import SwiftUI
import RepWiseCore

// Community's main page and the pages behind it, as approved on Dec 21. Same as Android CommunityPages.kt.

/// Milliseconds now.
func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

/// The other person's colour in duels and comparisons.
let themColor = Color(hex: 0x7C4DBC)

/// Someone in a list: photo, name, a line, and something at the end.
struct PersonLine<End: View>: View {
    let name: String, sub: String?, username: String?, person: String
    let size: CGFloat
    let action: (() -> Void)?
    @ViewBuilder let end: () -> End
    init(_ name: String, _ sub: String? = nil, username: String? = nil, person: String? = nil, size: CGFloat = 44, action: (() -> Void)? = nil, @ViewBuilder end: @escaping () -> End = { EmptyView() }) {
        self.name = name; self.sub = sub; self.username = username; self.person = person ?? name; self.size = size; self.action = action; self.end = end
    }
    private var who: some View {
        HStack(spacing: 12) {
            Avatar(name: person, size: size, username: username)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(2)
                if let sub, !sub.isEmpty { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
    var body: some View {
        HStack(spacing: 12) {
            if let action { Button(action: action) { who }.buttonStyle(.plain) } else { who }
            end()
        }
        .padding(.vertical, 8).frame(minHeight: 60)
    }
}

/// A big title in the middle with a line under it.
struct MiddleTitle: View {
    let title: String, sub: String?
    init(_ title: String, _ sub: String? = nil) { self.title = title; self.sub = sub }
    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(Typo.jakarta(28, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink).multilineTextAlignment(.center)
            if let sub, !sub.isEmpty { Small(sub, center: true) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// How the crew is doing this week.
@MainActor func crewWeek(_ pm: PartnerModel, _ crew: IroncueAPI.Crew) -> CrewProgress {
    CrewGoals.compute(pm.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) }, members: crew.members.map(\.id), weeklyGoal: crew.weeklyGoal, now: nowMillis(), since: crew.createdAt)
}

/// Each person's part of the crew plate, 0 to 1: their own weekly target when they show it, else an equal share of the goal.
func crewParts(_ crew: IroncueAPI.Crew, _ myId: String?, _ done: [String: Int]) -> [Double] {
    let share = max(1, Int((Double(crew.weeklyGoal) / Double(max(crew.members.count, 1))).rounded(.up)))
    return crewOrder(crew, myId).map { m in min(1, Double(done[m.id] ?? 0) / Double(max(1, m.target ?? share))) }
}
/// The crew's last finished weeks, oldest first, as parts of a plate (only weeks someone trained).
@MainActor func crewPastWeeks(_ pm: PartnerModel, _ crew: IroncueAPI.Crew) -> [(ago: Int, parts: [Double])] {
    let list = pm.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) }
    return (1...4).reversed().compactMap { w in
        let p = CrewGoals.compute(list, members: crew.members.map(\.id), weeklyGoal: crew.weeklyGoal, now: nowMillis() - Int64(w) * 604_800_000, since: crew.createdAt)
        let parts = crewParts(crew, pm.myId, p.perMember)
        return parts.contains { $0 > 0 } ? (w, parts) : nil
    }
}

// MARK: - Community's top part

/// Community's top part, above the feed: requests, your crew's bar (or "Your plate is on. Who's next?"), who's training
/// now, something worth a cheer, then Compete, Boards and Train together.
struct CommunityTop: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    let openUser: (String) -> Void
    let search: () -> Void
    let invite: () -> Void
    let open: (CommunitySection) -> Void
    let goToWorkout: () -> Void
    @State private var together = false

    var body: some View {
        let crew = partner.crew.flatMap { $0.members.count > 1 ? $0 : nil }
        let duels = (model.duels?.list ?? []).filter { $0.status != "done" }
        VStack(alignment: .leading, spacing: 12) {
            FriendRequestBanner()
            if let crew { CrewCard(crew: crew, open: { open(.crew) }, together: { together = true }) } else { StartCrewCard(invite: invite, crew: { open(.crew) }) }
            TrainingNowStrip(onAdd: search, goToWorkout: goToWorkout)
            if crew == nil { MonthCard { open(.challenges) } }
            WorthACheer(openUser: openUser)
            HStack(alignment: .top, spacing: 10) {
                tile("trophy.fill", tr("Compete"), duels.count) { open(.compete) }
                tile("list.number", tr("Boards"), 0) { open(.boards) }
                tile("person.2.fill", tr("Train together"), 0) { together = true }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
        .task(id: model.socialProfile?.username) { await friends.refresh(); await model.loadDuels() }
        .sheet(isPresented: $together) { TrainTogetherSheet(onStarted: goToWorkout) }
    }

    /// An icon over its name, and a count when something's waiting.
    private func tile(_ icon: String, _ title: String, _ count: Int, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                IconTile(icon: icon).overlay(alignment: .topTrailing) {
                    if count > 0 { Text("\(count)").font(Typo.caps).foregroundStyle(.white).padding(.horizontal, 7).frame(minHeight: 20).background(Brand.blue, in: Capsule()).offset(x: 8, y: -6) }
                }
                Text(title).font(Typo.label.weight(.bold)).foregroundStyle(Brand.ink).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 6).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 96, maxHeight: .infinity)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }
}

/// No crew yet: a bar with your plate on it, waiting for a friend's.
private struct StartCrewCard: View {
    @Environment(AppModel.self) private var model
    let invite: () -> Void, crew: () -> Void
    var body: some View {
        RedCard {
            Caption(tr("Start a crew"), Brand.link)
            HalvesView().frame(maxWidth: .infinity).frame(height: 210)
            Text(tr("You have half a plate")).font(Typo.title).foregroundStyle(Brand.ink)
            Small(tr("Invite a friend and they bring the other half."))
            BigButton(tr("Invite a friend"), action: crew)
            Button(tr("You both get Pro days"), action: invite).font(Typo.label).foregroundStyle(Brand.link).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
        }
    }
}

/// This month's challenge: something to join on your own.
private struct MonthCard: View {
    @Environment(AppModel.self) private var model
    let open: () -> Void
    var body: some View {
        let list = model.communityChallenges?.list ?? []
        if let c = list.first(where: { $0.kind == "workouts" }) ?? list.first {
            Button(action: open) {
                RedCard {
                    HStack(spacing: 14) {
                        IconTile(icon: "trophy.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("{0} challenge", I18n.lang == "en" ? monthLabel(Date()) : monthLabel(Date()).lowercased())).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Small(c.joined ? tr("You're in") : tr("You can join on your own"))
                        }
                        Spacer(minLength: 0)
                        if c.joined { Arrow() } else { SmallButton(tr("Join"), action: open) }
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// Your crew, big: the shared bar, how far everyone is this week, and Train together.
private struct CrewCard: View {
    @Environment(PartnerModel.self) private var pm
    let crew: IroncueAPI.Crew
    let open: () -> Void, together: () -> Void
    var body: some View {
        let p = crewWeek(pm, crew)
        RedCard(hot: true) {
            Button(action: open) {
                VStack(spacing: 12) {
                    HStack { Caption(tr("Your crew"), Brand.link); Spacer(); Small(tr("{0} of {1} workouts together", p.total, p.weeklyGoal)) }
                    CrewPlateView(parts: crewParts(crew, pm.myId, p.perMember)).frame(maxWidth: .infinity).frame(height: 190)
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(Array(crewOrder(crew, pm.myId).prefix(4).enumerated()), id: \.element.id) { i, m in CrewPerson(m: m, me: m.id == pm.myId, color: crewColor(i), done: p.perMember[m.id] ?? 0) }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            BigButton(tr("Train together"), action: together)
        }
    }
}

/// A crew member under the bar: "Done" or "3 to go" when they chose to show it, else their workouts this week.
struct CrewPerson: View {
    let m: IroncueAPI.Member, me: Bool, color: Color, done: Int
    var body: some View {
        let left: Int? = m.target.map { $0 - done }
        let line: String = left.map { $0 <= 0 ? tr("Done") : tr("{0} to go", $0) } ?? (done == 1 ? tr("1 workout") : tr("{0} workouts", done))
        VStack(spacing: 3) {
            CrewAvatar(name: m.name, color: color, size: 48)
            Text(me ? tr("You") : firstName(m.name)).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
            Text(line).font(Typo.small).foregroundStyle((left ?? 1) <= 0 ? Brand.up : Brand.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A friend's record or first workout back, with one-tap emoji. Only people you follow or your crew.
private struct WorthACheer: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var pm
    @Environment(FriendsModel.self) private var friends
    let openUser: (String) -> Void
    @State private var sent: [String: String] = [:]

    var body: some View {
        let backIds = Set((pm.crew?.members ?? []).filter { $0.back && $0.id != pm.myId }.map(\.id))
        let back = Set(friends.friends.filter { backIds.contains($0.id) }.compactMap(\.username))
        let items = fresh(back)
        if !items.isEmpty {
            RedCard {
                Caption(tr("Worth a cheer"))
                ForEach(items) { h in
                    let name = h.displayName ?? h.username ?? ""
                    let isBack = back.contains(h.username ?? "")
                    PersonLine(isBack ? tr("{0} is back after a break", name) : tr("{0} set a record", name), isBack ? tr("Say welcome back") : h.title, username: h.username, person: name, action: { if let u = h.username { openUser(u) } })
                    HStack(spacing: 8) { ForEach(["strong": "💪", "fire": "🔥", "clap": "👏"].sorted { $0.key > $1.key }, id: \.key) { k, e in emoji(h.postId ?? "", k, e) } }
                }
            }
        }
    }

    private func fresh(_ back: Set<String>) -> [SocialAPI.ActivityItem] {
        let since = nowMillis() - 48 * 3_600_000
        var seen = Set<String>()
        let ok = model.activity.filter { i in
            guard i.at > since, i.postId != nil, let u = i.username else { return false }
            return i.kind == "record" || (i.kind == "post" && back.contains(u))
        }
        let one = ok.filter { seen.insert($0.username ?? "").inserted }
        return Array((one.filter { back.contains($0.username ?? "") } + one.filter { !back.contains($0.username ?? "") }).prefix(2))
    }

    private func emoji(_ id: String, _ key: String, _ e: String) -> some View {
        let on = sent[id] == key
        return Button {
            guard sent[id] == nil else { return }
            sent[id] = key
            Task { if case .failed = await SocialAPI.react(id, key, true) { sent[id] = nil } }
        } label: {
            Text(e).font(.system(size: 18)).frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Brand.blueSoft : Brand.chip, in: Capsule()).overlay(Capsule().stroke(on ? Brand.blueBorder : Brand.line))
        }
        .buttonStyle(.plain).accessibilityLabel(tr("Send {0}", e)).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Training now, friends, requests

/// Friends training right now: a card each, with Join. Nothing when nobody is.
struct TrainingNowStrip: View {
    @Environment(FriendsModel.self) private var friends
    var onAdd: () -> Void
    var goToWorkout: () -> Void
    @State private var joining: IroncueAPI.LiveSession?
    var body: some View {
        VStack(spacing: 12) {
            ForEach(friends.trainingNow.prefix(3)) { f in if let live = f.live { RedCard { FriendLiveLine(f: f, live: live) { joining = live.session } } } }
        }
        .task { await friends.refresh() }
        .sheet(item: $joining) { s in JoinFriendSheet(session: s, onJoined: goToWorkout) }
    }
}

private struct FriendLiveLine: View {
    @Environment(FriendsModel.self) private var friends
    let f: IroncueAPI.Friend, live: IroncueAPI.FriendLive
    let join: () -> Void
    var body: some View {
        let st = friends.asked[live.session.id] ?? live.status
        HStack(spacing: 12) {
            Avatar(name: f.name, size: 48, username: f.username).overlay(alignment: .bottomTrailing) { LiveDot(size: 12) }
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("{0} is training", f.name)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                Small(st == "quiet" ? tr("Not taking anyone right now") : st == "pending" ? tr("Waiting for {0} to accept…", f.name) : live.invited ? tr("Invited you") : liveLine(live.session))
            }
            Spacer(minLength: 0)
            if st == nil { SmallButton(tr("Join"), action: join) }
            else if st == "pending" || st == "quiet" { SmallButton(tr("Cancel"), quiet: true) { friends.cancelAsk(live.session.id) } }
        }
    }
}

/// Friends: who's training, who sees you, alerts, and your friends (star = close friend; press and hold to block or report).
struct FriendsView: View {
    @Environment(FriendsModel.self) private var friends
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var goToWorkout: () -> Void = {}
    var findPeople: () -> Void = {}
    @State private var joining: IroncueAPI.LiveSession?
    @State private var reporting: String?

    /// Opened from a notification: offer that session once it is in the list.
    private func offerOpenSession(_ list: [IroncueAPI.Friend]) {
        guard joining == nil, let id = friends.openSession, let s = list.compactMap({ $0.live?.session }).first(where: { $0.id == id }) else { return }
        friends.openSession = nil
        joining = s
    }

    var body: some View {
        FullPage(tr("Training with friends")) {
            if let m = friends.message { Small(m, Brand.down) }
            FriendRequestBanner()
            if !friends.trainingNow.isEmpty {
                Caption(tr("Training now"))
                ForEach(friends.trainingNow) { f in if let live = f.live { RedCard { FriendLiveLine(f: f, live: live) { joining = live.session } } } }
            }
            Caption(tr("Show me training to"))
            Segments(options: ["all", "close", "nobody"].map { ($0, visibilityLabel($0)) }, selected: friends.settings.visibility) { friends.setVisibility($0) }
            Small(tr("They see that you're training and your exercises. Never where you are."))
            Rows([
                SwitchLine("bell.fill", tr("Friend alerts"), tr("When they start or ask to join. Never at night."), on: friends.settings.notify) { on in
                    if on { Task { _ = await Push.askAndRegister(); friends.setNotify(true) } } else { friends.setNotify(false) }
                }.any(),
                SwitchLine("star.fill", tr("Close friends join without asking"), tr("Fewer pop-ups during your sets"), on: friends.settings.closeAuto) { friends.setCloseAuto($0) }.any(),
                model.active != nil && friends.settings.visibility != "nobody" ? SwitchLine("lock.fill", tr("Go invisible for this workout"), tr("Friends won't see this one."), on: friends.invisible) { friends.setInvisible($0) }.any() : nil,
            ])
            Caption(friends.friends.isEmpty ? tr("Your friends") : tr("Your friends · {0}", friends.friends.count))
            if friends.loaded && friends.friends.isEmpty {
                EmptyBox(tr("No friends yet"), tr("Follow people in Community. When they follow you back, they show up here. Your crew is here too."))
                BigButton(tr("Find people")) { dismiss(); findPeople() }
            }
            if !friends.friends.isEmpty { Rows(friends.friends.map { row($0).any() }) }
            Small(tr("Friends are people you follow who follow you back, and your crew. Press and hold a name to block or report."))
        }
        .task { await friends.refresh() }
        .onChange(of: friends.friends) { _, list in offerOpenSession(list) }
        .onAppear { offerOpenSession(friends.friends) }
        .sheet(item: $joining) { s in JoinFriendSheet(session: s, onJoined: { goToWorkout() }) }
        .sheet(isPresented: Binding(get: { friends.showRequests }, set: { friends.showRequests = $0 })) { RequestsView() }
        .sheet(isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } })) {
            if let u = reporting { ReportSheet { reason in Task { _ = await SocialAPI.report(postId: nil, username: u, reason: reason) } } }
        }
    }

    private func row(_ f: IroncueAPI.Friend) -> some View {
        let sub = [f.close ? tr("Close friend") : nil, f.crew ? tr("Crew") : f.username.map { "@\($0)" }].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 12) {
            Avatar(name: f.name, size: 44, username: f.username).overlay(alignment: .bottomTrailing) { if f.live != nil { LiveDot(size: 11) } }
            VStack(alignment: .leading, spacing: 2) { Text(f.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1); if !sub.isEmpty { Small(sub) } }
            Spacer(minLength: 0)
            Button { friends.setClose(f.id, !f.close) } label: { Image(systemName: f.close ? "star.fill" : "star").foregroundStyle(f.close ? Brand.gold : Brand.muted).frame(width: 44, height: 44) }
                .buttonStyle(.plain)
                .accessibilityLabel(f.close ? tr("Remove {0} from close friends", f.name) : tr("Make {0} a close friend", f.name))
        }
        .padding(.vertical, 6).frame(minHeight: 60).contentShape(Rectangle())
        .contextMenu {
            if let u = f.username {
                Button(tr("Report")) { reporting = u }
                Button(tr("Block"), role: .destructive) { Task { _ = await SocialAPI.block(u, true); await friends.refresh() } }
            }
        }
    }
}

/// Requests to join: waiting ones (Accept / No) and the ones you said no to in this workout (Let in).
struct RequestsView: View {
    @Environment(FriendsModel.self) private var friends
    @Environment(AppModel.self) private var model
    var body: some View {
        FullPage(tr("Requests")) {
            if let m = friends.message { Small(m, Brand.down) }
            if friends.mine == nil { EmptyBox(tr("No requests right now"), tr("When you train and friends can see you, their requests to join show up here.")) }
            else if friends.pendingRequests.isEmpty && friends.declinedRequests.isEmpty { EmptyBox(tr("No requests yet"), tr("Friends who see you training can ask to join. You'll get them here.")) }
            if !friends.pendingRequests.isEmpty { Caption(tr("Waiting for you")) }
            ForEach(friends.pendingRequests) { r in
                RedCard(hot: true) {
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        PersonLine(tr("{0} wants to train with you", r.name), r.quiet ? tr("Arrived quietly: you said no to them a few times lately") : askedAgo(r.at), person: r.name, size: 48)
                    }
                    HStack(spacing: 10) {
                        BigButton(tr("Accept")) { model.answerFriend(r.userId, accept: true) }
                        NoMenu(name: r.name) { never in model.answerFriend(r.userId, accept: false, never: never) }.frame(maxWidth: .infinity)
                    }
                }
            }
            if !friends.declinedRequests.isEmpty {
                Caption(tr("You said no"))
                Rows(friends.declinedRequests.map { r in PersonLine(r.name, tr("This workout only")) { SmallButton(tr("Let in"), quiet: true) { model.answerFriend(r.userId, accept: true) } }.any() })
                NoteBox("clock", tr("Mistake?"), tr("You can still let them in until this workout ends."))
            }
            UndoNoBar()
        }
        .task {
            while !Task.isCancelled { await friends.refresh(); try? await Task.sleep(for: .seconds(30)) }
        }
    }
}

// MARK: - Join a friend, train together

/// Join someone training now: which workout you do. Their workout (from where they are, or the beginning), your plan
/// for today, a routine or an empty workout. With a workout open: replace it (nothing logged yet), keep it, or add
/// their exercises after yours. Friends get a request and say yes or no; your crew (or an invite) lets you straight in.
struct JoinFriendSheet: View {
    let session: IroncueAPI.LiveSession
    var crew = false
    var onJoined: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    @Environment(\.dismiss) private var dismiss
    private enum Pick: Hashable { case theirs, plan, routine, empty, keep, append }
    @State private var pick: Pick?
    @State private var fromStart = false
    @State private var count = true
    @State private var routineId: Int64?

    private var name: String { session.hostName.isEmpty ? tr("your friend") : session.hostName }
    private var logged: Int { model.active?.blocks.reduce(0) { $0 + $1.sets.filter(\.completed).count } ?? 0 }
    private var picks: [Pick] {
        let none = session.plan.isEmpty
        if model.active == nil { return (none ? [] : [.theirs]) + [.plan] + (model.routines.isEmpty ? [] : [.routine]) + [.empty] }
        if logged == 0 { return none ? [.keep] : [.theirs, .keep] }
        return none ? [.keep] : [.append, .keep]
    }

    var body: some View {
        let check = model.joinCheck(session)
        let at = session.plan.isEmpty ? 0 : min(max(check.hostIndex, 0), session.plan.count - 1)
        let chosen = pick.flatMap { picks.contains($0) ? $0 : nil } ?? picks[0]
        FullPage(tr("Join {0}", name)) {
            RedCard {
                HStack(spacing: 14) {
                    Avatar(name: name, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("{0} is training", name)).font(Typo.title).foregroundStyle(Brand.ink)
                        Small([session.title.isEmpty ? nil : session.title, session.plan.isEmpty ? nil : tr("exercise {0} of {1}", at + 1, session.plan.count)].compactMap { $0 }.joined(separator: " · "))
                    }
                }
                if !session.plan.isEmpty { Meter(part: Double(at + 1) / Double(session.plan.count)) }
            }
            if model.active != nil && logged > 0 { Small(tr("You've already started {0}: {1} sets logged. They're never deleted.", model.active?.title ?? "", logged)) }
            Caption(tr("Which workout?"))
            ForEach(picks, id: \.self) { p in
                option(p, chosen == p)
                if chosen == p && p == .theirs && at > 0 { Segments(options: [(false, tr("Start where they are")), (true, tr("From the beginning"))], selected: fromStart) { fromStart = $0 } }
                if chosen == p && p == .routine { Chips(options: model.routines.map { ($0.id, $0.name) }, selected: { $0 == (routineId ?? model.routines.first?.id) }) { routineId = $0 } }
            }
            if chosen == .theirs {
                if let day = check.programDay {
                    HStack {
                        Small(count ? tr("Counts as your {0} day", day) : tr("Doesn't count as a program day"))
                        Spacer()
                        Button(tr("Change")) { count.toggle() }.font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).frame(minHeight: 44)
                    }
                }
                if !check.recovery.isEmpty { Small(tr("You trained {0} yesterday. Go lighter.", check.recovery.map { $0.label.lowercased() }.joined(separator: tr(" and "))), Brand.behind) }
            }
            if !crew && friends.friends.first(where: { $0.id == session.hostId })?.live?.invited != true { Small(tr("{0} gets a request and says yes or no.", name)) }
        } bottom: {
            BigButton(buttonTitle(chosen)) { join(chosen, check: check) }
        }
    }

    private func choice(_ p: Pick) -> AppModel.JoinChoice {
        switch p {
        case .theirs: return .theirs(fromStart: fromStart)
        case .plan: return .plan
        case .routine: return (routineId ?? model.routines.first?.id).map { .routine($0) } ?? .plan
        case .empty: return .empty
        case .keep: return .keep
        case .append: return .append
        }
    }

    private func join(_ p: Pick, check: AppModel.JoinCheck) {
        let c = choice(p)
        if crew { model.joinTrainTogether(session, choice: c, then: onJoined) }
        else { model.askToJoinFriend(session, choice: c, countAsProgram: p == .theirs && count && check.programDay != nil, then: onJoined) }
        dismiss()
    }

    private func buttonTitle(_ p: Pick) -> String {
        switch p {
        case .theirs: return tr("Join with {0}'s workout", name)
        case .plan: return tr("Join with your plan")
        case .routine: return tr("Join with this routine")
        case .empty: return tr("Join with an empty workout")
        case .keep: return tr("Join with {0}", model.active?.title ?? tr("your workout"))
        case .append: return tr("Join and add their exercises")
        }
    }

    private func option(_ p: Pick, _ on: Bool) -> some View {
        let open = model.active
        let (icon, title, sub): (String, String, String) = {
            switch p {
            case .theirs:
                return ("person.2.fill", tr("{0}'s workout", name) + (session.title.isEmpty ? "" : " · " + session.title),
                        open != nil ? tr("Replaces {0}. You haven't logged anything yet.", open?.title ?? "") : tr("Their exercises, your own weights. An extra session: your program waits."))
            case .plan:
                return ("dumbbell.fill", tr("Your plan for today") + (model.plan.map { " · " + $0.title } ?? ""),
                        [model.programView.flatMap { $0.locked ? nil : $0.program.name }, tr("you'll see each other's sets")].compactMap { $0 }.joined(separator: " · "))
            case .routine: return ("list.bullet", tr("One of your routines"), model.routines.prefix(3).map(\.name).joined(separator: ", "))
            case .empty: return ("plus", tr("Empty workout"), tr("Add exercises as you go"))
            case .keep: return ("dumbbell.fill", tr("Keep {0}", open?.title ?? tr("your workout")), tr("The workout you have open. You'll see each other's sets."))
            case .append: return ("plus", tr("Add their exercises after yours"), tr("Your sets stay. Their exercises come next."))
            }
        }()
        return ChoiceCard(icon: icon, title: title, sub: sub, selected: on) { pick = p }
    }
}

/// Train together: what you're training (when nothing is open yet), then who's invited: your crew and people you
/// both follow. Invited people join without asking and can do your workout or their own.
struct TrainTogetherSheet: View {
    var preselect: Set<String> = []
    var onStarted: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    @Environment(\.dismiss) private var dismiss
    private enum Pick: Hashable { case plan, routine, empty }
    @State private var pick: Pick = .plan
    @State private var routineId: Int64?
    @State private var chosen: Set<String> = []

    var body: some View {
        let open = model.active
        FullPage(tr("Train together")) {
            Small(open == nil ? tr("Each of you uses your own weights and sees the other's sets live.") : tr("Invite people to join this workout live. Each of you uses your own weights."))
            if open == nil {
                Caption(tr("1 · WHAT ARE YOU TRAINING?"))
                ChoiceCard(icon: "dumbbell.fill", title: tr("Today's plan"), sub: model.plan.map { $0.title + " · " + tr("{0} exercises", $0.items.count) } ?? "", selected: pick == .plan) { pick = .plan }
                if !model.routines.isEmpty {
                    ChoiceCard(icon: "list.bullet", title: tr("A routine"), sub: tr("Pick one of your {0} routines", model.routines.count), selected: pick == .routine) { pick = .routine }
                    if pick == .routine { Chips(options: model.routines.map { ($0.id, $0.name) }, selected: { $0 == (routineId ?? model.routines.first?.id) }) { routineId = $0 } }
                }
                ChoiceCard(icon: "plus", title: tr("Empty workout"), sub: tr("Add exercises as you go"), selected: pick == .empty) { pick = .empty }
            }
            Caption(open == nil ? tr("2 · WHO'S INVITED?") : tr("WHO'S INVITED?"))
            if friends.loaded && friends.friends.isEmpty { Small(tr("Nobody to invite yet. Your crew and people you both follow show up here.")) }
            if !friends.friends.isEmpty { Rows((friends.friends.filter(\.crew) + friends.friends.filter { !$0.crew }).map { person($0).any() }) }
            Small(tr("They can do your workout or their own. Up to 5 people."))
            if let m = friends.message { Small(m, Brand.down) }
        } bottom: {
            BigButton(buttonTitle, enabled: open == nil || !chosen.isEmpty) {
                let start: AppModel.StartChoice = pick == .plan ? .plan : pick == .empty ? .empty : (routineId ?? model.routines.first?.id).map { .routine($0) } ?? .plan
                model.inviteToTrain(Array(chosen), start: start, then: onStarted)
                dismiss()
            }
        }
        .task { await friends.refresh() }
        .onAppear { chosen = preselect }
    }

    private func person(_ f: IroncueAPI.Friend) -> some View {
        let on = chosen.contains(f.id)
        return PersonLine(f.name, f.crew ? tr("Your crew") : tr("You both follow each other"), username: f.username, action: { if on { chosen.remove(f.id) } else if chosen.count < 5 { chosen.insert(f.id) } }) { Tick(on: on) }
            .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private var buttonTitle: String {
        let names = friends.friends.filter { chosen.contains($0.id) }.map(\.name)
        if model.active != nil { return names.count == 1 ? tr("Invite 1 person") : tr("Invite {0} people", names.count) }
        let what: String
        switch pick {
        case .plan: what = model.plan?.title ?? tr("your workout")
        case .empty: what = tr("an empty workout")
        case .routine: what = model.routines.first { $0.id == (routineId ?? model.routines.first?.id) }?.name ?? tr("your routine")
        }
        if names.isEmpty { return tr("Start {0}", what) }
        return names.count == 1 ? tr("Start {0} and invite {1}", what, names[0]) : tr("Start {0} and invite {1} people", what, names.count)
    }
}

// MARK: - Duels and challenges

private let dayMs: Int64 = 86_400_000
func metricLabel(_ m: String, _ n: Int) -> String { m == "sets" ? tr("{0} sets", n) : tr("{0} workouts", n) }
func metricName(_ m: String) -> String { m == "sets" ? tr("Most sets") : tr("Most workouts") }
private func daysLeft(_ end: Int64) -> Int { Int(max(0, end - nowMillis()) / dayMs) + 1 }

/// Two people face to face.
private struct Versus: View {
    @Environment(AppModel.self) private var model
    let name: String, user: String?
    var body: some View {
        HStack(spacing: 24) {
            Avatar(name: model.socialProfile?.displayName ?? tr("You"), size: 74, username: model.socialProfile?.username)
            Text("VS").font(Typo.number(40)).foregroundStyle(Brand.link)
            Avatar(name: name, size: 74, username: user)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
    }
}

/// Your duels, a card each: the invite, the score so far, or how it ended.
struct DuelsCard: View {
    @Environment(AppModel.self) private var model
    let openUser: (String) -> Void
    var body: some View {
        VStack(spacing: 12) { ForEach(model.duels?.list ?? []) { d in card(d) } }.task { await model.loadDuels() }
    }

    @ViewBuilder private func card(_ d: SocialAPI.Duel) -> some View {
        if d.status == "pending" {
            RedCard(hot: d.incoming) {
                Caption(d.incoming ? tr("Duel invite") : tr("Duel sent"), Brand.link)
                PersonLine(tr("You vs {0}", d.displayName), metricName(d.metric) + " · " + tr("{0} days", d.days), username: d.username, person: d.displayName, size: 48, action: { openUser(d.username) }) {
                    if !d.incoming { SmallButton(tr("Cancel"), quiet: true) { Task { await model.answerDuel(d.id, "cancel") } } }
                }
                if d.incoming {
                    HStack(spacing: 10) {
                        BigButton(tr("Accept")) { Task { await model.answerDuel(d.id, "accept") } }
                        BigButton(tr("Decline"), quiet: true) { Task { await model.answerDuel(d.id, "decline") } }
                    }
                } else { Small(tr("Waiting for them to accept.")) }
            }
        } else {
            let total = Double(d.mine + d.theirs)
            let part: Double = total == 0 ? 0.5 : min(0.96, max(0.04, Double(d.mine) / total))
            RedCard(hot: d.status == "active") {
                Caption(d.status == "active" ? tr("Duel · {0} days left", daysLeft(d.endsAt ?? nowMillis())) : tr("Duel"), Brand.link)
                Button { openUser(d.username) } label: {
                    HStack {
                        side(model.socialProfile?.displayName ?? tr("You"), model.socialProfile?.username, d.mine, tr("You"))
                        Text("VS").font(Typo.number(28)).foregroundStyle(Brand.link)
                        side(d.displayName, d.username, d.theirs, d.displayName)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Whoever does more pushes the plate toward the other side.
                DuelLane(part: part)
                if d.status == "done" {
                    Text(d.result == "won" ? tr("You won 🏆") : d.result == "lost" ? tr("They won") : tr("Tie")).font(Typo.headline).foregroundStyle(d.result == "won" ? Brand.up : Brand.muted).frame(maxWidth: .infinity)
                }
                Small(metricName(d.metric), center: true)
            }
        }
    }

    private func side(_ name: String, _ user: String?, _ n: Int, _ label: String) -> some View {
        VStack(spacing: 2) {
            Avatar(name: name, size: 52, username: user)
            Text("\(n)").font(Typo.number(48)).foregroundStyle(Brand.ink)
            Text(label).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Pick a duel (what and how long) and send the invite.
struct StartDuelSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let username: String
    let displayName: String
    @State private var metric = "sets"
    @State private var days = 7
    @State private var busy = false
    @State private var error: String?
    @State private var sent = false

    var body: some View {
        FullPage(tr("Duel {0}", displayName)) {
            Versus(name: displayName, user: username)
            if sent {
                MiddleTitle(tr("Duel sent"), tr("They have 3 days to accept. Only workouts logged live count."))
                BigButton(tr("Done")) { dismiss() }
            } else {
                Caption(tr("Who does more?"))
                Segments(options: ["sets", "workouts"].map { ($0, metricName($0)) }, selected: metric) { metric = $0 }
                Caption(tr("How long?"))
                Segments(options: [3, 7, 14].map { ($0, tr("{0} days", $0)) }, selected: days) { days = $0 }
                NoteBox("clock", tr("They have 3 days to accept. Only workouts logged live count."))
                if let error { Small(error, Brand.down) }
                BigButton(tr("Send duel"), enabled: !busy) {
                    busy = true; error = nil
                    Task { let e = await model.startDuel(username, metric: metric, days: days); busy = false; if e == nil { sent = true } else { error = e } }
                }
            }
        }
    }
}

/// You against a friend: this week's sets per muscle group, bars growing from the middle, and the two bodies.
struct CompareSheet: View {
    @Environment(AppModel.self) private var model
    let username: String
    @State private var data: SocialAPI.Compare?
    @State private var failed = false
    @State private var duel = false

    var body: some View {
        FullPage(data.map { tr("You vs {0}", $0.displayName) } ?? tr("Compare")) {
            if failed { EmptyBox(tr("Can't compare"), tr("You can't compare with this person. They choose who can, in their profile.")) }
            else if let d = data { content(d) }
            else { Skeleton() }
        }
        .task { if case .ok(let c) = await SocialAPI.compare(username) { data = c } else { failed = true } }
        .sheet(isPresented: $duel) { StartDuelSheet(username: username, displayName: data?.displayName ?? username) }
    }

    @ViewBuilder private func content(_ d: SocialAPI.Compare) -> some View {
        let you = groups(d.you), them = groups(d.them)
        HStack(spacing: 12) {
            Avatar(name: model.socialProfile?.displayName ?? tr("You"), size: 52, username: model.socialProfile?.username)
            Text(tr("You")).font(Typo.title).foregroundStyle(Brand.ink)
            Spacer(minLength: 0)
            Text(d.displayName).font(Typo.title).foregroundStyle(Brand.ink).lineLimit(1)
            Avatar(name: d.displayName, size: 52, username: username)
        }
        if you.values.reduce(0, +) + them.values.reduce(0, +) == 0 {
            EmptyBox(tr("Nothing to compare yet"), tr("No sets logged by either of you this week yet."))
        } else {
            RedCard {
                Small(tr("Sets this week"), center: true)
                ForEach(Radar.axes, id: \.self) { g in MirrorRow(title: g.label, a: Double(you[g] ?? 0), b: Double(them[g] ?? 0), textA: "\(you[g] ?? 0)", textB: "\(them[g] ?? 0)") }
            }
            RedCard { CrewBodies(compare: d) }
            BigButton(tr("Start a duel"), quiet: true) { duel = true }
        }
    }

    private func groups(_ m: [String: Int]) -> [MuscleGroup: Int] {
        var out: [MuscleGroup: Int] = [:]
        for g in Radar.axes { out[g] = m[g.rawValue] ?? 0 }
        return out
    }
}

/// Goals friends made for a group: your progress, who's in it, and Join.
struct OwnChallengesBlock: View {
    @Environment(AppModel.self) private var model
    /// Compete has its own "Challenge someone" button.
    var showMake = true
    @State private var creating = false
    @State private var deleting: SocialAPI.OwnChallenge?

    var body: some View {
        let list = model.ownChallenges ?? []
        VStack(alignment: .leading, spacing: 12) {
            if showMake || !list.isEmpty { Caption(tr("Friends' challenges")) }
            if showMake && list.isEmpty { Small(tr("Make a challenge for you and your friends. People who follow you can join.")) }
            ForEach(list) { c in card(c) }
            if showMake && model.socialProfile?.isPublic == true { BigButton(tr("Make a challenge"), quiet: true) { creating = true } }
        }
        .task { await model.loadOwnChallenges() }
        .sheet(isPresented: $creating) { ChallengeMakerSheet(startWithGroup: true) }
        .alert(tr("Delete this challenge?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete"), role: .destructive) { if let c = deleting { Task { await model.deleteOwnChallenge(c.id) } } }
        }
    }

    private func card(_ c: SocialAPI.OwnChallenge) -> some View {
        RedCard {
            HStack(spacing: 14) {
                IconTile(icon: "flag.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Small([metricLabel(c.metric, c.target), tr("{0} days left", daysLeft(c.endsAt)), tr("by {0}", c.ownerName), tr("{0} joined", c.members)].joined(separator: " · "))
                }
                Spacer(minLength: 0)
                if !c.mine && !c.joined { SmallButton(tr("Join")) { Task { await model.joinOwnChallenge(c.id, true) } } }
            }
            if c.joined { Meter(part: min(Double(c.progress) / Double(max(c.target, 1)), 1)) }
            ForEach(Array(c.top.prefix(5).enumerated()), id: \.offset) { i, e in
                HStack {
                    Text("\(i + 1)").font(Typo.number(22)).foregroundStyle(e.you ? Brand.link : Brand.muted).frame(width: 24, alignment: .leading)
                    Text(e.you ? tr("You") : e.displayName).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Spacer()
                    Small("\(min(e.progress, c.target))/\(c.target)")
                }
            }
            if c.mine || c.joined { LineButton(c.mine ? tr("Delete") : tr("Leave")) { if c.mine { deleting = c } else { Task { await model.joinOwnChallenge(c.id, false) } } } }
        }
    }
}

/// This month's challenges for everyone: the workouts one big, the others in a list.
private struct MonthChallenges: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let local = model.monthProgress()
        if let d = model.communityChallenges {
            if let c = d.list.first(where: { $0.kind == "workouts" }) {
                let n = c.joined ? min(local[c.kind] ?? c.progress, c.target) : 0
                RedCard {
                    JarView(filled: n, total: c.target).frame(maxWidth: .infinity)
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("{0} challenge", I18n.lang == "en" ? monthLabel(Date()) : monthLabel(Date()).lowercased())).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Small((c.joined ? tr("{0} of {1} workouts", n, c.target) : challengeTitle(c.kind, c.target)) + " · " + tr("{0} days left", daysLeft(c.endsAt)))
                        }
                        Spacer(minLength: 0)
                        if !c.joined { SmallButton(tr("Join")) { Task { await model.joinChallenge(c.id, true) } } }
                    }
                    if c.joined, n >= c.target { Small(tr("Full! The badge is yours."), Brand.up) }
                    if c.following > 0 { Small(c.following == 1 ? tr("1 person you follow is in it.") : tr("{0} people you follow are in it.", c.following)) }
                    if c.joined { Button(tr("Leave")) { Task { await model.joinChallenge(c.id, false) } }.font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 32) }
                }
            }
            let rest = d.list.filter { $0.kind != "workouts" }
            if !rest.isEmpty {
                Rows(rest.map { c in
                    let n = c.joined ? min(local[c.kind] ?? c.progress, c.target) : 0
                    return Line(c.kind == "sets" ? "flag.fill" : "medal.fill", challengeTitle(c.kind, c.target), c.joined ? tr("{0} of {1} · {2} joined", n, c.target, c.members) : tr("Not joined yet")) {
                        SmallButton(c.joined ? tr("Leave") : tr("Join"), quiet: c.joined) { Task { await model.joinChallenge(c.id, !c.joined) } }
                    }.any()
                })
            }
        } else { Skeleton(cards: 1) }
    }
}

/// Community → challenges: your first week, friends' challenges, this month's, and the badges you earned.
struct ChallengesSection: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        RedPage(tr("Challenges")) {
            FirstWeekCard()
            OwnChallengesBlock()
            Caption(tr("This month"))
            MonthChallenges()
            if let d = model.communityChallenges {
                Caption(tr("Your badges"))
                RedCard {
                    if d.badges.isEmpty { Small(tr("Finish a challenge to earn its badge.")) }
                    else { Flow(spacing: 10) { ForEach(d.badges, id: \.self) { MiniPlate(text: challengeBadgeLabel($0), size: 52) } } }
                }
                Small(tr("Joining shares only your count for this month (workouts, sets or records), never your workouts."))
            }
        }
        .task { await model.loadChallenges() }
    }
}

/// Compete: your duels, "Challenge someone", this month's challenges, friends' challenges, the crew's Fair fight and Boards.
struct CompetePage: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var pm
    let openUser: (String) -> Void
    var openMonthly: () -> Void = {}
    var openBoards: () -> Void = {}
    @State private var making = false

