import SwiftUI
import RepWiseCore

// Notifications (approved Dec 19): one bell on every main screen, the Activity screen behind it, and live banners
// that slide down while the app is open. Same as Android (ActivityUi.kt).

/// Opens Activity from any main screen (one sheet, owned by the tab view).
private struct OpenActivityKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    var openActivity: () -> Void {
        get { self[OpenActivityKey.self] }
        set { self[OpenActivityKey.self] = newValue }
    }
}

/// The bell with a number badge, next to your avatar at the top of every main screen.
struct BellButton: View {
    @Environment(\.openActivity) private var openActivity
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.account != nil {
            let n = model.activityUnseen
            Button(action: openActivity) {
                Image(systemName: "bell").font(.title3).foregroundStyle(Brand.ink)
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if n > 0 {
                            Text(n > 9 ? "9+" : "\(n)").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                                .background(Brand.blue, in: Capsule())
                                .overlay(Capsule().stroke(Brand.page, lineWidth: 2))
                                .offset(x: -4, y: 6)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(n > 0 ? tr("Activity, {0} new", n) : tr("Activity"))
        }
    }
}

/// "2h", "3d": short time for activity rows and banners.
enum ShortAgo {
    static func text(_ at: Int64, now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> String {
        let m = max(0, (now - at) / 60_000)
        if m < 1 { return tr("now") }
        if m < 60 { return tr("{0}m", m) }
        if m < 1440 { return tr("{0}h", m / 60) }
        if m < 10_080 { return tr("{0}d", m / 1440) }
        return tr("{0}w", m / 10_080)
    }
}

/// Activity behind the bell: filters, "Mark all read", grouped reactions with stacked faces, unread rows tinted.
struct ActivityInboxView: View {
    var openUser: ((String) -> Void)? = nil
    var openChallenges: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var filter = 0
    @State private var user: String?
    @State private var seenAtOpen: Int64 = 0
    @State private var followed: Set<String> = []
    /// The post or profile a tapped row opens. Shown from here: iOS can't open a second sheet from the root while this list is up.
    @State private var target: AppModel.OpenTarget?

    private var filters: [String] { [tr("All"), tr("Reactions"), tr("Comments"), tr("Followers"), tr("Training")] }

    private func matches(_ i: SocialAPI.ActivityItem) -> Bool {
        switch filter {
        case 1: return i.kind == "likes"
        case 2: return i.kind == "comment"
        case 3: return i.kind == "follow"
        case 4: return ["post", "record", "badge"].contains(i.kind)
        default: return true
        }
    }

