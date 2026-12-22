import SwiftUI
import RepWiseCore

// Community's top part (above the feed). Cards show only when they have something in them; a brand-new user gets three
// simple first steps. Same as Android CommunityHubUi.kt.


/// Community's top part, above the feed: requests, who's training now, your crew in one row, then Compete, Boards
/// and Train together. A brand-new user gets three simple first steps instead.
struct CommunityTop: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    let openUser: (String) -> Void
    let search: () -> Void
    let invite: () -> Void
    let open: (CommunitySection) -> Void
    let goToWorkout: () -> Void
    @State private var following: Int?
    @State private var together = false

    var body: some View {
        let crew = partner.crew.flatMap { $0.members.count > 1 ? $0 : nil }
        let now = friends.trainingNow
        let duels = (model.duels?.list ?? []).filter { $0.status != "done" }
        let newUser = following == 0 && crew == nil && now.isEmpty && duels.isEmpty && friends.friends.isEmpty
        VStack(alignment: .leading, spacing: 10) {
            FriendRequestBanner()
            if newUser {
                Text(tr("Train with friends. Everything here is optional.")).font(Typo.body).foregroundStyle(Brand.muted)
                step(1, tr("Find a friend"), tr("Search by name or username"), tr("Find"), primary: true, search)
                step(2, tr("Invite someone"), tr("You both get Pro days"), tr("Invite"), primary: false, invite)
                step(3, tr("Start a crew"), tr("A few friends, one weekly goal"), tr("Start"), primary: false) { open(.crew) }
            } else {
                if !now.isEmpty { TrainingNowStrip(onAdd: search, goToWorkout: goToWorkout) }
                if crew != nil {
                    CrewCard(open: { open(.crew) }, together: { together = true })
                } else {
                    Button { open(.crew) } label: {
                        HStack {
                            Text(tr("Start a crew")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Text(tr("A few friends, one weekly goal")).font(Typo.small).foregroundStyle(Brand.muted)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
                        }
                        .padding(14)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                chip("⚔️", tr("Compete"), duels.isEmpty ? nil : "\(duels.count)") { open(.compete) }
                chip("🏆", tr("Boards"), nil) { open(.boards) }
                chip("🤝", tr("Train together"), nil) { together = true }
            }
        }
        .padding(.top, 4)
        .task(id: model.socialProfile?.username) {
            await friends.refresh()
            await model.loadDuels()
            if let u = model.socialProfile?.username, case .ok(let page) = await SocialAPI.user(u) { following = page.following }
        }
        .sheet(isPresented: $together) { TrainTogetherSheet(onStarted: goToWorkout) }
    }

    private func chip(_ emoji: String, _ title: String, _ badge: String?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(emoji).accessibilityHidden(true)
                Text(title).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.8)
                if let badge { Text(badge).font(Typo.caps).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 2).background(Brand.blue, in: Capsule()) }
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 44)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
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
}

/// Your crew, big: the shared bar, everyone's workouts this week, and Train together.
private struct CrewCard: View {
    @Environment(PartnerModel.self) private var pm
    let open: () -> Void, together: () -> Void

    var body: some View {
        if let crew = pm.crew {
            let p = CrewGoals.compute(pm.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) },
                                      members: crew.members.map(\.id), weeklyGoal: crew.weeklyGoal, now: Int64(Date().timeIntervalSince1970 * 1000), since: crew.createdAt)
            RedCard(hot: true) {
                Button(action: open) {
                    VStack(spacing: 12) {
                        HStack {
                            Text(tr("YOUR CREW")).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link)
                            Spacer()
                            Text(tr("{0} of {1} together this week", p.total, p.weeklyGoal)).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        BarbellPicture(name: "crew").frame(maxWidth: .infinity).frame(height: 150)
                        HStack(alignment: .top) {
                            ForEach(crew.members.sorted { (p.perMember[$0.id] ?? 0) > (p.perMember[$1.id] ?? 0) }.prefix(4), id: \.id) { m in
                                let n = p.perMember[m.id] ?? 0
                                VStack(spacing: 3) {
                                    Avatar(name: m.name, size: 48)
                                    Text(m.id == pm.myId ? tr("You") : m.name.split(separator: " ").first.map(String.init) ?? m.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                                    Text(n == 1 ? tr("1 workout") : tr("{0} workouts", n)).font(Typo.small).foregroundStyle(n > 0 ? Brand.up : Brand.muted).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                PrimaryButton(title: tr("Train together"), action: together)
            }
        }
    }
}