    var body: some View {
        RedPage(tr("Compete")) {
            if (model.duels?.list ?? []).isEmpty { NoteBox("trophy.fill", tr("No duels yet"), tr("Challenge a friend, or make a goal for a group."), hot: true) } else { DuelsCard(openUser: openUser) }
            BigButton(tr("Challenge someone"), enabled: model.socialProfile?.isPublic == true) { making = true }
            if model.socialProfile?.isPublic != true { Small(tr("Turn on your public profile to challenge people.")) }
            Caption(tr("This month"))
            MonthChallenges()
            OwnChallengesBlock(showMake: false)
            if let crew = pm.crew, crew.members.count > 1 { LeaderboardSection(crew: crew) }
            Rows([
                Line("list.number", tr("Boards"), tr("See where you rank"), action: openBoards).any(),
                Line("medal.fill", tr("Challenge badges"), tr("The ones you earned"), action: openMonthly).any(),
            ])
        }
        .task { await model.loadDuels(); await model.loadOwnChallenges(); await model.loadChallenges() }
        .sheet(isPresented: $making) { ChallengeMakerSheet() }
    }
}

/// "Make a challenge" in 3 steps: who (a friend, or a group of people who follow you), what, and how long.
struct ChallengeMakerSheet: View {
    var startWithGroup = false
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    @Environment(\.dismiss) private var dismiss
    private enum Who: Hashable { case person(String, String), group }
    @State private var step = 1
    @State private var who: Who?
    @State private var metric = "workouts"
    @State private var days = 7
    @State private var target = 8
    @State private var title = ""
    @State private var busy = false
    @State private var error: String?

