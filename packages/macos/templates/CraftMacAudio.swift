#if CRAFT_AUDIO
import AVFoundation
import Foundation

/// Native macOS audio playback (`capabilities.audio`), matching Craft's shared
/// `Audio` bridge protocol (`play`, `pause`, `resume`, `stop`, `setVolume`, `stopAll`)
/// with `SOUND_EVENT` delivery on completion or decode error.
///
/// Only bundled app resources (`bundle://<path>` or `file://` inside `Bundle.main`)
/// are opened so a screen cannot probe arbitrary host files.
final class CraftMacAudio: NSObject, AVAudioPlayerDelegate {
    static let shared = CraftMacAudio()

    private struct Entry {
        let id: String
        let ownerId: ObjectIdentifier
        weak var owner: CraftMacRuntime?
        let player: AVAudioPlayer
        var fadeTimer: Timer?
    }

    private var entries: [String: Entry] = [:]

    func perform(
        _ method: String,
        args: [Any],
        owner: CraftMacRuntime,
        answer: @escaping (Any) -> Void,
        fail: @escaping (String, String) -> Void
    ) {
        let ownerId = ObjectIdentifier(owner)
        switch method {
        case "play":
            guard args.count >= 2,
                  let id = args[0] as? String, !id.isEmpty,
                  let rawUrl = args[1] as? String, !rawUrl.isEmpty else {
                fail("INVALID_ARGUMENT", "Audio.play requires an id and URL")
                return
            }
            let options = args.count > 2 ? (args[2] as? [String: Any] ?? [:]) : [:]
            guard let fileURL = Self.resolveBundledURL(rawUrl) else {
                fail("INVALID_ARGUMENT", "Audio.play only allows bundled audio resources: \(rawUrl)")
                return
            }
            do {
                let player = try AVAudioPlayer(contentsOf: fileURL)
                player.delegate = self
                let loop = options["loop"] as? Bool == true
                player.numberOfLoops = loop ? -1 : 0
                let rawVolume = (options["volume"] as? NSNumber)?.doubleValue ?? 1.0
                let targetVolume = Float(min(max(rawVolume.isFinite ? rawVolume : 1.0, 0), 1))
                let rawFadeIn = (options["fadeIn"] as? NSNumber)?.doubleValue ?? 0
                let fadeIn = rawFadeIn.isFinite && rawFadeIn > 0 ? rawFadeIn : 0
                player.volume = fadeIn > 0 ? 0 : targetVolume
                guard player.prepareToPlay(), player.play() else {
                    fail("AUDIO_ERROR", "Unable to start audio playback")
                    return
                }
                if fadeIn > 0 { player.setVolume(targetVolume, fadeDuration: fadeIn) }
                let key = Self.key(ownerId, id)
                stopKey(key, fadeOut: 0)
                entries[key] = Entry(id: id, ownerId: ownerId, owner: owner, player: player, fadeTimer: nil)
                answer(true)
            } catch {
                fail("AUDIO_ERROR", error.localizedDescription)
            }

        case "pause":
            guard let id = args.first as? String, let entry = entries[Self.key(ownerId, id)] else { answer(false); return }
            entry.player.pause()
            answer(true)

        case "resume":
            guard let id = args.first as? String, let entry = entries[Self.key(ownerId, id)] else { answer(false); return }
            entry.player.play()
            answer(true)

        case "stop":
            guard let id = args.first as? String else { answer(false); return }
            let options = args.count > 1 ? (args[1] as? [String: Any] ?? [:]) : [:]
            let rawFade = (options["fadeOut"] as? NSNumber)?.doubleValue ?? 0
            let fadeOut = rawFade.isFinite && rawFade > 0 ? rawFade : 0
            stopKey(Self.key(ownerId, id), fadeOut: fadeOut)
            answer(true)

        case "setVolume":
            guard args.count >= 2,
                  let id = args[0] as? String,
                  let rawVolume = (args[1] as? NSNumber)?.doubleValue,
                  let entry = entries[Self.key(ownerId, id)] else { answer(false); return }
            let options = args.count > 2 ? (args[2] as? [String: Any] ?? [:]) : [:]
            let rawFade = (options["fade"] as? NSNumber)?.doubleValue ?? 0
            let fade = rawFade.isFinite && rawFade > 0 ? rawFade : 0
            let volume = Float(min(max(rawVolume.isFinite ? rawVolume : 1.0, 0), 1))
            if fade > 0 { entry.player.setVolume(volume, fadeDuration: fade) }
            else { entry.player.volume = volume }
            answer(true)

        case "stopAll":
            let options = args.first as? [String: Any] ?? [:]
            let rawFade = (options["fadeOut"] as? NSNumber)?.doubleValue ?? 0
            let fadeOut = rawFade.isFinite && rawFade > 0 ? rawFade : 0
            stopAll(owner: owner, fadeOut: fadeOut)
            answer(true)

        default:
            fail("UNSUPPORTED_METHOD", "Unsupported Audio method: \(method)")
        }
    }

