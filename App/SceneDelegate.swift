import UIKit

/// Where the app should go next: from a notification, a quick action or an invite link.
@MainActor
final class Router {
    static let shared = Router()
    weak var web: WebController?
    private(set) var waiting: String?

    func open(_ link: String) {
        guard link.hasPrefix("#"), link.count < 80 else { return }
        if let web, web.isReady { web.go(link) } else { waiting = link }
    }

    func take() -> String? {
        defer { waiting = nil }
        return waiting
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var web: WebController?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        if let item = options.shortcutItem { Router.shared.open(item.type) }
        if let note = options.notificationResponse { Router.shared.open(note.notification.request.content.userInfo["link"] as? String ?? "") }
        let web = WebController(start: options.userActivities.compactMap(\.webpageURL).first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = web
        window.makeKeyAndVisible()
        self.window = window
        self.web = web
        Router.shared.web = web
        AppLock.shared.attach(scene)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        if let url = userActivity.webpageURL { web?.open(url) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler done: @escaping (Bool) -> Void) {
        Router.shared.open(item.type)
        done(true)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        AppLock.shared.active()
        web?.cameBack()
    }

    func sceneWillResignActive(_ scene: UIScene) { AppLock.shared.cover() }
    func sceneDidEnterBackground(_ scene: UIScene) { AppLock.shared.left() }
}
