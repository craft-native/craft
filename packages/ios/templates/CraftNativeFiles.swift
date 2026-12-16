import AVFoundation
import CryptoKit
import Darwin
import Foundation
import ImageIO
import Network
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

/// UserNotifications takes ownership of attachment files. Never give it a
/// picker/download original: stage copies and retain them until `add` answers.
final class CraftNotificationAttachments {
    let attachments: [UNNotificationAttachment]
    let directory: URL?

    init(_ raw: Any?) throws {
        guard let raw else { attachments = []; directory = nil; return }
        func invalid(_ message: String) -> NSError {
            NSError(domain: "CraftNotification", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
        guard let entries = raw as? [[String: Any]], entries.count <= 10 else {
            throw invalid("attachments must be an array of at most ten { id, path } entries")
        }
        var identifiers = Set<String>()
        let sources: [(String, URL)] = try entries.map { entry in
            guard let id = entry["id"] as? String, !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  identifiers.insert(id).inserted,
                  let path = entry["path"] as? String, let url = CraftNativeFiles.owned(path) else {
                throw invalid("Each attachment needs a unique nonempty id and an existing craft.files path")
            }
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  let size = attributes[.size] as? NSNumber, size.int64Value > 0, size.int64Value <= 50 * 1024 * 1024 else {
                throw invalid("An attachment must be a nonempty regular file no larger than 50 MiB")
            }
            return (id, url)
        }
        guard !sources.isEmpty else { attachments = []; directory = nil; return }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("craft-notification-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            attachments = try sources.map { id, source in
                // Use generated names, keeping the extension for iOS type detection.
                let copy = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(source.pathExtension)
                try FileManager.default.copyItem(at: source, to: copy)
                // iOS validates supported media, including the lower image/audio
                // limits. A failure rejects the entire notification, never a subset.
                return try UNNotificationAttachment(identifier: id, url: copy, options: nil)
            }
            directory = folder
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    func cleanup() {
        // Only our staging folder, never attachment.url (which iOS can move).
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    func schedule(_ request: UNNotificationRequest,
                  submit: (UNNotificationRequest, @escaping (Error?) -> Void) -> Void = { UNUserNotificationCenter.current().add($0, withCompletionHandler: $1) },
                  completion: @escaping (Error?) -> Void) {
        submit(request) { error in
            self.cleanup()
            completion(error)
        }
    }

    deinit { cleanup() }
}

// `craft.files` on a native screen: a photo picked from the library (or taken
// with the camera), a file downloaded for the share sheet, and those files
// sent as a multipart form through the screen's `fetch`.
//
// A file is a path in the app's temporary directory (tmp/craft-files/<id>/
// <name>), described to JavaScript as `{ path, name, type, size }`. Its bytes
// never cross the bridge: a picked photo goes from the picker to disk to the
// upload without becoming a base64 string in JavaScriptCore, so a photo costs
// what its file costs rather than a third more, twice over, in the screen's
// memory. `fetch` and the share sheet take the path; only files made here are
// read back for a form, so a screen cannot post an arbitrary file of the app's.

/// A request waiting on a system picker, as the one picker slot sees it.
protocol CraftPickerRequest: AnyObject {
    /// Where its picker is.
    var presence: CraftPickerPresence { get }
    /// It has neither been answered by its picker nor finished.
    var isWaiting: Bool { get }
    /// The picker went without a choice or a cancel reaching its delegate.
    /// One that was on screen answers as a cancel; one that never appeared
    /// answers that it could not be presented.
    func pickerLeft(shown: Bool)
}

extension CraftPickerRequest {
    /// Still waiting on a picker that can no longer answer.
    var lostItsPicker: Bool { isWaiting && presence.lost }
}

/// Where a request's picker is: on its way to the screen, on it, or gone.
///
/// UIKit tells a picker's delegate about a choice and about a cancel. It
/// says nothing when the picker goes because what presented it did (an app
/// closing the sheet the picker was on), or when it gives a presentation up
/// before it began: a system picker runs in another process and is presented
/// once that process answers, and by then the sheet it was to appear on may
/// have closed ("whose view is not in the window hierarchy", in the console
/// only). The request then never answered and kept the one picker slot:
/// every later pick was refused as BUSY until the app was restarted.
final class CraftPickerPresence {
    weak var picker: UIViewController?
    /// What the picker was handed to for presenting.
    weak var presenter: UIViewController?
    weak var watch: CraftPickerWatch?

    /// The picker has been on screen.
    var shown: Bool { watch?.shown ?? false }

    /// The picker cannot answer any more.
    var lost: Bool {
        guard let picker else { return true }
        if picker.presentingViewController != nil { return false }
        // It was on screen, is not now, and nothing presents it.
        if shown { return picker.viewIfLoaded?.window == nil }
        // It has not appeared yet, and what was to present it has gone.
        guard let presenter else { return true }
        return presenter.viewIfLoaded?.window == nil
    }
}

/// A view inside a system picker that says when the picker has been seen
/// and when it is gone: it leaves the window when the picker does and is
/// released when the picker is, whichever way that happens.
final class CraftPickerWatch: UIView {
    private(set) var shown = false
    private var left: ((_ shown: Bool) -> Void)?

    static func attach(to picker: UIViewController, left: @escaping (_ shown: Bool) -> Void) -> CraftPickerWatch {
        let watch = CraftPickerWatch(frame: .zero)
        watch.isHidden = true
        watch.isUserInteractionEnabled = false
        watch.left = left
        picker.view.addSubview(watch)
        return watch
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { shown = true } else if shown { report() }
    }

    deinit { report() }

    private func report() {
        guard let left else { return }
        let shown = shown
        DispatchQueue.main.async { left(shown) }
    }
}

enum CraftNativeFiles {
    /// The longest side of a picked photo unless the screen asks otherwise:
    /// sharp on any phone screen and in a share card, a few hundred kilobytes
    /// as JPEG, where the original can be 48 megapixels of HEIC.
    static let defaultMaxPixels = 2048
    static let largestMaxPixels = 8192
    static let defaultQuality = 0.85
    /// The part of a refused download's answer handed back, for its error.
    static let errorBodyLimit = 64 * 1024
    /// Ceiling for `files.download` (100 MiB), matching Android and browser.
    static let defaultDownloadMaxBytes: Int64 = 100 * 1024 * 1024

    static var root: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("craft-files", isDirectory: true)
    }

    private static let lock = NSLock()
    private static var swept = false
    /// The picker on screen, kept alive until it answers. One at a time.
    private static var activePicker: NSObject?

    /// The slot is free when nothing holds it, or when what holds it is
    /// waiting on a picker that can no longer answer.
    private static func pickerSlotIsFree() -> Bool {
        guard let request = activePicker as? CraftPickerRequest else { return activePicker == nil }
        guard request.lostItsPicker else { return false }
        activePicker = nil
        request.pickerLeft(shown: request.presence.shown)
        return true
    }

    /// Follow `picker` for the request that is waiting on it.
    private static func watch(_ picker: UIViewController, for request: CraftPickerRequest) {
        let presence = request.presence
        presence.picker = picker
        presence.presenter = CraftPresenter.topViewController()
        presence.watch = CraftPickerWatch.attach(to: picker) { [weak request] shown in request?.pickerLeft(shown: shown) }
        awaitAppearance(of: request, checks: 60)
    }

    /// Until the picker is on screen nothing of its own can say it never
    /// will be, and UIKit may hold a presentation it cannot make for as long
    /// as the picker's process takes to answer. Look twice a second, for half
    /// a minute at most, and answer for a picker whose presenter has gone.
    private static func awaitAppearance(of request: CraftPickerRequest, checks: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak request] in
            guard let request, request.isWaiting, !request.presence.shown else { return }
            if request.presence.lost {
                request.pickerLeft(shown: false)
            } else if checks > 1 {
                awaitAppearance(of: request, checks: checks - 1)
            }
        }
    }

    // MARK: Files of our own

    /// A new file called `name`, in a folder of its own so two files can share
    /// a name (the share sheet shows it).
    static func newFile(named name: String) throws -> URL {
        sweepOnce()
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(safeName(name))
    }

    /// The file at `path` when it is one made here and still there, else nil.
    static func owned(_ path: String) -> URL? {
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        let base = root.standardizedFileURL.resolvingSymlinksInPath().path + "/"
        var isDirectory: ObjCBool = false
        guard url.path.hasPrefix(base),
              FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else { return nil }
        return url
    }

    /// A file name with no path in it that the disk will take. A long name
    /// is cut to fit and keeps its extension, which is how a share sheet and
    /// an upload know what the file is.
    static func safeName(_ name: String) -> String {
        let parts = name.components(separatedBy: CharacterSet(charactersIn: "/\\:\u{0}\r\n"))
        var cleaned = parts.joined(separator: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        // 255 UTF-16 units is what the file system takes, and 120 characters
        // of flags or family emoji is more than that.
        guard cleaned.count > 120 || cleaned.utf16.count > 255 else { return cleaned.isEmpty ? "file" : cleaned }
        let ending = (cleaned as NSString).pathExtension
        let suffix = ending.isEmpty || ending.count > 15 ? "" : "." + ending
        var stem = String(cleaned.dropLast(suffix.count).prefix(120 - suffix.count))
        while (stem + suffix).utf16.count > 255, !stem.isEmpty { stem.removeLast() }
        return stem + suffix
    }

    static func describe(_ url: URL, type: String, extra: [String: Any] = [:]) -> [String: Any] {
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        var info: [String: Any] = ["path": url.path, "name": url.lastPathComponent, "type": type, "size": size]
        for (key, value) in extra { info[key] = value }
        return info
    }

    /// Forget only the requested owned file. True only when it was removed;
    /// pruning its now-empty directory is best effort, not recursive deletion.
    @discardableResult
    static func remove(_ path: String) -> Bool {
        guard let url = owned(path) else { return false }
        // unlink cannot recursively remove a directory if the entry changes
        // after ownership validation. A denied or already-gone file is false.
        guard url.path.withCString({ unlink($0) }) == 0 else { return false }
        let parent = url.deletingLastPathComponent()
        let base = root.standardizedFileURL.resolvingSymlinksInPath()
        if parent.path != base.path {
            // rmdir refuses nonempty directories, even if a sibling appears
            // concurrently. Never recursively delete an imported file's peers.
            _ = parent.path.withCString { rmdir($0) }
        }
        return true
    }

    /// Files from earlier launches that nobody removed: the system clears tmp
    /// eventually, this clears what is a day old the first time a file is made.
    private static func sweepOnce() {
        lock.lock()
        let first = !swept
        swept = true
        lock.unlock()
        guard first else { return }
        let fm = FileManager.default
        let dayAgo = Date().addingTimeInterval(-86_400)
        let folders = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for folder in folders {
            // Only generic per-file folders: private voice captures have their
            // own launch lifetime and must not be swept during a live recording.
            guard UUID(uuidString: folder.lastPathComponent) != nil else { continue }
            let created = (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
            if created < dayAgo { try? fm.removeItem(at: folder) }
        }
    }

    // MARK: Picking a photo

    /// A photo from the library (PHPickerViewController: no permission asked,
    /// the person sees only the picker) or, with `source: 'camera'` and the
    /// camera enabled, a new one (UIImagePickerController). Saved as a JPEG no
    /// larger than `maxPixels` on its longest side, upright, with no metadata
    /// (no location) left in it. Answers the file, or null when the person
    /// closed the picker. Main thread.
    static func pickImage(_ options: [String: Any], cameraEnabled: Bool, requestToken: String? = nil, isCancelled: @escaping () -> Bool = { false }, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        guard !isCancelled() else { done(.failure(importCancelled())); return }
        let maxPixels = craftNativeNumber(options["maxPixels"])
            .map { $0.doubleValue }
            .flatMap { value in
                guard value.isFinite else { return nil }
                return Int(max(64, min(Double(largestMaxPixels), value)))
            } ?? defaultMaxPixels
        let quality = min(1, max(0.1, craftNativeNumber(options["quality"])
            .map { $0.doubleValue }
            .flatMap { $0.isFinite ? $0 : nil } ?? defaultQuality))
        let source = options["source"] as? String ?? "library"
        guard pickerSlotIsFree() else {
            done(.failure(CraftNativeActionError(code: "BUSY", message: "A picker is already open")))
            return
        }
        if source == "camera" {
            #if CRAFT_PERMISSION_CAMERA
            guard cameraEnabled else {
                done(.failure(CraftNativeActionError(code: "CAPABILITY_DISABLED", message: "The camera is disabled")))
                return
            }
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                done(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "This device has no camera")))
                return
            }
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            presentCamera(picker, maxPixels: maxPixels, quality: quality, requestToken: requestToken, isCancelled: isCancelled, done: done)
            #else
            done(.failure(CraftNativeActionError(code: "CAPABILITY_DISABLED", message: "The camera was not enabled when this app was built")))
            #endif
            return
        }
        guard source == "library" else {
            done(.failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.pickImage source is 'library' or 'camera'")))
            return
        }

        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        // The file as it is (HEIC stays HEIC): it is decoded once, below, at the size wanted.
        configuration.preferredAssetRepresentationMode = .current
        let delegate = LibraryDelegate(maxPixels: maxPixels, quality: quality, requestToken: requestToken, isCancelled: isCancelled, done: done)
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = delegate
        delegate.controller = picker
        activePicker = delegate
        watch(picker, for: delegate)
        if !CraftPresenter.present(picker, from: nil) {
            delegate.finish(.failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the photo picker")))
        }
    }

    /// Decode `source` at no more than `maxPixels` on its longest side, turned
    /// upright, and write it as a JPEG. ImageIO's thumbnail reads only what
    /// that size needs, so a huge original never sits in memory whole.
    static func writeJPEG(from source: CGImageSource, maxPixels: Int, quality: Double, name: String) -> Result<Any, CraftNativeActionError> {
        let thumbnail: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnail as CFDictionary) else {
            return .failure(CraftNativeActionError(code: "DECODE_ERROR", message: "The photo could not be read"))
        }
        return writeJPEG(image, quality: quality, name: name)
    }

    static func writeJPEG(_ image: CGImage, quality: Double, name: String) -> Result<Any, CraftNativeActionError> {
        do {
            let url = try newFile(named: name)
            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
                return .failure(CraftNativeActionError(code: "WRITE_ERROR", message: "The photo could not be saved"))
            }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
                return .failure(CraftNativeActionError(code: "WRITE_ERROR", message: "The photo could not be saved"))
            }
            return .success(describe(url, type: "image/jpeg", extra: ["width": image.width, "height": image.height]))
        } catch {
            return .failure(CraftNativeActionError(code: "WRITE_ERROR", message: error.localizedDescription))
        }
    }

    /// `IMG_1234.jpg` for the picker's `IMG_1234`, `photo.jpg` without one.
    static func jpegName(_ suggested: String?) -> String {
        var base = safeName(suggested ?? "photo")
        if let dot = base.lastIndex(of: "."), dot > base.startIndex { base = String(base[..<dot]) }
        return "\(base).jpg"
    }

    final class LibraryDelegate: NSObject, PHPickerViewControllerDelegate, CraftPickerRequest {
        let maxPixels: Int
        let quality: Double
        let videoLimit: Int?
        let requestToken: String?
        let isCancelled: () -> Bool
        let done: (Result<Any, CraftNativeActionError>) -> Void
        weak var controller: PHPickerViewController?
        private let stateLock = NSLock()
        private var cancelled = false
        private var answered = false
        private var finished = false
        private var progress: Progress?

        init(maxPixels: Int = defaultMaxPixels, quality: Double = defaultQuality, videoLimit: Int? = nil, requestToken: String?, isCancelled: @escaping () -> Bool, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
            self.maxPixels = maxPixels
            self.quality = quality
            self.videoLimit = videoLimit
            self.requestToken = requestToken
            self.isCancelled = isCancelled
            self.done = done
        }

        private func cancellationRequested() -> Bool {
            stateLock.lock()
            let value = cancelled
            stateLock.unlock()
            return value || isCancelled()
        }

        func cancel() {
            guard !finished else { return }
            stateLock.lock()
            cancelled = true
            stateLock.unlock()
            answered = true
            progress?.cancel()
            controller?.dismiss(animated: false)
            // A provider may ignore Progress.cancel or never answer. Release
            // the UI now, retaining our own cancellation flag after the bridge
            // drains its token so a late callback cannot resurrect the import.
            finish(.failure(importCancelled()))
        }

        func finish(_ result: Result<Any, CraftNativeActionError>) {
            DispatchQueue.main.async {
                let cancelled = self.cancellationRequested()
                if self.finished || cancelled {
                    if case .success(let value) = result,
                       let file = value as? [String: Any], let path = file["path"] as? String {
                        CraftNativeFiles.remove(path)
                    }
                }
                guard !self.finished else { return }
                self.finished = true
                self.progress = nil
                self.controller?.dismiss(animated: false)
                if activePicker === self { activePicker = nil }
                self.done(cancelled ? .failure(importCancelled()) : result)
            }
        }

        let presence = CraftPickerPresence()
        var isWaiting: Bool { !answered && !finished }

        func pickerLeft(shown: Bool) {
            guard lostItsPicker else { return }
            answered = true
            finish(shown ? .success(NSNull()) : .failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the \(videoLimit == nil ? "photo" : "video") picker")))
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            // A picker whose request was already answered still closes.
            guard !answered else { picker.dismiss(animated: true); return }
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider else {
                answered = true
                finish(.success(NSNull()))
                return
            }
            load(provider)
        }

        func load(_ provider: NSItemProvider) {
            guard !answered else { return }
            answered = true
            guard !cancellationRequested() else { finish(.failure(importCancelled())); return }
            let type = videoLimit == nil ? UTType.image.identifier : UTType.movie.identifier
            guard provider.hasItemConformingToTypeIdentifier(type) else {
                finish(.failure(CraftNativeActionError(code: "DECODE_ERROR", message: "The selected media has an unsupported type")))
                return
            }
            let name = CraftNativeFiles.jpegName(provider.suggestedName)
            // The file is only there for the length of this callback.
            progress = provider.loadFileRepresentation(forTypeIdentifier: type) { url, error in
                guard !self.cancellationRequested() else { self.finish(.failure(importCancelled())); return }
                if let limit = self.videoLimit {
                    guard let url else {
                        self.finish(.failure(CraftNativeActionError(code: "READ_ERROR", message: error?.localizedDescription ?? "The video could not be read")))
                        return
                    }
                    self.finish(CraftNativeFiles.copyVideo(url, limit: limit, isCancelled: self.cancellationRequested))
                    return
                }
                guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
                    self.finish(.failure(CraftNativeActionError(code: "DECODE_ERROR", message: error?.localizedDescription ?? "The photo could not be read")))
                    return
                }
                self.finish(CraftNativeFiles.writeJPEG(from: source, maxPixels: self.maxPixels, quality: self.quality, name: name))
            }
        }
    }

    #if CRAFT_PERMISSION_CAMERA
    /// The caller checks camera permission configuration and device availability
    /// before constructing a camera picker. Keep presentation ownership here so
    /// failure and cancellation use the same exactly-once settlement path.
    static func presentCamera(_ picker: UIImagePickerController, maxPixels: Int, quality: Double, requestToken: String?, isCancelled: @escaping () -> Bool, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        let delegate = CameraDelegate(maxPixels: maxPixels, quality: quality, requestToken: requestToken, isCancelled: isCancelled, done: done)
        picker.delegate = delegate
        delegate.controller = picker
        activePicker = delegate
        watch(picker, for: delegate)
        if !CraftPresenter.present(picker, from: nil) {
            delegate.finish(.failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the camera")))
        }
    }

    final class CameraDelegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate, CraftPickerRequest {
        let maxPixels: Int
        let quality: Double
        let requestToken: String?
        let isCancelled: () -> Bool
        let done: (Result<Any, CraftNativeActionError>) -> Void
        weak var controller: UIImagePickerController?
        private var answered = false
        private var finished = false
        private var cancelled = false

        init(maxPixels: Int, quality: Double, requestToken: String?, isCancelled: @escaping () -> Bool, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
            self.maxPixels = maxPixels
            self.quality = quality
            self.requestToken = requestToken
            self.isCancelled = isCancelled
            self.done = done
        }

        func cancel() {
            guard !finished else { return }
            cancelled = true
            answered = true
            controller?.dismiss(animated: false)
            finish(.failure(importCancelled()))
        }

        func finish(_ result: Result<Any, CraftNativeActionError>) {
            DispatchQueue.main.async {
                let cancelled = self.cancelled || self.isCancelled()
                if self.finished || cancelled {
                    if case .success(let value) = result,
                       let file = value as? [String: Any], let path = file["path"] as? String {
                        CraftNativeFiles.remove(path)
                    }
                }
                guard !self.finished else { return }
                self.finished = true
                self.controller?.dismiss(animated: false)
                if activePicker === self { activePicker = nil }
                self.done(cancelled ? .failure(importCancelled()) : result)
            }
        }

        private static let photoDateFormatterLock = NSLock()
        private static let photoDateFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            return formatter
        }()

        private static func photoTimestamp() -> String {
            photoDateFormatterLock.lock()
            defer { photoDateFormatterLock.unlock() }
            return photoDateFormatter.string(from: Date())
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard !answered else { return }
            answered = true
            guard !cancelled, !isCancelled() else { finish(.failure(importCancelled())); return }
            picker.dismiss(animated: true)
            guard let image = info[.originalImage] as? UIImage else {
                finish(.failure(CraftNativeActionError(code: "DECODE_ERROR", message: "The photo could not be read")))
                return
            }
            // Drawn at the size wanted, which also turns it upright.
            let longest = max(image.size.width * image.scale, image.size.height * image.scale)
            let factor = min(1, CGFloat(maxPixels) / max(1, longest))
            let size = CGSize(width: (image.size.width * image.scale * factor).rounded(), height: (image.size.height * image.scale * factor).rounded())
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            guard let cgImage = drawn.cgImage else {
                finish(.failure(CraftNativeActionError(code: "DECODE_ERROR", message: "The photo could not be read")))
                return
            }
            finish(CraftNativeFiles.writeJPEG(cgImage, quality: quality, name: "IMG_\(Self.photoTimestamp()).jpg"))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            guard !answered else { return }
            answered = true
            finish(.success(NSNull()))
        }

        let presence = CraftPickerPresence()
        var isWaiting: Bool { !answered && !finished }

        func pickerLeft(shown: Bool) {
            guard lostItsPicker else { return }
            answered = true
            finish(shown ? .success(NSNull()) : .failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the camera")))
        }
    }

    #endif

    // MARK: Picking a video

    /// System pickers grant access to just the selected video. Copy it while
    /// the provider's URL is valid; no movie bytes cross JavaScriptCore.
    static func pickVideo(_ options: [String: Any], requestToken: String? = nil, isCancelled: @escaping () -> Bool = { false }, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        guard !isCancelled() else { done(.failure(importCancelled())); return }
        guard pickerSlotIsFree() else {
            done(.failure(CraftNativeActionError(code: "BUSY", message: "A picker is already open")))
            return
        }
        let limit = craftNativeNumber(options["maxBytes"])
            .map { $0.doubleValue }
            .flatMap { value in
                guard value.isFinite else { return nil }
                return Int(max(1, min(Double(512 * 1024 * 1024), value)))
            } ?? 512 * 1024 * 1024
        if options["source"] as? String == "files" {
            let delegate = DocumentDelegate(limit: limit, video: true, requestToken: requestToken, isCancelled: isCancelled, done: done)
            var types: [UTType] = [.movie]
            if let webm = UTType(filenameExtension: "webm") { types.append(webm) }
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
            picker.allowsMultipleSelection = false
            picker.delegate = delegate
            delegate.controller = picker
            activePicker = delegate
            watch(picker, for: delegate)
            if !CraftPresenter.present(picker, from: nil) {
                delegate.finish(.failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the video picker")))
            }
        } else {
            var configuration = PHPickerConfiguration()
            configuration.filter = .videos
            configuration.selectionLimit = 1
            configuration.preferredAssetRepresentationMode = .current
            let delegate = LibraryDelegate(videoLimit: limit, requestToken: requestToken, isCancelled: isCancelled, done: done)
            let picker = PHPickerViewController(configuration: configuration)
            picker.delegate = delegate
            delegate.controller = picker
            activePicker = delegate
            watch(picker, for: delegate)
            if !CraftPresenter.present(picker, from: nil) {
                delegate.finish(.failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the video picker")))
            }
        }
    }

    // MARK: Picking a general file

    /// Pick one or more documents and copy them into app-owned storage while
    /// the security-scoped URLs are valid. `contentTypes` accepts MIME types,
    /// UTIs, or filename extensions; an empty list means any document.
    static func pickFile(_ options: [String: Any], requestToken: String? = nil, isCancelled: @escaping () -> Bool = { false }, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        guard !isCancelled() else { done(.failure(importCancelled())); return }
        guard pickerSlotIsFree() else {
            done(.failure(CraftNativeActionError(code: "BUSY", message: "A picker is already open")))
            return
        }
        let limit = craftNativeNumber(options["maxBytes"])
            .map { $0.doubleValue }
            .flatMap { value in
                guard value.isFinite else { return nil }
                return Int(max(1, min(Double(512 * 1024 * 1024), value)))
            } ?? 512 * 1024 * 1024
        let selectionLimit = craftNativeNumber(options["maxSelections"])
            .map { $0.doubleValue }
            .flatMap { value in
                guard value.isFinite else { return nil }
                return Int(max(1, min(20, value)))
            } ?? 1
        let types: [UTType]
        do {
            types = try documentTypes(options["contentTypes"])
        } catch let error as CraftNativeActionError {
            done(.failure(error))
            return
        } catch {
            done(.failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.pickFile contentTypes are invalid")))
            return
        }
        let delegate = DocumentDelegate(limit: limit, video: false, selectionLimit: selectionLimit, requestToken: requestToken, isCancelled: isCancelled, done: done)
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = selectionLimit > 1
        picker.delegate = delegate
        delegate.controller = picker
        activePicker = delegate
        watch(picker, for: delegate)
        if !CraftPresenter.present(picker, from: nil) {
            delegate.finish(.failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the file picker")))
        }
    }

    /// Resolve an app-supplied content filter without silently broadening it.
    /// A MIME type, UTI, or extension is enough for `UTType`; applications can
    /// therefore ask for `application/pdf`, `com.adobe.pdf`, or `pdf` alike.
    private static func documentTypes(_ value: Any?) throws -> [UTType] {
        guard let value else { return [.item] }
        guard let entries = value as? [Any] else {
            throw CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.pickFile contentTypes must be an array")
        }
        guard !entries.isEmpty else { return [.item] }
        var types: [UTType] = []
        for entry in entries {
            guard let raw = entry as? String else {
                throw CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.pickFile contentTypes must be strings")
            }
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty,
                  let type = UTType(mimeType: name) ?? UTType(name) ?? UTType(filenameExtension: name.trimmingCharacters(in: CharacterSet(charactersIn: "."))) else {
                throw CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.pickFile contentType is not a MIME type, UTI, or extension: \(raw)")
            }
            types.append(type)
        }
        return types
    }

    /// Copy an arbitrary selected document into Craft's private file area and
    /// return the same descriptor used by downloads, writes, and uploads.
    static func copyFile(_ source: URL, limit: Int, isCancelled: () -> Bool = { false }) -> Result<Any, CraftNativeActionError> {
        let contentType = (try? source.resourceValues(forKeys: [.contentTypeKey]))?.contentType
        return copyImport(source, limit: limit, type: mimeType(for: source, contentType: contentType), isCancelled: isCancelled)
    }

    private static func importCancelled() -> CraftNativeActionError {
        CraftNativeActionError(code: "CANCELLED", message: "The file import was cancelled")
    }

    /// Validate the opened file, not just its path metadata. Nonblocking open
    /// avoids hanging on a FIFO; no-follow refuses symlinks. Metadata is only
    /// an early rejection: enforce the limit on bytes actually read as well.
    private static func copyImport(_ source: URL, limit: Int, type: String, isCancelled: () -> Bool) -> Result<Any, CraftNativeActionError> {
        var destination: URL?
        var succeeded = false
        defer {
            if !succeeded, let destination {
                _ = destination.path.withCString { unlink($0) }
                _ = destination.deletingLastPathComponent().path.withCString { rmdir($0) }
            }
        }
        do {
            guard !isCancelled() else { throw importCancelled() }
            guard source.isFileURL else {
                throw CraftNativeActionError(code: "INVALID_FILE", message: "Choose a regular local file")
            }
            let descriptor = source.path.withCString { open($0, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC) }
            guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            let input = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            defer { try? input.close() }
            var metadata = stat()
            guard fstat(descriptor, &metadata) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            guard metadata.st_mode & S_IFMT == S_IFREG else {
                throw CraftNativeActionError(code: "INVALID_FILE", message: "Choose a regular file, not a directory or special file")
            }
            let oversized = CraftNativeActionError(code: "FILE_TOO_LARGE", message: "Choose a nonempty file no larger than \(limit) bytes.")
            guard limit > 0, metadata.st_size > 0, metadata.st_size <= limit else { throw oversized }
            let target = try newFile(named: source.lastPathComponent)
            destination = target
            guard FileManager.default.createFile(atPath: target.path, contents: nil) else {
                throw CraftNativeActionError(code: "WRITE_ERROR", message: "The imported file could not be created")
            }
            let output = try FileHandle(forWritingTo: target)
            defer { try? output.close() }
            var total = 0
            while true {
                guard !isCancelled() else { throw importCancelled() }
                // At the limit, probe one more byte without writing it. This
                // also avoids overflowing limit + 1 for an Int.max caller.
                let chunk = try input.read(upToCount: max(1, min(64 * 1024, limit - total))) ?? Data()
                guard !isCancelled() else { throw importCancelled() }
                if chunk.isEmpty { break }
                guard chunk.count <= limit - total else { throw oversized }
                try output.write(contentsOf: chunk)
                total += chunk.count
            }
            guard total > 0 else { throw oversized }
            try output.close()
            guard !isCancelled() else { throw importCancelled() }
            succeeded = true
            return .success(describe(target, type: type))
        } catch {
            return .failure((error as? CraftNativeActionError) ?? CraftNativeActionError(code: "READ_ERROR", message: error.localizedDescription))
        }
    }

    /// All-or-nothing ownership for a multi-document selection. Security scope
    /// lasts through each copy; cancellation also rolls back earlier results.
    static func copyFiles(_ sources: [URL], limit: Int, isCancelled: () -> Bool = { false }) -> Result<Any, CraftNativeActionError> {
        var results: [[String: Any]] = []
        var succeeded = false
        defer {
            if !succeeded { results.compactMap { $0["path"] as? String }.forEach { remove($0) } }
        }
        for source in sources {
            guard !isCancelled() else { return .failure(importCancelled()) }
            let granted = source.startAccessingSecurityScopedResource()
            defer { if granted { source.stopAccessingSecurityScopedResource() } }
            switch copyFile(source, limit: limit, isCancelled: isCancelled) {
            case .success(let value):
                guard let info = value as? [String: Any] else {
                    return .failure(CraftNativeActionError(code: "READ_ERROR", message: "The selected file could not be described"))
                }
                results.append(info)
            case .failure(let error): return .failure(error)
            }
        }
        guard !isCancelled() else { return .failure(importCancelled()) }
        succeeded = true
        return .success(results)
    }

    private static func mimeType(for source: URL, contentType: UTType?) -> String {
        let generic = "application/octet-stream"
        if let preferred = contentType?.preferredMIMEType, preferred != generic { return preferred }
        if let preferred = UTType(filenameExtension: source.pathExtension)?.preferredMIMEType, preferred != generic {
            return preferred
        }
        switch source.pathExtension.lowercased() {
        case "gpx": return "application/gpx+xml"
        case "tcx": return "application/vnd.garmin.tcx+xml"
        case "fit": return "application/vnd.ant.fit"
        case "csv": return "text/csv"
        case "json": return "application/json"
        case "txt": return "text/plain"
        default: return generic
        }
    }

    /// Screen disposal can cancel a request while its system picker is open.
    /// A stale request must never dismiss a newer request's picker.
    static func cancelPicker(requestToken: String) {
        DispatchQueue.main.async {
            #if CRAFT_PERMISSION_CAMERA
            if let picker = activePicker as? CameraDelegate, picker.requestToken == requestToken {
                picker.cancel()
                return
            }
            #endif
            if let picker = activePicker as? LibraryDelegate, picker.requestToken == requestToken {
                picker.cancel()
                return
            }
            guard let picker = activePicker as? DocumentDelegate,
                  picker.requestToken == requestToken else { return }
            picker.cancel()
        }
    }

    final class DocumentDelegate: NSObject, UIDocumentPickerDelegate, CraftPickerRequest {
        let limit: Int
        let video: Bool
        let selectionLimit: Int
        let requestToken: String?
        let isCancelled: () -> Bool
        let done: (Result<Any, CraftNativeActionError>) -> Void
        weak var controller: UIDocumentPickerViewController?
        private let stateLock = NSLock()
        private var cancelled = false
        private var answered = false
        private var finished = false
        private var importing = false

        init(limit: Int, video: Bool, selectionLimit: Int = 1, requestToken: String?, isCancelled: @escaping () -> Bool, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
            self.limit = limit; self.video = video; self.selectionLimit = max(1, selectionLimit)
            self.requestToken = requestToken; self.isCancelled = isCancelled; self.done = done
        }

        private func cancellationRequested() -> Bool {
            stateLock.lock()
            let value = cancelled
            stateLock.unlock()
            return value || isCancelled()
        }

        func cancel() {
            guard !finished else { return }
            stateLock.lock()
            cancelled = true
            stateLock.unlock()
            answered = true
            controller?.dismiss(animated: false)
            // Do not drain the cancellation token while a worker still polls
            // it: that would let the remainder of a cancelled copy succeed.
            if !importing { finish(.failure(importCancelled())) }
        }

        func finish(_ result: Result<Any, CraftNativeActionError>) {
            DispatchQueue.main.async {
                let cancelled = self.cancellationRequested()
                if self.finished || cancelled, case .success(let value) = result {
                    if let file = value as? [String: Any], let path = file["path"] as? String {
                        CraftNativeFiles.remove(path)
                    } else if let files = value as? [[String: Any]] {
                        for file in files {
                            if let path = file["path"] as? String { CraftNativeFiles.remove(path) }
                        }
                    }
                }
                guard !self.finished else { return }
                self.finished = true
                self.controller?.dismiss(animated: false)
                if activePicker === self { activePicker = nil }
                self.done(cancelled ? .failure(importCancelled()) : result)
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            guard !answered else { return }
            answered = true
            finish(.success(video ? NSNull() : []))
        }

        let presence = CraftPickerPresence()
        var isWaiting: Bool { !answered && !finished }

        func pickerLeft(shown: Bool) {
            guard lostItsPicker else { return }
            answered = true
            finish(shown ? .success(video ? NSNull() : []) : .failure(CraftNativeActionError(code: "PICKER_ERROR", message: "Unable to present the \(video ? "video" : "file") picker")))
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard !answered else { return }
            answered = true
            guard !cancellationRequested() else { finish(.failure(importCancelled())); return }
            let urls = video ? Array(urls.prefix(1)) : Array(urls.prefix(selectionLimit))
            guard !urls.isEmpty else { finish(.success(video ? NSNull() : [])); return }
            importing = true
            let (limit, isCancelled, video) = (self.limit, self.cancellationRequested, self.video)
            DispatchQueue.global(qos: .userInitiated).async {
                let result: Result<Any, CraftNativeActionError>
                if video {
                    let url = urls[0]
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    result = CraftNativeFiles.copyVideo(url, limit: limit, isCancelled: isCancelled)
                } else {
                    result = CraftNativeFiles.copyFiles(urls, limit: limit, isCancelled: isCancelled)
                }
                self.finish(result)
            }
        }
    }

    static func copyVideo(_ source: URL, limit: Int, isCancelled: () -> Bool = { false }) -> Result<Any, CraftNativeActionError> {
        let ext = source.pathExtension.lowercased()
        let types = ["mp4": "video/mp4", "m4v": "video/x-m4v", "mov": "video/quicktime", "webm": "video/webm"]
        guard let type = types[ext] else {
            return .failure(CraftNativeActionError(code: "INVALID_VIDEO", message: "Choose an MP4, MOV or WebM video."))
        }
        return copyImport(source, limit: limit, type: type, isCancelled: isCancelled)
    }

    // MARK: Sending files

    /// A multipart/form-data body from a screen's `FormData`: parts are
    /// `{ name, value }` or `{ name, path, filename?, type? }`, a file made
    /// here. Answers the body and its boundary.
    static func multipart(_ parts: [Any]) -> Result<(URL, String), CraftNativeActionError> {
        let boundary = "craft-\(UUID().uuidString)"
        var temporary: URL?
        do {
            let destination = try newFile(named: "upload.multipart")
            temporary = destination
            FileManager.default.createFile(atPath: destination.path, contents: nil)
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }
            func append(_ text: String) throws { try output.write(contentsOf: Data(text.utf8)) }
            for item in parts {
                guard let part = item as? [String: Any], let name = part["name"] as? String else {
                    throw CraftNativeActionError(code: "INVALID_ARGUMENT", message: "A form part needs a name")
                }
                try append("--\(boundary)\r\n")
                if let path = part["path"] as? String {
                    guard let url = owned(path) else {
                        throw CraftNativeActionError(code: "INVALID_ARGUMENT", message: "A form file must be one craft.files made, and still there")
                    }
                    let filename = (part["filename"] as? String).map(safeName) ?? url.lastPathComponent
                    let type = (part["type"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "application/octet-stream"
                    try append("Content-Disposition: form-data; name=\"\(quoted(name))\"; filename=\"\(quoted(filename))\"\r\n")
                    try append("Content-Type: \(type.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: ""))\r\n\r\n")
                    let input = try FileHandle(forReadingFrom: url)
                    defer { try? input.close() }
                    while let chunk = try input.read(upToCount: 64 * 1024), !chunk.isEmpty {
                        try output.write(contentsOf: chunk)
                    }
                    try append("\r\n")
                } else {
                    try append("Content-Disposition: form-data; name=\"\(quoted(name))\"\r\n\r\n")
                    try append(part["value"] as? String ?? "")
                    try append("\r\n")
                }
            }
            try append("--\(boundary)--\r\n")
            return .success((destination, boundary))
        } catch {
            if let temporary, !remove(temporary.path) {
                try? FileManager.default.removeItem(at: temporary.deletingLastPathComponent())
            }
            return .failure((error as? CraftNativeActionError) ?? CraftNativeActionError(code: "WRITE_ERROR", message: error.localizedDescription))
        }
    }

    /// A name inside a quoted header value, escaped as browsers send it.
    static func quoted(_ value: String) -> String {
        value.replacingOccurrences(of: "\"", with: "%22").replacingOccurrences(of: "\r", with: "%0D").replacingOccurrences(of: "\n", with: "%0A")
    }

    /// Keep a downloaded body as a file made here: the name the screen gave,
    /// else the server's (`Content-Disposition`), else the address's.
    static func downloadExceedsLimit(at location: URL, response: HTTPURLResponse, maxBytes: Int64) -> Bool {
        if response.expectedContentLength > maxBytes { return true }
        if let size = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value,
           size > maxBytes { return true }
        return false
    }

    static func keepDownload(at location: URL, response: HTTPURLResponse, name: String?, maxBytes: Int64 = defaultDownloadMaxBytes) -> Result<Any, CraftNativeActionError> {
        if downloadExceedsLimit(at: location, response: response, maxBytes: maxBytes) {
            return .failure(CraftNativeActionError(code: "RESPONSE_TOO_LARGE", message: "File downloads are limited to \(maxBytes) bytes"))
        }
        let chosen = name.flatMap { $0.isEmpty ? nil : $0 } ?? response.suggestedFilename ?? "download"
        var created: URL?
        do {
            let url = try newFile(named: chosen)
            created = url
            try FileManager.default.moveItem(at: location, to: url)
            let type = (response.mimeType ?? "application/octet-stream")
            return .success(describe(url, type: type, extra: ["ok": true, "status": response.statusCode]))
        } catch {
            if let created { try? FileManager.default.removeItem(at: created.deletingLastPathComponent()) }
            return .failure(CraftNativeActionError(code: "WRITE_ERROR", message: error.localizedDescription))
        }
    }

    /// Base64 as `atob` reads it, which is what the browser host runs and
    /// what Android is held to: the alphabet, ASCII white space anywhere,
    /// padding optional but right when it is there, and nothing else.
    /// Foundation alone wants the padding present and lets a third `=` by.
    static func decodeBase64(_ text: String) -> Data? {
        var data = [UInt8]()
        data.reserveCapacity(text.utf8.count + 2)
        var padding = 0
        for byte in text.utf8 {
            switch byte {
            case 0x20, 0x09, 0x0A, 0x0C, 0x0D: continue
            case UInt8(ascii: "="): padding += 1
            case _ where padding > 0: return nil
            case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "+"), UInt8(ascii: "/"):
                data.append(byte)
            default: return nil
            }
        }
        guard padding <= 2, data.count % 4 != 1, padding == 0 || (data.count + padding) % 4 == 0 else { return nil }
        data.append(contentsOf: repeatElement(UInt8(ascii: "="), count: (4 - data.count % 4) % 4))
        return Data(base64Encoded: Data(data))
    }

    /// What a screen made itself (a CSV export, a route it built) written as
    /// a file for the share sheet: `data` is text (`encoding: 'utf8'`, the
    /// default, so a CSV crosses the bridge once and no larger) or base64
    /// (`encoding: 'base64'`, for bytes). What is already on a server is
    /// `download`ed instead, straight to disk.
    static func write(name: String, data: Any?, options: [String: Any]) -> Result<Any, CraftNativeActionError> {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.write needs a file name"))
        }
        guard let text = data as? String else {
            return .failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.write needs its contents as a string"))
        }
        // Absent or null is utf8. Anything else that is not one of the two
        // names is refused, a number included, rather than read as utf8.
        let encoding: String?
        switch options["encoding"] {
        case nil, is NSNull: encoding = "utf8"
        case let named: encoding = named as? String
        }
        let bytes: Data
        switch encoding {
        case "utf8":
            bytes = Data(text.utf8)
        case "base64":
            guard let decoded = decodeBase64(text) else {
                return .failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.write was given base64 it could not read"))
            }
            bytes = decoded
        default:
            return .failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "files.write encoding is 'utf8' or 'base64'"))
        }
        let type = (options["type"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "application/octet-stream"
        var created: URL?
        do {
            let url = try newFile(named: name)
            created = url
            try bytes.write(to: url, options: .atomic)
            return .success(describe(url, type: type))
        } catch {
            if let created { try? FileManager.default.removeItem(at: created.deletingLastPathComponent()) }
            return .failure(CraftNativeActionError(code: "WRITE_ERROR", message: error.localizedDescription))
        }
    }

    /// A refused download: its status and the start of its answer, so the
    /// screen can say what the server said. No file is kept.
    static func refusedDownload(at location: URL?, response: HTTPURLResponse) -> [String: Any] {
        var text = ""
        if let location, let handle = try? FileHandle(forReadingFrom: location) {
            let data = handle.readData(ofLength: errorBodyLimit)
            try? handle.close()
            text = String(decoding: data, as: UTF8.self)
        }
        return ["ok": false, "status": response.statusCode, "body": text]
    }
}

// MARK: Exporting a video for upload (#595)

/// `craft.files.exportVideo`: one phone clip in (HEVC, HDR, rotated, 4K60),
/// a small MP4 any browser plays out. H.264 High and AAC, BT.709 SDR (the
/// video composition tone-maps HDR), the rotation drawn into the pixels, no
/// metadata, moov first. The poster is taken from the written MP4, so it is
/// SDR, upright and the video's size. The original file is left alone.
final class CraftVideoExport {
    struct Options {
        var box = (1280, 720)
        var fps = 30.0
        var bitrate = 3_000_000
        var posterAt: Double?
        var poster = true
        var progressID = ""

        init(_ options: [String: Any]) throws {
            func invalid(_ message: String) -> CraftNativeActionError { CraftNativeActionError(code: "INVALID_ARGUMENT", message: message) }
            if let value = options["maxBox"] {
                guard let pair = value as? [Any], pair.count == 2,
                      let a = craftNativeNumber(pair[0])?.doubleValue, let b = craftNativeNumber(pair[1])?.doubleValue,
                      a.isFinite, b.isFinite, a >= 16, b >= 16, a <= 7680, b <= 7680 else {
                    throw invalid("exportVideo maxBox is [width, height], each 16 to 7680")
                }
                box = (Int(a), Int(b))
            }
            if let value = options["fps"] {
                guard let fps = craftNativeNumber(value)?.doubleValue, fps.isFinite, fps >= 1, fps <= 120 else { throw invalid("exportVideo fps is 1 to 120") }
                self.fps = fps
            }
            if let value = options["bitrateKbps"] {
                guard let kbps = craftNativeNumber(value)?.doubleValue, kbps.isFinite, kbps >= 100, kbps <= 50_000 else { throw invalid("exportVideo bitrateKbps is 100 to 50000") }
                bitrate = Int(kbps * 1000)
            }
            if let value = options["poster"] {
                if let enabled = value as? Bool { poster = enabled }
                else if let spec = value as? [String: Any] {
                    if let at = spec["at"] {
                        guard let seconds = craftNativeNumber(at)?.doubleValue, seconds.isFinite, seconds >= 0 else { throw invalid("exportVideo poster.at is seconds, 0 or more") }
                        posterAt = seconds
                    }
                } else if !(value is NSNull) { throw invalid("exportVideo poster is { at } or false") }
            }
            progressID = options["progressId"] as? String ?? ""
        }
    }

    /// The upright size fitted inside the box (its long side along the
    /// clip's long side), never larger than the clip, in even numbers.
    static func fittedSize(_ upright: CGSize, box: (Int, Int)) -> (width: Int, height: Int) {
        let long = Double(max(box.0, box.1)), short = Double(min(box.0, box.1))
        let width = Double(upright.width), height = Double(upright.height)
        let (boxWidth, boxHeight) = width >= height ? (long, short) : (short, long)
        let scale = min(1, boxWidth / width, boxHeight / height)
        func even(_ value: Double) -> Int { max(2, Int(value.rounded()) / 2 * 2) }
        return (even(width * scale), even(height * scale))
    }

    /// The H.264 rate: the ceiling, or the clip's own rate when that is lower.
    static func targetBitrate(ceiling: Int, source: Float) -> Int {
        source > 0 ? max(100_000, min(ceiling, Int(source))) : ceiling
    }

    static let queue = DispatchQueue(label: "craft.files.exportVideo", qos: .userInitiated)

    private let source: URL
    private let options: Options
    private let progress: (Double) -> Void
    private let done: (Result<Any, CraftNativeActionError>) -> Void
    private let lock = NSLock()
    private var stopped: CraftNativeActionError?
    private var settled = false
    private var pumpCancel: (() -> Void)?
    private var output: URL?
    private var backgroundTime: CraftUploadBackgroundTime?

    init(source: URL, options: Options, progress: @escaping (Double) -> Void, done: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        self.source = source
        self.options = options
        self.progress = progress
        self.done = done
    }

    /// Stop with this error: CANCELLED for the caller, BACKGROUND_EXPIRED
    /// when iOS takes the time back. Nothing written is kept.
    func stop(_ error: CraftNativeActionError) {
        lock.lock()
        guard stopped == nil, !settled else { return lock.unlock() }
        stopped = error
        let cancel = pumpCancel
        lock.unlock()
        // Never call AVAssetReader.cancelReading() or AVAssetWriter.cancelWriting()
        // off the pump's serial queue: cancelling a reader concurrently with
        // copyNextSampleBuffer() triggers EXC_BAD_ACCESS inside MediaToolbox.
        cancel?()
    }

    private var stopError: CraftNativeActionError? {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    private func settle(_ result: Result<Any, CraftNativeActionError>) {
        lock.lock()
        guard !settled else { return lock.unlock() }
        settled = true
        pumpCancel = nil
        let output = self.output
        let result = stopped.map { Result<Any, CraftNativeActionError>.failure($0) } ?? result
        lock.unlock()
        backgroundTime?.finish()
        if case .failure = result, let output { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        done(result)
    }

    private func fail(_ code: String, _ message: String) { settle(.failure(CraftNativeActionError(code: code, message: message))) }

    func start() {
        backgroundTime = CraftUploadBackgroundTime(name: "craft.exportVideo")
        backgroundTime?.watch { [weak self] in
            self?.stop(CraftNativeActionError(code: "BACKGROUND_EXPIRED", message: "iOS suspended the app before the export finished"))
        }
        Self.queue.async { self.run() }
    }

    private func run() {
        guard stopError == nil else { return settle(.failure(stopError!)) }
        let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard asset.isReadable, let videoTrack = asset.tracks(withMediaType: .video).first else {
            return fail("UNSUPPORTED_SOURCE", "exportVideo found no video it can read in this file")
        }
        let duration = asset.duration
        guard duration.isValid, duration.seconds > 0 else { return fail("UNSUPPORTED_SOURCE", "exportVideo found no duration in this file") }
        let transform = videoTrack.preferredTransform
        let bounds = CGRect(origin: .zero, size: videoTrack.naturalSize).applying(transform)
        let upright = CGSize(width: abs(bounds.width), height: abs(bounds.height))
        guard upright.width >= 2, upright.height >= 2 else { return fail("UNSUPPORTED_SOURCE", "exportVideo found a video with no size") }
        let size = Self.fittedSize(upright, box: options.box)
        let sourceRate = Double(videoTrack.nominalFrameRate)
        let fps = sourceRate > 0 ? min(options.fps, sourceRate) : options.fps

        let composition = AVMutableVideoComposition()
        composition.renderSize = CGSize(width: size.width, height: size.height)
        composition.frameDuration = CMTime(seconds: 1 / fps, preferredTimescale: 60_000)
        composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layer.setTransform(transform
            .concatenating(CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY))
            .concatenating(CGAffineTransform(scaleX: CGFloat(size.width) / upright.width, y: CGFloat(size.height) / upright.height)), at: .zero)
        instruction.layerInstructions = [layer]
        composition.instructions = [instruction]

        // A recording with spatial audio carries several audio tracks: take
        // the AAC one when there is one, else the first enabled.
        let audioTracks = asset.tracks(withMediaType: .audio)
        let audioTrack = audioTracks.first { track in
            (track.formatDescriptions as? [CMFormatDescription])?.contains { CMFormatDescriptionGetMediaSubType($0) == kAudioFormatMPEG4AAC } == true
        } ?? audioTracks.first { $0.isEnabled } ?? audioTracks.first

        let name = (CraftNativeFiles.safeName(source.deletingPathExtension().lastPathComponent) as NSString).deletingPathExtension
        let stem = name.isEmpty ? "video" : name
        let url: URL, reader: AVAssetReader, writer: AVAssetWriter
        do {
            url = try CraftNativeFiles.newFile(named: stem + ".mp4")
            reader = try AVAssetReader(asset: asset)
            writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        } catch {
            return fail("EXPORT_FAILED", error.localizedDescription)
        }
        lock.lock()
        self.output = url
        lock.unlock()
        writer.shouldOptimizeForNetworkUse = true
        writer.metadata = []

        let videoOutput = AVAssetReaderVideoCompositionOutput(videoTracks: [videoTrack], videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        videoOutput.videoComposition = composition
        videoOutput.alwaysCopiesSampleData = false
        let color: [String: Any] = [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ]
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
            AVVideoColorPropertiesKey: color,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Self.targetBitrate(ceiling: options.bitrate, source: videoTrack.estimatedDataRate),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoH264EntropyModeKey: AVVideoH264EntropyModeCABAC,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: max(1, Int((fps * 2).rounded())),
            ],
        ])
        videoInput.expectsMediaDataInRealTime = false
        guard reader.canAdd(videoOutput), writer.canAdd(videoInput) else { return fail("UNSUPPORTED_SOURCE", "exportVideo can't convert this video") }
        reader.add(videoOutput)
        writer.add(videoInput)

        var audioPair: (AVAssetReaderTrackOutput, AVAssetWriterInput)?
        if let audioTrack {
            var stereo = AudioChannelLayout()
            stereo.mChannelLayoutTag = kAudioChannelLayoutTag_Stereo
            let layout = Data(bytes: &stereo, count: MemoryLayout<AudioChannelLayout>.size)
            let audioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVChannelLayoutKey: layout,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ])
            audioOutput.alwaysCopiesSampleData = false
            let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVChannelLayoutKey: layout,
                AVEncoderBitRateKey: 128_000,
            ])
            audioInput.expectsMediaDataInRealTime = false
            if reader.canAdd(audioOutput), writer.canAdd(audioInput) {
                reader.add(audioOutput)
                writer.add(audioInput)
                audioPair = (audioOutput, audioInput)
            }
        }

        guard stopError == nil else { return settle(.failure(stopError!)) }
        guard reader.startReading() else {
            return fail("UNSUPPORTED_SOURCE", reader.error?.localizedDescription ?? "exportVideo can't read this video")
        }
        guard writer.startWriting() else {
            reader.cancelReading()
            return fail("EXPORT_FAILED", writer.error?.localizedDescription ?? "exportVideo can't write the MP4")
        }
        writer.startSession(atSourceTime: .zero)

        let group = DispatchGroup()
        let total = duration.seconds
        var reported = -1.0
        // Serialize video/audio reads, appends, and cancellation on one queue so
        // reader.cancelReading() never races copyNextSampleBuffer() and
        // writer.cancelWriting() never races append()/markAsFinished().
        let mediaQueue = DispatchQueue(label: "craft.files.exportVideo.media", qos: .userInitiated)
        var videoFinished = false
        var audioFinished = (audioPair == nil)
        var cancelledOnMediaQueue = false

        let finishVideo = {
            guard !videoFinished else { return }
            videoFinished = true
            if writer.status == .writing { videoInput.markAsFinished() }
            group.leave()
        }
        let finishAudio = {
            guard !audioFinished else { return }
            audioFinished = true
            if writer.status == .writing { audioPair?.1.markAsFinished() }
            group.leave()
        }
        let abortPump = {
            guard !cancelledOnMediaQueue, !(videoFinished && audioFinished) else { return }
            cancelledOnMediaQueue = true
            finishVideo()
            finishAudio()
            reader.cancelReading()
            if writer.status == .writing { writer.cancelWriting() }
        }

        group.enter()
        videoInput.requestMediaDataWhenReady(on: mediaQueue) { [weak self] in
            while !videoFinished && videoInput.isReadyForMoreMediaData {
                if self?.stopError != nil {
                    abortPump()
                    return
                }
                guard let sample = videoOutput.copyNextSampleBuffer() else {
                    finishVideo()
                    return
                }
                let seconds = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                if !videoInput.append(sample) {
                    abortPump()
                    return
                }
                let fraction = min(0.99, max(0, seconds / total))
                if fraction - reported >= 0.01 { reported = fraction; self?.progress(fraction) }
            }
        }
        if let (audioOutput, audioInput) = audioPair {
            group.enter()
            audioInput.requestMediaDataWhenReady(on: mediaQueue) { [weak self] in
                while !audioFinished && audioInput.isReadyForMoreMediaData {
                    if self?.stopError != nil {
                        abortPump()
                        return
                    }
                    guard let sample = audioOutput.copyNextSampleBuffer() else {
                        finishAudio()
                        return
                    }
                    if !audioInput.append(sample) {
                        abortPump()
                        return
                    }
                }
            }
        }
        group.notify(queue: Self.queue) { [self] in
            lock.lock()
            pumpCancel = nil
            lock.unlock()
            if let error = stopError { return settle(.failure(error)) }
            if reader.status == .failed || writer.status == .failed {
                if writer.status == .writing { writer.cancelWriting() }
                let error = writer.error ?? reader.error
                return fail(reader.status == .failed ? "UNSUPPORTED_SOURCE" : "EXPORT_FAILED", error?.localizedDescription ?? "exportVideo stopped")
            }
            writer.finishWriting { [self] in
                Self.queue.async { [self] in
                    if let error = stopError { return settle(.failure(error)) }
                    guard writer.status == .completed else {
                        return fail("EXPORT_FAILED", writer.error?.localizedDescription ?? "exportVideo could not finish the MP4")
                    }
                    finished(url, stem: stem)
                }
            }
        }
        lock.lock()
        let alreadyStopped = stopped != nil
        if !alreadyStopped {
            pumpCancel = { mediaQueue.async { abortPump() } }
        }
        lock.unlock()
        if alreadyStopped {
            mediaQueue.async { abortPump() }
        }
    }

    /// Measure the file as written and take the poster from it.
    private func finished(_ url: URL, stem: String) {
        let written = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = written.tracks(withMediaType: .video).first else { return fail("EXPORT_FAILED", "exportVideo wrote no video") }
        let size = track.naturalSize
        let duration = written.duration.seconds
        let frameRate = Double(track.nominalFrameRate)
        let bytes = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        var poster: Any = NSNull()
        if options.poster {
            let generator = AVAssetImageGenerator(asset: written)
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 10)
            generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 10)
            let at = min(options.posterAt ?? min(1, duration / 3), max(0, duration - 0.05))
            if let image = try? generator.copyCGImage(at: CMTime(seconds: at, preferredTimescale: 600), actualTime: nil),
               case .success(let file) = CraftNativeFiles.writeJPEG(image, quality: 0.85, name: stem + ".jpg") {
                poster = file
            }
        }
        guard stopError == nil else {
            if let file = poster as? [String: Any], let path = file["path"] as? String { CraftNativeFiles.remove(path) }
            return settle(.failure(stopError!))
        }
        progress(1)
        settle(.success([
            "video": CraftNativeFiles.describe(url, type: "video/mp4", extra: ["width": Int(size.width), "height": Int(size.height), "duration": duration]),
            "poster": poster,
            "width": Int(size.width),
            "height": Int(size.height),
            "duration": duration,
            "frameRate": frameRate,
            "bytes": bytes,
        ]))
    }
}