    var body: some View {
        NavigationStack {
            let items = model.activity.filter(matches).sorted { $0.at > $1.at }
            let new = items.filter { $0.at > seenAtOpen }, earlier = items.filter { $0.at <= seenAtOpen }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(filters.enumerated()), id: \.offset) { i, t in
                                Button { filter = i } label: {
                                    Text(t).font(Typo.label).foregroundStyle(filter == i ? .white : Brand.muted)
                                        .padding(.horizontal, 14).frame(height: 32)
                                        .background(filter == i ? Brand.blue : .clear, in: Capsule())
                                        .overlay(Capsule().stroke(filter == i ? Brand.blue : Brand.line))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 6)
                    }
                    if items.isEmpty {
                        EmptyStateCard(title: tr("Nothing new yet"),
                                       message: tr("New followers, reactions, comments and records show up here."),
                                       action: tr("Join a challenge"), onAction: openChallenges)
                            .padding(18)
                    }
                    if !new.isEmpty { section(tr("NEW")); ForEach(new) { row($0, unread: true) } }
                    if !earlier.isEmpty { section(tr("EARLIER")); ForEach(earlier) { row($0, unread: false) } }
                    Text(tr("Choose which of these also notify you in You → Notifications.")).font(Typo.small).foregroundStyle(Brand.muted)
                        .padding(18)
                }
            }
            .background(Brand.page)
            .navigationTitle(tr("Activity"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() }.tint(Brand.blue) }
                ToolbarItem(placement: .primaryAction) {
                    Button(tr("Mark all read")) { model.markActivitySeen(); seenAtOpen = model.activitySeen }.tint(Brand.blue)
                        .disabled(model.activityUnseen == 0)
                }
            }
            .navigationDestination(item: $user) { UserPageView(username: $0) }
            .sheet(item: $target) { OpenedTargetSheet(target: $0) }
            .task {
                seenAtOpen = model.activitySeen
                await model.loadActivity()
            }
            .refreshable { await model.loadActivity() }
            .onDisappear { model.markActivitySeen() }
        }
    }

    private func section(_ t: String) -> some View {
        Text(t).font(Typo.small.weight(.heavy)).tracking(0.8).foregroundStyle(Brand.muted)
            .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 4)
    }

    private func open(_ i: SocialAPI.ActivityItem) {
        let u: String?
        switch i.kind {
        case "badge": openChallenges(); return
        case "likes", "comment", "record", "post":
            if let id = i.postId { target = AppModel.OpenTarget(postId: id, username: nil, comments: i.kind == "comment"); return }
            u = i.username
        default: u = i.username
        }
        guard let u else { return }
        if let openUser { openUser(u) } else { user = u }
    }

    @ViewBuilder private func lead(_ i: SocialAPI.ActivityItem) -> some View {
        if i.kind == "likes", !i.names.isEmpty {
            HStack(spacing: -14) {
                ForEach(Array(i.names.prefix(3).enumerated()), id: \.offset) { _, n in
                    Avatar(name: n, size: 40).overlay(Circle().stroke(Brand.page, lineWidth: 2))
                }
            }
        } else if ["badge", "record"].contains(i.kind) {
            Image(systemName: "trophy.fill").foregroundStyle(Brand.blue).frame(width: 40, height: 40).background(Brand.blueSoft, in: Circle())
        } else {
            Avatar(name: i.displayName ?? i.username ?? "?", size: 40)
        }
    }

    private func row(_ i: SocialAPI.ActivityItem, unread: Bool) -> some View {
        Button { open(i) } label: {
            HStack(spacing: 10) {
                Circle().fill(unread ? Brand.blue : .clear).frame(width: 8, height: 8)
                lead(i)
                VStack(alignment: .leading, spacing: 2) {
                    Text(CommunityCheck.line(i)).font(Typo.body).foregroundStyle(Brand.ink).multilineTextAlignment(.leading)
                    Text(ShortAgo.text(i.at)).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer(minLength: 0)
                if !i.muscles.isEmpty { ActivityThumb(muscles: i.muscles) }
                if i.kind == "follow", let u = i.username {
                    let on = followed.contains(u)
                    Button(on ? tr("Following") : tr("Follow back")) {
                        Task { if case .ok = await SocialAPI.follow(u, !on) { if on { followed.remove(u) } else { followed.insert(u) } } }
                    }
                    .font(Typo.label).buttonStyle(.borderedProminent).tint(on ? Brand.line : Brand.blue).controlSize(.small)
                }
                if i.kind == "record", let pid = i.postId { KudosButton(postId: pid) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(unread ? Brand.blueSoft.opacity(0.35) : .clear)
        }
        .buttonStyle(.plain)
    }
}

/// Live banners: slide down from the top while the app is open, about 4 s each, swipe up to dismiss, tap to open.
struct ActivityBannerHost: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openActivity) private var openActivity
    @State private var drag: CGFloat = 0

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let i = model.banners.first {
                HStack(spacing: 10) {
                    Avatar(name: i.displayName ?? i.names.first ?? i.username ?? "I", size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.displayName ?? i.names.first ?? tr("Ironcue")).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                        Text(CommunityCheck.line(i)).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if !i.muscles.isEmpty { ActivityThumb(muscles: i.muscles) }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
                .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                .padding(.horizontal, 12)
                .offset(y: min(0, drag))
                .gesture(DragGesture().onChanged { drag = $0.translation.height }.onEnded { v in
                    if v.translation.height < -20 { dismiss() }
                    withAnimation(.spring(duration: 0.25)) { drag = 0 }
                })
                .onTapGesture {
                    dismiss()
                    if let id = i.postId, ["comment", "likes", "record", "post"].contains(i.kind) { model.openTarget = AppModel.OpenTarget(postId: id, username: nil, comments: i.kind == "comment") }
                    else if i.kind == "follow", let u = i.username { model.openTarget = AppModel.OpenTarget(postId: nil, username: u) }
                    else { openActivity() }
                }
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .task(id: i.id) {
                    try? await Task.sleep(for: .seconds(4))
                    if model.banners.first?.id == i.id { dismiss() }
                }
                .zIndex(10)
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: model.banners.first?.id)
    }

    private func dismiss() { if !model.banners.isEmpty { model.banners.removeFirst() } }
}


/// The small picture on a notification row: the workout's top muscles as bars, the most worked one named.
struct ActivityThumb: View {
    let muscles: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                ForEach(Array(muscles.prefix(3).enumerated()), id: \.offset) { k, _ in
                    Capsule().fill(Brand.blue.opacity([1, 0.6, 0.3][k])).frame(height: 5)
                }
            }
            Spacer(minLength: 0)
            Text(Muscle(rawValue: muscles[0].uppercased())?.label ?? muscles[0].capitalized).font(.system(size: 9, weight: .semibold)).foregroundStyle(Brand.muted).lineLimit(1)
        }
        .padding(6).frame(width: 44, height: 44)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.line))
        .accessibilityHidden(true)
    }
}

/// Opens what a notification is for: that post with its comments, or that profile.
struct OpenedTargetSheet: View {
    let target: AppModel.OpenTarget
    @Environment(AppModel.self) private var model
    @State private var post: SocialAPI.Post?
    @State private var missing = false

    var body: some View {
        Group {
            if let u = target.username, target.postId == nil {
                UserPageView(username: u)
            } else if let p = post {
                PostDetailView(post: p, onUser: { model.openTarget = AppModel.OpenTarget(postId: nil, username: p.username) }, startComments: target.comments)
            } else if missing {
                ContentUnavailableView(tr("This post is no longer available."), systemImage: "bubble.left")
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            guard let id = target.postId else { return }
            if case .ok(let p) = await SocialAPI.onePost(id) { post = p } else { missing = true }
        }
    }
}

/// Listens for a tapped notification and opens its post or profile in a sheet.
struct OpenTargetHost: ViewModifier {
    @Environment(AppModel.self) private var model
    let close: () -> Void
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: Push.openTarget)) { n in
                // Close the Activity list first; a new sheet can't open while another is showing or closing.
                close()
                let t = n.object as? AppModel.OpenTarget
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { model.openTarget = t }
            }
            .onReceive(NotificationCenter.default.publisher(for: Push.socialArrived)) { _ in Task { await model.pollActivity() } }
            .sheet(item: Binding(get: { model.openTarget }, set: { model.openTarget = $0 })) { t in OpenedTargetSheet(target: t) }
    }
}
