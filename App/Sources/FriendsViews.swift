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
        if let no = friends.lastNo {
            HStack {
                Text(tr("You said no to {0}", no.name)).font(Typo.body).foregroundStyle(dark ? Focus.text : Brand.card)
                Spacer()
                Button(tr("Undo")) { friends.undoNo(no.userId) }.font(Typo.bodyBold).foregroundStyle(dark ? Focus.accent : Brand.blueSoft)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(dark ? Focus.control : Brand.ink, in: RoundedRectangle(cornerRadius: 14))
        }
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
                                        TimelineView(.periodic(from: .now, by: 30)) { _ in
                                            Text(askedAgo(r.at)).font(Typo.small).foregroundStyle(Brand.muted)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Button(tr("Accept")) { model.answerFriend(r.userId, accept: true) }.buttonStyle(.borderedProminent)
                                    Button(tr("No")) { model.answerFriend(r.userId, accept: false) }.buttonStyle(.borderless)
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
                    Text(tr("Closing a request only hides it. It waits here until you answer or your workout ends. Open this from the bell on your workout screen or Community."))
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
            .navigationTitle(tr("Friends"))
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
            Avatar(name: f.name, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.name).font(Typo.label).lineLimit(1)
                Group {
                    if let live, asked == "pending" { Text(tr("Waiting for {0} to accept…", f.name)) }
                    else if let live { Text([tr("Training now"), live.session.title.isEmpty ? nil : live.session.title].compactMap { $0 }.joined(separator: " · ")) }
                    else if let u = f.username { Text("@\(u)") }
                    else if f.crew { Text(tr("Crew")) }
                }
                .font(Typo.small).foregroundStyle(live != nil ? Brand.up : Brand.muted)
            }
            Spacer(minLength: 4)
            if let live, asked == "pending" {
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
                                    Avatar(name: f.name, size: 36)
                                    Text(f.name).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(1)
                                    Text(liveLine(live.session)).font(Typo.small).foregroundStyle(Brand.up).lineLimit(1)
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
                            Image(systemName: "plus").font(.title2).foregroundStyle(Brand.blue)
                            Text(tr("Add")).font(Typo.label).foregroundStyle(Brand.blue)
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

/// Join a friend: their workout (their exercises, your own weights) or side by side (your plan); where you start, a
/// recovery check, and whether it counts as your program day. They get a request and say yes or no.
struct JoinFriendSheet: View {
    let session: IroncueAPI.LiveSession
    var onJoined: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var theirs = true
    @State private var fromStart = false
    @State private var count = true

    var body: some View {
        let check = model.joinCheck(session)
        let name = session.hostName.isEmpty ? tr("your friend") : session.hostName
        let canTheirs = model.active == nil && !session.plan.isEmpty
        let at = session.plan.isEmpty ? 0 : min(max(check.hostIndex, 0), session.plan.count - 1)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Avatar(name: name, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(Typo.title)
                            Text([session.title.isEmpty ? nil : session.title,
                                  at > 0 ? tr("on exercise {0} of {1}", at + 1, session.plan.count) : nil,
                                  tr("{0} min", minutesSince(session.createdAt))].compactMap { $0 }.joined(separator: " · "))
                                .font(Typo.body).foregroundStyle(Brand.muted)
                        }
                    }
                    if !session.plan.isEmpty {
                        session.plan.enumerated().reduce(Text("")) { acc, e in
                            let sep = e.offset > 0 ? Text(" · ") : Text("")
                            let t = Text(tr(e.element.exercise))
                            return acc + sep + (e.offset == at && at > 0 ? t.bold().foregroundColor(Brand.ink) : t)
                        }
                        .font(Typo.body).foregroundStyle(Brand.muted)
                    }

                    option(selected: theirs && canTheirs, enabled: canTheirs, title: tr("Join their workout"),
                           sub: canTheirs ? tr("Their exercises, your own weights") : tr("Finish or discard your workout first.")) { theirs = true }
                    option(selected: !theirs || !canTheirs, enabled: true, title: tr("Train side by side"), sub: tr("Your plan, see each other's sets")) { theirs = false }

                    if theirs && canTheirs {
                        CardBox(padding: 14) {
                            if let day = check.programDay {
                                HStack {
                                    Text(count ? tr("Counts as your {0} day", day) : tr("Doesn't count as a program day"))
                                    Spacer()
                                    Button(tr("Change")) { count.toggle() }.buttonStyle(.borderless)
                                }
                                .font(Typo.body)
                            }
                            if !check.recovery.isEmpty {
                                Text(tr("You trained {0} yesterday. Go lighter.", check.recovery.map { $0.label.lowercased() }.joined(separator: tr(" and "))))
                                    .font(Typo.body).foregroundStyle(Brand.behind)
                            }
                            if at > 0 {
                                HStack {
                                    Text(fromStart ? tr("You'll start from the beginning") : tr("You'll start at {0}, after a warm-up", tr(session.plan[at].exercise)))
                                    Spacer()
                                    Button(fromStart ? tr("Where they are") : tr("From the start")) { fromStart.toggle() }.buttonStyle(.borderless)
                                }
                                .font(Typo.body)
                            }
                        }
                    }
                    Text(tr("{0} gets a request and says yes or no.", name)).font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(16)
            }
            .background(Brand.page)
            .safeAreaInset(edge: .bottom) {
                Button {
                    let t = theirs && canTheirs
                    model.askToJoinFriend(session, theirs: t, fromStart: fromStart, countAsProgram: t && count && check.programDay != nil, then: onJoined)
                    dismiss()
                } label: { Text(tr("Ask to join")).font(Typo.bodyBold).frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.borderedProminent)
                .padding(16)
                .background(Brand.page)
            }
            .navigationTitle(tr("Join a friend"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
            .onAppear { if !canTheirs { theirs = false } }
        }
    }

    private func option(selected: Bool, enabled: Bool, title: String, sub: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.label).foregroundStyle(enabled ? (selected ? Brand.blueInk : Brand.ink) : Brand.muted)
                Text(sub).font(Typo.small).foregroundStyle(selected ? Brand.blueInk : Brand.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Brand.blue : Brand.line, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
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