    private var group: Bool { who == .group }
    private var withName: String { if case .person(_, let n) = who { return n }; return tr("a group") }
    private var maxTarget: Int { (metric == "sets" ? 90 : 3) * days }

    var body: some View {
        FullPage(tr("Make a challenge"), back: { if step == 1 { dismiss() } else { step -= 1 } }) {
            Small(step == 1 ? tr("Step {0} of 3", 1) : tr("Step {0} of 3 · with {1}", step, withName))
            Meter(part: Double(step) / 3)
            Text(step == 1 ? tr("Who?") : step == 2 ? tr("What's the challenge?") : tr("How long?")).font(Typo.jakarta(28, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink)
            switch step {
            case 1: whoStep
            case 2: whatStep
            default: howLongStep
            }
        } bottom: {
            BigButton(step == 1 ? tr("Next: what") : step == 2 ? tr("Next: how long") : (group ? tr("Make the challenge") : tr("Send the challenge")),
                      enabled: !busy && who != nil && (step < 3 || !group || title.trimmingCharacters(in: .whitespaces).count >= 3)) {
                if step < 3 { step += 1 } else { send() }
            }
        }
        .task { await friends.refresh() }
        .onAppear { if startWithGroup && who == nil { who = .group; days = 14 } }
        .onChange(of: maxTarget) { _, m in target = min(target, m) }
    }

    @ViewBuilder private var whoStep: some View {
        let people = friends.friends.filter { $0.username != nil }
        ChoiceCard(icon: "person.2.fill", title: tr("A group"), sub: tr("Make a goal people who follow you can join"), selected: group) { who = .group; metric = "workouts"; days = 14 }
        if people.isEmpty { Small(tr("People you both follow show up here.")) }
        else {
            Rows(people.map { f in
                let w = Who.person(f.username ?? "", f.name)
                return PersonLine(f.name, f.crew ? tr("Your crew") : tr("You both follow each other"), username: f.username, action: { who = w; days = 7 }) { Tick(on: who == w) }.any()
            })
        }
    }

    @ViewBuilder private var whatStep: some View {
        if group {
            ChoiceCard(icon: "person.2.fill", title: tr("Workouts together"), sub: tr("Hit a number of workouts as a team. No winner."), selected: metric == "workouts") { metric = "workouts" }
            ChoiceCard(icon: "dumbbell.fill", title: tr("Sets together"), sub: tr("Hit a number of working sets as a team."), selected: metric == "sets") { metric = "sets" }
        } else {
            ChoiceCard(icon: "calendar", title: tr("Most workouts"), sub: tr("Whoever trains more days wins"), selected: metric == "workouts") { metric = "workouts" }
            ChoiceCard(icon: "trophy.fill", title: tr("Most sets"), sub: tr("Total working sets"), selected: metric == "sets") { metric = "sets" }
            Small(tr("Fair fight (against your own past) runs every month for your crew, on its own."))
        }
    }

    @ViewBuilder private var howLongStep: some View {
        Segments(options: (group ? [7, 14, 30] : [3, 7, 14]).map { ($0, tr("{0} days", $0)) }, selected: days) { days = $0 }
        if group {
            TextField(tr("Name"), text: Binding(get: { title }, set: { title = String($0.filter { !$0.isNewline }.prefix(40)) })).box()
            let by = metric == "sets" ? 10 : 1
            BigStepper(label: tr("Goal"), value: "\(target)", unit: metric == "sets" ? tr("sets") : tr("workouts"), note: tr("1 to {0}", maxTarget), less: { target = max(1, target - by) }, more: { target = min(maxTarget, target + by) })
        } else { NoteBox("clock", tr("They have 3 days to accept. Only workouts logged live count.")) }
        if let error { Small(error, Brand.down) }
    }

    private func send() {
        busy = true; error = nil
        Task {
            let e: String?
            switch who {
            case .person(let u, _)?: e = await model.startDuel(u, metric: metric, days: days)
            case .group?: e = await model.createOwnChallenge(title: title.trimmingCharacters(in: .whitespaces), metric: metric, target: min(max(target, 1), maxTarget), days: days)
            case nil: e = nil
            }
            busy = false
            if e == nil { dismiss() } else { error = e }
        }
    }
}

// MARK: - Crew

/// The Crew page: your crew's bar this week and what it trains; or how to start one.
struct TogetherView: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    var goToWorkout: () -> Void = {}
    var openPro: () -> Void = {}
    /// Inside the Community tab (which has its own navigation).
    var embedded = false
    @State private var together = false