// `craft.media` on a native screen: video and audio kept on the phone for
// when there is no signal (a gym's basement, a plane). Not tmp/craft-files,
// which iOS and the sweep above both empty: Application Support/craft-media,
// left out of iCloud backups because every file can be fetched again. A file
// is named by its address's SHA-256, so the native `Video` element finds the
// copy of the URL it was given and plays it instead, with no lookup in
// JavaScript. The screen decides what to keep (`keep`) and what to drop
// (`prune`); nothing is evicted behind its back.
enum CraftNativeMedia {
    /// A caller-owned account + resource + version identity. Never used as a network URL.
    static func identity(_ source: String, options: [String: Any]) -> String {
        guard let key = options["cacheKey"] as? String, !key.isEmpty, key.utf8.count <= 1024 else { return source }
        return "craft-media-key:" + key
    }

    /// Foundation often wraps ENOSPC inside a URL or Cocoa file error.
    static func errorCode(_ error: Error, fallback: String) -> String {
        var cause: NSError? = error as NSError
        var seen = Set<ObjectIdentifier>()
        while let current = cause, seen.insert(ObjectIdentifier(current)).inserted {
            if (current.domain == NSCocoaErrorDomain && current.code == NSFileWriteOutOfSpaceError)
                || (current.domain == NSPOSIXErrorDomain && current.code == Int(POSIXError.Code.ENOSPC.rawValue)) {
                return "NO_SPACE"
            }
            cause = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return fallback
    }

    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("craft-media", isDirectory: true)
    }

