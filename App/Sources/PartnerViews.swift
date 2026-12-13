import SwiftUI
import CoreImage.CIFilterBuiltins
import RepWiseCore

/// The Together tab: your training partner or crew, in one place.
struct TogetherView: View {
    @Environment(PartnerModel.self) private var partnerModel
    @Environment(AppModel.self) private var model
    var goToWorkout: () -> Void = {}
    var openPro: () -> Void = {}
    /// Inside the Community tab's Crew section (which has its own navigation).
    var embedded = false
    @State private var code = ""
    @State private var confirmLeave = false
    @State private var removing: IroncueAPI.Member?
    @State private var together = false
    @ViewBuilder private func wrap<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        if embedded { c() } else { NavigationStack { c() } }
    }

    var body: some View {
        let pm = partnerModel
        wrap {
            List {
                if let m = pm.message {
                    Text(m).font(Typo.small).foregroundStyle(Brand.down)
                }
                if !pm.signedIn {
                    Section {
                        Text(tr("Train together")).font(Typo.headline)
                        Text(tr("Train with your partner or a small crew. See each other's workouts, share a weekly goal, and train together live, each with your own weights."))
                            .font(Typo.body).foregroundStyle(Brand.muted)
                        Text(tr("Sign in with Apple from Account to use partner mode.")).font(Typo.small).foregroundStyle(Brand.muted)
                        if pm.pendingCode != nil {
                            Text(tr("Sign in to join the crew you were invited to.")).font(Typo.small).foregroundStyle(Brand.blueInk)
                        }
                    }
                } else {
                    FriendsNowSection()
                    if let pending = pm.pendingCode { pendingSection(pending) }
                    if let crew = pm.crew {
                        membersSection(crew)
                        Section {
                            Toggle(tr("Share my workouts with the crew"), isOn: Binding(get: { pm.shareSummaries }, set: { pm.shareSummaries = $0 }))
                        }
                        if let invite = pm.invite, pm.hasRoom { InviteSection(invite: invite) }
                        Section {
                            JoinLiveCard(goToWorkout: goToWorkout).listRowInsets(EdgeInsets())
                            if pm.live == nil && pm.liveAvailable == nil {
                                Text(tr("Train together")).font(Typo.headline)
                                Text(model.active != nil
                                     ? tr("Your crew can join your session: each of you does your own workout, or they can do yours. You'll see each other's sets live.")
                                     : tr("Starts today's workout and invites your crew. Each of you does your own workout with your own weights, and you see each other's sets live."))
                                    .font(Typo.body).foregroundStyle(Brand.muted)
                                PrimaryButton(title: tr("Start training together"), enabled: !pm.busy) { together = true }
                            } else if pm.live != nil && model.active == nil {
                                // In a session without a workout (it was discarded or finished): leave, so a new one can start.
                                Text(tr("You're still in the train-together session, but your workout has ended.")).font(Typo.headline)
                                PrimaryButton(title: tr("Leave the session")) { pm.leaveAfterWorkout() }
                            } else if pm.live != nil {
                                Text(tr("You're training together now.")).font(Typo.headline)
                                PrimaryButton(title: tr("Back to the workout")) { goToWorkout() }
                            }
                        }
                        goalSection(crew)
                        LeaderboardSection(crew: crew)
                        CrewProgramSection(crew: crew)
                        if crew.sync != nil && crew.program == nil { SyncSection(crew: crew) }
                        Section(tr("Recent workouts")) {
                            let others = pm.feed.filter { $0.userId != pm.myId }.prefix(12)
                            if others.isEmpty {
                                Text(tr("Nothing yet. Workouts show here once they finish one.")).font(Typo.body).foregroundStyle(Brand.muted)
                            }
                            ForEach(Array(others)) { item in
                                VStack(alignment: .leading, spacing: 2) {
                                    let who = crew.members.first { $0.id == item.userId }?.name
                                    let title = item.cardio ? (item.sport == "ride" ? tr("Ride") : tr("Run")) : (item.title.isEmpty ? tr("Workout") : item.title)
                                    Text([who, title, shortDate(item.startedAt)].compactMap { $0 }.joined(separator: " · ")).font(Typo.label)
                                    if item.cardio {
                                        Text([tr("{0} min", item.minutes), item.distanceKm.map { Units.distance($0) }].compactMap { $0 }.joined(separator: " · "))
                                            .font(Typo.small).foregroundStyle(Brand.muted)
                                    } else {
                                        Text(tr("{0} min · {1} sets", item.minutes, item.sets)).font(Typo.small).foregroundStyle(Brand.muted)
                                    }
                                    ForEach(item.exercises.prefix(4), id: \.self) { e in Text("\(tr(e.name)) · \(e.best)").font(Typo.small) }
                                    ForEach(item.records.prefix(3), id: \.self) { r in Text("🏆 \(r)").font(Typo.small).foregroundStyle(Brand.up) }
                                }
                            }
                        }
                        Section {
                            Button(crew.members.count <= 2 ? tr("Unlink {0}", crew.othersLabel(pm.myId)) : tr("Leave the crew"), role: .destructive) { confirmLeave = true }
                        }
                    } else {
                        startSection()
                        if let invite = pm.invite { InviteSection(invite: invite) }
                        Section(tr("Have a code?")) {
                            TextField(tr("Invite code"), text: $code)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .font(Typo.headline)
                            PrimaryButton(title: tr("Join"), enabled: !pm.busy && code.filter { $0.isLetter || $0.isNumber }.count == 8) {
                                pm.join(code: code)
                            }
                        }
                    }
                }
            }
            .navigationTitle(embedded ? tr("Community") : tr("Together"))
            .sheet(isPresented: Binding(get: { pm.justJoined && pm.crew != nil }, set: { if !$0 { pm.justJoined = false } })) {
                if let c = pm.crew {
                    CrewWelcomeView(crew: c, myId: pm.myId,
                                    share: Binding(get: { pm.shareSummaries }, set: { pm.shareSummaries = $0 }),
                                    onStart: { pm.justJoined = false; goToWorkout() })
                }
            }
            .task { await pm.refresh() }
            .refreshable { await pm.refresh() }
            // Start training together: your workout, then invite your crew (already ticked) or people you both follow.
            .sheet(isPresented: $together) {
                TrainTogetherSheet(preselect: Set((pm.crew?.members ?? []).map(\.id).filter { $0 != pm.myId }), onStarted: goToWorkout)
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
    }

    @ViewBuilder
    private func pendingSection(_ code: String) -> some View {
        let pm = partnerModel
        Section {
            Text(tr("You've been invited to a crew")).font(Typo.headline).foregroundStyle(Brand.blueInk)
            Text(pm.crew != nil ? tr("You're already in a crew. Leave it first to join this one.") : tr("Join to share workouts, a weekly goal and live sessions."))
                .font(Typo.body).foregroundStyle(Brand.muted)
            PrimaryButton(title: tr("Join"), enabled: !pm.busy && pm.crew == nil) { pm.join(code: code) }
            Button(tr("Not now")) { pm.pendingCode = nil }.frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func startSection() -> some View {
        let pm = partnerModel
        Section {
            Image(systemName: "person.3.fill").font(.title2).foregroundStyle(Brand.blue)
                .frame(width: 56, height: 56).background(Brand.blueSoft, in: Circle())
            Text(tr("Train together")).font(Typo.title)
            Text(tr("Invite up to 2 friends for free, or up to 5 if you have Pro. Members never pay. Everyone keeps their own weights.")).font(Typo.body).foregroundStyle(Brand.muted)
            if pm.invite == nil {
                PrimaryButton(title: tr("Invite someone"), enabled: !pm.busy) { pm.createInvite() }
            }
            if !model.pro {
                Button(tr("Free: 1 partner. Pro: crews of up to 6.")) { openPro() }.font(Typo.small).tint(Brand.link)
            }
        }
    }

    @ViewBuilder
    private func membersSection(_ crew: IroncueAPI.Crew) -> some View {
        let pm = partnerModel
        Section {
            ForEach(crew.members) { m in
                HStack(spacing: 12) {
                    Text(String(m.name.prefix(1)).uppercased()).font(Typo.headline).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(Brand.blue, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.id == pm.myId ? tr("{0} (you)", m.name) : m.name).font(Typo.body)
                        Text((m.id == crew.ownerId ? tr("Owner") + " · " : "") + tr("Joined {0}", shortDate(m.since)))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    if pm.isOwner && m.id != pm.myId {
                        Button(tr("Remove")) { removing = m }.font(Typo.small).tint(Brand.down).buttonStyle(.borderless)
                    }
                }
            }
            if pm.hasRoom && pm.invite == nil {
                Button(tr("Invite someone")) { pm.createInvite() }.disabled(pm.busy)
            } else if !pm.hasRoom && pm.isOwner && !model.pro {
                Button(tr("Want a bigger crew? Pro lets you have up to 6 people.")) { openPro() }.font(Typo.small).tint(Brand.link)
            }
        } header: {
            HStack {
                Text(crew.members.count <= 2 ? tr("Your training partner") : tr("Your crew"))
                Spacer()
                Text(tr("{0} of {1}", crew.members.count, crew.maxMembers))
            }
        }
    }

    @ViewBuilder
    private func goalSection(_ crew: IroncueAPI.Crew) -> some View {
        let p = CrewGoals.compute(partnerModel.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) },
                                  members: crew.members.map(\.id), weeklyGoal: crew.weeklyGoal,
                                  now: Int64(Date().timeIntervalSince1970 * 1000), since: crew.createdAt)
        Section(tr("Weekly goal")) {
            Stepper(value: Binding(get: { p.weeklyGoal }, set: { partnerModel.setWeeklyGoal($0) }), in: 1...42) {
                Text(tr("{0} sessions a week together", p.weeklyGoal)).font(Typo.body)
            }
            ProgressView(value: min(1, Double(p.total) / Double(p.weeklyGoal))).tint(p.weekDone ? Brand.up : Brand.blue)
            Text(p.weekDone ? tr("Goal reached this week: {0} of {1}!", p.total, p.weeklyGoal) : tr("This week: {0} of {1}", p.total, p.weeklyGoal))
                .font(Typo.small).foregroundStyle(p.weekDone ? Brand.up : Brand.muted)
            Text(crew.members.map { "\($0.id == partnerModel.myId ? tr("you") : $0.name) \(p.perMember[$0.id] ?? 0)" }.joined(separator: " · "))
                .font(Typo.small).foregroundStyle(Brand.muted)
            if p.sharedDays > 0 {
                Text(tr("Trained on the same day {0} times this week", p.sharedDays)).font(Typo.small).foregroundStyle(Brand.muted)
            }
            HStack(spacing: 12) {
                stat("🔥 \(p.streakWeeks)", tr("week streak"))
                stat("\(p.monthTotal)/\(p.monthTarget)", tr("monthly challenge"))
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Typo.title).foregroundStyle(Brand.blueInk)
            Text(label).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// The invite: share the link, show a QR code to scan at the gym, or read out the code.
struct InviteSection: View {
    @Environment(PartnerModel.self) private var pm
    let invite: IroncueAPI.Invite
    @State private var showQR = false

    private var url: URL { URL(string: invite.url.isEmpty ? "https://ironcue.app/join/?c=\(invite.code)" : invite.url)! }

    var body: some View {
        Section(tr("Invite to your crew")) {
            Text(tr("Send the link, or let them scan the QR code. It works for 7 days, for {0} more people.", max(1, invite.maxMembers - invite.members)))
                .font(Typo.small).foregroundStyle(Brand.muted)
            ShareLink(item: url, message: Text(tr("Train with me on Ironcue! Join my crew: {0}", url.absoluteString))) {
                Label(tr("Share invite link"), systemImage: "square.and.arrow.up")
            }
            Button { showQR.toggle() } label: {
                Label(showQR ? tr("Hide QR code") : tr("Show QR code"), systemImage: "qrcode")
            }
            if showQR, let img = QRCode.image(url.absoluteString) {
                Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                    .frame(width: 220, height: 220).padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(tr("QR code for the invite link"))
            }
            HStack {
                Text(tr("Code")).font(Typo.small).foregroundStyle(Brand.muted)
                Text(String(invite.code.prefix(4)) + "-" + String(invite.code.suffix(4))).font(Typo.title).foregroundStyle(Brand.blue)
                    .accessibilityLabel(invite.code.map(String.init).joined(separator: " "))
                Spacer()
                Button(tr("New link")) { pm.createInvite(fresh: true) }.disabled(pm.busy).buttonStyle(.borderless)
            }
        }
    }
}

/// A small QR code to ironcue.app on a white rounded tile (for share images).
struct ShareQR: View {
    var size: CGFloat = 56
    var body: some View {
        if let img = QRCode.image("https://ironcue.app") {
            Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                .frame(width: size, height: size).padding(size * 0.08)
                .background(.white, in: RoundedRectangle(cornerRadius: size * 0.14))
                .accessibilityLabel("ironcue.app")
        }
    }
}

enum QRCode {
    static func image(_ text: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private func shortDate(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
}

/// Shown when your partner has started a session you haven't joined (or you can rejoin yours).
struct JoinLiveCard: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    var dark = false
    var goToWorkout: () -> Void = {}
    @State private var joining: IroncueAPI.LiveSession?

    var body: some View {
        if let s = pm.liveAvailable, pm.live?.id != s.id {
            let fromPartner = s.hostId != pm.myId
            VStack(alignment: .leading, spacing: 8) {
                Text(fromPartner ? tr("{0} started training together", s.hostName.isEmpty ? tr("Your partner") : s.hostName)
                     : tr("Your train-together session is open"))
                    .font(Typo.headline).foregroundStyle(dark ? Focus.text : Brand.blueInk)
                if !s.plan.isEmpty {
                    Text(s.plan.map { tr($0.exercise) }.joined(separator: " · ")).font(Typo.small)
                        .foregroundStyle(dark ? Focus.muted : Brand.muted).lineLimit(2)
                }
                if fromPartner {
                    // Pick which workout: theirs, your plan, a routine, empty (or keep / add to the one you have open).
                    PrimaryButton(title: tr("Join {0}", s.hostName.isEmpty ? tr("your partner") : s.hostName)) { joining = s }
                } else {
                    PrimaryButton(title: tr("Rejoin")) { model.joinTrainTogether(s, choice: model.active == nil ? .plan : .keep, then: goToWorkout) }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(dark ? Focus.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 18))
            .sheet(item: $joining) { j in JoinFriendSheet(session: j, crew: true, onJoined: goToWorkout) }
        }
    }
}

private func loadText(_ s: LiveSetDone) -> String { s.weightKg > 0 ? "\(Units.w(s.weightKg)) × \(s.reps)" : tr("{0} reps", s.reps) }

/// "Bench press · set 3 of 4"
private func whereText(_ p: LiveProgress) -> String {
    guard let cur = p.current else { return tr("Getting started") }
    let ex = tr(cur)
    if let of = p.currentOf { return p.currentDone >= of ? tr("{0} · done", ex) : tr("{0} · set {1} of {2}", ex, p.currentDone + 1, of) }
    return tr("{0} · set {1}", ex, p.currentDone + 1)
}

private func mmss(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }

/// Strip at the top of the live workout while training together. Tap someone to see their whole workout.
struct LiveStripView: View {
    @Environment(PartnerModel.self) private var pm
    @State private var openId: String?
    @State private var expanded = false

    var body: some View {
        if pm.live != nil {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let others = pm.crewLive(now: ctx.date)
                VStack(alignment: .leading, spacing: 8) {
                    Button { withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() } } label: {
                        HStack(spacing: 8) {
                            Text(title(others))
                                .font(Typo.label).foregroundStyle(Focus.text).lineLimit(1)
                            Spacer()
                            Image(systemName: expanded ? "chevron.up" : "chevron.down").foregroundStyle(Focus.muted)
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expanded ? tr("Hide training together") : tr("Show training together"))
                    if expanded {
                    ForEach(others, id: \.progress.userId) { entry in
                        let p = entry.progress
                        Button { openId = p.userId } label: {
                            HStack(alignment: .center, spacing: 10) {
                                Circle().fill(entry.online ? Focus.done : Focus.muted).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).font(Typo.label).foregroundStyle(Focus.text)
                                    Text(p.finished ? tr("Finished · {0} sets", p.setsDone) : whereText(p)).font(Typo.body).foregroundStyle(Focus.text)
                                    if let r = p.restLeft {
                                        Text(tr("Resting · {0}", mmss(r))).font(Typo.small).foregroundStyle(Focus.accent)
                                    } else if let l = p.last {
                                        Text(tr("Last set: {0}", loadText(l))).font(Typo.small).foregroundStyle(Focus.muted)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Focus.muted)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .background(Focus.control, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(tr("See {0}'s workout", p.name))
                    }
                    HStack(spacing: 8) {
                        ForEach(["🔥", "💪", "👏", "🎉"], id: \.self) { e in
                            Button { pm.cheer(e) } label: {
                                Text(e).font(.title3).frame(minWidth: 52, minHeight: 44)
                                    .background(Focus.control, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tr("Send {0}", e))
                        }
                        Spacer(minLength: 0)
                        Button(tr("Leave")) { pm.leave(end: false) }.font(Typo.small).foregroundStyle(Focus.muted).frame(minHeight: 44)
                    }
                    }
                }
                .padding(14)
                .background(Focus.card, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Focus.border))
            }
            .sheet(item: Binding(get: { openId.map(SheetId.init) }, set: { openId = $0?.id })) { sid in
                LiveDetailSheet(userId: sid.id)
            }
        }
    }

    private struct SheetId: Identifiable { let id: String }

    private func title(_ others: [(progress: LiveProgress, online: Bool)]) -> String {
        if !pm.liveConnected { return tr("Reconnecting…") }
        if others.isEmpty {
            return tr("Waiting for {0} to join", pm.crew.map { $0.othersLabel(pm.myId) }.flatMap { $0.isEmpty ? nil : $0 } ?? tr("your crew"))
        }
        if expanded { return tr("Training together") }
        return others.map { e in
            let p = e.progress
            let state = p.finished ? tr("finished") : (p.restLeft.map { tr("resting {0}", mmss($0)) } ?? whereText(p))
            return "\(p.name) · \(state)"
        }.joined(separator: "  ·  ")
    }
}

/// Someone's whole session: every exercise, each set done (weight × reps), and what's left. Updates live.
struct LiveDetailSheet: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(\.dismiss) private var dismiss
    let userId: String
    @State private var picking: String?

    /// Emojis already sent to this person for exercise#set.
    private func sentReactions(_ key: String) -> String {
        pm.events.filter { $0.type == "cheer" && $0.to == userId && "\($0.exercise ?? "")#\($0.set ?? 0)" == key }
            .compactMap(\.emoji).suffix(4).joined()
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                if let p = pm.crewLive(now: ctx.date).first(where: { $0.progress.userId == userId })?.progress {
                    List {
                        Section {
                            Text(tr("Tap a set to react to it.")).font(Typo.small).foregroundStyle(Brand.muted)
                            Text(p.finished ? tr("Finished · {0} sets", p.setsDone)
                                 : p.restLeft.map { whereText(p) + " · " + tr("Resting · {0}", mmss($0)) } ?? whereText(p))
                                .font(Typo.body).foregroundStyle(Brand.blueInk)
                        }
                        ForEach(p.exercises, id: \.name) { ex in
                            let isCurrent = ex.name == p.current && !p.finished
                            Section {
                                if ex.done.isEmpty {
                                    Text(isCurrent ? tr("Up now") : tr("Not started")).font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                ForEach(ex.done, id: \.set) { s in
                                    let key = "\(ex.name)#\(s.set)"
                                    Button { picking = picking == key ? nil : key } label: {
                                        HStack {
                                            Text(tr("Set {0}: {1}", s.set, loadText(s))).font(Typo.body).foregroundStyle(Brand.ink)
                                            Spacer()
                                            Text(sentReactions(key)).font(.body)
                                        }
                                        .frame(minHeight: 36)
                                    }
                                    .buttonStyle(.plain)
                                    if picking == key {
                                        HStack(spacing: 6) {
                                            ForEach(PartnerModel.reactions, id: \.self) { e in
                                                Button { pm.cheer(e, to: userId, exercise: ex.name, set: s.set); picking = nil } label: {
                                                    Text(e).font(.title2).frame(width: 44, height: 44).background(Brand.blueSoft, in: Circle())
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel(tr("React with {0}", e))
                                            }
                                        }
                                    }
                                }
                            } header: {
                                HStack {
                                    Text((ex.complete ? "✓ " : "") + tr(ex.name)).foregroundStyle(ex.complete ? Brand.up : (isCurrent ? Brand.blue : Brand.ink))
                                    Spacer()
                                    Text(ex.planned.map { tr("{0}/{1} sets", ex.done.count, $0) } ?? tr("{0} sets", ex.done.count))
                                }
                            }
                        }
                    }
                    .navigationTitle(tr("{0}'s workout", p.name))
                } else {
                    Text(tr("They've left the session.")).font(Typo.body).foregroundStyle(Brand.muted)
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}


private let isoWeek = [1, 2, 3, 4, 5, 6, 7]

private func weekdayShort(_ iso: Int) -> String {
    let symbols = Calendar.current.shortWeekdaySymbols // Sunday first
    return symbols[iso % 7]
}

private func defaultDays(_ perWeek: Int) -> Set<Int> {
    switch min(7, max(1, perWeek)) {
    case 1: return [1]
    case 2: return [1, 4]
    case 3: return [1, 3, 5]
    case 4: return [1, 2, 4, 5]
    case 5: return [1, 2, 3, 5, 6]
    case let n: return Set(1...n)
    }
}

/// Synced program: same days and day type for the whole crew, own weights.
/// Follow a program together: one program for the crew, each at your own level.
struct CrewProgramSection: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    let crew: IroncueAPI.Crew
    @State private var message: String?
    @State private var confirmStop = false

    var body: some View {
        Section(tr("Follow a program together")) {
            if let cp = crew.program {
                if let program = ProgramCatalog.byId(cp.id) {
                    let c = artColors(program.art)
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(program.name).font(Typo.bodyBold).foregroundStyle(c.ink)
                            Text(program.schedule).font(Typo.small).foregroundStyle(c.ink)
                            if let by = crew.members.first(where: { $0.id == cp.by }) {
                                Text(tr("Picked by {0}", by.id == pm.myId ? tr("you") : by.name)).font(Typo.small).foregroundStyle(c.ink)
                            }
                        }
                        Spacer(minLength: 0)
                        ProgramArtwork(art: program.art).frame(width: 76)
                    }
                    .padding(12)
                    .background(c.bg, in: RoundedRectangle(cornerRadius: 14))
                    let mine = model.programView
                    if let mine, mine.program.id == program.id, mine.active.together {
                        let pr = mine.progress
                        Text(pr.weeks.map { tr("You're in. Week {0} of {1} · next: {2}", pr.week, $0, pr.day.title) } ?? tr("You're in. Next: {0}", pr.day.title))
                            .font(Typo.body).foregroundStyle(Brand.up)
                    } else {
                        Text(tr("Same exercises for everyone, each at your own level with your own weights. Starts at week 1."))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                        PrimaryButton(title: mine != nil ? tr("Switch and join in") : tr("Join in"), enabled: !pm.busy) { message = model.joinCrewProgram() }
                        if let message { Text(message).font(Typo.small).foregroundStyle(Brand.down) }
                    }
                } else {
                    Text(tr("Your crew follows a program this version doesn't have. Update Ironcue to join in.")).font(Typo.body).foregroundStyle(Brand.muted)
                }
                Button(tr("Stop following together"), role: .destructive) { confirmStop = true }
            } else {
                Text(tr("Pick one program for the crew. Everyone does the same exercises at their own level, with their own weights. Stronger lifters get a short bonus block."))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                NavigationLink { ProgramsView() } label: {
                    Text(tr("Choose a program")).font(Typo.bodyBold).foregroundStyle(Brand.link)
                }
            }
        }
        .alert(tr("Stop following together?"), isPresented: $confirmStop) {
            Button(tr("Stop"), role: .destructive) { model.stopCrewProgram() }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Your crew stops sharing this program. Everyone keeps their own progress and can keep following it alone."))
        }
    }
}

struct SyncSection: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    let crew: IroncueAPI.Crew
    @State private var editing = false
    @State private var split: SyncSplit = .fullBody
    @State private var days: Set<Int> = [1, 3, 5]

    var body: some View {
        Section(tr("Synced program")) {
            let names = crew.othersLabel(pm.myId)
            if let sync = crew.sync, let current = SyncSplit(rawValue: sync.split), !editing {
                Text(tr("Same days, same muscles: {0}. Each of you keeps your own weights and progress.", current.label))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                if let anchor = AppModel.parseDay(sync.anchor) {
                    ForEach(SyncedSchedule.upcoming(current, days: Set(sync.days), anchor: anchor, from: Date(), count: 4), id: \.date) { d in
                        HStack {
                            Text(d.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))).font(Typo.body).frame(width: 110, alignment: .leading)
                            Text(d.day.label).font(Typo.label)
                        }
                    }
                }
                Text(sync.by == pm.myId ? tr("You set this up. {0} sees the same plan.", names)
                     : tr("{0} set this up. You all see the same plan.", crew.members.first { $0.id == sync.by }?.name ?? names))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                Button(tr("Change")) {
                    split = current
                    days = Set(sync.days)
                    editing = true
                }
                Button(tr("Stop syncing"), role: .destructive) { pm.setSync(split: nil, days: []) }
            } else {
                Text(tr("Line up your programs with {0}: you train the same muscles on the same days, each with your own weights. Pick a split and your shared days.", names))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                Picker(tr("Split"), selection: $split) {
                    ForEach(SyncSplit.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Text(tr("Training days")).font(Typo.label)
                HStack(spacing: 6) {
                    ForEach(isoWeek, id: \.self) { d in
                        let on = days.contains(d)
                        Button { if on { days.remove(d) } else { days.insert(d) } } label: {
                            Text(weekdayShort(d)).font(Typo.small)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .foregroundStyle(on ? .white : Brand.ink)
                                .background(on ? Brand.blue : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                PrimaryButton(title: crew.sync == nil ? tr("Sync our programs") : tr("Save"), enabled: !pm.busy && !days.isEmpty) {
                    pm.setSync(split: split, days: days)
                    editing = false
                }
                if editing { Button(tr("Cancel")) { editing = false } }
            }
        }
        .onAppear {
            if crew.sync == nil {
                let per = model.profile?.daysPerWeek ?? 3
                split = SyncSplit.suggested(per, per)
                days = defaultDays(per)
            }
        }
    }
}

/// Fair fight for the crew: everyone against their own past, ranked.
struct LeaderboardSection: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    let crew: IroncueAPI.Crew

    private func period(_ offset: Int) -> (String, String) {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let start = cal.date(byAdding: .month, value: offset, to: cal.dateInterval(of: .month, for: Date())!.start)!
        let c = cal.dateComponents([.year, .month], from: start)
        return (String(format: "%04d-%02d", c.year!, c.month!), start.formatted(.dateTime.month(.wide)))
    }

    private func score(_ userId: String?, _ p: String, current: Bool) -> FairScore? {
        if current, userId == pm.myId, let mine = model.myFairScore { return mine }
        return pm.scores.first { $0.userId == userId && $0.period == p }.map { FairScore(pct: $0.pct, lifts: $0.lifts, sessions: $0.sessions) }
    }

    var body: some View {
        let (now, monthName) = period(0)
        let ranked = FairFight.ranking(crew.members.map { ($0, score($0.id, now, current: true)) })
        Section(tr("Fair fight · {0}", monthName)) {
            Text(tr("Who improved most on their own lifts this month: not who lifts most.")).font(Typo.small).foregroundStyle(Brand.muted)
            ForEach(Array(ranked.enumerated()), id: \.offset) { i, entry in
                let name = entry.0.id == pm.myId ? tr("You") : entry.0.name
                row(entry.1?.pct != nil ? "\(i + 1). \(name)" : name, entry.1, entry.0.id == pm.myId ? Brand.blue : Brand.up)
            }
            let leader = ranked.first.flatMap { $0.1?.pct != nil ? $0.0 : nil }
            Text(leader == nil ? tr("Not enough training yet this month to compare. Keep logging.")
                 : leader!.id == pm.myId ? tr("You're ahead this month. 💪")
                 : tr("{0} is ahead this month. Your move!", leader!.name)).font(Typo.label)
            let (last, lastName) = period(-1)
            if let w = FairFight.ranking(crew.members.map { ($0, score($0.id, last, current: false)) }).first, w.1?.pct != nil {
                Text(w.0.id == pm.myId ? tr("{0}: you won.", lastName) : tr("{0}: {1} won.", lastName, w.0.name))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            Text(tr("How it works: for each lift you did both this month and in the 12 weeks before, your best set this month is compared with your best before. Your score is the average change. One lift can count for at most ±50%."))
                .font(Typo.small).foregroundStyle(Brand.muted)
        }
    }

    private func row(_ name: String, _ s: FairScore?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(Typo.body)
                Spacer()
                Text(s?.pct.map { ($0 > 0 ? "+" : "") + String(format: "%.1f%%", $0) } ?? "—").font(Typo.title).foregroundStyle(s?.pct == nil ? Brand.muted : color)
            }
            ProgressView(value: min(1, max(0, (s?.pct ?? 0) / 20))).tint(color)
            if let s { Text(tr("{0} lifts compared · {1} workouts", s.lifts, s.sessions)).font(Typo.small).foregroundStyle(Brand.muted) }
        }
    }
}

/// Emojis from the crew float up the screen; a banner says who reacted to what.
struct LiveReactionsOverlay: View {
    @Environment(PartnerModel.self) private var pm
    @State private var floaters: [Floater] = []
    @State private var banner: String?
    @State private var seenUntil: Int64 = Int64(Date().timeIntervalSince1970 * 1000)

    struct Floater: Identifiable { let id = UUID(); let emoji: String; let x: CGFloat; let delay: Double; let drift: CGFloat }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(floaters) { f in
                    FloatingEmoji(f: f, size: geo.size) { floaters.removeAll { $0.id == f.id } }
                }
                if let banner {
                    Text(banner).font(Typo.label).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Brand.ink.opacity(0.9), in: Capsule())
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 60)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: pm.events.count) { _, _ in pop() }
    }

    private func pop() {
        let fresh = pm.events.filter { $0.type == "cheer" && $0.at > seenUntil && $0.userId != pm.myId }
        seenUntil = max(seenUntil, pm.events.map(\.at).max() ?? seenUntil)
        for e in fresh.suffix(3) {
            guard let emoji = e.emoji else { continue }
            for i in 0..<7 {
                floaters.append(Floater(emoji: emoji, x: .random(in: 0.15...0.85), delay: Double(i) * 0.09, drift: .random(in: -30...30)))
            }
            let text: String? = {
                if e.to == pm.myId, let ex = e.exercise {
                    return e.set.map { tr("{0} {1} your {2}, set {3}", e.name, emoji, tr(ex), $0) } ?? tr("{0} {1} your {2}", e.name, emoji, tr(ex))
                }
                return e.to == nil ? tr("{0} sent {1}", e.name, emoji) : nil
            }()
            if let text {
                withAnimation { banner = text }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2.6))
                    if banner == text { withAnimation { banner = nil } }
                }
            }
        }
    }
}

private struct FloatingEmoji: View {
    let f: LiveReactionsOverlay.Floater
    let size: CGSize
    let done: () -> Void
    @State private var t: CGFloat = 0

    var body: some View {
        Text(f.emoji)
            .font(.system(size: 30))
            .scaleEffect(0.6 + 0.7 * t)
            .opacity(Double(1 - t))
            .position(x: size.width * f.x + f.drift * t, y: size.height - 90 - size.height * 0.6 * t)
            .onAppear {
                withAnimation(.easeOut(duration: 2.2).delay(f.delay)) { t = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.3 + f.delay) { done() }
            }
            .accessibilityHidden(true)
    }
}

/// Right after joining a crew: who's in it and who invited you, the crew's plan, what you share (changeable), and
/// that it's free. Start training or later.
struct CrewWelcomeView: View {
    let crew: IroncueAPI.Crew
    let myId: String?
    @Binding var share: Bool
    let onStart: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var changing = false

    var body: some View {
        let owner = crew.members.first { $0.id == crew.ownerId }?.name ?? tr("your friend")
        VStack(alignment: .leading, spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(tr("Welcome to the crew")).font(Typo.title).padding(.top, 24)
                    HStack(spacing: 6) { ForEach(crew.members.prefix(6), id: \.id) { m in Avatar(name: m.name, size: 52) } }
                    Text(tr("{0} invited you to their crew", owner)).font(Typo.headline)
                    Group {
                        if let p = crew.program, let program = ProgramCatalog.byId(p.id) {
                            Text(program.name).bold() + Text(tr(", {0} days a week. Same exercises, your own weights.", p.daysPerWeek))
                        } else if crew.sync != nil {
                            Text(tr("The crew trains on the same days. Same split, your own weights."))
                        } else {
                            Text(tr("Everyone trains their own program, and you see each other's workouts."))
                        }
                    }
                    .font(Typo.body)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(share ? tr("The crew sees a summary of your workouts.") : tr("The crew doesn't see your workouts.")).font(Typo.body)
                            Spacer()
                            Button(tr("Change")) { changing.toggle() }.buttonStyle(.borderless)
                        }
                        if changing {
                            Toggle(isOn: $share) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tr("Share my workouts with the crew")).font(Typo.body)
                                    Text(tr("A summary only: title, time, sets, total weight and best sets. Never your body log or health answers."))
                                        .font(Typo.small).foregroundStyle(Brand.muted)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
                    Text(tr("Free for you. Always.")).font(Typo.bodyBold).foregroundStyle(Brand.up)
                }
            }
            PrimaryButton(title: tr("Start training")) { onStart() }
            Button(tr("Later")) { dismiss() }.frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(24)
        .background(Brand.page)
    }
}