    var body: some View {
        Group { if embedded { page } else { NavigationStack { page } } }
            .sheet(isPresented: Binding(get: { pm.justJoined && pm.crew != nil }, set: { if !$0 { pm.justJoined = false } })) {
                if let c = pm.crew {
                    CrewWelcomeView(crew: c, myId: pm.myId, share: Binding(get: { pm.shareSummaries }, set: { pm.shareSummaries = $0 }), onStart: { pm.justJoined = false; goToWorkout() })
                }
            }
            .sheet(isPresented: $together) { TrainTogetherSheet(preselect: Set(friends.friends.filter(\.crew).map(\.id)), onStarted: goToWorkout) }
            .task { await pm.refresh(); await friends.refresh() }
    }

    private var page: some View {
        RedPage(tr("Crew")) {
            if let m = pm.message { Small(m, Brand.down) }
            if !pm.signedIn {
                RedCard(hot: true) {
                    Text(tr("Train together")).font(Typo.title).foregroundStyle(Brand.ink)
                    Small(tr("Train with your partner or a small crew. See each other's workouts, share a weekly goal, and train together live, each with your own weights."))
                    Small(tr("Sign in with Apple from Account to use partner mode."))
                    if pm.pendingCode != nil { Small(tr("Sign in to join the crew you were invited to."), Brand.link) }
                }
            } else if let code = pm.pendingCode {
                PendingJoin(code: code)
            } else if let crew = pm.crew {
                crewPage(crew)
            } else {
                StartCrew(openPro: openPro)
                Rows([Line("bolt.fill", tr("Training with friends"), tr("Who sees you, alerts and close friends")) { friends.showFriends = true }.any()])
            }
        }
        .refreshable { await pm.refresh() }
        .toolbar {
            if let crew = pm.crew, pm.signedIn {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { CrewManageView(crew: crew, openPro: openPro) } label: { Image(systemName: "gearshape").frame(width: 44, height: 44) }.accessibilityLabel(tr("Manage crew"))
                }
            }
        }
    }

