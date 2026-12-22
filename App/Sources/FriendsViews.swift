import SwiftUI
import RepWiseCore

/// "22 min" since a session started (server time, so a rough clock difference is fine).
private func minutesSince(_ ms: Int64) -> Int { max(0, Int((Int64(Date().timeIntervalSince1970 * 1000) - ms) / 60_000)) }

/// "Legs · 22 min" for a friend training now.
private func liveLine(_ s: IroncueAPI.LiveSession) -> String {
    [s.title.isEmpty ? nil : s.title, tr("{0} min", minutesSince(s.createdAt))].compactMap { $0 }.joined(separator: " · ")
}

/// "Asked 2 min ago" / "Asked just now".
private func askedAgo(_ at: Int64) -> String {
    guard at > 0 else { return tr("Waiting for you") }
    let m = minutesSince(at)
    return m < 1 ? tr("Asked just now") : tr("Asked {0} min ago", m)
}

private func visibilityLabel(_ v: String) -> String {
    switch v { case "all": return tr("Friends"); case "close": return tr("Close friends"); default: return tr("Off") }
}

/// A rounded card on the page background.
private struct CardBox<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }
}

private struct SectionLabel: View {
    let text: String
    var body: some View { Text(text.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 4) }
}

/// A friendly empty screen: what this is for, and one thing to do next.
struct EmptyStateCard: View {
    let title: String
    let message: String
    var action: String?
    var onAction: () -> Void = {}
    var secondary: String?
    var onSecondary: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Typo.headline).foregroundStyle(Brand.ink)
            Text(message).font(Typo.body).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            if action != nil || secondary != nil {
                HStack(spacing: 8) {
                    if let action { Button(action, action: onAction).buttonStyle(.borderedProminent) }
                    if let secondary { Button(secondary, action: onSecondary).buttonStyle(.bordered) }
                }
                .padding(.top, 4)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }
}

/// On the Crew screen: friends training now. Opens the Friends screen.
struct FriendsNowSection: View {
    @Environment(FriendsModel.self) private var friends