    private static let lock = NSLock()
    /// Addresses being fetched now, so a second `keep` waits for the first.
    private struct Flight {
        let id: UUID
        let ownership: CraftNativeMediaOwnership.Stamp
        var waiting: [(Result<Any, CraftNativeActionError>) -> Void]
    }
    private static var inFlight: [String: Flight] = [:]
    private static var owner: CraftNativeMediaOwnership?

    /// Called under the same lock as cache commits. Keep the journal outside
    /// the cache directory so clear/prune cannot erase revocation history.
    private static func ownership() throws -> CraftNativeMediaOwnership {
        if let owner { return owner }
        let value = try CraftNativeMediaOwnership(url: root.deletingLastPathComponent().appendingPathComponent("craft-media-ownership.json"))
        owner = value
        return value
    }

    private static func ownerKey(_ address: String) -> String {
        String(file(for: address).lastPathComponent.prefix(64))
    }

    /// Remove only this identity's complete and staging files. A failed
    /// unlink remains observable; its durable tombstone still hides the copy.
    private static func removeFiles(_ address: String) throws -> Int {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return 0 }
        let prefix = ownerKey(address) + "."
        var removed = 0
        var failure: Error?
        for url in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) where url.lastPathComponent.hasPrefix(prefix) {
            do { try fm.removeItem(at: url); removed += 1 }
            catch { failure = error }
        }
        if let failure { throw failure }
        return removed
    }

    /// Where `address`'s copy lives (whether or not it is there yet). The
    /// extension is the address's, because AVPlayer reads the type from it.
    static func file(for address: String) -> URL {
        let digest = SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
        let ext = URL(string: address)?.pathExtension.lowercased() ?? ""
        let safe = ext.range(of: "^[a-z0-9]{1,5}$", options: .regularExpression) != nil ? ext : "bin"
        return root.appendingPathComponent("\(digest).\(safe)")
    }

    /// The copy of `address` on this phone, or nil.
    static func local(_ address: String) -> URL? {
        guard !address.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard (try? ownership().permitsLocal(ownerKey(address))) == true else { return nil }
        let url = file(for: address)
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        return values?.isRegularFile == true && (values?.fileSize ?? 0) > 0 ? url : nil
    }

    static func describe(_ address: String, _ url: URL) -> [String: Any] {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ["ok": true, "url": address, "path": url.path, "size": size]
    }

    /// A new download's identity, or nil after joining an existing download.
    static func begin(_ address: String, _ done: @escaping (Result<Any, CraftNativeActionError>) -> Void) -> UUID? {
        lock.lock()
        if inFlight[address] != nil {
            inFlight[address]!.waiting.append(done)
            lock.unlock()
            return nil
        }
        do {
            let stamp = try ownership().activate(ownerKey(address)) { _ = try removeFiles(address) }
            let id = UUID()
            inFlight[address] = Flight(id: id, ownership: stamp, waiting: [done])
            lock.unlock()
            return id
        } catch {
            lock.unlock()
            done(.failure(CraftNativeActionError(code: errorCode(error, fallback: "IO_ERROR"), message: "Media ownership could not be persisted")))
            return nil
        }
    }

    static func ownershipStamp(_ address: String, flight: UUID) -> CraftNativeMediaOwnership.Stamp? {
        lock.lock()
        defer { lock.unlock() }
        guard let current = inFlight[address], current.id == flight else { return nil }
        return current.ownership
    }

    static func acceptsTransfer(_ address: String, stamp: CraftNativeMediaOwnership.Stamp) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return (try? ownership().accepts(ownerKey(address), stamp: stamp)) == true
    }

    /// Whether `flight` is still the download `address`'s keeps wait for.
    static func isWaiting(_ address: String, flight: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return inFlight[address]?.id == flight
    }

    static func finish(_ address: String, flight: UUID, _ result: Result<Any, CraftNativeActionError>) {
        lock.lock()
        let waiting = inFlight[address]?.id == flight ? inFlight.removeValue(forKey: address)?.waiting ?? [] : []
        lock.unlock()
        for done in waiting { done(result) }
    }

    /// A finished download moved into place (atomically, so a half-written
    /// file is never played), or a refusal with the server's status.
    static func store(_ address: String, at location: URL, response: HTTPURLResponse, flight: UUID? = nil, stamp: CraftNativeMediaOwnership.Stamp? = nil, stillWanted: (() -> Bool)? = nil) -> Result<Any, CraftNativeActionError> {
        guard response.statusCode == 200 else {
            return .success(["ok": false, "url": address, "status": response.statusCode])
        }
        let fm = FileManager.default
        // Commit and prune share a lock; neither can remove a file being committed.
        lock.lock()
        defer { lock.unlock() }
        if let flight, inFlight[address]?.id != flight {
            return .failure(CraftNativeActionError(code: "CANCELLED", message: "The media cache was cleared"))
        }
        let captured = stamp ?? flight.flatMap { inFlight[address]?.id == $0 ? inFlight[address]?.ownership : nil }
        guard let captured, (try? ownership().accepts(ownerKey(address), stamp: captured)) == true else {
            return .failure(CraftNativeActionError(code: "CANCELLED", message: "Media ownership was retired"))
        }
        // A background transfer from before the cache was cleared (sign-out).
        if let stillWanted, !stillWanted() {
            return .failure(CraftNativeActionError(code: "CANCELLED", message: "The media cache was cleared"))
        }
        let staging = root.appendingPathComponent(ownerKey(address) + "." + UUID().uuidString + ".part")
        defer { try? fm.removeItem(at: staging) }
        do {
            // URL resource values can retain a previous size when a retry
            // reuses a temporary location. Validate the current file itself.
            let size = (try fm.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value ?? 0
            // URLSession normally rejects a truncated transfer; also guard this boundary.
            let expected = response.expectedContentLength
            let encoded = response.value(forHTTPHeaderField: "Content-Encoding")
            if size <= 0 || (encoded == nil && expected >= 0 && size != expected) {
                return .failure(CraftNativeActionError(code: "NETWORK_ERROR", message: "media.keep received an incomplete file"))
            }
            var folder = root
            if !fm.fileExists(atPath: folder.path) {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try? folder.setResourceValues(values)
            }
            let target = file(for: address)
            try fm.moveItem(at: location, to: staging)
            if fm.fileExists(atPath: target.path) {
                _ = try fm.replaceItemAt(target, withItemAt: staging)
            } else {
                try fm.moveItem(at: staging, to: target)
            }
            return .success(describe(address, target))
        }
        catch {
            return .failure(CraftNativeActionError(code: errorCode(error, fallback: "IO_ERROR"), message: "media.keep could not store the file: \(error.localizedDescription)"))
        }
    }

    /// End an account's cache lifetime.
    static func clear() throws -> Int {
        lock.lock()
        var failure: Error?
        do { try ownership().clear() }
        catch { failure = error }
        let waiting = inFlight.values.flatMap { $0.waiting }
        inFlight.removeAll()
        // Under the same lock a background transfer commits under: none
        // started before this lands after it.
        CraftNativeMediaTransfers.shared.cancelAll()
        let fm = FileManager.default
        var files: [URL] = []
        do {
            if fm.fileExists(atPath: root.path) { files = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) }
        } catch { failure = error }
        var removed = 0
        for url in files {
            do { try fm.removeItem(at: url); removed += 1 }
            catch { failure = error }
        }
        lock.unlock()
        for done in waiting { done(.failure(CraftNativeActionError(code: "CANCELLED", message: "The media cache was cleared"))) }
        if let failure { throw failure }
        return removed
    }

    /// Revoke one cache identity without removing other authorized media.
    static func remove(_ address: String) throws -> Int {
        guard !address.isEmpty else { throw CraftNativeActionError(code: "INVALID_ARGUMENT", message: "media.remove needs a source or cache key") }
        lock.lock()
        var failure: Error?
        do { try ownership().retire(ownerKey(address)) }
        catch { failure = error }
        let waiting = inFlight.removeValue(forKey: address)?.waiting ?? []
        CraftNativeMediaTransfers.shared.cancelRetired(address: address)
        var removed = 0
        do { removed = try removeFiles(address) }
        catch { failure = error }
        lock.unlock()
        for done in waiting { done(.failure(CraftNativeActionError(code: "CANCELLED", message: "Media ownership was retired"))) }
        if let failure { throw failure }
        return removed
    }

    /// Removes every copy whose address is not in `keep`; answers how many.
    static func prune(keep: [String]) -> Int {
        CraftNativeMediaTransfers.shared.cancel(except: keep + Array(inFlightAddresses()))
        lock.lock()
        defer { lock.unlock() }
        let wanted = Set(keep.map { file(for: $0).lastPathComponent })
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        var removed = 0
        let active = Set(inFlight.keys.map { file(for: $0).lastPathComponent })
        for url in files where !wanted.contains(url.lastPathComponent) && !active.contains(url.lastPathComponent) {
            if (try? FileManager.default.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }

    private static func inFlightAddresses() -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return Set(inFlight.keys)
    }

    /// What the kept copies come to, in bytes, and how many there are.
    static func usage() -> [String: Any] {
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let kept = files.filter { $0.pathExtension != "part" }
        let bytes = kept.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return ["files": kept.count, "bytes": bytes]
    }
}

