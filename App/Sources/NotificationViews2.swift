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
            .buttonStyle(.plain).fluidSource("bell")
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

/// Activity behind the bell (approved Dec 21, "Needs you first"): your week, what's waiting for an answer, then the rest by day.
struct ActivityInboxView: View {
    var openUser: ((String) -> Void)? = nil
    var openChallenges: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    @Environment(\.dismiss) private var dismiss
    @State private var user: String?
    @State private var seenAtOpen: Int64 = 0
    @State private var followed: Set<String> = []
    /// The post or profile a tapped row opens. Shown from here: iOS can't open a second sheet from the root while this list is up.
    @State private var target: AppModel.OpenTarget?

    var body: some View {
        NavigationStack {
            let items = model.activity.sorted { $0.at > $1.at }
            let follows = Array(items.filter { $0.kind == "follow" && !$0.following && $0.username != nil }.prefix(5))
            let rest = items.filter { !follows.contains($0) }
            let today = Int64(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 * 1000)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    weekCard(items)
                    if items.isEmpty && friends.pendingRequests.isEmpty {
                        EmptyStateCard(title: tr("Nothing new yet"),
                                       message: tr("New followers, reactions, comments and records show up here."),
                                       action: tr("Join a challenge"), onAction: openChallenges)
                    }
                    waiting(follows)
                    section(tr("TODAY"), rest.filter { $0.at >= today })
                    section(tr("EARLIER"), rest.filter { $0.at < today })
                    Text(tr("Choose which of these also notify you in You → Notifications.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(.horizontal, 18).padding(.vertical, 8)
            }
            .background(Brand.page)
            .navigationTitle(tr("Activity"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() }.tint(Brand.link) }
                ToolbarItem(placement: .primaryAction) {
                    Button(tr("Mark all read")) { model.markActivitySeen(); seenAtOpen = model.activitySeen }.tint(Brand.link)
                        .disabled(model.activityUnseen == 0)
                }
            }
            .fullScreenCover(item: Binding(get: { user.map(InboxUser.init) }, set: { user = $0?.id })) { ProfileCover(username: $0.id) }
            .sheet(item: $target) { OpenedTargetSheet(target: $0) }
            .task {
                seenAtOpen = model.activitySeen
                await model.loadActivity()
            }
            .refreshable { await model.loadActivity() }
            .onDisappear { model.markActivitySeen() }
        }
    }

