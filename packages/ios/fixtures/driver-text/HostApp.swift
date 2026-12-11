import UIKit
import WebKit
import AVFAudio

@main
final class DriverTextHost: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = DriverTextScene.self
        return configuration
    }
}

final class DriverTextScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        if ProcessInfo.processInfo.arguments.contains("tabbed-scroll") {
            let tabs = UITabBarController()
            let account = DriverTabbedScrollController()
            account.tabBarItem = UITabBarItem(title: "Account", image: UIImage(systemName: "person"), tag: 0)
            account.tabBarItem.accessibilityIdentifier = "craft-tab-account"
            let home = UIViewController()
            home.tabBarItem = UITabBarItem(title: "Home", image: UIImage(systemName: "house"), tag: 1)
            tabs.viewControllers = [account, home]
            window.rootViewController = tabs
        } else if ProcessInfo.processInfo.arguments.contains("offscreen-button") {
            window.rootViewController = DriverOffscreenController()
        } else if ProcessInfo.processInfo.arguments.contains("microphone-permission") {
            window.rootViewController = DriverMicrophonePermissionController()
        } else if ProcessInfo.processInfo.arguments.contains("dismiss-prompt") {
            window.rootViewController = DriverDismissController()
        } else if ProcessInfo.processInfo.arguments.contains("browser-focus") {
            window.rootViewController = DriverBrowserFocusController()
        } else if ProcessInfo.processInfo.arguments.contains("invalid-toggle-evidence") {
            window.rootViewController = DriverToggleEvidenceController()
        } else {
            window.rootViewController = DriverTextController()
        }
        window.makeKeyAndVisible()
        self.window = window
    }
}

/// Keep a hittable control partially behind native chrome, as in #630.
final class DriverTabbedScrollController: UIViewController {
    private let scroll = UIScrollView()
    private let language = UIButton(type: .system)
    private var positioned = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        scroll.contentInsetAdjustmentBehavior = .never
        view.addSubview(scroll)
        language.setTitle("Deutsch", for: .normal)
        language.accessibilityIdentifier = "native-language-de"
        language.addAction(UIAction { [weak self] _ in
            self?.language.setTitle("Selected Deutsch", for: .normal)
        }, for: .touchUpInside)
        scroll.addSubview(language)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scroll.frame = view.bounds
        scroll.contentSize = CGSize(width: view.bounds.width, height: view.bounds.height * 2)
        guard !positioned, let bar = tabBarController?.tabBar, !bar.frame.isEmpty else { return }
        let top = bar.convert(bar.bounds, to: scroll).minY
        language.frame = CGRect(x: 24, y: top - 30, width: view.bounds.width - 48, height: 44)
        positioned = true
    }
}

final class DriverOffscreenController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let scroll = UIScrollView()
        let content = UIView()
        let count = UILabel()
        count.text = "Taps: 0"
        count.accessibilityIdentifier = "offscreen-count"
        let button = UIButton(type: .system)
        button.setTitle("Hidden action", for: .normal)
        button.accessibilityIdentifier = "offscreen-action"
        // The overlay intercepts a centered drag while leaving both sides of
        // the scroll view available to touch, as a floating control can do.
        let overlay = UIView()
        overlay.translatesAutoresizingMaskIntoConstraints = false
        var taps = 0
        button.addAction(UIAction { [weak count] _ in
            taps += 1
            count?.text = "Taps: \(taps)"
        }, for: .touchUpInside)
        for item in [scroll, content, count, button] { item.translatesAutoresizingMaskIntoConstraints = false }
        view.addSubview(scroll)
        view.addSubview(overlay)
        scroll.addSubview(content)
        content.addSubview(count)
        content.addSubview(button)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            overlay.topAnchor.constraint(equalTo: scroll.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            overlay.widthAnchor.constraint(equalToConstant: 80),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(equalToConstant: 1500),
            count.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            count.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            button.topAnchor.constraint(equalTo: content.topAnchor, constant: 1200),
            button.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            button.heightAnchor.constraint(equalToConstant: 44),
        ])
    }
}