/// The downloads `media.keep` starts, on a background URLSession: a transfer
/// carries on while the app is suspended or closed, waits for Wi-Fi when it
/// was asked to, and lands in CraftNativeMedia when it finishes, whether or
/// not anyone is still waiting for it (the address travels with the task as
/// its description, so a transfer outlives the launch that started it).
///
/// A request answers as soon as its file is kept, or at once with
/// `{ ok: false, reason: "cellular" | "offline", queued: true }` when the
/// phone cannot fetch it now: the transfer stays with iOS and finishes on
/// its own, and the next `keep` of that address answers from the copy.
final class CraftNativeMediaTransfers: NSObject, URLSessionDownloadDelegate {
    static let shared = CraftNativeMediaTransfers()
    static let maxRedirects = 10
    static var identifier: String { "\(Bundle.main.bundleIdentifier ?? "dev.craft.app").craft-media" }

    static func sameOrigin(_ a: URL?, _ b: URL?) -> Bool {
        guard let a, let b,
              let schemeA = a.scheme?.lowercased(), let schemeB = b.scheme?.lowercased(),
              let hostA = a.host?.lowercased(), let hostB = b.host?.lowercased() else { return false }
        let portA = a.port ?? (schemeA == "https" ? 443 : 80)
        let portB = b.port ?? (schemeB == "https" ? 443 : 80)
        return schemeA == schemeB && hostA == hostB && portA == portB
    }

