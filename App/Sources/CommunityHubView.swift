import SwiftUI
import RepWiseCore

// Community on one page: what your friends are doing this week. Cards show only when they have something in them;
// a brand-new user gets three simple first steps. Same as Android CommunityHubUi.kt.

private let gold = Color(hex: 0xF5B83D)
private let goldBg = Color(hex: 0x2A2312)
private let live = Color(hex: 0x4ADE80)

struct CommunityHub: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    let openUser: (String) -> Void
    let search: () -> Void
    let invite: () -> Void
    let open: (CommunitySection) -> Void
    let goToWorkout: () -> Void
    @State private var following: Int?

    var body: some View {
        let crew = partner.crew.flatMap { $0.members.count > 1 ? $0 : nil }
        let now = friends.trainingNow
        let duels = model.duels?.list ?? []
        let highlights = Array(model.activity.filter { $0.kind == "record" && $0.postId != nil }.prefix(3))
        let newUser = following == 0 && crew == nil && now.isEmpty && duels.isEmpty && friends.friends.isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(newUser ? tr("Train with friends. Everything here is optional.") : tr("What your friends are doing this week"))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                FriendRequestBanner()
                if newUser {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("It's quiet here")).font(Typo.title).foregroundStyle(.white)
                        Text(tr("Add a friend and this page fills up: who's training now, your crew's goal, duels and records.")).font(Typo.body).foregroundStyle(Color(hex: 0xDCE6FF))
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [Color(hex: 0x2563EB), Color(hex: 0x1E3A8A)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
                    step(1, tr("Find a friend"), tr("Search by name or username"), tr("Find"), primary: true, search)
                    step(2, tr("Invite someone"), tr("You both get Pro days"), tr("Invite"), primary: false, invite)
                    step(3, tr("Start a crew"), tr("A few friends, one weekly goal"), tr("Start"), primary: false) { open(.crew) }
                    Text(tr("Your profile is private until you choose to share. You can change this in You → Privacy and safety."))
                        .font(Typo.small).foregroundStyle(Brand.muted).padding(.horizontal, 8)
                } else {
                    if !now.isEmpty {
                        card {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    label(tr("Training now"), dot: live)
                                    Text(tr("Start a workout and they'll see you joined")).font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                Spacer()
                                ForEach(now.prefix(3)) { f in
                                    VStack(spacing: 2) {
                                        Avatar(name: f.name, size: 44).overlay(alignment: .bottomTrailing) { Circle().fill(live).frame(width: 12, height: 12) }
                                        Text(f.name.split(separator: " ").first.map(String.init) ?? f.name).font(Typo.caps).lineLimit(1)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                            if model.active == nil { Button(tr("Start yours"), action: goToWorkout).font(Typo.label) }
                        }
                    }
                    if let c = crew {
                        let p = CrewGoals.compute(partner.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) }, members: c.members.map(\.id),
                                                  weeklyGoal: c.weeklyGoal, now: Int64(Date().timeIntervalSince1970 * 1000), since: c.createdAt)
                        let left = p.weeklyGoal - p.total
                        Button { open(.crew) } label: {
                            card {
                                HStack { label(tr("Your crew")); Spacer(); Text(tr("Open")).font(Typo.label).foregroundStyle(Brand.blue) }
                                HStack(alignment: .lastTextBaseline, spacing: 6) {
                                    Text("\(p.total)").font(Typo.number(30)).foregroundStyle(Brand.ink)
                                    Text(tr("of {0} workouts this week", p.weeklyGoal)).font(Typo.body).foregroundStyle(Brand.muted)
                                }
                                ProgressView(value: min(1, Double(p.total) / Double(max(p.weeklyGoal, 1))))
                                Text(left <= 0 ? tr("Goal reached this week. Nice work, crew.") : left == 1 ? tr("1 more and the crew hits the goal") : tr("{0} more and the crew hits the goal", left))
                                    .font(Typo.small).foregroundStyle(left <= 0 ? Brand.up : Brand.muted)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if !duels.isEmpty { DuelsCard(openUser: openUser) }
                    if !highlights.isEmpty {
                        card {
                            label(tr("Highlights"), dot: gold)
                            ForEach(highlights) { h in HighlightRow(item: h, openUser: openUser) }
                        }
                    }
                    if now.isEmpty && crew == nil && duels.isEmpty && highlights.isEmpty {
                        card {
                            Text(tr("Nothing new this week yet")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Text(tr("Records, duels and friends who are training show up here.")).font(Typo.small).foregroundStyle(Brand.muted)
                            HStack(spacing: 16) {
                                Button(tr("Start a crew")) { open(.crew) }
                                Button(tr("Find friends"), action: search)
                            }
                            .font(Typo.label)
                        }
                    }
                }
                HStack(spacing: 8) {
                    more(tr("All posts"), tr("Everyone you follow")) { open(.feed) }
                    more(tr("Boards"), tr("Who trains most")) { open(.boards) }
                    more(tr("Challenges"), tr("Monthly goals")) { open(.challenges) }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .task(id: model.socialProfile?.username) {
            await friends.refresh()
            await model.loadDuels()
            await model.loadActivity()
            if let u = model.socialProfile?.username, case .ok(let page) = await SocialAPI.user(u) { following = page.following }
        }
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }

    private func label(_ text: String, dot: Color? = nil) -> some View {
        HStack(spacing: 8) {
            if let dot { Circle().fill(dot).frame(width: 10, height: 10) }
            Text(text).font(Typo.headline).foregroundStyle(Brand.ink)
        }
    }

    private func step(_ n: Int, _ title: String, _ sub: String, _ button: String, primary: Bool, _ action: @escaping () -> Void) -> some View {
        card {
            HStack(spacing: 12) {
                Text("\(n)").font(Typo.bodyBold).foregroundStyle(Brand.blueInk).frame(width: 30, height: 30).background(Brand.blueSoft, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                if primary { Button(button, action: action).buttonStyle(.borderedProminent) } else { Button(button, action: action).buttonStyle(.bordered) }
            }
        }
    }

    private func more(_ title: String, _ sub: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                Text(sub).font(Typo.caps).foregroundStyle(Brand.muted).lineLimit(2)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }
}

private struct HighlightRow: View {
    let item: SocialAPI.ActivityItem
    let openUser: (String) -> Void
    @State private var sent = false

    var body: some View {
        let name = item.displayName ?? item.username ?? ""
        HStack(spacing: 12) {
            Button { if let u = item.username { openUser(u) } } label: { Avatar(name: name, size: 36) }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("{0} · new record", name)).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                if let t = item.title { Text(t).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1) }
            }
            Spacer()
            Button {
                sent = true
                if let pid = item.postId { Task { _ = await SocialAPI.react(pid, "fire", true) } }
            } label: {
                Text(sent ? tr("Sent") : tr("Kudos")).font(Typo.label.weight(.heavy)).foregroundStyle(gold)
                    .padding(.horizontal, 12).frame(minHeight: 36).background(goldBg, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain).disabled(sent)
        }
        .frame(minHeight: 52)
    }
}