/// Requests permission only. The fixture never starts an audio session or recording.
final class DriverMicrophonePermissionController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let status = UILabel()
        status.accessibilityIdentifier = "microphone-permission-status"
        status.text = "Not requested"
        let button = UIButton(type: .system)
        button.setTitle("Request microphone permission", for: .normal)
        button.accessibilityIdentifier = "request-microphone"
        button.addAction(UIAction { [weak status] _ in
            // Keep the choice absent during the driver's first lookup. The
            // driver must resolve the exact choice when the alert arrives.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                AVAudioApplication.requestRecordPermission { granted in
                    DispatchQueue.main.async { status?.text = granted ? "Granted" : "Denied" }
                }
            }
        }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [button, status])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            button.heightAnchor.constraint(equalToConstant: 44),
        ])
    }
}

/// Enabled buttons receive the gesture but stop reporting a Boolean value.
/// Their independent action counters distinguish missing evidence from a lost tap.
final class DriverToggleEvidenceController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        for (id, after) in [("missing-value", nil), ("unknown-value", "unavailable"), ("valid-value", "1")] as [(String, String?)] {
            let button = UIButton(type: .system)
            button.setTitle(id, for: .normal)
            button.accessibilityIdentifier = id
            button.accessibilityValue = "0"
            let counter = UILabel()
            counter.accessibilityIdentifier = "\(id)-count"
            counter.text = "Taps: 0"
            var taps = 0
            button.addAction(UIAction { [weak button, weak counter] _ in
                taps += 1
                button?.accessibilityValue = after
                counter?.text = "Taps: \(taps)"
            }, for: .touchUpInside)
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
            stack.addArrangedSubview(button)
            stack.addArrangedSubview(counter)
        }
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])
    }
}

// Craft's native TextInput controls are UITextView and UITextField. Observe
// those controls directly so the fixture measures native editing events.
final class DriverTextController: UIViewController, UITextViewDelegate {
    private let transcript = UITextView()
    private let name = UITextField()
    private let transcriptCount = UILabel()
    private let nameCount = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        transcript.text = "Dies ist eine synthetische Testnachricht. Bitte kürze meinen nächsten Lauf."
        transcript.font = .preferredFont(forTextStyle: .body)
        transcript.accessibilityIdentifier = "transcript"
        transcript.autocorrectionType = .no
        transcript.autocapitalizationType = .none
        transcript.delegate = self
        name.text = "Original name"
        name.accessibilityIdentifier = "name"
        name.borderStyle = .roundedRect
        name.autocorrectionType = .no
        name.autocapitalizationType = .none
        name.addTarget(self, action: #selector(nameChanged), for: .editingChanged)
        transcriptCount.accessibilityIdentifier = "transcript-count"
        nameCount.accessibilityIdentifier = "name-count"
        let native = UISwitch()
        let solid = CraftNativeSolidSwitch(frame: .zero)
        let frozenNative = UISwitch()
        let frozenSolid = CraftNativeSolidSwitch(frame: .zero)
        // XCTest on iOS 26 recognizes toggleButton as a Switch. Keep a plain
        // boolean-valued Button to exercise the other accessibility shape too.
        let frozenButton = UIButton(type: .system)
        frozenButton.setTitle("Frozen", for: .normal)
        frozenButton.accessibilityValue = "0"
        frozenButton.isEnabled = false
        let controls: [(UIControl, String)] = [(native, "native-switch"), (solid, "solid-switch"),
                                             (frozenNative, "frozen-native"), (frozenSolid, "frozen-solid"),
                                             (frozenButton, "frozen-button")]
        for (control, id) in controls { control.accessibilityIdentifier = id }
        frozenNative.isEnabled = false
        frozenSolid.isEnabled = false
        let toggles = UIStackView(arrangedSubviews: controls.map { $0.0 })
        toggles.axis = .horizontal
        toggles.distribution = .equalSpacing
        let stack = UIStackView(arrangedSubviews: [toggles, transcript, transcriptCount, name, nameCount])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            transcript.heightAnchor.constraint(equalToConstant: 180),
            name.heightAnchor.constraint(equalToConstant: 44),
        ])
        updateCounts()
    }

    func textViewDidChange(_ textView: UITextView) { updateCounts() }
    @objc private func nameChanged() { updateCounts() }
    private func updateCounts() {
        transcriptCount.text = "Transcript characters: \(transcript.text.count)"
        nameCount.text = "Name characters: \(name.text?.count ?? 0)"
    }
}