    /// iOS's handler from relaunching the app for this session's events.
    var backgroundCompletion: (() -> Void)?

    private struct Transfer {
        let address: String
        /// The keep still waiting for this transfer; nil once answered early.
        var flight: UUID?
        let wifiOnly: Bool
        /// Transfers from before the last `clear` must not land.
        let generation: Int
    }

    private struct Description: Codable {
        let address: String
        let ownership: CraftNativeMediaOwnership.Stamp
    }

    private static func describe(_ address: String, ownership: CraftNativeMediaOwnership.Stamp) -> String {
        // No network capability is added to the journal: only the task that
        // already owns the authorized request carries its cache identity.
        let data = try! JSONEncoder().encode(Description(address: address, ownership: ownership))
        return "craft-media-v2:" + data.base64EncodedString()
    }

    private static func description(_ task: URLSessionTask) -> Description? {
        guard let text = task.taskDescription, text.hasPrefix("craft-media-v2:"),
              let data = Data(base64Encoded: String(text.dropFirst("craft-media-v2:".count))) else { return nil }
        return try? JSONDecoder().decode(Description.self, from: data)
    }

    private let lock = NSLock()
    private var transfers: [Int: Transfer] = [:]
    /// What each finished download came to, until its task completes.
    private var finished: [Int: Result<Any, CraftNativeActionError>] = [:]
    private var redirectCounts: [Int: Int] = [:]
    private var redirectErrors: [Int: String] = [:]
    /// Transfers left running by an earlier launch, by address.
    private var restored: [String: URLSessionDownloadTask] = [:]
    private var generation = 0
    private let monitor = NWPathMonitor()