    @ViewBuilder private func crewPage(_ crew: IroncueAPI.Crew) -> some View {
        let p = crewWeek(pm, crew)
        // Only while someone in the crew is training.
        if pm.liveAvailable != nil && pm.live?.id != pm.liveAvailable?.id { JoinLiveCard(goToWorkout: goToWorkout) }
        else if pm.live != nil {
            RedCard(hot: true) {
                Text(model.active == nil ? tr("You're still in the train-together session, but your workout has ended.") : tr("You're training together now.")).font(Typo.headline).foregroundStyle(Brand.ink)
                if model.active == nil { BigButton(tr("Leave the session")) { pm.leaveAfterWorkout() } } else { BigButton(tr("Back to the workout")) { goToWorkout() } }
            }
        }
        RedCard(hot: true) { CrewHeroCard(crew: crew, myId: pm.myId, progress: p, next: model.programView.map { $0.progress.day.title }) }
            .onAppear { model.noteCrewWeeks(p.streakWeeks) }
            .onChange(of: p.streakWeeks) { _, n in model.noteCrewWeeks(n) }
        if pm.live == nil { BigButton(tr("Train together")) { together = true } }
        NavigationLink { RedPage(tr("Plan together")) { CrewProgramSection(crew: crew) } } label: { RedCard { HStack { CrewPlanRow(crew: crew); Spacer(minLength: 0); Arrow() } } }.buttonStyle(.plain)
        if crew.sync != nil && crew.program == nil { SyncSection(crew: crew) }
        LeaderboardSection(crew: crew)
        Caption(tr("Recent"))
        RedCard {
            let items = Array(pm.feed.prefix(8))
            if items.isEmpty { Small(tr("Nothing yet. Workouts show here once they finish one.")) }
            ForEach(items) { item in CrewRecentRow(item: item, crew: crew, myId: pm.myId) }
        }
    }
}

