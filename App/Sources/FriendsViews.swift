import SwiftUI
import RepWiseCore

/// On the Together tab: friends training now and requests to join you. Opens the Friends screen.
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
                    if !friends.pendingRequests.isEmpty {
                        Text(tr("{0} asked to join you", friends.pendingRequests.map(\.name).joined(separator: ", ")))
                            .font(Typo.small.weight(.semibold)).foregroundStyle(Brand.blue)
                    }
                }
            }
        }
        .task { await friends.refresh() }
    }
}

/// "Priya wants to train with you": accept or decline (workout screen and Friends screen).
struct FriendRequestsCard: View {
    @Environment(FriendsModel.self) private var friends
    @Environment(AppModel.self) private var model
    var dark = false

    var body: some View {
        if !friends.pendingRequests.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(friends.pendingRequests) { r in
                    Text(tr("{0} wants to train with you", r.name)).font(Typo.headline).foregroundStyle(dark ? Focus.text : Brand.blueInk)
                    HStack {
                        Button(tr("Accept")) { model.answerFriend(r.userId, accept: true) }.buttonStyle(.borderedProminent)
                        Button(tr("Decline")) { model.answerFriend(r.userId, accept: false) }.buttonStyle(.bordered)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(dark ? Focus.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 18))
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

/// Friends: who can see you train, alerts, close friends, who's training now (ask to join), and block or report.
struct FriendsView: View {
    @Environment(FriendsModel.self) private var friends
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var goToWorkout: () -> Void = {}
    @State private var joining: IroncueAPI.LiveSession?
    @State private var reporting: String?

    var body: some View {
        NavigationStack {
            List {
                if let m = friends.message { Text(m).font(Typo.small).foregroundStyle(Brand.down) }
                if !friends.pendingRequests.isEmpty { Section { FriendRequestsCard().listRowInsets(EdgeInsets()) } }

                Section {
                    Picker(tr("Who can see me training"), selection: Binding(get: { friends.settings.visibility }, set: { friends.setVisibility($0) })) {
                        Text(tr("All friends")).tag("all")
                        Text(tr("Close friends only")).tag("close")
                        Text(tr("Nobody")).tag("nobody")
                    }
                    .pickerStyle(.inline)
                    if model.active != nil && friends.settings.visibility != "nobody" {
                        Toggle(isOn: Binding(get: { friends.invisible }, set: { friends.setInvisible($0) })) {
                            VStack(alignment: .leading) {
                                Text(tr("Go invisible for this workout"))
                                Text(tr("Friends won't see this one.")).font(Typo.small).foregroundStyle(Brand.muted)
                            }
                        }
                    }
                } header: { Text(tr("Who can see me training")) } footer: {
                    Text(tr("Friends are people you follow who follow you back, and your crew. They only see that you're training and your exercises, never where you are. They ask to join, and you accept or decline."))
                }

                Section {
                    Toggle(isOn: Binding(get: { friends.settings.notify }, set: { on in
                        if on { Task { _ = await Push.askAndRegister(); friends.setNotify(true) } } else { friends.setNotify(false) }
                    })) {
                        VStack(alignment: .leading) {
                            Text(tr("Tell me when friends start"))
                            Text(tr("At most one alert per friend a day, never at night.")).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                    }
                }

                if !friends.trainingNow.isEmpty {
                    Section(tr("Training now")) {
                        ForEach(friends.trainingNow) { f in
                            if let live = f.live {
                                let asked = friends.asked[live.session.id] ?? live.status
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(f.name).font(Typo.headline)
                                    if !live.session.plan.isEmpty {
                                        Text(live.session.plan.map { tr($0.exercise) }.joined(separator: " · ")).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(2)
                                    }
                                    switch asked {
                                    case "pending":
                                        HStack {
                                            Text(tr("Waiting for {0} to accept…", f.name)).font(Typo.small).foregroundStyle(Brand.muted)
                                            Spacer()
                                            Button(tr("Cancel")) { friends.cancelAsk(live.session.id) }.buttonStyle(.borderless)
                                        }
                                    case "declined":
                                        Text(tr("They can't take more people right now.")).font(Typo.small).foregroundStyle(Brand.muted)
                                    default:
                                        Button(tr("Ask to join")) { joining = live.session }.buttonStyle(.borderedProminent)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }

                Section {
                    if friends.loaded && friends.friends.isEmpty {
                        Text(tr("No friends yet. Follow people in Community; when they follow you back, they show up here. Your crew is here too."))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    ForEach(friends.friends) { f in
                        HStack {
                            Circle().fill(f.live != nil ? Brand.up : Brand.line).frame(width: 10, height: 10)
                            VStack(alignment: .leading) {
                                Text(f.name)
                                let sub = [f.username.map { "@\($0)" }, f.crew ? tr("Crew") : nil].compactMap { $0 }.joined(separator: " · ")
                                if !sub.isEmpty { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
                            }
                            Spacer()
                            Button { friends.setClose(f.id, !f.close) } label: {
                                Image(systemName: f.close ? "star.fill" : "star").foregroundStyle(f.close ? Brand.blue : Brand.muted)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(f.close ? tr("Remove {0} from close friends", f.name) : tr("Make {0} a close friend", f.name))
                            if let u = f.username {
                                Menu {
                                    Button(tr("Report")) { reporting = u }
                                    Button(tr("Block"), role: .destructive) {
                                        Task { _ = await SocialAPI.block(u, true); await friends.refresh() }
                                    }
                                } label: { Image(systemName: "ellipsis").foregroundStyle(Brand.muted).frame(width: 32, height: 32) }
                                .accessibilityLabel(tr("More for {0}", f.name))
                            }
                        }
                    }
                } header: { Text(tr("Your friends")) } footer: {
                    if !friends.friends.isEmpty { Text(tr("Tap the star to make someone a close friend.")) }
                }
            }
            .navigationTitle(tr("Friends"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
            .task { await friends.refresh() }
            .onChange(of: friends.friends) { _, list in
                // Opened from a notification: offer that session.
                guard let id = friends.openSession, let s = list.compactMap({ $0.live?.session }).first(where: { $0.id == id }) else { return }
                friends.openSession = nil
                joining = s
            }
            .sheet(item: $joining) { s in
                JoinFriendSheet(session: s, onJoined: { goToWorkout() })
            }
            .sheet(isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } })) {
                if let u = reporting {
                    ReportSheet { reason in Task { _ = await SocialAPI.report(postId: nil, username: u, reason: reason) } }
                }
            }
        }
    }
}

/// Before asking to join: your own plan or their workout; if theirs, jump in where they are or start from the
/// beginning; a recovery check; and whether it counts as your program day.
struct JoinFriendSheet: View {
    let session: IroncueAPI.LiveSession
    var onJoined: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var theirs = true
    @State private var fromStart = false
    @State private var count = false

    var body: some View {
        let check = model.joinCheck(session)
        let name = session.hostName.isEmpty ? tr("your friend") : session.hostName
        let canTheirs = model.active == nil && !session.plan.isEmpty
        NavigationStack {
            Form {
                Section {
                    Picker("", selection: $theirs) {
                        Text(tr("Do my own plan")).tag(false)
                        Text(tr("Do their workout")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text(theirs ? (canTheirs ? tr("Their exercises in their order, with your own weights (never copied from them).") : tr("Finish or discard your workout first."))
                         : tr("You see each other's sets live."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
                if theirs && canTheirs {
                    Section(tr("If they're already going")) {
                        Picker("", selection: $fromStart) {
                            Text(tr("Jump in where they are")).tag(false)
                            Text(tr("Start from the beginning")).tag(true)
                        }
                        .pickerStyle(.inline)
                        Text(fromStart ? tr("Their whole workout, in order.") : tr("Warm-up sets first; the exercises you missed come at the end."))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                        if let day = check.programDay {
                            Toggle(tr("Count this as your {0} day?", day), isOn: $count)
                        }
                    }
                    if !check.recovery.isEmpty {
                        Text(tr("You trained {0} in the last day. Go lighter, or do your own plan today.",
                                check.recovery.map { $0.label.lowercased() }.joined(separator: tr(" and "))))
                            .font(Typo.small).foregroundStyle(Brand.down)
                    }
                }
                Section {
                    Button(tr("Ask to join")) {
                        let t = theirs && canTheirs
                        model.askToJoinFriend(session, theirs: t, fromStart: fromStart, countAsProgram: t && count, then: onJoined)
                        dismiss()
                    }
                } footer: { Text(tr("{0} gets a request and can accept or decline.", name)) }
            }
            .navigationTitle(tr("Train with {0}", name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
            .onAppear { if !canTheirs { theirs = false } }
        }
        .presentationDetents([.medium, .large])
    }
}