    /// Made once, at first use: iOS hands this identifier's finished
    /// transfers to whichever session object the app makes with it.
    private(set) var session: URLSession!

    override init() {
        super.init()
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        session.getAllTasks { [weak self] tasks in
            guard let self else { return }
            self.lock.lock()
            for case let task as URLSessionDownloadTask in tasks where task.state == .running || task.state == .suspended {
                // A pre-upgrade address-only description cannot establish
                // durable ownership. A new authorized keep can replace it.
                guard let description = Self.description(task) else { task.cancel(); continue }
                if self.transfers[task.taskIdentifier] == nil { self.restored[description.address] = task }
            }
            self.lock.unlock()
        }
        // A connection lost (or only a metered one left for a Wi-Fi-only
        // keep) answers the waiting keeps; their transfers carry on later.
        monitor.pathUpdateHandler = { [weak self] path in self?.release(on: path) }
        monitor.start(queue: DispatchQueue(label: "dev.craft.native.media.path"))
    }

    /// Fetches `request` into the copy for `address`, finishing `flight`.
    func start(_ request: URLRequest, address: String, flight: UUID, ownership: CraftNativeMediaOwnership.Stamp, wifiOnly: Bool) -> URLSessionTask {
        lock.lock()
        let task: URLSessionDownloadTask
        if let earlier = restored.removeValue(forKey: address), earlier.state == .running || earlier.state == .suspended {
            if Self.description(earlier)?.ownership == ownership,
               earlier.originalRequest?.url == request.url && earlier.originalRequest?.allHTTPHeaderFields == request.allHTTPHeaderFields {
                task = earlier
            }
            else {
                // A queued capability can expire while the app is suspended.
                // Retain its cache identity, replace only its authorized source.
                earlier.taskDescription = nil
                earlier.cancel()
                task = session.downloadTask(with: request)
                task.taskDescription = Self.describe(address, ownership: ownership)
            }
        }
        else {
            task = session.downloadTask(with: request)
            task.taskDescription = Self.describe(address, ownership: ownership)
        }
        transfers[task.taskIdentifier] = Transfer(address: address, flight: flight, wifiOnly: wifiOnly, generation: generation)
        lock.unlock()
        task.resume()
        release(on: monitor.currentPath)
        return task
    }