// Read the receipt on demand. Recording an edit must not publish accessibility
// changes of its own and accidentally refresh the field snapshot under test.
final class DriverFocusEvidenceLabel: UILabel {
    var readEvidence: (() -> String?)?
    override var accessibilityValue: String? {
        get { readEvidence?() ?? super.accessibilityValue }
        set { super.accessibilityValue = newValue }
    }
}

// A real WebKit form makes text entry cross the same process boundary as a
// system-browser checkout. The native field below also exercises delayed and
// refused focus deterministically, independently of keyboard startup speed.
final class DriverBrowserFocusController: UIViewController, UITextFieldDelegate {
    private let delayed = UITextField()
    private let refused = UITextField()
    private let focusEvidence = DriverFocusEvidenceLabel()
    private var focusEvents: [[String: Any]] = []
    private let startedAt = ProcessInfo.processInfo.systemUptime
    private let discardInput = ProcessInfo.processInfo.arguments.contains("discard-input")
    private var scheduledFocus = false
    private var allowFocus = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        delayed.accessibilityIdentifier = "delayed-field"
        delayed.accessibilityLabel = "Delayed field"
        delayed.borderStyle = .roundedRect
        delayed.delegate = self
        refused.accessibilityIdentifier = "refused-field"
        refused.accessibilityLabel = "Refused field"
        refused.borderStyle = .roundedRect
        refused.delegate = self
        focusEvidence.text = "Focus evidence"
        focusEvidence.accessibilityIdentifier = "focus-evidence"
        focusEvidence.readEvidence = { [weak self] in
            guard let self, let data = try? JSONSerialization.data(withJSONObject: self.focusEvents, options: [.sortedKeys]) else { return nil }
            return String(data: data, encoding: .utf8)
        }
        delayed.addTarget(self, action: #selector(focusTextChanged), for: .editingChanged)
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardDidShowNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: name, object: nil)
        }
        let web = WKWebView()
        web.accessibilityIdentifier = "browser-form"
        let stack = UIStackView(arrangedSubviews: [delayed, refused, focusEvidence, web])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            delayed.heightAnchor.constraint(equalToConstant: 44),
            refused.heightAnchor.constraint(equalToConstant: 44),
        ])
        web.loadHTMLString("""
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <p>Payment details</p>
            <input id="card" aria-label="Card number" autocomplete="off" style="display:block;width:90%;height:44px;font-size:16px">
            <output id="echo" aria-live="polite"></output>
            <script>document.getElementById('card').addEventListener('input', event => {
                document.getElementById('echo').textContent = 'Entered: ' + event.target.value
            })</script>
            """, baseURL: nil)
    }

    private func recordFocus(_ event: String, replacement: String? = nil, range: NSRange? = nil) {
        var entry: [String: Any] = ["event": event, "at": ProcessInfo.processInfo.systemUptime - startedAt,
                                  "focused": delayed.isFirstResponder, "text": delayed.text ?? ""]
        if let replacement { entry["replacement"] = replacement }
        if let range { entry["range"] = [range.location, range.length] }
        focusEvents.append(entry)
    }

    @objc private func focusTextChanged() { recordFocus("editingChanged") }
    @objc private func keyboardChanged(_ notification: Notification) { recordFocus(notification.name.rawValue) }
    func textFieldDidBeginEditing(_ textField: UITextField) { recordFocus("didBeginEditing") }
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        recordFocus(discardInput ? "rejectedChange" : "shouldChangeCharacters", replacement: string, range: range)
        return !discardInput
    }

    func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool {
        recordFocus(textField === delayed ? "delayedFocusRequested" : "refusedFocusRequested")
        guard textField === delayed else { return false }
        if allowFocus { return true }
        if !scheduledFocus {
            scheduledFocus = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                self?.allowFocus = true
                self?.delayed.becomeFirstResponder()
            }
        }
        return false
    }
}

