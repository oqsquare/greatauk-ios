import UIKit
import UserNotifications

/// Apple's notifications: the question, and the address Apple gives this iPhone.
@MainActor
final class Push {
    static let shared = Push()
    private(set) var token: String?
    private var waiting: [CheckedContinuation<String?, Never>] = []

    /// The same three words the web app knows: "default" (not asked yet), "granted", "denied".
    func permission() async -> String {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return "default"
        case .denied: return "denied"
        default: return "granted"
        }
    }

    func ask() async -> String {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
        return await permission()
    }

    func address() async -> String? {
        if let token { return token }
        guard await permission() == "granted" else { return nil }
        return await withCheckedContinuation { c in
            waiting.append(c)
            UIApplication.shared.registerForRemoteNotifications()
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { self.finish(nil) }
        }
    }

    nonisolated func got(_ token: String?) {
        Task { @MainActor in
            if let token { self.token = token }
            self.finish(token)
        }
    }

    private func finish(_ token: String?) {
        let list = waiting
        waiting = []
        list.forEach { $0.resume(returning: token) }
    }

    func badge(_ n: Int) {
        UNUserNotificationCenter.current().setBadgeCount(max(0, min(n, 999)))
        if n == 0 { UNUserNotificationCenter.current().removeAllDeliveredNotifications() }
    }
}