/// Start a crew: you and two empty places, share the link or show the QR code, or use a friend's code.
private struct StartCrew: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    let openPro: () -> Void
    @State private var code = ""
    var body: some View {
        HStack(spacing: 14) {
            Avatar(name: model.socialProfile?.displayName ?? tr("You"), size: 74, username: model.socialProfile?.username)
            ForEach(0..<2, id: \.self) { _ in Image(systemName: "plus").font(.title2).foregroundStyle(Brand.muted).frame(width: 74, height: 74).background(Brand.quiet, in: Circle()).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        MiddleTitle(tr("A few friends, one weekly goal"), tr("Share workouts, cheer each other on and train live. Members never pay."))
        if !model.pro { Button(tr("Free: 1 partner. Pro: crews of up to 6."), action: openPro).font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44) }
        // The link is made on the first tap; sharing it and its QR code come next.
        if let invite = pm.invite { InviteSection(invite: invite) } else { BigButton(tr("Invite someone"), enabled: !pm.busy) { pm.createInvite() } }
        RedCard {
            Text(tr("Have a code?")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
            HStack(spacing: 10) {
                TextField(tr("Invite code"), text: Binding(get: { code }, set: { code = String($0.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == " ") }.prefix(9)) }))
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().box()
                SmallButton(tr("Join"), enabled: !pm.busy && code.filter { $0.isLetter || $0.isNumber }.count == 8, quiet: true) { pm.join(code: code) }
            }
        }
    }
}