    func stopAll(owner: CraftMacRuntime, fadeOut: TimeInterval = 0) {
        let ownerId = ObjectIdentifier(owner)
        let keys = entries.values.filter { $0.ownerId == ownerId }.map { Self.key($0.ownerId, $0.id) }
        for key in keys { stopKey(key, fadeOut: fadeOut) }
    }

    private func stopKey(_ key: String, fadeOut: TimeInterval) {
        guard var entry = entries[key] else { return }
        entry.fadeTimer?.invalidate()
        entry.fadeTimer = nil
        if fadeOut > 0, entry.player.isPlaying {
            entry.player.setVolume(0, fadeDuration: fadeOut)
            let timer = Timer.scheduledTimer(withTimeInterval: fadeOut + 0.02, repeats: false) { [weak self] _ in
                guard let self, let current = self.entries.removeValue(forKey: key) else { return }
                current.player.stop()
            }
            entry.fadeTimer = timer
            entries[key] = entry
        } else {
            entries.removeValue(forKey: key)
            entry.player.stop()
        }
    }

    private static func key(_ ownerId: ObjectIdentifier, _ id: String) -> String {
        "\(UInt(bitPattern: ownerId)):\(id)"
    }

    /// Resolves `bundle://<resource>` (or a `file://` URL inside `Bundle.main`).
    static func resolveBundledURL(_ raw: String) -> URL? {
        guard let resourceRoot = Bundle.main.resourceURL?.standardizedFileURL else { return nil }
        let rootPrefix = resourceRoot.path.hasSuffix("/") ? resourceRoot.path : resourceRoot.path + "/"
        if raw.hasPrefix("bundle://") {
            let relative = String(raw.dropFirst("bundle://".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !relative.isEmpty, !relative.contains(".."), !relative.contains("\\") else { return nil }
            let direct = resourceRoot.appendingPathComponent(relative).standardizedFileURL
            if direct.path.hasPrefix(rootPrefix), FileManager.default.fileExists(atPath: direct.path) {
                return direct
            }
            let base = URL(fileURLWithPath: relative)
            let ext = base.pathExtension
            let name = ext.isEmpty ? base.lastPathComponent : base.deletingPathExtension().lastPathComponent
            if let found = Bundle.main.url(forResource: name, withExtension: ext.isEmpty ? nil : ext)?.standardizedFileURL,
               found.path.hasPrefix(rootPrefix) {
                return found
            }
            return nil
        }
        if raw.hasPrefix("file://"), let url = URL(string: raw)?.standardizedFileURL {
            let bundleRoot = Bundle.main.bundleURL.standardizedFileURL.path
            let bundlePrefix = bundleRoot.hasSuffix("/") ? bundleRoot : bundleRoot + "/"
            if url.path.hasPrefix(bundlePrefix), FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard let pair = entries.first(where: { $0.value.player === player }) else { return }
        let entry = pair.value
        entry.fadeTimer?.invalidate()
        entries.removeValue(forKey: pair.key)
        entry.owner?.send("SOUND_EVENT", [
            "id": entry.id,
            "event": flag ? "ended" : "error",
            "message": flag ? "" : "Audio playback ended unsuccessfully",
        ])
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        guard let pair = entries.first(where: { $0.value.player === player }) else { return }
        let entry = pair.value
        entry.fadeTimer?.invalidate()
        entries.removeValue(forKey: pair.key)
        entry.owner?.send("SOUND_EVENT", [
            "id": entry.id,
            "event": "error",
            "message": error?.localizedDescription ?? "Audio decode error",
        ])
    }
}
#endif
