import AuthenticationServices
import UIKit

/// Asks Apple for a fresh one-time code right before an account is deleted. The code works once, for five minutes.
@MainActor final class AppleConfirm: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    /// `unavailable`: Apple couldn't be asked (offline, or signed out of the Apple Account). Deleting goes on without it.
    enum Answer: Equatable { case code(String), cancelled, unavailable }
    private static var running: AppleConfirm?
    private var done: ((Answer) -> Void)?

    static func ask() async -> Answer {
        #if TEST_TOOLS && targetEnvironment(simulator)
        return .unavailable
        #else
        guard running == nil else { return .cancelled }
        let me = AppleConfirm()
        running = me
        defer { running = nil }
        return await withCheckedContinuation { c in
            me.done = { c.resume(returning: $0) }
            let ask = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
            ask.delegate = me
            ask.presentationContextProvider = me
            ask.performRequests()
        }
        #endif
    }

    private func finish(_ a: Answer) { done?(a); done = nil }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization auth: ASAuthorization) {
        let code = (auth.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        finish(code.map { .code($0) } ?? .unavailable)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        finish((error as? ASAuthorizationError)?.code == .canceled ? .cancelled : .unavailable)
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }
}