/// The crew invite: share the link, show its QR code to scan at the gym, or read out the code.
struct InviteSection: View {
    @Environment(PartnerModel.self) private var pm
    let invite: IroncueAPI.Invite
    @State private var showQR = false
    private var url: URL { URL(string: invite.url) ?? URL(string: "https://ironcue.app/join/?c=\(invite.code)") ?? URL(string: "https://ironcue.app")! }
    var body: some View {
        ShareLink(item: url, message: Text(tr("Train with me on Ironcue! Join my crew: {0}", url.absoluteString))) {
            Text(tr("Share invite link")).font(Typo.jakarta(16, .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 54).background(Brand.blue, in: RoundedRectangle(cornerRadius: 17))
        }
        BigButton(showQR ? tr("Hide QR code") : tr("Show QR code"), quiet: true) { showQR.toggle() }
        RedCard {
            if showQR, let img = QRCode.image(url.absoluteString) {
                Image(uiImage: img).interpolation(.none).resizable().scaledToFit().frame(width: 220, height: 220).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: .infinity).accessibilityLabel(tr("QR code for the invite link"))
            }
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Caption(tr("Code"), Brand.link)
                    Text(String(invite.code.prefix(4)) + "-" + String(invite.code.suffix(4))).font(Typo.number(36)).foregroundStyle(Brand.ink).accessibilityLabel(invite.code.map(String.init).joined(separator: " "))
                }
                Spacer()
                SmallButton(tr("New link"), enabled: !pm.busy, quiet: true) { pm.createInvite(fresh: true) }
            }
            Small(tr("It works for 7 days, for {0} more people.", max(1, invite.maxMembers - invite.members)))
        }
    }
}

/// You opened a crew link: the shared bar, what a crew is, and Join.
private struct PendingJoin: View {
    @Environment(PartnerModel.self) private var pm
    let code: String
    var body: some View {
        HalvesView().frame(maxWidth: .infinity).frame(height: 230)
        Text(tr("Crew invite").uppercased()).font(Typo.caps).kerning(0.7).foregroundStyle(Brand.link).frame(maxWidth: .infinity)
        MiddleTitle(tr("A friend has the other half"), pm.crew != nil ? tr("You're already in a crew. Leave it first to join another one.") : tr("Share workouts, one weekly goal and live sessions. Free for you, always."))
        BigButton(tr("Join"), enabled: !pm.busy && pm.crew == nil) { pm.join(code: code) }
        LineButton(tr("Not now")) { pm.pendingCode = nil }
    }
}

/// Right after joining: who's in it, what you follow together, and what you share.
struct CrewWelcomeView: View {
    let crew: IroncueAPI.Crew
    let myId: String?
    @Binding var share: Bool
    let onStart: () -> Void
    @State private var joined = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let owner = crew.members.first { $0.id == crew.ownerId }?.name ?? tr("your friend")
        let plan: String = {
            if let p = crew.program, let program = ProgramCatalog.byId(p.id) { return program.name + tr(", {0} days a week. Same exercises, your own weights.", p.daysPerWeek) }
            return crew.sync != nil ? tr("The crew trains on the same days. Same split, your own weights.") : tr("Everyone trains their own program, and you see each other's workouts.")
        }()
        ScrollView {
            VStack(spacing: 14) {
                HalvesView(joined: joined).frame(maxWidth: .infinity).frame(height: 230)
                    .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { joined = true } }
                Text(tr("Welcome to the crew").uppercased()).font(Typo.caps).kerning(0.7).foregroundStyle(Brand.link)
                MiddleTitle(tr("You and {0} have a whole plate", owner), plan)
                HStack(spacing: 8) { ForEach(Array(crewOrder(crew, myId).prefix(6).enumerated()), id: \.element.id) { i, m in CrewAvatar(name: m.name, color: crewColor(i), size: 48) } }
                Rows([SwitchLine(nil, tr("Share my workouts with the crew"), tr("A summary only: title, time, sets, total weight and best sets. Never your body log or health answers."), on: share) { share = $0 }.any()])
                BigButton(tr("Start training"), action: onStart)
                LineButton(tr("Later")) { dismiss() }
            }
            .padding(18).padding(.top, 14)
        }
        .background(TabPageBackground()).tint(Brand.link)
    }
}

/// Manage crew: who's in it, the invite, the weekly goal, what you share, and leaving.
struct CrewManageView: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    let crew: IroncueAPI.Crew
    var openPro: () -> Void = {}
    @State private var confirmLeave = false
    @State private var removing: IroncueAPI.Member?

    var body: some View {
        let c = pm.crew ?? crew
        RedPage(tr("Manage crew")) {
            if let m = pm.message { Small(m, Brand.down) }
            Caption(tr("Members · {0} of {1}", c.members.count, c.maxMembers))
            Rows(Array(crewOrder(c, pm.myId).enumerated()).map { i, m in member(c, i, m).any() })
            if let invite = pm.invite, pm.hasRoom { InviteSection(invite: invite) }
            else if pm.hasRoom { BigButton(tr("Invite someone"), enabled: !pm.busy) { pm.createInvite() } }
            else if pm.isOwner && !model.pro { Button(tr("Want a bigger crew? Pro lets you have up to 6 people."), action: openPro).font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).frame(minHeight: 44) }
            BigStepper(label: tr("Weekly goal"), value: "\(c.weeklyGoal)", unit: tr("together"), note: tr("Workouts a week, everyone added up"), size: 50,
                       less: { if c.weeklyGoal > 1 { pm.setWeeklyGoal(c.weeklyGoal - 1) } }, more: { if c.weeklyGoal < 42 { pm.setWeeklyGoal(c.weeklyGoal + 1) } })
            Rows([
                SwitchLine("person.2.fill", tr("Share my workouts with the crew"), tr("A summary only, never your body log"), on: pm.shareSummaries) { pm.shareSummaries = $0 }.any(),
                SwitchLine("heart.fill", tr("Show my workouts left"), tr("And that I'm back after a break. Off until you turn it on."), on: c.members.first { $0.id == pm.myId }?.target != nil) { pm.setCrewStatus($0 ? min(7, max(1, model.profile?.daysPerWeek ?? 3)) : nil) }.any(),
                NavigationLink { RedPage(tr("Plan together")) { CrewProgramSection(crew: c) } } label: { Line("calendar", tr("Plan together"), c.program.flatMap { ProgramCatalog.byId($0.id)?.name } ?? tr("None yet")) { Arrow() } }.buttonStyle(.plain).any(),
                Line("bolt.fill", tr("Training with friends"), tr("Who sees you, alerts and close friends")) { friends.showFriends = true }.any(),
            ])
            LineButton(c.members.count <= 2 ? tr("Unlink {0}", c.othersLabel(pm.myId)) : tr("Leave the crew")) { confirmLeave = true }
            Small(tr("Everyone keeps their own workouts"), center: true)
        }
        .alert(tr("Leave the crew?"), isPresented: $confirmLeave) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Leave"), role: .destructive) { pm.leaveCrew() }
        } message: {
            Text(tr("You'll stop seeing each other's workouts and goals, and your shared summaries and scores are deleted. Your own workouts aren't affected."))
        }
        .alert(removing.map { tr("Remove {0}?", $0.name) } ?? "", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button(tr("Cancel"), role: .cancel) { removing = nil }
            Button(tr("Remove"), role: .destructive) { if let m = removing { pm.removeMember(m.id) }; removing = nil }
        } message: {
            Text(removing.map { tr("{0} leaves the crew and their shared summaries are deleted. They can join again with a new link.", $0.name) } ?? "")
        }
    }

    private func member(_ c: IroncueAPI.Crew, _ i: Int, _ m: IroncueAPI.Member) -> some View {
        HStack(spacing: 12) {
            CrewAvatar(name: m.name, color: crewColor(i), size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(m.id == pm.myId ? tr("{0} (you)", m.name) : m.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                Small(m.id == c.ownerId ? tr("Owner") : tr("Joined {0}", shortDay(m.since)))
            }
            Spacer(minLength: 0)
            if pm.isOwner && m.id != pm.myId { SmallButton(tr("Remove"), quiet: true) { removing = m } }
        }
        .padding(.vertical, 6).frame(minHeight: 60)
    }
}

// MARK: - Training together, live

