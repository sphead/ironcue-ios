import SwiftUI
import CoreImage.CIFilterBuiltins
import RepWiseCore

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

func loadText(_ s: LiveSetDone) -> String { s.weightKg > 0 ? "\(Units.w(s.weightKg)) × \(s.reps)" : tr("{0} reps", s.reps) }

/// "Bench press · set 3 of 4"
func whereText(_ p: LiveProgress) -> String {
    guard let cur = p.current else { return tr("Getting started") }
    let ex = tr(cur)
    if let of = p.currentOf { return p.currentDone >= of ? tr("{0} · done", ex) : tr("{0} · set {1} of {2}", ex, p.currentDone + 1, of) }
    return tr("{0} · set {1}", ex, p.currentDone + 1)
}

func mmss(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }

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
        RedCard {
            Caption(tr("Follow a program together"))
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
        RedCard {
            Caption(tr("Synced program"))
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

    @State private var showHow = false

    var body: some View {
        let (now, monthName) = period(0)
        let order = crewOrder(crew, pm.myId)
        let ranked = FairFight.ranking(order.map { ($0, score($0.id, now, current: true)) })
        let (last, lastName) = period(-1)
        let lastWinner = FairFight.ranking(order.map { ($0, score($0.id, last, current: false)) }).first.flatMap { $0.1?.pct != nil ? $0.0 : nil }
        RedCard {
            HStack {
                Text(tr("Fair fight · {0}", monthName)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                Spacer()
                Button { showHow.toggle() } label: { Image(systemName: "info.circle").foregroundStyle(Brand.muted) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(tr("How it works"))
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Who improved most on their own lifts.") + (lastWinner.map { " " + ($0.id == pm.myId ? tr("{0}: you won 🏆", lastName) : tr("{0}: {1} won", lastName, firstName($0.name))) } ?? ""))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                ForEach(Array(ranked.enumerated()), id: \.offset) { _, entry in
                    let i = order.firstIndex { $0.id == entry.0.id } ?? 0
                    row(entry.0, entry.1, crewColor(i))
                }
                if showHow {
                    Text(tr("How it works: for each lift you did both this month and in the 12 weeks before, your best set this month is compared with your best before. Your score is the average change. One lift can count for at most ±50%."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
    }

    /// A bar from the middle: right = better than before, left = below.
    private func row(_ m: IroncueAPI.Member, _ s: FairScore?, _ color: Color) -> some View {
        let name = m.id == pm.myId ? tr("You") : firstName(m.name)
        return HStack(spacing: 10) {
            CrewAvatar(name: m.name, color: color, size: 26)
            if let pct = s?.pct {
                GeometryReader { g in
                    let half = g.size.width / 2
                    let w = min(half, half * CGFloat(min(abs(pct), 20) / 20))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Brand.line).frame(height: 10)
                        Rectangle().fill(Brand.muted.opacity(0.5)).frame(width: 2, height: 16).offset(x: half - 1)
                        Capsule().fill(pct >= 0 ? Brand.up : Brand.down).frame(width: max(6, w), height: 10)
                            .offset(x: pct >= 0 ? half : half - max(6, w))
                    }
                    .frame(height: 16)
                }
                .frame(height: 16)
                Text((pct > 0 ? "+" : "") + String(format: "%.1f%%", pct)).font(Typo.bodyBold)
                    .foregroundStyle(pct >= 0 ? Brand.up : Brand.down).frame(width: 64, alignment: .trailing)
            } else {
                Text(m.id == pm.myId ? tr("One more workout to get your score") : tr("{0} needs one more workout to get a score", name))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                Spacer()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Emojis from the crew float up the screen; a banner says who reacted to what.
struct LiveReactionsOverlay: View {
    @Environment(PartnerModel.self) private var pm
    @State private var floaters: [Floater] = []
    @State private var banner: String?
    /// The server's time of the newest thing seen. Never compared with this phone's clock, which can be off.
    @State private var seenUntil: Int64 = 0
    @Environment(\.accessibilityReduceMotion) private var still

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
                        .background(Color(hex: 0x23262E).opacity(0.94), in: Capsule())
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 60)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { seenUntil = newest }
        .onChange(of: pm.events.last) { _, _ in pop() }
        .onChange(of: pm.sentCheer) { _, s in
            guard let s else { return }
            if let e = s.emoji { fly(e) }
            say(s.text)
        }
    }

    private var newest: Int64 { pm.events.map(\.at).max() ?? 0 }

    private func fly(_ emoji: String) {
        for i in 0..<(still ? 1 : 7) {
            floaters.append(Floater(emoji: emoji, x: still ? 0.5 : .random(in: 0.15...0.85), delay: Double(i) * 0.09, drift: still ? 0 : .random(in: -30...30)))
        }
    }

    private func say(_ text: String) {
        withAnimation { banner = text }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            if banner == text { withAnimation { banner = nil } }
        }
    }

    private func pop() {
        let top = newest
        // Joining (or coming back) brings everything since the start: only the last seconds of it are news.
        let fresh = pm.events.filter { $0.type == "cheer" && $0.at > max(seenUntil, top - 15_000) && $0.userId != pm.myId }
        seenUntil = max(seenUntil, top)
        for e in fresh.suffix(3) {
            guard let emoji = e.emoji else { continue }
            fly(emoji)
            let text: String? = {
                if e.to == pm.myId, let ex = e.exercise {
                    return e.set.map { tr("{0} {1} your {2}, set {3}", e.name, emoji, tr(ex), $0) } ?? tr("{0} {1} your {2}", e.name, emoji, tr(ex))
                }
                return e.to == nil ? tr("{0} sent {1}", e.name, emoji) : nil
            }()
            if let text { say(text) }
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
            let others = crew.active.filter { $0.id != pm.myId }
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            let p = CrewGoals.compute(pm.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) },
                                      members: crew.active.map(\.id), weeklyGoal: crew.weeklyGoal, now: now, since: crew.createdAt)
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
                        Text(crew.paused(pm.myId) ? tr("You're paused in this crew") : crew.shrinkAt.map { tr("Back to 3 people on {0}", shortDay($0)) } ?? tr("{0} of {1} together this week", p.total, p.weeklyGoal))
                            .font(Typo.small).foregroundStyle(crew.shrinkAt != nil ? Brand.link : Brand.muted)
                    }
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
}

// MARK: - Crew page (V1): you and your crew at a glance; everything you rarely change is in Manage crew.

/// Me first in your accent colour (Look and units), then the others in their own colours.
func crewColor(_ index: Int) -> Color {
    index % 6 == 0 ? Brand.blue : [Color(hex: 0xEC4899), Color(hex: 0x14B8A6), Color(hex: 0xF59E0B), Color(hex: 0x8B5CF6), Color(hex: 0x22C55E)][(index % 6) - 1]
}

/// The active members with me first (the order used for colours everywhere on the page).
func crewOrder(_ crew: IroncueAPI.Crew, _ myId: String?) -> [IroncueAPI.Member] {
    crew.active.filter { $0.id == myId } + crew.active.filter { $0.id != myId }
}

func firstName(_ name: String) -> String { String(name.split(separator: " ").first ?? Substring(name)) }

struct CrewAvatar: View {
    let name: String
    let color: Color
    var size: CGFloat = 40
    var body: some View {
        Text(String(name.prefix(1)).uppercased()).font(.system(size: size * 0.42, weight: .heavy)).foregroundStyle(.white)
            .frame(width: size, height: size).background(color, in: Circle())
            .overlay(Circle().stroke(Brand.page, lineWidth: 3))
            .accessibilityHidden(true)
    }
}

private func homeFirstName(_ name: String) -> String { name.split(separator: " ").first.map(String.init) ?? name }

/// After the owner's Pro ended: the notice, the owner's choice, a free place, or "you're paused". Nothing otherwise.
struct CrewSizeCard: View {
    let crew: IroncueAPI.Crew
    let openPro: () -> Void
    @Environment(PartnerModel.self) private var pm
    @State private var leaving = false

    var body: some View {
        let others = crew.members.filter { $0.id != crew.ownerId }, free = 3 - crew.active.count
        Group {
            if crew.paused(pm.myId) {
                RedCard(hot: true) {
                    head(tr("You're paused in this crew"), tr("You can still see the crew. Your workouts are saved for you, but don't count here for now."))
                    BigButton(tr("Start my own crew"), enabled: !pm.busy) { pm.startOwn() }
                    BigButton(tr("Leave this crew"), quiet: true) { leaving = true }
                }
            } else if let at = crew.shrinkAt, pm.isOwner {
                PickCard(title: tr("Your Pro has ended"), text: tr("On {0} your crew goes back to 3 people. Pick 2 to stay active with you.", shortDay(at)), all: crew.members.count, people: others,
                         start: Set(others.filter(\.keep).map(\.id)), max: 2, off: tr("Paused on {0}", shortDay(at)), openPro: openPro) { pm.keep($0) }.id(crew.shrinkAt)
            } else if let at = crew.shrinkAt {
                RedCard(hot: true) { head(tr("Your crew is getting smaller"), tr("From {0}, 3 people can be active. The crew owner picks who.", shortDay(at))) }
            } else if crew.shrunk, pm.isOwner, free > 0, others.contains(where: \.paused) {
                PickCard(title: tr("There's a free place"), text: tr("Pick who becomes active again."), all: crew.members.count, people: others.filter(\.paused), start: [], max: free, off: tr("Paused"), openPro: openPro) { ids in
                    pm.keep(others.filter { !$0.paused }.map(\.id) + ids)
                }
            }
        }
        .alert(tr("Leave the crew?"), isPresented: $leaving) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Leave"), role: .destructive) { pm.leaveCrew() }
        }
    }

    @ViewBuilder private func head(_ t: String, _ s: String) -> some View {
        Text(t).font(Typo.title).foregroundStyle(Brand.ink)
        Text(s).font(Typo.body).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
    }
}

private struct PickCard: View {
    let title: String, text: String, all: Int
    let people: [IroncueAPI.Member]
    let start: Set<String>, max: Int, off: String
    let openPro: () -> Void
    let save: ([String]) -> Void
    @Environment(PartnerModel.self) private var pm
    @State private var picked: [String]
    init(title: String, text: String, all: Int, people: [IroncueAPI.Member], start: Set<String>, max: Int, off: String, openPro: @escaping () -> Void, save: @escaping ([String]) -> Void) {
        self.title = title; self.text = text; self.all = all; self.people = people; self.start = start; self.max = max; self.off = off; self.openPro = openPro; self.save = save
        _picked = State(initialValue: people.map(\.id).filter { start.contains($0) })
    }
    var body: some View {
        RedCard(hot: true) {
            Text(title).font(Typo.title).foregroundStyle(Brand.ink)
            Text(text).font(Typo.body).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(Array(people.enumerated()), id: \.element.id) { i, m in
                    let on = picked.contains(m.id)
                    Button {
                        if on { picked.removeAll { $0 == m.id } } else { if picked.count >= max { picked.removeFirst() }; picked.append(m.id) }
                    } label: {
                        HStack(spacing: 12) {
                            CrewAvatar(name: m.name, color: crewColor(i + 1), size: 40)
                            Text(m.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Spacer(minLength: 0)
                            if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Brand.link) }
                            Text(on ? tr("Stays active") : off).font(Typo.small).foregroundStyle(on ? Brand.link : Brand.muted)
                        }
                        .frame(minHeight: 56).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            BigButton(tr("Save my choice"), enabled: !pm.busy && !picked.isEmpty && Set(picked) != start) { save(picked) }
            BigButton(tr("Keep all {0} with Pro", all), quiet: true, action: openPro)
            Small(tr("If you don't pick, the people who have been here longest stay."))
        }
    }
}

/// This week together: one ring filling toward the goal (a colour per person), who trained each day, streak and challenge.
struct CrewHeroCard: View {
    let crew: IroncueAPI.Crew
    let myId: String?
    let progress: CrewProgress
    /// Your next program day, when you follow one.
    let next: String?
    @Environment(PartnerModel.self) private var pm

    var body: some View {
        let order = crewOrder(crew, myId)
        let p = progress
        VStack(spacing: 10) {
            HStack {
                Text(tr("THIS WEEK")).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link)
                Spacer()
                Text(tr("{0} of {1} together this week", p.total, p.weeklyGoal)).font(Typo.small).foregroundStyle(Brand.muted)
            }
            CrewPlateView(parts: crewParts(crew, myId, p.perMember)).frame(maxWidth: .infinity).frame(height: 210)
            let past = crewPastWeeks(pm, crew)
            if !past.isEmpty {
                // The plates you finished together in the last weeks.
                HStack(spacing: 14) {
                    ForEach(past, id: \.ago) { w in
                        VStack(spacing: 4) { CrewPlateView(parts: w.parts).frame(width: 58, height: 58); Small(w.ago == 1 ? tr("Last week") : tr("{0} weeks ago", w.ago), center: true) }.frame(maxWidth: .infinity)
                    }
                }
            }
            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(order.prefix(6).enumerated()), id: \.element.id) { i, m in person(i, m) }
            }
            if let b = order.first(where: { $0.back && $0.id != myId }) {
                Text(tr("{0} is back after a break. Say welcome back!", firstName(b.name))).font(Typo.bodyBold).foregroundStyle(Brand.link)
            }
            days(order)
            HStack(spacing: 8) {
                chip("\(p.streakWeeks)", flame: p.streakWeeks, p.streakWeeks == 0 ? tr("weeks in a row · hit {0} to start", p.weeklyGoal) : tr("weeks in a row"))
                chip("\(p.monthTotal)/\(p.monthTarget)", tr("{0} challenge", Date().formatted(.dateTime.month(.wide))))
            }
            Group {
                if p.weekDone {
                    Text(tr("Goal reached this week: {0} of {1}!", p.total, p.weeklyGoal)).font(Typo.label).foregroundStyle(Brand.up)
                } else {
                    let left = p.weeklyGoal - p.total
                    (Text(left == 1 ? tr("1 more to hit your goal.") : tr("{0} more to hit your goal.", left)).font(Typo.label).foregroundStyle(Brand.ink)
                     + Text(next.map { " " + tr("Next for you: {0}", $0) } ?? "").font(Typo.small).foregroundStyle(Brand.muted))
                }
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func person(_ i: Int, _ m: IroncueAPI.Member) -> some View {
        let n = progress.perMember[m.id] ?? 0
        let left: Int? = m.target.map { $0 - n }
        let line: String = left.map { $0 <= 0 ? tr("Done") : tr("{0} to go", $0) } ?? (n == 1 ? tr("1 workout") : tr("{0} workouts", n))
        return VStack(spacing: 3) {
            CrewAvatar(name: m.name, color: crewColor(i), size: 46)
            Text(m.id == myId ? tr("You") : firstName(m.name)).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
            Text(line).font(Typo.small).foregroundStyle((left ?? 1) <= 0 ? Brand.up : Brand.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private func days(_ order: [IroncueAPI.Member]) -> some View {
        // Monday first, in the app's language.
        var cal = Calendar(identifier: .gregorian); cal.locale = Locale(identifier: I18n.lang)
        let sym = cal.veryShortStandaloneWeekdaySymbols   // Sunday first
        let letters = (1...7).map { sym[$0 % 7].uppercased() }
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let who = i < progress.days.count ? progress.days[i] : []
                VStack(spacing: 5) {
                    Text(letters[i]).font(Typo.caps).foregroundStyle(i == progress.todayIndex ? Brand.ink : Brand.muted)
                    HStack(spacing: 3) {
                        if who.isEmpty {
                            Circle().stroke(Brand.line).frame(width: 8, height: 8)
                        } else {
                            ForEach(who, id: \.self) { id in
                                Circle().fill(crewColor(order.firstIndex { $0.id == id } ?? 0)).frame(width: 8, height: 8)
                            }
                        }
                    }
                    .frame(height: 8)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Days trained this week"))
    }

    private func chip(_ value: String, flame: Int? = nil, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                // Streak flame: a little bigger for every week in a row.
                if let flame { StreakFlame(weeks: flame, base: 18) }
                Text(value).font(Typo.bodyBold).foregroundStyle(Brand.ink)
            }
            Text(label).font(Typo.small).foregroundStyle(Brand.blueInk).lineLimit(3)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Slim plan card: the program you follow together, or an invitation to pick one.
struct CrewPlanRow: View {
    @Environment(PartnerModel.self) private var pm
    @Environment(AppModel.self) private var model
    let crew: IroncueAPI.Crew

    var body: some View {
        let program = crew.program.flatMap { ProgramCatalog.byId($0.id) }
        HStack(spacing: 12) {
            Image(systemName: "calendar").font(.system(size: 18, weight: .semibold)).foregroundStyle(Brand.blueInk)
                .frame(width: 44, height: 44).background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("YOUR PLAN TOGETHER")).font(Typo.caps).foregroundStyle(Brand.blueInk)
                if let program {
                    Text(program.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    if let mine = model.programView, mine.program.id == program.id, mine.active.together {
                        let pr = mine.progress
                        Text(pr.weeks.map { tr("Week {0} of {1} · next: {2}", pr.week, $0, pr.day.title) } ?? tr("Next: {0}", pr.day.title))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    } else {
                        Text(tr("Tap to join in")).font(Typo.small).foregroundStyle(Brand.link)
                    }
                } else {
                    Text(tr("Pick a plan together")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text(tr("Same exercises, each with your own weights")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
        .frame(minHeight: 44)
    }
}

/// "Priya · Pull · your workout · Mon"; tap to see the exercises.
struct CrewRecentRow: View {
    let item: IroncueAPI.FeedItem
    let crew: IroncueAPI.Crew
    let myId: String?
    @State private var open = false

    var body: some View {
        let order = crewOrder(crew, myId)
        let i = order.firstIndex { $0.id == item.userId } ?? 0
        let who = item.userId == myId ? tr("You") : firstName(order.first { $0.id == item.userId }?.name ?? "")
        let me = crew.members.first { $0.id == myId }?.name ?? ""
        let raw = item.cardio ? (item.sport == "ride" ? tr("Ride") : tr("Run")) : (item.title.isEmpty ? tr("Workout") : item.title)
        // A session someone did with your exercises is titled with your name: say "your workout".
        let title = !me.isEmpty && item.userId != myId && raw.hasPrefix(me) ? tr("your workout") : raw
        Button { withAnimation { open.toggle() } } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    CrewAvatar(name: order.first { $0.id == item.userId }?.name ?? who, color: crewColor(i), size: 28)
                    (Text(who).font(Typo.bodyBold) + Text(" · " + title).font(Typo.body)).foregroundStyle(Brand.ink).lineLimit(1)
                    Spacer()
                    Text(Date(timeIntervalSince1970: Double(item.startedAt) / 1000).formatted(.dateTime.weekday(.abbreviated)))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
                if open {
                    Group {
                        if item.cardio {
                            Text([tr("{0} min", item.minutes), item.distanceKm.map { Units.distance($0) }].compactMap { $0 }.joined(separator: " · "))
                        } else {
                            Text(tr("{0} min · {1} sets", item.minutes, item.sets))
                            ForEach(item.exercises.prefix(6), id: \.self) { e in Text("\(tr(e.name)) · \(PostUnits.best(e.best, postUnit: item.unit))") }
                            ForEach(item.records.prefix(3), id: \.self) { r in Text("🏆 \(r)").foregroundStyle(Brand.up) }
                        }
                    }
                    .font(Typo.small).foregroundStyle(Brand.muted)
                    .padding(.leading, 38)
                }
            }
            .frame(minHeight: 36)
        }
        .buttonStyle(.plain)
    }
}

