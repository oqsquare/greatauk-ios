import LocalAuthentication
import UIKit

/// The app lock: Face ID, Touch ID or the iPhone's passcode, only when the person turned it on.
@MainActor
final class AppLock {
    static let shared = AppLock()
    private let key = "lock"
    private var window: UIWindow?
    private var leftAt: Date?
    private var asking = false
    private var open = false
    private var askByItself = true   // once per opening. After a "Cancel" the button asks again, not the app

    var on: Bool { UserDefaults.standard.bool(forKey: key) }

    /// Empty when this iPhone has no passcode, so the switch is not shown.
    var name: String {
        let c = LAContext()
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return "" }
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return "your passcode" }
        return c.biometryType == .touchID ? "Touch ID" : "Face ID"
    }

    func attach(_ scene: UIWindowScene) {
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = LockController { [weak self] in self?.ask() }
        self.window = window
        if on { window.isHidden = false }
    }

    func set(_ on: Bool) async -> Bool {
        guard on != self.on else { return on }
        guard await check() else { return self.on }
        UserDefaults.standard.set(on, forKey: key)
        open = true
        return on
    }

    /// Hides the screen while other apps are on top, so nothing shows in the app switcher.
    func cover() { if on, !asking { window?.isHidden = false } }
    func left() { if leftAt == nil { leftAt = Date() } }

    func active() {
        guard on else { window?.isHidden = true; return }
        if let leftAt, Date().timeIntervalSince(leftAt) > 60 { open = false; askByItself = true }
        leftAt = nil
        if open { window?.isHidden = true; return }
        window?.isHidden = false
        if askByItself { askByItself = false; ask() }
    }

    private func ask() {
        guard !asking else { return }
        window?.isHidden = false
        Task {
            if await check() {
                open = true
                window?.isHidden = true
            }
        }
    }

    private func check() async -> Bool {
        asking = true
        defer { asking = false }
        let c = LAContext()
        // No passcode on this iPhone any more: nothing to check with, so never lock someone out
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        return (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open Great Auk")) ?? false
    }
}

final class LockController: UIViewController {
    private let unlock: () -> Void
    init(unlock: @escaping () -> Void) {
        self.unlock = unlock
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "Paper")
        let button = Look.button("Open Great Auk") { [weak self] in self?.unlock() }
        Look.centre([Look.mark(), Look.title("Great Auk is locked"), button], in: view)
    }
}