/// Strip at the top of the live workout: one line per session. Tap to see everyone's lane, react or leave.
struct LiveStripView: View {
    @Environment(PartnerModel.self) private var pm
    @State private var open = false
    var body: some View {
        if pm.live != nil {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let others = pm.crewLive(now: ctx.date)
                Button { open = true } label: {
                    HStack(spacing: 10) {
                        ForEach(others.prefix(3), id: \.progress.userId) { Avatar(name: $0.progress.name, size: 34) }
                        Text(line(others)).font(Typo.bodyBold).foregroundStyle(Focus.text).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(Focus.muted)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 56).contentShape(Rectangle())
                    .background(Focus.card, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Focus.border))
                }
                .buttonStyle(.plain).accessibilityHint(tr("Show training together"))
            }
            .sheet(isPresented: $open) { LivePage() }
        }
    }

    private func line(_ others: [(progress: LiveProgress, online: Bool)]) -> String {
        if !pm.liveConnected { return tr("Reconnecting…") }
        if others.isEmpty { return liveWaiting(pm) }
        return others.map { e in
            let p = e.progress
            return p.name + " · " + (p.finished ? tr("finished") : p.restLeft.map { tr("resting {0}", mmss($0)) } ?? whereText(p))
        }.joined(separator: "  ·  ")
    }
}

@MainActor private func liveWaiting(_ pm: PartnerModel) -> String {
    if pm.liveIsFriend { return tr("Waiting for your friend to join") }
    return tr("Waiting for {0} to join", pm.crew.map { $0.othersLabel(pm.myId) }.flatMap { $0.isEmpty ? nil : $0 } ?? tr("your crew"))
}

/// Training together: a lane for you and each friend (sets done, resting, last set), a quick reaction, and Leave.
private struct LivePage: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var detail: String?
    @State private var leave = false

    var body: some View {
        FullPage(tr("Training together")) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in lanes(pm.crewLive(now: ctx.date)) }
            BigButton(tr("Back to the workout")) { dismiss() }
            LineButton(tr("Leave the session")) { leave = true }
        } actions: {
            Text(pm.liveConnected ? tr("Live") : tr("Reconnecting…")).font(Typo.label).foregroundStyle(pm.liveConnected ? Brand.up : Brand.behind)
        }
        .sheet(isPresented: Binding(get: { detail != nil }, set: { if !$0 { detail = nil } })) { if let id = detail { LiveDetailSheet(userId: id) } }
        .alert(tr("Leave the session?"), isPresented: $leave) {
            Button(tr("Stay"), role: .cancel) {}
            Button(tr("Leave the session"), role: .destructive) { dismiss(); pm.leave(end: false) }
        } message: { Text(tr("Your workout stays open. You just stop seeing each other's sets.")) }
    }

    @ViewBuilder private func lanes(_ others: [(progress: LiveProgress, online: Bool)]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let one = others.max(by: { $0.progress.setsDone < $1.progress.setsDone }) {
                let mine = model.active?.sets.filter(\.completed).count ?? 0, theirs = one.progress.setsDone, name = firstName(one.progress.name)
                RedCard {
                    TiltBar(left: theirs, right: mine)
                    HStack {
                        VStack(spacing: 0) { Text("\(theirs)").font(Typo.number(40)).foregroundStyle(Brand.ink); Small(name) }.frame(maxWidth: .infinity)
                        VStack(spacing: 0) { Text("\(mine)").font(Typo.number(40)).foregroundStyle(Brand.ink); Small(tr("You")) }.frame(maxWidth: .infinity)
                    }
                    Text(theirs == mine ? tr("Level. Keep it there!") : theirs > mine ? tr("{0} is {1} sets ahead. Lift to level it.", name, theirs - mine) : tr("You're {0} sets ahead of {1}.", mine - theirs, name))
                        .font(Typo.bodyBold).foregroundStyle(Brand.ink).frame(maxWidth: .infinity)
                }
            }
            if let blocks = model.active?.blocks, let b = blocks.first(where: { $0.sets.contains { !$0.completed } }) ?? blocks.last, let first = b.sets.first {
                Lane(name: tr("You"), user: model.socialProfile?.username, sub: model.exercise(first.exerciseId).map { tr($0.name) } ?? "", done: b.sets.filter(\.completed).count, of: b.sets.count, note: nil, online: true)
            }
            if others.isEmpty { EmptyBox(tr("Nobody's here yet"), liveWaiting(pm)) }
            ForEach(others, id: \.progress.userId) { e in
                let p = e.progress
                Button { detail = p.userId } label: {
                    Lane(name: p.name, user: nil, sub: p.finished ? tr("Finished · {0} sets", p.setsDone) : (p.current.map { tr($0) } ?? tr("Getting started")) + (p.restLeft.map { " · " + tr("resting {0}", mmss($0)) } ?? ""),
                         done: p.currentDone, of: p.currentOf, note: p.last.map { tr("Last set: {0}", loadText($0)) } ?? tr("Just started"), online: e.online)
                }
                .buttonStyle(.plain).accessibilityHint(tr("See {0}'s workout", p.name))
            }
            if let one = others.first {
                Text(others.count == 1 ? tr("React to {0}'s set", one.progress.name) : tr("React to everyone")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                HStack(spacing: 10) {
                    ForEach(["💪", "🔥", "👏"], id: \.self) { e in
                        Button { pm.cheer(e) } label: { Text(e).font(.system(size: 24)).frame(maxWidth: .infinity, minHeight: 56).background(Brand.chip, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line)) }
                            .buttonStyle(.plain).accessibilityLabel(tr("Send {0}", e))
                    }
                }
            }
        }
    }
}

private struct Lane: View {
    let name: String, user: String?, sub: String, done: Int, of: Int?, note: String?, online: Bool
    var body: some View {
        RedCard {
            HStack(spacing: 12) {
                Avatar(name: name, size: 48, username: user).overlay(alignment: .bottomTrailing) { if online { LiveDot(size: 11) } }
                VStack(alignment: .leading, spacing: 2) { Text(name).font(Typo.bodyBold).foregroundStyle(Brand.ink); Small(sub) }
                Spacer(minLength: 0)
                Text(of.map { "\(done)/\($0)" } ?? "\(done)").font(Typo.number(34)).foregroundStyle(Brand.ink)
            }
            SetPieces(done: done, total: of ?? (done + 1))
            if let note { Small(note) }
        }
    }
}

// MARK: - The crew's week

struct RecapRef: Identifiable { let recap: CrewWeekRecap; var id: String { "\(Int(recap.monday.timeIntervalSince1970))" } }

/// "Full bar!": the crew's bar, how everyone did, weeks in a row, and a cheer for everyone.
struct CrewRecapView: View {
    let r: CrewWeekRecap
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var sent = false

    var body: some View {
        FullPage(tr("Your crew's week")) {
            CrewPlateView(parts: r.rows.map { $0.hit ? 1 : min(0.8, Double($0.done) * 0.25) }).frame(maxWidth: .infinity).frame(height: 230)
            MiddleTitle(r.full ? tr("The plate is whole!") : r.reached ? tr("Goal reached!") : tr("Your week together"),
                        r.full ? tr("Everyone hit their goal.") + " " + tr("{0} workouts together", r.total) + "." : tr("{0} of {1} workouts together", r.total, r.goal))
            Rows(Array(r.rows.enumerated()).map { i, row in line(i, row).any() })
            if r.streakWeeks > 0 {
                NoteBox("flag.fill", r.streakWeeks == 1 ? tr("1 week on goal") : tr("{0} weeks in a row on goal", r.streakWeeks), r.streakWeeks < 4 ? tr("4 in a row earns the crew badge.") : nil)
            }
        } actions: {
            ShareLink(item: tr("Our crew did {0} workouts together this week.", r.total) + " " + tr("Tracked with Ironcue · ironcue.app")) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel(tr("Share"))
        } bottom: {
            BigButton(sent ? tr("Cheer sent") : tr("Send a cheer to everyone"), enabled: !sent) { sent = true; Task { sent = await pm.cheerCrew() } }
            BigButton(tr("Same goal next week"), quiet: true) { dismiss() }
        }
        .onAppear { model.noteCrewWeeks(r.streakWeeks) }
    }

    private func line(_ i: Int, _ row: RecapRow) -> some View {
        let m = pm.crew?.members.first { $0.id == row.id }
        let sub: String = {
            if let rec = row.record { return tr("{0} record", tr(rec)) }
            if m?.back == true && row.id != pm.myId { return tr("Back after a break") }
            return row.done == 1 ? tr("1 workout") : tr("{0} workouts", row.done)
        }()
        return HStack(spacing: 12) {
            CrewAvatar(name: m?.name ?? "?", color: crewColor(i), size: 44)
            VStack(alignment: .leading, spacing: 2) { Text(row.id == pm.myId ? tr("You") : firstName(m?.name ?? "")).font(Typo.bodyBold).foregroundStyle(Brand.ink); Small(sub) }
            Spacer(minLength: 0)
            if row.hit { MiniPlate(text: "\(row.done)", gold: row.record != nil) } else { Small("\(row.done)") }
        }
        .padding(.vertical, 8).frame(minHeight: 64)
    }
}