    /// Answers the keeps that cannot be fetched on `path`; their transfers stay queued with iOS.
    private func release(on path: NWPath) {
        let offline = path.status != .satisfied
        let metered = path.isExpensive || path.isConstrained
        lock.lock()
        var answered: [(String, UUID, String)] = []
        for (id, transfer) in transfers {
            guard let flight = transfer.flight, offline || (transfer.wifiOnly && metered) else { continue }
            transfers[id]?.flight = nil
            answered.append((transfer.address, flight, offline ? "offline" : "cellular"))
        }
        lock.unlock()
        for (address, flight, reason) in answered {
            CraftNativeMedia.finish(address, flight: flight, .success(["ok": false, "url": address, "reason": reason, "queued": true]))
        }
    }

    /// Stops every transfer: an account's copies are being cleared, and none of its videos may land after.
    func cancelAll() {
        lock.lock()
        generation += 1
        restored.removeAll()
        lock.unlock()
        // The asynchronous enumeration may run after a new authorized keep.
        // Retire only obsolete stamps, never that new generation's task.
        session.getAllTasks { tasks in
            for task in tasks {
                guard let description = Self.description(task), CraftNativeMedia.acceptsTransfer(description.address, stamp: description.ownership) else {
                    task.cancel()
                    continue
                }
            }
        }
    }