    @ViewBuilder private func weekCard(_ items: [SocialAPI.ActivityItem]) -> some View {
        let w = ActivitySummary.of(items.map { .init(kind: $0.kind, at: $0.at, count: $0.count) }, now: Int64(Date().timeIntervalSince1970 * 1000))
        if w.any {
            let comments = w.comments == 1 ? tr("1 comment") : tr("{0} comments", w.comments)
            let followers = w.followers == 1 ? tr("1 new follower") : tr("{0} new followers", w.followers)
            HStack(spacing: 4) {
                IronImage(name: "pl12").frame(width: 84, height: 84).padding(.vertical, 10).padding(.leading, 14)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("THIS WEEK")).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link)
                    Text(w.cheers == 0 ? tr("Your week in the community") : w.cheers == 1 ? tr("1 cheer") : tr("{0} cheers", w.cheers))
                        .font(Typo.title).foregroundStyle(Brand.ink)
                    Text(comments + " · " + followers).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.trailing, 16)
            .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.blueBorder))
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func waiting(_ follows: [SocialAPI.ActivityItem]) -> some View {
        let requests = friends.pendingRequests
        if !requests.isEmpty || !follows.isEmpty {
            head(tr("WAITING FOR YOU"), Brand.link)
            card {
                ForEach(requests) { r in
                    HStack(spacing: 12) {
                        Avatar(name: r.name)
                        words(tr("{0} wants to train with you", r.name.split(separator: " ").first.map(String.init) ?? r.name), r.at, unread: false)
                        Button(tr("Accept")) { model.answerFriend(r.userId, accept: true) }
                            .font(Typo.label).buttonStyle(.borderedProminent).tint(Brand.blue)
                    }
                    .padding(.vertical, 10)
                    if r.id != requests.last?.id || !follows.isEmpty { Divider() }
                }
                ForEach(follows) { i in
                    row(i)
                    if i.id != follows.last?.id { Divider() }
                }
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ rows: [SocialAPI.ActivityItem]) -> some View {
        if !rows.isEmpty {
            head(title, Brand.muted)
            card {
                ForEach(rows) { i in
                    row(i)
                    if i.id != rows.last?.id { Divider() }
                }
            }
        }
    }

    private func head(_ t: String, _ c: Color) -> some View {
        Text(t).font(Typo.small.weight(.heavy)).tracking(0.8).foregroundStyle(c).padding(.top, 6)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0, content: content)
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }

    private func words(_ t: String, _ at: Int64, unread: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(Typo.bodyBold).foregroundStyle(Brand.ink).multilineTextAlignment(.leading)
            HStack(spacing: 6) {
                if unread { Circle().fill(Brand.blue).frame(width: 8, height: 8) }
                Text(ShortAgo.text(at)).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func open(_ i: SocialAPI.ActivityItem) {
        switch i.kind {
        case "badge": openChallenges(); return
        case "likes", "comment", "record", "post":
            if let id = i.postId { target = AppModel.OpenTarget(postId: id, username: nil, comments: i.kind == "comment"); return }
        default: break
        }
        guard let u = i.username else { return }
        if let openUser { openUser(u) } else { user = u }
    }

    @ViewBuilder private func lead(_ i: SocialAPI.ActivityItem) -> some View {
        if i.kind == "likes", !i.names.isEmpty {
            HStack(spacing: -14) {
                ForEach(Array(i.names.prefix(3).enumerated()), id: \.offset) { k, n in
                    Avatar(name: n, size: 40, username: k < i.users.count ? i.users[k] : nil).overlay(Circle().stroke(Brand.card, lineWidth: 2))
                }
            }
        } else if ["badge", "record"].contains(i.kind) {
            IconTile(icon: "trophy.fill", size: 40)
        } else {
            Avatar(name: i.displayName ?? i.username ?? "?", size: 40, username: i.username)
        }
    }

    private func row(_ i: SocialAPI.ActivityItem) -> some View {
        HStack(spacing: 12) {
            Button { open(i) } label: {
                HStack(spacing: 12) { lead(i); words(CommunityCheck.line(i), i.at, unread: i.at > seenAtOpen) }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            end(i)
        }
        .padding(.vertical, 10).frame(minHeight: 64)
    }

    @ViewBuilder private func end(_ i: SocialAPI.ActivityItem) -> some View {
        if i.kind == "follow", !i.following, let u = i.username {
            let on = followed.contains(u)
            Button(on ? tr("Following") : tr("Follow back")) {
                Task { if case .ok = await SocialAPI.follow(u, !on) { if on { followed.remove(u) } else { followed.insert(u) } } }
            }
            .font(Typo.label).buttonStyle(.bordered).tint(Brand.link)
        } else if i.kind == "comment" {
            Button(tr("Reply")) { open(i) }.font(Typo.label).buttonStyle(.bordered).tint(Brand.link)
        } else if i.kind == "record", let pid = i.postId {
            KudosButton(postId: pid)
        } else if !i.muscles.isEmpty {
            ActivityThumb(muscles: i.muscles)
        }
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
                    Avatar(name: i.displayName ?? i.names.first ?? i.username ?? "I", size: 40, username: i.username)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.displayName ?? i.names.first ?? tr("Ironcue")).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                        Text(CommunityCheck.line(i)).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if !i.muscles.isEmpty { ActivityThumb(muscles: i.muscles) }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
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
                ProfileCover(username: u)
            } else if let p = post {
                PostDetailView(post: p, onUser: { model.openTarget = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { model.openTarget = AppModel.OpenTarget(postId: nil, username: p.username) } }, startComments: target.comments)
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
            .sheet(item: Binding(get: { model.openTarget.flatMap { $0.postId != nil ? $0 : nil } }, set: { if $0 == nil, model.openTarget?.postId != nil { model.openTarget = nil } })) { t in OpenedTargetSheet(target: t) }
            // Someone's profile is a page of its own.
            .fullScreenCover(item: Binding(get: { model.openTarget.flatMap { $0.postId == nil ? $0 : nil } }, set: { if $0 == nil, model.openTarget?.postId == nil { model.openTarget = nil } })) { t in OpenedTargetSheet(target: t) }
    }
}

private struct InboxUser: Identifiable { let id: String }
