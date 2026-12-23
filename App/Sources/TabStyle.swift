import SwiftUI

/// The main tabs' page: the usual background with a soft accent glow at the top.
struct TabPageBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack(alignment: .top) {
            Brand.page
            RadialGradient(colors: [Brand.blue.opacity(scheme == .dark ? 0.34 : 0.15), .clear],
                           center: UnitPoint(x: 0.3, y: 0), startRadius: 0, endRadius: 360)
                .frame(height: 360)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Content rises in a little the first time a tab shows. Off with Reduce Motion.
struct RiseIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                if reduceMotion { shown = true } else { withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { shown = true } }
            }
    }
}

extension View {
    /// Main tab look: glow background and a rise-in on first show.
    func tabPage() -> some View { modifier(RiseIn()).background(TabPageBackground()) }
    /// The tab bar always stays whole while scrolling (iOS 26 and later could shrink it).
    @ViewBuilder func steadyTabBar() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { self.tabBarMinimizeBehavior(.never) } else { self }
        #else
        self
        #endif
    }
}