    var body: some View {
        Section {
            Button { friends.showFriends = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Friends training now")).font(Typo.headline).foregroundStyle(Brand.ink)
                    let now = friends.trainingNow
                    Text(friends.settings.visibility == "nobody" && now.isEmpty
                         ? tr("Train live with friends wherever they are. Off until you choose who can see you.")
                         : now.isEmpty ? tr("Nobody right now. You'll see friends here when they start.")
                         : tr("Training now: {0}", now.map(\.name).joined(separator: ", ")))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
        .task { await friends.refresh() }
    }
}

/// "Maya wants to train with you · Answer" (Community) or "Maya wants to join · Accept ✕" (workout). Closing only
/// hides the banner: the request waits on the Requests screen.
struct FriendRequestBanner: View {
    @Environment(FriendsModel.self) private var friends
    @Environment(AppModel.self) private var model
    var dark = false

    var body: some View {
        VStack(spacing: 8) {
            ForEach(friends.bannerRequests) { r in
                HStack(spacing: 10) {
                    Avatar(name: r.name, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name).font(Typo.label).foregroundStyle(dark ? Focus.text : Brand.blueInk).lineLimit(1)
                        Text(dark ? tr("wants to join") : tr("wants to train with you")).font(Typo.small).foregroundStyle(dark ? Focus.muted : Brand.blueInk)
                    }
                    Spacer(minLength: 4)
                    if dark {
                        Button(tr("Accept")) { model.answerFriend(r.userId, accept: true) }
                            .buttonStyle(.borderedProminent).tint(Focus.accent).foregroundStyle(Focus.onAccent)
                        NoMenu(name: r.name, dark: true) { never in model.answerFriend(r.userId, accept: false, never: never) }
                        Button { friends.hideRequest(r.userId) } label: {
                            Image(systemName: "xmark").foregroundStyle(Focus.muted).frame(width: 36, height: 36)
                        }
                        .accessibilityLabel(tr("Hide request from {0}", r.name))
                    } else {
                        Button(tr("Answer")) { friends.showRequests = true }.buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(dark ? Focus.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(dark ? Focus.border : Brand.blueBorder))
                .contentShape(Rectangle())
                .onTapGesture { friends.showRequests = true }
            }
            UndoNoBar(dark: dark)
        }
    }
}

/// "You said no to Sam · Undo", for a few seconds after saying no.
struct UndoNoBar: View {
    @Environment(FriendsModel.self) private var friends
    var dark = false

    var body: some View {
        if let no = friends.lastNo, let at = friends.lastNoAt {
            let ink = dark ? Focus.text : Brand.card
            HStack(spacing: 12) {
                // Seconds left to undo.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = max(0, FriendsModel.undoSeconds - Int(ctx.date.timeIntervalSince(at)))
                    ZStack {
                        Circle().stroke(ink.opacity(0.25), lineWidth: 2.5)
                        Circle().trim(from: 0, to: CGFloat(left) / CGFloat(FriendsModel.undoSeconds))
                            .stroke(dark ? Focus.accent : Brand.blueSoft, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                        Text("\(left)").font(Typo.caps).foregroundStyle(ink)
                    }
                    .frame(width: 28, height: 28)
                    .accessibilityLabel(tr("{0} seconds to undo", left))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("You said no to {0}", no.name)).font(Typo.label).foregroundStyle(ink)
                    Text(tr("Mistake? You can still let them in later.")).font(Typo.small).foregroundStyle(ink.opacity(0.8))
                }
                Spacer()
                Button(tr("Undo")) { friends.undoNo(no.userId) }.font(Typo.bodyBold).foregroundStyle(dark ? Focus.accent : Brand.blueSoft)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(dark ? Focus.control : Brand.ink, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

/// "No ▾": "No, not now" or "No, and don't ask me again" (stops their requests until you turn them back on in Privacy).
struct NoMenu: View {
    let name: String
    var dark = false
    let onNo: (_ never: Bool) -> Void

    var body: some View {
        Menu {
            Button(tr("No, not now")) { onNo(false) }
            Button(tr("No, and don't ask me again"), role: .destructive) { onNo(true) }
        } label: {
            HStack(spacing: 3) {
                Text(tr("No"))
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(Typo.label).foregroundStyle(dark ? Focus.text : Brand.ink)
            .padding(.horizontal, 10).frame(minHeight: 36)
            .background(dark ? Focus.control : Brand.card, in: RoundedRectangle(cornerRadius: 10))
        }
        .accessibilityLabel(tr("Say no to {0}", name))
        .accessibilityHint(tr("Choose not now, or don't ask me again. Don't ask again stops their requests until you turn them back on in Privacy."))
    }
}

/// "Priya moved on to Barbell Row." while training live with a friend.
struct LivePromptBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let text = model.livePrompt {
            HStack {
                Text(text).font(Typo.body).foregroundStyle(Focus.text)
                Spacer()
                Button(tr("OK")) { model.livePrompt = nil }.foregroundStyle(Focus.text)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Focus.control, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

/// Requests to join: waiting ones (Accept / No) and the ones you said no to in this workout (Let in). Closing a
/// banner only hides it; everything is here until you answer or your workout ends.
struct RequestsView: View {
    @Environment(FriendsModel.self) private var friends
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let m = friends.message { Text(m).font(Typo.small).foregroundStyle(Brand.down) }
                    if friends.mine == nil {
                        EmptyStateCard(title: tr("No requests right now"),
                                       message: tr("When you train and friends can see you, their requests to join show up here."))
                    } else if friends.pendingRequests.isEmpty && friends.declinedRequests.isEmpty {
                        EmptyStateCard(title: tr("No requests yet"),
                                       message: tr("Friends who see you training can ask to join. You'll get them here."))
                    }
                    if !friends.pendingRequests.isEmpty {
                        SectionLabel(text: tr("Waiting for you"))
                        CardBox(padding: 14) {
                            ForEach(Array(friends.pendingRequests.enumerated()), id: \.element.id) { i, r in
                                if i > 0 { Divider() }
                                HStack(spacing: 10) {
                                    Avatar(name: r.name, size: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.name).font(Typo.label).lineLimit(1)
                                        if r.quiet {
                                            Text(tr("Arrived quietly: you said no to them a few times lately")).font(Typo.small).foregroundStyle(Brand.muted)
                                        } else {
                                            TimelineView(.periodic(from: .now, by: 30)) { _ in
                                                Text(askedAgo(r.at)).font(Typo.small).foregroundStyle(Brand.muted)
                                            }
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Button(tr("Accept")) { model.answerFriend(r.userId, accept: true) }.buttonStyle(.borderedProminent)
                                    NoMenu(name: r.name) { never in model.answerFriend(r.userId, accept: false, never: never) }
                                }
                            }
                        }
                    }
                    if !friends.declinedRequests.isEmpty {
                        SectionLabel(text: tr("You said no"))
                        CardBox(padding: 14) {
                            ForEach(Array(friends.declinedRequests.enumerated()), id: \.element.id) { i, r in
                                if i > 0 { Divider() }
                                HStack(spacing: 10) {
                                    Avatar(name: r.name, size: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.name).font(Typo.label).lineLimit(1)
                                        Text(tr("This workout only")).font(Typo.small).foregroundStyle(Brand.muted)
                                    }
                                    Spacer(minLength: 4)
                                    Button(tr("Let in")) { model.answerFriend(r.userId, accept: true) }.buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                    Text(tr("\"Let in\" works until this workout ends. Closing a request only hides it: it waits here until you answer."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    UndoNoBar()
                }
                .padding(16)
            }
            .background(Brand.page)
            .navigationTitle(tr("Requests"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
            .task {
                while !Task.isCancelled {
                    await friends.refresh()
                    try? await Task.sleep(for: .seconds(30))
                }
            }
        }
    }
}

/// Three-way switch: Friends · Close friends · Off.
private struct VisibilitySwitch: View {
    let value: String
    let onChange: (String) -> Void
    var body: some View {
        HStack(spacing: 4) {
            ForEach(["all", "close", "nobody"], id: \.self) { v in
                let on = value == v
                Button { onChange(v) } label: {
                    Text(visibilityLabel(v)).font(on ? Typo.bodyBold : Typo.label)
                        .foregroundStyle(on ? Color.white : Brand.ink)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(on ? Brand.blue : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(4)
        .background(Brand.page, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
    }
}

private struct ToggleRow: View {
    let title: String
    let sub: String
    let on: Bool
    let onChange: (Bool) -> Void
    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: onChange)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.body)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
    }
}

/// Friends: who sees you training, alerts, close friends joining without asking, and your friends (star = close
/// friend; press and hold to block or report).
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
        guard joining == nil, let id = friends.openSession,
              let s = list.compactMap({ $0.live?.session }).first(where: { $0.id == id }) else { return }
        friends.openSession = nil
        joining = s
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let m = friends.message { Text(m).font(Typo.small).foregroundStyle(Brand.down) }
                    FriendRequestBanner()

                    CardBox {
                        Text(tr("Show me training to")).font(Typo.label)
                        VisibilitySwitch(value: friends.settings.visibility) { friends.setVisibility($0) }
                        Text(tr("They see that you're training and your exercises. Never where you are.")).font(Typo.small).foregroundStyle(Brand.muted)
                        Divider()
                        ToggleRow(title: tr("Friend alerts"), sub: tr("When they start or ask to join. Never at night."), on: friends.settings.notify) { on in
                            if on { Task { _ = await Push.askAndRegister(); friends.setNotify(true) } } else { friends.setNotify(false) }
                        }
                        Divider()
                        ToggleRow(title: tr("Close friends join without asking"), sub: tr("Fewer pop-ups during your sets"), on: friends.settings.closeAuto) { friends.setCloseAuto($0) }
                        if model.active != nil && friends.settings.visibility != "nobody" {
                            Divider()
                            ToggleRow(title: tr("Go invisible for this workout"), sub: tr("Friends won't see this one."), on: friends.invisible) { friends.setInvisible($0) }
                        }
                    }

                    SectionLabel(text: friends.friends.isEmpty ? tr("Your friends") : tr("Your friends · {0}", friends.friends.count))
                    if friends.loaded && friends.friends.isEmpty {
                        EmptyStateCard(title: tr("No friends yet"),
                                       message: tr("Follow people in Community. When they follow you back, they show up here. Your crew is here too."),
                                       action: tr("Find people"), onAction: { dismiss(); findPeople() })
                    }
                    if !friends.friends.isEmpty {
                        Text(tr("Star = close friend")).font(Typo.small).foregroundStyle(Brand.muted)
                        CardBox(padding: 14) {
                            ForEach(Array(friends.friends.enumerated()), id: \.element.id) { i, f in
                                if i > 0 { Divider() }
                                friendRow(f)
                            }
                        }
                    }
                    Text(tr("Friends are people you follow who follow you back, and your crew. Press and hold a name to block or report."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(16)
            }
            .background(Brand.page)
            .navigationTitle(tr("Training with friends"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
            .task { await friends.refresh() }
            .onChange(of: friends.friends) { _, list in offerOpenSession(list) }
            .onAppear { offerOpenSession(friends.friends) }
            .sheet(item: $joining) { s in
                JoinFriendSheet(session: s, onJoined: { goToWorkout() })
            }
            .sheet(isPresented: Binding(get: { friends.showRequests }, set: { friends.showRequests = $0 })) { RequestsView() }
            .sheet(isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } })) {
                if let u = reporting {
                    ReportSheet { reason in Task { _ = await SocialAPI.report(postId: nil, username: u, reason: reason) } }
                }
            }
        }
    }

    @ViewBuilder private func friendRow(_ f: IroncueAPI.Friend) -> some View {
        let live = f.live
        let asked = live.flatMap { friends.asked[$0.session.id] ?? $0.status }
        HStack(spacing: 10) {
            Avatar(name: f.name, size: 40, username: f.username)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.name).font(Typo.label).lineLimit(1)
                Group {
                    if live != nil, asked == "quiet" { Text(tr("{0} isn't taking anyone right now. They can still let you in.", f.name)) }
                    else if let live, asked == "pending" { Text(tr("Waiting for {0} to accept…", f.name)) }
                    else if let live { Text([tr("Training now"), live.session.title.isEmpty ? nil : live.session.title].compactMap { $0 }.joined(separator: " · ")) }
                    else if let u = f.username { Text("@\(u)") }
                    else if f.crew { Text(tr("Crew")) }
                }
                .font(Typo.small).foregroundStyle(live != nil ? Brand.up : Brand.muted)
            }
            Spacer(minLength: 4)
            if let live, asked == "pending" || asked == "quiet" {
                Button(tr("Cancel")) { friends.cancelAsk(live.session.id) }.buttonStyle(.borderless)
            } else if let live, asked == nil {
                Button(tr("Join")) { joining = live.session }.buttonStyle(.borderless)
            }
            Button { friends.setClose(f.id, !f.close) } label: {
                Image(systemName: f.close ? "star.fill" : "star").foregroundStyle(f.close ? Brand.blue : Brand.muted).frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(f.close ? tr("Remove {0} from close friends", f.name) : tr("Make {0} a close friend", f.name))
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .contextMenu {
            if let u = f.username {
                Button(tr("Report")) { reporting = u }
                Button(tr("Block"), role: .destructive) { Task { _ = await SocialAPI.block(u, true); await friends.refresh() } }
            }
        }
    }
}

/// Community home: friends training now (tap to join), who can see you, and a way to add friends.
struct TrainingNowStrip: View {
    @Environment(FriendsModel.self) private var friends
    var onAdd: () -> Void
    var goToWorkout: () -> Void
    @State private var joining: IroncueAPI.LiveSession?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("TRAINING NOW")).font(Typo.caps).foregroundStyle(Brand.muted)
                Spacer()
                Button { friends.showFriends = true } label: {
                    (Text(tr("Visible to: ")) + Text(visibilityLabel(friends.settings.visibility)).bold()).font(Typo.small)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    if friends.trainingNow.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr("Nobody right now")).font(Typo.label)
                            Text(tr("Friends show up here when they start a workout.")).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        .padding(12).frame(width: 220, alignment: .leading)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
                    }
                    ForEach(friends.trainingNow) { f in
                        if let live = f.live {
                            Button { joining = live.session } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    // Live dot: pulses next to friends training right now.
                                    Avatar(name: f.name, size: 36, username: f.username).overlay(alignment: .bottomTrailing) { LiveDot(size: 11).offset(x: 3, y: 3) }
                                    Text(f.name).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(1)
                                    let st = friends.asked[live.session.id] ?? live.status
                                    Text(st == "quiet" ? tr("Not taking anyone right now") : live.invited ? tr("Invited you") : liveLine(live.session))
                                        .font(Typo.small).foregroundStyle(st == "quiet" ? Brand.muted : Brand.up).lineLimit(2)
                                }
                                .padding(12).frame(width: 150, alignment: .leading)
                                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Button(action: onAdd) {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(.title2).foregroundStyle(Brand.link)
                            Text(tr("Add")).font(Typo.label).foregroundStyle(Brand.link)
                        }
                        .frame(width: 84, height: 96)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task { await friends.refresh() }
        .sheet(item: $joining) { s in JoinFriendSheet(session: s, onJoined: goToWorkout) }
    }
}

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

    var body: some View {
        let check = model.joinCheck(session)
        let at = session.plan.isEmpty ? 0 : min(max(check.hostIndex, 0), session.plan.count - 1)
        let open = model.active
        let picks: [Pick] = open == nil ? (session.plan.isEmpty ? [.plan, .routine, .empty] : [.theirs, .plan, .routine, .empty])
            : logged == 0 ? (session.plan.isEmpty ? [.keep] : [.theirs, .keep]) : (session.plan.isEmpty ? [.keep] : [.append, .keep])
        let chosen = pick.flatMap { picks.contains($0) ? $0 : nil } ?? picks[0]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Avatar(name: name, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Join {0}", name)).font(Typo.title).foregroundStyle(Brand.ink)
                            HStack(spacing: 6) {
                                Circle().fill(Brand.up).frame(width: 8, height: 8)
                                Text([tr("Training now"), session.title.isEmpty ? nil : session.title,
                                      at > 0 ? tr("exercise {0} of {1}", at + 1, session.plan.count) : nil].compactMap { $0 }.joined(separator: " · "))
                                    .font(Typo.small).foregroundStyle(Brand.up)
                            }
                        }
                    }
                    if open != nil && logged > 0 {
                        Text(tr("You've already started {0}: {1} sets logged. They're never deleted.", open?.title ?? "", logged))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Text(tr("WHICH WORKOUT?")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 4)
                    ForEach(picks, id: \.self) { p in option(p, selected: chosen == p, at: at) }
                    if chosen == .theirs {
                        if let day = check.programDay {
                            HStack {
                                Text(count ? tr("Counts as your {0} day", day) : tr("Doesn't count as a program day")).font(Typo.small)
                                Spacer()
                                Button(tr("Change")) { count.toggle() }.font(Typo.label)
                            }
                        }
                        if !check.recovery.isEmpty {
                            Text(tr("You trained {0} yesterday. Go lighter.", check.recovery.map { $0.label.lowercased() }.joined(separator: tr(" and "))))
                                .font(Typo.small).foregroundStyle(Brand.behind)
                        }
                    }
                    if !crew && friends.friends.first(where: { $0.id == session.hostId })?.live?.invited != true {
                        Text(tr("{0} gets a request and says yes or no.", name)).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .padding(16)
            }
            .background(Brand.page)
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: buttonTitle(chosen), enabled: chosen != .routine || routineId != nil) { join(chosen, check: check) }
                    .padding(16).background(Brand.page)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func choice(_ p: Pick) -> AppModel.JoinChoice {
        switch p {
        case .theirs: return .theirs(fromStart: fromStart)
        case .plan: return .plan
        case .routine: return routineId.map { .routine($0) } ?? .plan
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

    @ViewBuilder private func option(_ p: Pick, selected: Bool, at: Int) -> some View {
        let open = model.active
        let (title, sub, thumbs): (String, String, [String]) = {
            switch p {
            case .theirs:
                return (tr("{0}'s workout", name) + (session.title.isEmpty ? "" : " · " + session.title),
                        open != nil ? tr("Replaces {0}. You haven't logged anything yet.", open?.title ?? "")
                                    : tr("Their exercises, your own weights. An extra session: your program waits."),
                        session.plan.prefix(3).map(\.exercise))
            case .plan:
                let p = model.plan
                return (tr("Your plan for today") + (p.map { " · " + $0.title } ?? ""),
                        [model.programView.flatMap { $0.locked ? nil : $0.program.name }, tr("you'll see each other's sets")].compactMap { $0 }.joined(separator: " · "),
                        (p?.items ?? []).prefix(3).map(\.exercise.name))
            case .routine:
                return (tr("One of your routines"), model.routines.isEmpty ? tr("You don't have any routines yet") : model.routines.prefix(3).map(\.name).joined(separator: ", "), [])
            case .empty:
                return (tr("Empty workout"), tr("Add exercises as you go"), [])
            case .keep:
                return (tr("Keep {0}", open?.title ?? tr("your workout")), tr("The workout you have open. You'll see each other's sets."), [])
            case .append:
                return (tr("Add their exercises after yours"), tr("Your sets stay. Their exercises come next."), session.plan.prefix(3).map(\.exercise))
            }
        }()
        VStack(alignment: .leading, spacing: 10) {
            Button { pick = p } label: {
                HStack(spacing: 12) {
                    if thumbs.isEmpty {
                        Image(systemName: p == .routine ? "list.bullet.rectangle" : p == .empty ? "plus" : "figure.strengthtraining.traditional")
                            .font(.title3).foregroundStyle(Brand.link).frame(width: 44, height: 44)
                    } else {
                        HStack(spacing: 3) { ForEach(Array(thumbs.enumerated()), id: \.offset) { _, n in ExerciseThumb(name: n, size: 26) } }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(2)
                        Text(sub).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(3)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle").foregroundStyle(selected ? Brand.blue : Brand.muted)
                }
            }
            .buttonStyle(.plain)
            .disabled(p == .routine && model.routines.isEmpty)
            if selected && p == .theirs && at > 0 {
                Picker(tr("Start"), selection: $fromStart) {
                    Text(tr("Start where they are")).tag(false)
                    Text(tr("From the beginning")).tag(true)
                }
                .pickerStyle(.segmented)
            }
            if selected && p == .routine && !model.routines.isEmpty {
                Picker(tr("Routine"), selection: Binding(get: { routineId ?? model.routines[0].id }, set: { routineId = $0 })) {
                    ForEach(model.routines) { r in Text(r.name).tag(r.id) }
                }
                .pickerStyle(.menu)
                .onAppear { if routineId == nil { routineId = model.routines.first?.id } }
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? Brand.blue : Brand.line, lineWidth: selected ? 2 : 1))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// "First week: 3 workouts": dots for each workout, days left, and a short "done" card for a few days after. Hidden
/// for anyone who isn't new, and when the week ends without 3 (it just goes away).
struct FirstWeekCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let s = model.firstWeek {
            let done = s.phase == .done
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("FIRST WEEK CHALLENGE")).font(Typo.caps).foregroundStyle(done ? Brand.up : Brand.blueInk)
                    Text(done ? tr("Done! 3 workouts in your first week.") : tr("{0} workouts this week", s.target))
                        .font(Typo.headline).foregroundStyle(done ? Brand.ink : Brand.blueInk)
                    Text(done ? tr("That's a habit starting. Keep the rhythm going.")
                         : s.done == 0 ? tr("{0} days left. Your first one counts.", s.daysLeft)
                         : s.daysLeft == 1 ? tr("{0} of {1} done · last day", s.done, s.target)
                         : tr("{0} of {1} done · {2} days left", s.done, s.target, s.daysLeft))
                        .font(Typo.small).foregroundStyle(done ? Brand.muted : Brand.blueInk)
                }
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    ForEach(0..<s.target, id: \.self) { i in
                        let filled = i < s.done
                        let c = done ? Brand.up : Brand.blue
                        ZStack {
                            Circle().fill(filled ? c : Color.clear)
                            Circle().stroke(filled ? c : Brand.blueBorder, lineWidth: 2)
                            if filled { Image(systemName: "checkmark").font(.caption2.bold()).foregroundStyle(.white) }
                        }
                        .frame(width: 22, height: 22)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("{0} of {1} workouts", s.done, s.target))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(done ? Brand.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(done ? Brand.line : Brand.blueBorder))
        }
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
        let crew = friends.friends.filter(\.crew)
        let mutual = friends.friends.filter { !$0.crew }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("Train together")).font(Typo.title).foregroundStyle(Brand.ink)
                    Text(open == nil ? tr("Each of you uses your own weights and sees the other's sets live.")
                         : tr("Invite people to join this workout live. Each of you uses your own weights."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    if open == nil {
                        Text(tr("1 · WHAT ARE YOU TRAINING?")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 4)
                        workoutOption(.plan)
                        workoutOption(.routine)
                        workoutOption(.empty)
                    }
                    Text(open == nil ? tr("2 · WHO'S INVITED?") : tr("WHO'S INVITED?")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 6)
                    if friends.loaded && friends.friends.isEmpty {
                        Text(tr("Nobody to invite yet. Your crew and people you both follow show up here.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    if !crew.isEmpty {
                        Text(tr("YOUR CREW")).font(Typo.caps).foregroundStyle(Brand.muted)
                        ForEach(crew) { f in person(f, sub: tr("Your crew")) }
                    }
                    if !mutual.isEmpty {
                        Text(tr("PEOPLE YOU BOTH FOLLOW")).font(Typo.caps).foregroundStyle(Brand.muted)
                        ForEach(mutual) { f in person(f, sub: tr("You both follow each other")) }
                    }
                    Text(tr("They can do your workout or their own. Up to 5 people.")).font(Typo.small).foregroundStyle(Brand.muted)
                    if let m = friends.message { Text(m).font(Typo.small).foregroundStyle(Brand.down) }
                }
                .padding(16)
            }
            .background(Brand.page)
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: buttonTitle, enabled: open == nil || !chosen.isEmpty) {
                    let start: AppModel.StartChoice = pick == .plan ? .plan : pick == .empty ? .empty : (routineId ?? model.routines.first?.id).map { .routine($0) } ?? .plan
                    model.inviteToTrain(Array(chosen), start: start, then: onStarted)
                    dismiss()
                }
                .padding(16).background(Brand.page)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
            .task { await friends.refresh() }
            .onAppear { chosen = preselect }
        }
    }

    private var buttonTitle: String {
        let names = friends.friends.filter { chosen.contains($0.id) }.map(\.name)
        if model.active != nil { return names.count == 1 ? tr("Invite 1 person") : tr("Invite {0} people", names.count) }
        let what = pick == .plan ? (model.plan?.title ?? tr("your workout")) : pick == .empty ? tr("an empty workout") : (model.routines.first { $0.id == (routineId ?? model.routines.first?.id) }?.name ?? tr("your routine"))
        if names.isEmpty { return tr("Start {0}", what) }
        return names.count == 1 ? tr("Start {0} and invite {1}", what, names[0]) : tr("Start {0} and invite {1} people", what, names.count)
    }

    private func workoutOption(_ p: Pick) -> some View {
        let selected = pick == p
        let plan = model.plan
        let (title, sub): (String, String) = {
            switch p {
            case .plan: return (tr("Today's plan") + (plan.map { " · " + $0.title } ?? ""),
                                [model.programView.flatMap { $0.locked ? nil : $0.program.name }, plan.map { tr("{0} exercises", $0.items.count) }].compactMap { $0 }.joined(separator: " · "))
            case .routine: return (tr("A routine"), model.routines.isEmpty ? tr("You don't have any routines yet") : tr("Pick one of your {0} routines", model.routines.count))
            case .empty: return (tr("Empty workout"), tr("Add exercises as you go"))
            }
        }()
        return VStack(alignment: .leading, spacing: 8) {
            Button { pick = p } label: {
                HStack(spacing: 12) {
                    if p == .plan, let plan, !plan.items.isEmpty {
                        HStack(spacing: 3) { ForEach(Array(plan.items.prefix(3).enumerated()), id: \.offset) { _, i in ExerciseThumb(name: i.exercise.name, size: 26) } }
                    } else {
                        Image(systemName: p == .routine ? "list.bullet.rectangle" : "plus").font(.title3).foregroundStyle(Brand.link).frame(width: 44, height: 44)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                        Text(sub).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle").foregroundStyle(selected ? Brand.blue : Brand.muted)
                }
            }
            .buttonStyle(.plain)
            .disabled(p == .routine && model.routines.isEmpty)
            if selected && p == .routine && !model.routines.isEmpty {
                Picker(tr("Routine"), selection: Binding(get: { routineId ?? model.routines[0].id }, set: { routineId = $0 })) {
                    ForEach(model.routines) { r in Text(r.name).tag(r.id) }
                }
                .pickerStyle(.menu)
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(selected ? Brand.blue : Brand.line, lineWidth: selected ? 2 : 1))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func person(_ f: IroncueAPI.Friend, sub: String) -> some View {
        let on = chosen.contains(f.id)
        return Button {
            if on { chosen.remove(f.id) } else if chosen.count < 5 { chosen.insert(f.id) }
        } label: {
            HStack(spacing: 12) {
                Avatar(name: f.name, size: 40, username: f.username)
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? Brand.blue : Brand.muted)
            }
            .frame(minHeight: 52)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}
