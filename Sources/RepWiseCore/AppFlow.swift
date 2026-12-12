import Foundation

/// Where the user is in the app lifecycle. Decided only by saved state, so it survives restarts.
public enum AppStage: String, Sendable { case loading, signIn, safety, healthCheck, details, main }

/// Splash → 1 Sign in → 2 Health & safety (terms, privacy, 18+) → 3 Health check → 4 Your details → Main app.
/// Signing out returns to step 1. "Delete all my data" returns to step 1 with everything cleared.
/// If the terms change (new version) for someone who accepted before, they go straight to the app and a
/// prompt there asks them to accept the new version. Only people who never accepted see step 2.
public func stageOf(
    loading: Bool, signedIn: Bool, skippedSignIn: Bool,
    termsAccepted: Bool, healthDone: Bool, hasProfile: Bool, acceptedBefore: Bool = false
) -> AppStage {
    if loading { return .loading }
    if !signedIn && !skippedSignIn { return .signIn }
    if !termsAccepted && !acceptedBefore { return .safety }
    if !healthDone { return .healthCheck }
    if !hasProfile { return .details }
    return .main
}
