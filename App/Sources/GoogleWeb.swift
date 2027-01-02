import AuthenticationServices
import CryptoKit
import UIKit

/// Sign in with Google on iPhone: Google's own page in Apple's sign-in window, with no Google code inside the app.
/// The answer is a one-time code. Only this app can swap it, because only it knows the random secret (PKCE), and the
/// signed token that comes back is checked again by api.ironcue.app.
@MainActor final class GoogleWeb: NSObject, ASWebAuthenticationPresentationContextProviding {
    enum Answer: Equatable { case token(String), cancelled, failed, offline }
    private static let app = "355480282137-ggnitqot9sbul01m1u4pk7mbn3m8mah7"
    private static let client = app + ".apps.googleusercontent.com"
    private static let scheme = "com.googleusercontent.apps." + app
    private static let back = scheme + ":/oauth2redirect"
    private static var running: GoogleWeb?
    private var session: ASWebAuthenticationSession?

    private static func b64(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    private static func secret() -> String { b64(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }) }

    static func signIn() async -> Answer {
        #if TEST_TOOLS && targetEnvironment(simulator)
        return .token("test")
        #else
        guard running == nil else { return .cancelled }
        let me = GoogleWeb()
        running = me
        defer { running = nil }
        return await me.ask()
        #endif
    }

    private func ask() async -> Answer {
        let verifier = Self.secret(), state = Self.secret(), nonce = Self.secret()
        var page = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        page.queryItems = [
            .init(name: "client_id", value: Self.client), .init(name: "redirect_uri", value: Self.back), .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email profile"), .init(name: "state", value: state), .init(name: "nonce", value: nonce),
            .init(name: "code_challenge", value: Self.b64(Data(SHA256.hash(data: Data(verifier.utf8))))), .init(name: "code_challenge_method", value: "S256"),
            .init(name: "prompt", value: "select_account"),
        ]
        guard let url = page.url else { return .failed }
        let (answer, error): (URL?, Error?) = await withCheckedContinuation { c in
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: Self.scheme) { c.resume(returning: ($0, $1)) }
            s.presentationContextProvider = self
            session = s
            // When the window can't open, the completion is never called.
            if !s.start() { c.resume(returning: (nil, nil)) }
        }
        session = nil
        guard let answer else { return (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin ? .cancelled : .failed }
        let q = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ n: String) -> String? { q.first { $0.name == n }?.value }
        if value("error") == "access_denied" { return .cancelled }
        guard value("state") == state, let code = value("code"), !code.isEmpty, code.count < 2000 else { return .failed }
        return await swap(code: code, verifier: verifier, nonce: nonce)
    }

    private func swap(code: String, verifier: String, nonce: String) async -> Answer {
        var form = URLComponents()
        form.queryItems = [.init(name: "client_id", value: Self.client), .init(name: "code", value: code), .init(name: "code_verifier", value: verifier),
                           .init(name: "grant_type", value: "authorization_code"), .init(name: "redirect_uri", value: Self.back)]
        var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
        r.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        // Nothing from a sign-in is written to the phone's web cache.
        let web = URLSession(configuration: .ephemeral)
        defer { web.finishTasksAndInvalidate() }
        guard let (data, resp) = try? await web.data(for: r) else { return .offline }
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = o["id_token"] as? String, Self.nonce(in: token) == nonce else { return .failed }
        return .token(token)
    }

    /// The nonce inside the token: it must be the one from this request. (The signature is checked by the server.)
    private static func nonce(in token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var p = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while p.count % 4 != 0 { p += "=" }
        guard let d = Data(base64Encoded: p), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return o["nonce"] as? String
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }
}

/// Who signed out of this phone last, so coming back is one tap. Only a name, a photo and the sign-in used: never a session.
struct SavedLogin: Codable, Equatable {
    var name: String
    var provider: String   // "apple" | "google"

    /// Not in iCloud backups: it belongs to this phone.
    private static var folder: URL? {
        guard var u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("SavedLogin", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }

    static func load() -> SavedLogin? {
        guard let f = folder, let d = try? Data(contentsOf: f.appendingPathComponent("who.json")), let s = try? JSONDecoder().decode(SavedLogin.self, from: d),
              s.provider == "apple" || s.provider == "google" else { return nil }
        return s
    }
    static func picture() -> UIImage? { folder.flatMap { UIImage(contentsOfFile: $0.appendingPathComponent("who.jpg").path) } }

    func save(picture: UIImage?) {
        guard let f = Self.folder, let d = try? JSONEncoder().encode(SavedLogin(name: String(name.prefix(80)), provider: provider)) else { return }
        try? d.write(to: f.appendingPathComponent("who.json"), options: [.atomic, .completeFileProtection])
        let p = f.appendingPathComponent("who.jpg")
        if let j = picture?.jpegData(compressionQuality: 0.88) { try? j.write(to: p, options: [.atomic, .completeFileProtection]) } else { try? FileManager.default.removeItem(at: p) }
    }
    static func forget() { if let f = folder { try? FileManager.default.removeItem(at: f) } }
}
