import SwiftUI
import CoreImage.CIFilterBuiltins
import RepWiseCore

/// The Together tab: your training partner or crew, in one place.
struct TogetherView: View {
    @Environment(PartnerModel.self) private var partnerModel
    @Environment(AppModel.self) private var model
    var goToWorkout: () -> Void = {}
    var openPro: () -> Void = {}
    @State private var code = ""
    @State private var confirmLeave = false
    @State private var removing: IroncueAPI.Member?

    var body: some View {
        let pm = partnerModel
        NavigationStack {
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
                    if let pending = pm.pendingCode { pendingSection(pending) }
                    if let crew = pm.crew {
                        membersSection(crew)
                        if let invite = pm.invite, pm.hasRoom { InviteSection(invite: invite) }
                        Section {
                            JoinLiveCard(goToWorkout: goToWorkout).listRowInsets(EdgeInsets())
                            if pm.live == nil && pm.liveAvailable == nil {
                                Text(tr("Train together")).font(Typo.headline)
                                Text(model.active != nil
                                     ? tr("Your crew can join your current workout: same exercises, their own weights. You'll see each other's sets live.")
                                     : tr("Starts today's workout and invites your crew: same exercises, each with your own weights. You'll see each other's sets live."))
                                    .font(Typo.body).foregroundStyle(Brand.muted)
                                PrimaryButton(title: tr("Start training together"), enabled: !pm.busy) { model.startTrainTogether(then: goToWorkout) }
                            } else if pm.live != nil {
                                Text(tr("You're training together now.")).font(Typo.headline)
                                PrimaryButton(title: tr("Back to the workout")) { goToWorkout() }
                            }
                        }
                        goalSection(crew)
                        LeaderboardSection(crew: crew)
                        SyncSection(crew: crew)
                        Section(tr("Recent workouts")) {
                            let others = pm.feed.filter { $0.userId != pm.myId }.prefix(12)
                            if others.isEmpty {
                                Text(tr("Nothing yet. Workouts show here once they finish one.")).font(Typo.body).foregroundStyle(Brand.muted)
                            }
                            ForEach(Array(others)) { item in
                                VStack(alignment: .leading, spacing: 2) {
                                    let who = crew.members.first { $0.id == item.userId }?.name
                                    Text([who, item.title.isEmpty ? tr("Workout") : item.title, shortDate(item.startedAt)].compactMap { $0 }.joined(separator: " · ")).font(Typo.label)
                                    Text(tr("{0} min · {1} sets", item.minutes, item.sets)).font(Typo.small).foregroundStyle(Brand.muted)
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
            .navigationTitle(tr("Together"))
            .task { await pm.refresh() }
            .refreshable { await pm.refresh() }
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
            Text(tr("Invite your training partner, or a crew of up to 6 with Pro. Everyone keeps their own weights.")).font(Typo.body).foregroundStyle(Brand.muted)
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
                PrimaryButton(title: fromPartner ? tr("Join") : tr("Rejoin")) { model.joinTrainTogether(s, then: goToWorkout) }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(dark ? Focus.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

/// Strip at the top of the live workout while training together: everyone's progress and cheers.
struct LiveStripView: View {
    @Environment(PartnerModel.self) private var pm

    var body: some View {
        if pm.live != nil {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let others = pm.crewLive(now: ctx.date)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(!pm.liveConnected ? tr("Reconnecting…")
                             : others.isEmpty ? tr("Waiting for {0} to join", pm.crew.map { $0.othersLabel(pm.myId) }.flatMap { $0.isEmpty ? nil : $0 } ?? tr("your crew"))
                             : tr("Training together"))
                            .font(Typo.label).foregroundStyle(Focus.text)
                        Spacer()
                        Button(tr("Leave")) { pm.leave(end: false) }.font(Typo.small).foregroundStyle(Focus.muted)
                    }
                    ForEach(others) { p in
                        HStack(alignment: .top, spacing: 8) {
                            Circle().fill(p.online ? Focus.done : Focus.muted).frame(width: 10, height: 10).padding(.top, 5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.finished ? tr("{0} finished · {1} sets", p.name, p.setsDone) : tr("{0} · {1} sets", p.name, p.setsDone))
                                    .font(Typo.body).foregroundStyle(Focus.text)
                                if let r = p.restLeft {
                                    Text(tr("{0} is resting · {1}", p.name, String(format: "%d:%02d", r / 60, r % 60))).font(Typo.small).foregroundStyle(Focus.accent)
                                } else if let last = p.last {
                                    Text(last).font(Typo.small).foregroundStyle(Focus.muted)
                                }
                            }
                        }
                    }
                    if let c = pm.recentCheer(now: ctx.date) {
                        Text(tr("{0} sent {1}", c.0, c.1)).font(.title3).foregroundStyle(Focus.text)
                    }
                    HStack(spacing: 8) {
                        ForEach(PartnerModel.cheers.prefix(3), id: \.self) { e in
                            Button { pm.cheer(e) } label: {
                                Text(e).font(.title3).frame(minWidth: 52, minHeight: 44)
                                    .background(Focus.control, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tr("Send {0}", e))
                        }
                    }
                }
                .padding(14)
                .background(Focus.card, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Focus.border))
            }
        }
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
