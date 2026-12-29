import AuthenticationServices
import UIKit

/// Apple's own login window, and Google in Safari's safe login window.
@MainActor
final class Login: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, ASWebAuthenticationPresentationContextProviding {
    private let window: UIWindow
    private var apple: CheckedContinuation<[String: String]?, Never>?
    private var google: ASWebAuthenticationSession?

    init(window: UIWindow) { self.window = window }

    func withApple(state: String, nonce: String) async -> [String: String]? {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.state = state
        request.nonce = nonce
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        return await withCheckedContinuation { c in
            apple = c
            controller.performRequests()
        }
    }

    func withGoogle(url: URL, state: String) async -> [String: String]? {
        await withCheckedContinuation { (c: CheckedContinuation<[String: String]?, Never>) in
            var answered = false
            func answer(_ a: [String: String]?) { if !answered { answered = true; c.resume(returning: a) } }
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "greatauk") { back, error in
                guard let back, let items = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems else {
                    let closed = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
                    return answer(closed ? nil : ["error": "Google didn't open. Please try again, or use your email."])
                }
                func value(_ k: String) -> String { items.first { $0.name == k }?.value ?? "" }
                if value("error") == "access_denied" { return answer(nil) }
                guard value("state") == state, !value("code").isEmpty else {
                    return answer(["error": "Google couldn't log you in. Please try again, or use your email."])
                }
                answer(["code": value("code")])
            }
            session.presentationContextProvider = self
            google = session
            if !session.start() { answer(["error": "Google didn't open. Please try again, or use your email."]) }
        }
    }

    private func appleDone(_ answer: [String: String]?) {
        apple?.resume(returning: answer)
        apple = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let id = authorization.credential as? ASAuthorizationAppleIDCredential,
              let data = id.authorizationCode, let code = String(data: data, encoding: .utf8) else {
            return appleDone(["error": "Apple didn't answer. Please try again, or use your email."])
        }
        var answer = ["code": code]
        // Apple gives the name only the first time
        if let name = id.fullName, name.givenName != nil || name.familyName != nil,
           let json = try? JSONSerialization.data(withJSONObject: ["name": ["firstName": name.givenName ?? "", "lastName": name.familyName ?? ""]]) {
            answer["user"] = String(data: json, encoding: .utf8)
        }
        appleDone(answer)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let closed = (error as? ASAuthorizationError)?.code == .canceled
        appleDone(closed ? nil : ["error": "Apple couldn't log you in. Please try again, or use your email."])
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { window }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { window }
}
