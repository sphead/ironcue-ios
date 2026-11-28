import SwiftUI
import RepWiseCore

/// Account → Training partner.
struct PartnerView: View {
    @Environment(PartnerModel.self) private var partnerModel
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var goToWorkout: () -> Void = {}
    @State private var code = ""
    @State private var confirmUnlink = false

    var body: some View {
        let pm = partnerModel
        List {
            if let m = pm.message {
                Text(m).font(Typo.small).foregroundStyle(Brand.down)
            }
            if !pm.signedIn {
                Section {
                    Text(tr("Train with your partner")).font(Typo.headline)
                    Text(tr("Link up with one person you train with. See each other's workouts, share a weekly goal, and train together live, each with your own weights."))
                        .font(Typo.body).foregroundStyle(Brand.muted)
                    Text(tr("Sign in with Apple from Account to use partner mode.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            } else if let partner = pm.partner {
                Section {
                    HStack(spacing: 12) {
                        Text(String(partner.name.prefix(1)).uppercased()).font(Typo.title).foregroundStyle(.white)
                            .frame(width: 48, height: 48).background(Brand.blue, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(partner.name).font(Typo.headline)
                            Text(tr("Partners since {0}", shortDate(partner.since))).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                    }
                }
                Section {
                    JoinLiveCard(goToWorkout: goToWorkout)
                    if pm.live == nil && pm.liveAvailable == nil {
                        Text(tr("Train together")).font(Typo.headline)
                        Text(model.active != nil
                             ? tr("{0} joins your current workout: same exercises, their own weights. You'll see each other's sets live.", partner.name)
                             : tr("Starts today's workout and invites {0}: same exercises, each with your own weights. You'll see each other's sets live.", partner.name))
                            .font(Typo.body).foregroundStyle(Brand.muted)
                        PrimaryButton(title: tr("Start training together"), enabled: !pm.busy) { model.startTrainTogether(then: goToWorkout) }
                    } else if pm.live != nil {
                        Text(tr("You're training together now.")).font(Typo.headline)
                        PrimaryButton(title: tr("Back to the workout"), action: goToWorkout)
                    }
                }
                SyncSection(partner: partner)
                FairFightSection(partner: partner)
                goalSection(partner)
                Section(tr("{0}'s recent workouts", partner.name)) {
                    let theirs = pm.feed.filter { $0.userId == partner.id }.prefix(10)
                    if theirs.isEmpty {
                        Text(tr("Nothing yet. Workouts show here once they finish one.")).font(Typo.body).foregroundStyle(Brand.muted)
                    }
                    ForEach(Array(theirs)) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(item.title.isEmpty ? tr("Workout") : item.title) · \(shortDate(item.startedAt))").font(Typo.label)
                            Text(tr("{0} min · {1} sets", item.minutes, item.sets)).font(Typo.small).foregroundStyle(Brand.muted)
                            ForEach(item.exercises.prefix(4), id: \.self) { e in Text("\(tr(e.name)) · \(e.best)").font(Typo.small) }
                            ForEach(item.records.prefix(3), id: \.self) { r in Text("🏆 \(r)").font(Typo.small).foregroundStyle(Brand.up) }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    Button(tr("Unlink {0}", partner.name), role: .destructive) { confirmUnlink = true }
                }
            } else {
                Section {
                    Text(tr("Link with your partner")).font(Typo.headline)
                    Text(tr("One of you shares a code, the other types it in. You can unlink at any time.")).font(Typo.body).foregroundStyle(Brand.muted)
                    if let invite = pm.invite {
                        let shown = stride(from: 0, to: invite.code.count, by: 4).map { i -> String in
                            let a = invite.code.index(invite.code.startIndex, offsetBy: i)
                            return String(invite.code[a..<invite.code.index(a, offsetBy: min(4, invite.code.count - i))])
                        }.joined(separator: "-")
                        Text(shown).font(.system(size: 36, weight: .bold, design: .monospaced)).foregroundStyle(Brand.blue)
                            .accessibilityLabel(invite.code.map(String.init).joined(separator: " "))
                        Text(tr("Valid for 24 hours, for one person.")).font(Typo.small).foregroundStyle(Brand.muted)
                        ShareLink(item: tr("Train with me on Ironcue: open Account → Training partner and enter {0}", shown)) {
                            Text(tr("Share code")).font(Typo.label)
                        }
                    } else {
                        PrimaryButton(title: tr("Get my code"), enabled: !pm.busy) { pm.createInvite() }
                    }
                }
                Section(tr("Have a code?")) {
                    TextField(tr("Partner's code"), text: $code)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .onChange(of: code) { _, v in code = String(v.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }.prefix(9)) }
                    PrimaryButton(title: tr("Link"), enabled: !pm.busy && code.filter { $0.isLetter || $0.isNumber }.count == 8) { pm.accept(code: code) }
                }
            }
        }
        .navigationTitle(tr("Training partner"))
        .task { await pm.refresh() }
        .refreshable { await pm.refresh() }
        .alert(tr("Unlink your partner?"), isPresented: $confirmUnlink) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Unlink"), role: .destructive) { pm.unlink() }
        } message: {
            Text(tr("You'll stop seeing each other's workouts and goals, and any live session ends. Your own workouts aren't affected."))
        }
    }

    @ViewBuilder
    private func goalSection(_ partner: IroncueAPI.Partner) -> some View {
        if let me = partnerModel.myId {
            let p = CoupleGoals.compute(partnerModel.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) },
                                        me: me, partner: partner.id, weeklyGoal: partner.weeklyGoal,
                                        now: Int64(Date().timeIntervalSince1970 * 1000), linkedAt: partner.since)
            Section(tr("Couple goal")) {
                Stepper(value: Binding(get: { p.weeklyGoal }, set: { partnerModel.setWeeklyGoal($0) }), in: 1...28) {
                    Text(tr("{0} sessions a week together", p.weeklyGoal)).font(Typo.body)
                }
                ProgressView(value: min(1, Double(p.together) / Double(p.weeklyGoal))).tint(p.weekDone ? Brand.up : Brand.blue)
                Text(p.weekDone ? tr("Goal reached this week: {0} of {1}!", p.together, p.weeklyGoal)
                     : tr("This week: {0} of {1} · you {2}, {3} {4}", p.together, p.weeklyGoal, p.mine, partner.name, p.theirs))
                    .font(Typo.small).foregroundStyle(p.weekDone ? Brand.up : Brand.muted)
                if p.sameDays > 0 {
                    Text(tr("Trained on the same day {0} times this week", p.sameDays)).font(Typo.small).foregroundStyle(Brand.muted)
                }
                HStack(spacing: 12) {
                    stat("🔥 \(p.streakWeeks)", tr("week streak"))
                    stat("\(p.monthTogether)/\(p.monthTarget)", tr("monthly challenge"))
                }
                Text(tr("Monthly challenge: {0} sessions between you this month.", p.monthTarget)).font(Typo.small).foregroundStyle(Brand.muted)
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
                Text(fromPartner ? tr("{0} started training together", s.hostName.isEmpty ? (pm.partner?.name ?? tr("Your partner")) : s.hostName)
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

/// Strip at the top of the live workout while training together.
struct LiveStripView: View {
    @Environment(PartnerModel.self) private var pm

    var body: some View {
        if pm.live != nil {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                if let p = pm.partnerLive(now: ctx.date) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Circle().fill(p.online ? Focus.done : Focus.muted).frame(width: 10, height: 10)
                            Text(p.finished ? tr("{0} finished · {1} sets", p.name, p.setsDone)
                                 : !pm.liveConnected ? tr("Reconnecting…")
                                 : p.online ? tr("Training with {0} · {1} sets", p.name, p.setsDone)
                                 : tr("Waiting for {0} to join", p.name))
                                .font(Typo.label).foregroundStyle(Focus.text)
                            Spacer()
                            Button(tr("Leave")) { pm.leave(end: false) }.font(Typo.small).foregroundStyle(Focus.muted)
                        }
                        if let last = p.last { Text(last).font(Typo.body).foregroundStyle(Focus.muted) }
                        if let r = p.restLeft {
                            Text(tr("{0} is resting · {1}", p.name, String(format: "%d:%02d", r / 60, r % 60))).font(Typo.small).foregroundStyle(Focus.accent)
                        }
                        if let c = pm.recentCheer(now: ctx.date) {
                            Text(tr("{0} sent {1}", p.name, c)).font(.title3).foregroundStyle(Focus.text)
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

/// Synced program: same days and day type for both partners, own weights.
struct SyncSection: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    let partner: IroncueAPI.Partner
    @State private var editing = false
    @State private var split: SyncSplit = .fullBody
    @State private var days: Set<Int> = [1, 3, 5]

    var body: some View {
        Section(tr("Synced program")) {
            if let sync = partner.sync, let current = SyncSplit(rawValue: sync.split), !editing {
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
                Text(sync.by == pm.myId ? tr("You set this up. {0} sees the same plan.", partner.name) : tr("{0} set this up. You both see the same plan.", partner.name))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                Button(tr("Change")) {
                    split = current
                    days = Set(sync.days)
                    editing = true
                }
                Button(tr("Stop syncing"), role: .destructive) { pm.setSync(split: nil, days: []) }
            } else {
                Text(tr("Line up your programs with {0}: you train the same muscles on the same days, each with your own weights. Pick a split and your shared days.", partner.name))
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
                PrimaryButton(title: partner.sync == nil ? tr("Sync our programs") : tr("Save"), enabled: !pm.busy && !days.isEmpty) {
                    pm.setSync(split: split, days: days)
                    editing = false
                }
                if editing { Button(tr("Cancel")) { editing = false } }
            }
        }
        .onAppear {
            if partner.sync == nil {
                let per = model.profile?.daysPerWeek ?? 3
                split = SyncSplit.suggested(per, per)
                days = defaultDays(per)
            }
        }
    }
}

/// Fair fight: who improved more on their own lifts this month.
struct FairFightSection: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    let partner: IroncueAPI.Partner

    private func period(_ offset: Int) -> (String, String) {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let start = cal.date(byAdding: .month, value: offset, to: cal.dateInterval(of: .month, for: Date())!.start)!
        let c = cal.dateComponents([.year, .month], from: start)
        return (String(format: "%04d-%02d", c.year!, c.month!), start.formatted(.dateTime.month(.wide)))
    }

    private func score(_ userId: String?, _ p: String) -> FairScore? {
        pm.scores.first { $0.userId == userId && $0.period == p }.map { FairScore(pct: $0.pct, lifts: $0.lifts, sessions: $0.sessions) }
    }

    var body: some View {
        let (now, monthName) = period(0)
        let mine = model.myFairScore ?? score(pm.myId, now)
        let theirs = score(partner.id, now)
        Section(tr("Fair fight · {0}", monthName)) {
            Text(tr("Who improved more on their own lifts this month: not who lifts more.")).font(Typo.small).foregroundStyle(Brand.muted)
            row(tr("You"), mine, Brand.blue)
            row(partner.name, theirs, Brand.up)
            Text({
                switch FairFight.verdict(mine: mine, theirs: theirs) {
                case .me: return tr("You're ahead this month. 💪")
                case .partner: return tr("{0} is ahead this month. Your move!", partner.name)
                case .tie: return tr("Dead even. 🤝")
                case .notYet: return tr("Not enough training yet this month to compare. Keep logging.")
                }
            }()).font(Typo.label)
            let (last, lastName) = period(-1)
            if let a = score(pm.myId, last), let b = score(partner.id, last) {
                let v = FairFight.verdict(mine: a, theirs: b)
                if v != .notYet {
                    Text(v == .me ? tr("{0}: you won.", lastName) : v == .partner ? tr("{0}: {1} won.", lastName, partner.name) : tr("{0}: a draw.", lastName))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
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