/// "Count runs and rides": Apple Health runs and rides count toward the crew goal.
struct CardioToggle: View {
    @Environment(PartnerModel.self) private var pm
    @State private var on = HealthSync.cardioEnabled

    var body: some View {
        if HealthSync.available {
            Toggle(isOn: Binding(get: { on }, set: { want in
                if !want { HealthSync.cardioEnabled = false; on = false; return }
                Task {
                    let ok = await HealthSync.requestCardioAccess()
                    HealthSync.cardioEnabled = ok
                    on = ok
                    if ok { await syncCardio(pm) }
                }
            })) {
                VStack(alignment: .leading) {
                    Text(tr("Count runs and rides"))
                    Text(tr("From Apple Health: they count toward the crew goal (time and distance only).")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            .task { if on { await syncCardio(pm) } }
        }
    }
}

/// Shares the last week's runs and rides with the crew (time, sport and distance only), once each.
@MainActor func syncCardio(_ pm: PartnerModel) async {
    guard pm.crew != nil, pm.shareSummaries else { return }
    let d = UserDefaults.standard
    var sent = Set(d.stringArray(forKey: "cardioSent") ?? [])
    let since = Date().addingTimeInterval(-7 * 86_400)
    let found = await HealthSync.readCardio(since: since)
    let fresh = found.filter { !sent.contains(String($0.startMs)) }
    for c in fresh {
        var s: [String: Any] = ["kind": "cardio", "sport": c.sport, "startedAt": c.startMs, "finishedAt": c.endMs,
                                "minutes": Int((c.endMs - c.startMs) / 60_000)]
        if let km = c.distanceKm { s["distanceKm"] = km }
        pm.postSummary(s)
        sent.insert(String(c.startMs))
    }
    if !fresh.isEmpty {
        let cutoff = Int64(Date().addingTimeInterval(-30 * 86_400).timeIntervalSince1970 * 1000)
        d.set(Array(sent.filter { (Int64($0) ?? 0) > cutoff }), forKey: "cardioSent")
    }
}

/// Home: one row for your crew ("Priya trained yesterday · You and Priya · 3 of 6 this week"). Nothing without a crew.
struct CrewHomeRow: View {
    @Environment(PartnerModel.self) private var pm
    let onOpen: () -> Void

    var body: some View {
        if let crew = pm.crew, crew.members.count > 1 {
            let others = crew.members.filter { $0.id != pm.myId }
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            let p = CrewGoals.compute(pm.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) },
                                      members: crew.members.map(\.id), weeklyGoal: crew.weeklyGoal, now: now, since: crew.createdAt)
            let latest = pm.feed.filter { $0.userId != pm.myId && now - $0.startedAt < 7 * 86_400_000 }.max { $0.startedAt < $1.startedAt }
            let who = latest.flatMap { l in crew.members.first { $0.id == l.userId } }.map { homeFirstName($0.name) }
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    HStack(spacing: -8) {
                        ForEach(others.prefix(3), id: \.id) { m in Avatar(name: m.name, size: 34) }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(latest.map { l in
                            let day = Calendar.current.isDateInToday(Date(timeIntervalSince1970: Double(l.startedAt) / 1000)) ? tr("today")
                                : Calendar.current.isDateInYesterday(Date(timeIntervalSince1970: Double(l.startedAt) / 1000)) ? tr("yesterday")
                                : Date(timeIntervalSince1970: Double(l.startedAt) / 1000).formatted(.dateTime.weekday(.wide))
                            return tr("{0} trained {1}", who ?? "", day)
                        } ?? (others.count == 1 ? tr("You and {0}", homeFirstName(others.first!.name)) : tr("Your crew")))
                            .font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Text(tr("{0} of {1} together this week", p.total, p.weeklyGoal)).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
                }
                .padding(14)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
            }
            .buttonStyle(.plain)
        }
    }
}

private func homeFirstName(_ name: String) -> String { name.split(separator: " ").first.map(String.init) ?? name }