    func cancelRetired(address: String) {
        lock.lock()
        restored.removeValue(forKey: address)
        lock.unlock()
        session.getAllTasks { tasks in
            for task in tasks {
                guard let description = Self.description(task) else { task.cancel(); continue }
                if description.address == address && !CraftNativeMedia.acceptsTransfer(address, stamp: description.ownership) { task.cancel() }
            }
        }
    }

    /// Stops the transfers for addresses no longer wanted.
    func cancel(except keep: [String]) {
        let wanted = Set(keep)
        lock.lock()
        restored = restored.filter { wanted.contains($0.key) }
        lock.unlock()
        session.getAllTasks { tasks in
            for task in tasks where !wanted.contains(Self.description(task)?.address ?? "") { task.cancel() }
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        lock.lock()
        let count = (redirectCounts[task.taskIdentifier] ?? 0) + 1
        redirectCounts[task.taskIdentifier] = count
        if count > Self.maxRedirects {
            redirectErrors[task.taskIdentifier] = "Too many redirects"
            lock.unlock()
            task.cancel()
            completionHandler(nil)
            return
        }
        guard let targetURL = request.url,
              let targetScheme = targetURL.scheme?.lowercased(),
              (targetScheme == "http" || targetScheme == "https"),
              targetURL.host?.isEmpty == false else {
            redirectErrors[task.taskIdentifier] = "Blocked or invalid redirect target"
            lock.unlock()
            task.cancel()
            completionHandler(nil)
            return
        }
        let sourceURL = response.url ?? task.currentRequest?.url ?? task.originalRequest?.url
        if sourceURL?.scheme?.lowercased() == "https", targetScheme == "http" {
            redirectErrors[task.taskIdentifier] = "Blocked or invalid redirect target"
            lock.unlock()
            task.cancel()
            completionHandler(nil)
            return
        }
        lock.unlock()
        var forwarded = request
        if !Self.sameOrigin(sourceURL, targetURL), let fields = forwarded.allHTTPHeaderFields {
            for key in fields.keys {
                let lower = key.lowercased()
                if lower == "authorization" || lower == "cookie" || lower == "proxy-authorization" {
                    forwarded.setValue(nil, forHTTPHeaderField: key)
                }
            }
        }
        completionHandler(forwarded)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.lock()
        let transfer = transfers[downloadTask.taskIdentifier]
        lock.unlock()
        // One left by an earlier launch belongs to the generation this launch began with.
        let started = transfer?.generation ?? 0
        guard let description = Self.description(downloadTask) else {
            record(downloadTask, .failure(CraftNativeActionError(code: "CANCELLED", message: "The media transfer has no durable ownership")))
            return
        }
        let address = description.address
        guard let http = downloadTask.response as? HTTPURLResponse else {
            record(downloadTask, .failure(CraftNativeActionError(code: "NETWORK_ERROR", message: "media.keep received a response that is not HTTP")))
            return
        }
        // The system deletes `location` once this returns: move it now. It
        // lands whether its keep is still waiting or was answered early; only
        // a clear since it started (sign-out) keeps it out.
        record(downloadTask, CraftNativeMedia.store(address, at: location, response: http, stamp: description.ownership, stillWanted: { [weak self] in self?.isCurrent(started) ?? false }))
    }

    /// How many times the cache was cleared in this launch; a transfer started before the last clear does not land.
    var currentGeneration: Int {
        lock.lock()
        defer { lock.unlock() }
        return generation
    }

    func isCurrent(_ started: Int) -> Bool {
        currentGeneration == started
    }

    private func record(_ task: URLSessionTask, _ result: Result<Any, CraftNativeActionError>) {
        lock.lock()
        finished[task.taskIdentifier] = result
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let transfer = transfers.removeValue(forKey: task.taskIdentifier)
        let result = finished.removeValue(forKey: task.taskIdentifier)
        let redirectError = redirectErrors.removeValue(forKey: task.taskIdentifier)
        redirectCounts.removeValue(forKey: task.taskIdentifier)
        if let address = Self.description(task)?.address, restored[address] === task { restored.removeValue(forKey: address) }
        lock.unlock()
        guard let transfer, let flight = transfer.flight else { return }
        if let redirectError {
            CraftNativeMedia.finish(transfer.address, flight: flight, .failure(CraftNativeActionError(code: "NETWORK_ERROR", message: redirectError)))
            return
        }
        if let error {
            let urlError = error as? URLError
            if urlError?.code == .cancelled {
                CraftNativeMedia.finish(transfer.address, flight: flight, .failure(CraftNativeActionError(code: "CANCELLED", message: "media.keep was cancelled")))
                return
            }
            // Refused only because the connection is metered: not a failure, a wait.
            if let reason = urlError?.networkUnavailableReason, reason == .expensive || reason == .constrained {
                CraftNativeMedia.finish(transfer.address, flight: flight, .success(["ok": false, "url": transfer.address, "reason": "cellular"]))
                return
            }
            let code = urlError?.code == .timedOut ? "TIMEOUT" : "NETWORK_ERROR"
            CraftNativeMedia.finish(transfer.address, flight: flight, .failure(CraftNativeActionError(code: CraftNativeMedia.errorCode(error, fallback: code), message: error.localizedDescription)))
            return
        }
        CraftNativeMedia.finish(transfer.address, flight: flight, result ?? .failure(CraftNativeActionError(code: "NETWORK_ERROR", message: "media.keep finished without a file")))
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { [weak self] in
            let done = self?.backgroundCompletion
            self?.backgroundCompletion = nil
            done?()
        }
    }
}