/// A delayed native sheet shares its action label with two visible body
/// controls. Neither body action belongs to optional system-prompt dismissal.
final class DriverDismissController: UIViewController {
    private let count = UILabel()
    private let promptCount = UILabel()
    private var bodyTaps = 0
    private var dismissals = 0
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        count.accessibilityIdentifier = "body-taps"
        count.text = "Body taps: 0"
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(count)
        promptCount.accessibilityIdentifier = "prompt-dismissals"
        promptCount.text = "Prompt dismissals: 0"
        stack.addArrangedSubview(promptCount)
        for index in 0..<2 {
            let button = UIButton(type: .system)
            button.setTitle("Not Now", for: .normal)
            button.accessibilityIdentifier = "body-not-now-\(index)"
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.bodyTaps += 1
                self.count.text = "Body taps: \(self.bodyTaps)"
            }, for: .touchUpInside)
            stack.addArrangedSubview(button)
        }
        let present = UIButton(type: .system)
        present.setTitle("Present prompt", for: .normal)
        present.accessibilityIdentifier = "present-prompt"
        present.addAction(UIAction { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                guard let self else { return }
                let alert = UIAlertController(title: "Save Password?", message: "Native dismissal fixture", preferredStyle: .actionSheet)
                // A Cancel-only popover omits its action entirely on iOS 26.
                // A real password prompt exposes Not Now as an actionable row.
                alert.addAction(UIAlertAction(title: "Not Now", style: .default) { [weak self] _ in
                    guard let self else { return }
                    self.dismissals += 1
                    self.promptCount.text = "Prompt dismissals: \(self.dismissals)"
                })
                alert.popoverPresentationController?.sourceView = present
                self.present(alert, animated: true)
            }
        }, for: .touchUpInside)
        stack.addArrangedSubview(present)
        let delayed = UIButton(type: .system)
        delayed.setTitle("Present delayed password prompt", for: .normal)
        delayed.accessibilityIdentifier = "present-delayed-prompt"
        delayed.addAction(UIAction { [weak self] _ in
            // Arrive after the driver's unchanged six-second optional check.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                guard let self else { return }
                let alert = UIAlertController(title: "Save Password?", message: "Late native interruption fixture", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Not Now", style: .cancel) { [weak self] _ in
                    guard let self else { return }
                    self.dismissals += 1
                    self.promptCount.text = "Prompt dismissals: \(self.dismissals)"
                })
                alert.addAction(UIAlertAction(title: "Save", style: .default))
                self.present(alert, animated: true)
            }
        }, for: .touchUpInside)
        stack.addArrangedSubview(delayed)
        let continued = UILabel()
        continued.accessibilityIdentifier = "continued-count"
        continued.text = "Continued: 0"
        let proceed = UIButton(type: .system)
        proceed.setTitle("Continue training", for: .normal)
        proceed.accessibilityIdentifier = "continue-training"
        proceed.addAction(UIAction { [weak continued] _ in continued?.text = "Continued: 1" }, for: .touchUpInside)
        stack.addArrangedSubview(proceed)
        stack.addArrangedSubview(continued)
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])
    }
}
