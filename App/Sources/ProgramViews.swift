import SwiftUI
import RepWiseCore

// MARK: - Artwork (original illustrations drawn in code; same as Android ProgramArt.kt)

struct ArtColors {
    let bg: Color, ink: Color, accent: Color
}

func artColors(_ a: ProgramArt) -> ArtColors {
    switch a {
    case .firstSteps: return ArtColors(bg: Color(hex: 0xC0DD97), ink: Color(hex: 0x27500A), accent: Color(hex: 0x3B6D11))
    case .strength: return ArtColors(bg: Color(hex: 0xB5D4F4), ink: Color(hex: 0x0C447C), accent: Color(hex: 0x185FA5))
    case .pushPullLegs: return ArtColors(bg: Color(hex: 0xCECBF6), ink: Color(hex: 0x3C3489), accent: Color(hex: 0x534AB7))
    case .upperLower: return ArtColors(bg: Color(hex: 0xD3D1C7), ink: Color(hex: 0x444441), accent: Color(hex: 0x5F5E5A))
    case .glutes: return ArtColors(bg: Color(hex: 0xF4C0D1), ink: Color(hex: 0x72243E), accent: Color(hex: 0xED93B1))
    case .lean: return ArtColors(bg: Color(hex: 0xF5C4B3), ink: Color(hex: 0x712B13), accent: Color(hex: 0xD85A30))
    case .dumbbells: return ArtColors(bg: Color(hex: 0x9FE1CB), ink: Color(hex: 0x085041), accent: Color(hex: 0x0F6E56))
    case .busy: return ArtColors(bg: Color(hex: 0xFAC775), ink: Color(hex: 0x633806), accent: Color(hex: 0x854F0B))
    case .arms: return ArtColors(bg: Color(hex: 0xF7C1C1), ink: Color(hex: 0x791F1F), accent: Color(hex: 0xA32D2D))
    case .comeback: return ArtColors(bg: Color(hex: 0xFAEEDA), ink: Color(hex: 0x633806), accent: Color(hex: 0xEF9F27))
    }
}

/// The drawing only (transparent background), on a 140 × 80 grid scaled to fit.
struct ProgramArtwork: View {
    let art: ProgramArt

    var body: some View {
        let c = artColors(art)
        Canvas { ctx, size in
            let k = size.width / 140
            let g = ArtGrid(ctx: ctx, k: k, ink: c.ink)
            switch art {
            case .firstSteps:
                g.oval(22, 62, 6, 9); g.oval(38, 48, 6, 9); g.oval(54, 58, 6, 9, alpha: 0.5); g.oval(70, 42, 6, 9, alpha: 0.5)
                g.line(92, 30, 128, 30); g.rect(88, 20, 8, 20); g.rect(124, 20, 8, 20)
            case .strength:
                g.line(10, 44, 130, 44)
                g.rect(22, 18, 10, 52); g.rect(34, 26, 8, 36); g.rect(108, 18, 10, 52); g.rect(98, 26, 8, 36)
            case .pushPullLegs:
                g.line(18, 40, 42, 40, w: 5); g.poly([(34, 30), (44, 40), (34, 50)], w: 5)
                g.line(82, 40, 58, 40, w: 5); g.poly([(66, 30), (56, 40), (66, 50)], w: 5)
                g.line(110, 18, 110, 58, w: 5); g.poly([(100, 48), (110, 58), (120, 48)], w: 5)
            case .upperLower:
                g.rect(20, 8, 70, 30, r: 5); g.rectStroke(20, 42, 70, 30, r: 5)
                g.circle(114, 40, 17)
                g.text("12", 114, 40, 15, Color(hex: 0xF1EFE8))
            case .glutes:
                g.rect(22, 52, 96, 8, r: 3); g.line(34, 60, 34, 74); g.line(106, 60, 106, 74)
                g.line(14, 32, 126, 32)
                g.circle(26, 32, 13, c.accent); g.circle(114, 32, 13, c.accent); g.circle(26, 32, 3); g.circle(114, 32, 3)
            case .lean:
                var handle = Path()
                handle.move(to: CGPoint(x: 56 * k, y: 30 * k))
                handle.addCurve(to: CGPoint(x: 84 * k, y: 30 * k), control1: CGPoint(x: 56 * k, y: 18 * k), control2: CGPoint(x: 84 * k, y: 18 * k))
                ctx.stroke(handle, with: .color(c.ink), style: StrokeStyle(lineWidth: 3 * k, lineCap: .round))
                var bell = Path()
                bell.move(to: CGPoint(x: 48 * k, y: 40 * k))
                bell.addCurve(to: CGPoint(x: 70 * k, y: 28 * k), control1: CGPoint(x: 48 * k, y: 32 * k), control2: CGPoint(x: 56 * k, y: 28 * k))
                bell.addCurve(to: CGPoint(x: 92 * k, y: 40 * k), control1: CGPoint(x: 84 * k, y: 28 * k), control2: CGPoint(x: 92 * k, y: 32 * k))
                bell.addLine(to: CGPoint(x: 92 * k, y: 62 * k))
                bell.addCurve(to: CGPoint(x: 82 * k, y: 72 * k), control1: CGPoint(x: 92 * k, y: 68 * k), control2: CGPoint(x: 88 * k, y: 72 * k))
                bell.addLine(to: CGPoint(x: 58 * k, y: 72 * k))
                bell.addCurve(to: CGPoint(x: 48 * k, y: 62 * k), control1: CGPoint(x: 52 * k, y: 72 * k), control2: CGPoint(x: 48 * k, y: 68 * k))
                bell.closeSubpath()
                ctx.fill(bell, with: .color(c.ink))
                var flame = Path()
                flame.move(to: CGPoint(x: 104 * k, y: 52 * k))
                flame.addCurve(to: CGPoint(x: 104 * k, y: 28 * k), control1: CGPoint(x: 96 * k, y: 46 * k), control2: CGPoint(x: 98 * k, y: 36 * k))
                flame.addCurve(to: CGPoint(x: 110 * k, y: 40 * k), control1: CGPoint(x: 106 * k, y: 34 * k), control2: CGPoint(x: 110 * k, y: 34 * k))
                flame.addCurve(to: CGPoint(x: 114 * k, y: 32 * k), control1: CGPoint(x: 114 * k, y: 38 * k), control2: CGPoint(x: 114 * k, y: 34 * k))
                flame.addCurve(to: CGPoint(x: 110 * k, y: 54 * k), control1: CGPoint(x: 120 * k, y: 40 * k), control2: CGPoint(x: 118 * k, y: 52 * k))
                ctx.stroke(flame, with: .color(c.accent), style: StrokeStyle(lineWidth: 3 * k, lineCap: .round, lineJoin: .round))
            case .dumbbells:
                g.line(22, 34, 58, 34); g.rect(14, 24, 10, 20); g.rect(56, 24, 10, 20)
                g.line(22, 60, 58, 60); g.rect(14, 50, 10, 20); g.rect(56, 50, 10, 20)
                g.poly([(90, 44), (108, 28), (126, 44), (126, 68), (90, 68)], close: true)
                g.rect(102, 54, 12, 14, r: 1)
            case .busy:
                g.line(70, 6, 70, 14); g.line(62, 6, 78, 6); g.line(94, 20, 100, 14)
                g.ring(70, 46, 30)
                g.text("45", 70, 46, 20, c.ink)
            case .arms:
                g.poly([(12, 50), (24, 42), (34, 50), (44, 42), (54, 50), (66, 42)])
                g.rect(4, 38, 8, 24); g.rect(66, 34, 8, 24)
                g.line(108, 6, 108, 22); g.ring(108, 26, 5); g.line(108, 31, 108, 58)
                g.rect(96, 58, 24, 16)
            case .comeback:
                var sun = Path()
                sun.addArc(center: CGPoint(x: 70 * k, y: 58 * k), radius: 36 * k, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                sun.closeSubpath()
                ctx.fill(sun, with: .color(c.accent))
                let ray = Color(hex: 0xBA7517)
                g.line(70, 6, 70, 14, color: ray); g.line(36, 20, 42, 26, color: ray); g.line(104, 20, 98, 26, color: ray)
                g.line(20, 44, 28, 44, color: ray); g.line(112, 44, 120, 44, color: ray)
                g.line(46, 62, 94, 62); g.rect(38, 52, 10, 20); g.rect(92, 52, 10, 20)
            }
        }
        .aspectRatio(140 / 80, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct ArtGrid {
    let ctx: GraphicsContext
    let k: CGFloat
    let ink: Color

    func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, w: CGFloat = 3, color: Color? = nil) {
        var p = Path(); p.move(to: CGPoint(x: x1 * k, y: y1 * k)); p.addLine(to: CGPoint(x: x2 * k, y: y2 * k))
        ctx.stroke(p, with: .color(color ?? ink), style: StrokeStyle(lineWidth: w * k, lineCap: .round))
    }
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 2) {
        ctx.fill(Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: r * k), with: .color(ink))
    }
    func rectStroke(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 2) {
        ctx.stroke(Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: r * k), with: .color(ink), lineWidth: 3 * k)
    }
    func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, alpha: Double = 1) {
        ctx.fill(Path(ellipseIn: CGRect(x: (cx - rx) * k, y: (cy - ry) * k, width: 2 * rx * k, height: 2 * ry * k)), with: .color(ink.opacity(alpha)))
    }
    func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ color: Color? = nil) {
        ctx.fill(Path(ellipseIn: CGRect(x: (cx - r) * k, y: (cy - r) * k, width: 2 * r * k, height: 2 * r * k)), with: .color(color ?? ink))
    }
    func ring(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
        ctx.stroke(Path(ellipseIn: CGRect(x: (cx - r) * k, y: (cy - r) * k, width: 2 * r * k, height: 2 * r * k)), with: .color(ink), lineWidth: 3 * k)
    }
    func poly(_ pts: [(CGFloat, CGFloat)], w: CGFloat = 3, close: Bool = false) {
        var p = Path()
        p.move(to: CGPoint(x: pts[0].0 * k, y: pts[0].1 * k))
        for pt in pts.dropFirst() { p.addLine(to: CGPoint(x: pt.0 * k, y: pt.1 * k)) }
        if close { p.closeSubpath() }
        ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: w * k, lineCap: .round, lineJoin: .round))
    }
    func text(_ s: String, _ cx: CGFloat, _ cy: CGFloat, _ size: CGFloat, _ color: Color) {
        ctx.draw(Text(s).font(.system(size: size * k, weight: .bold)).foregroundColor(color), at: CGPoint(x: cx * k, y: cy * k))
    }
}

// MARK: - Program card (thumbnail)

struct ProgramThumb: View {
    let program: TrainingProgram
    var active = false
    var pro = false
    let onTap: () -> Void

    var body: some View {
        let c = artColors(program.art)
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                ProgramArtwork(art: program.art).padding(.horizontal, 8).padding(.vertical, 2)
                Text(program.name).font(Typo.label).foregroundStyle(c.ink).lineLimit(2).multilineTextAlignment(.leading)
                Text(program.line).font(Typo.small).foregroundStyle([.glutes, .comeback].contains(program.art) ? c.ink : c.accent)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(c.bg, in: RoundedRectangle(cornerRadius: 16))
            .overlay(alignment: .topTrailing) {
                if let badge = active ? tr("Active") : (program.free ? tr("Free") : (pro ? nil : tr("Pro"))) {
                    Text(badge).font(Typo.caps).foregroundStyle(c.ink)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(program.name), \(program.line)")
    }
}

// MARK: - Coach screen card

/// The program you follow, or an invitation to pick one. Tapping opens the programs.
struct ProgramCoachCard: View {
    let view: ProgramView?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            if let v = view {
                let c = artColors(v.program.art)
                let pr = v.progress
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("YOUR PROGRAM")).font(Typo.caps).foregroundStyle(c.ink)
                        Text(v.program.name).font(Typo.headline).foregroundStyle(c.ink)
                        Text(status(v)).font(Typo.small).foregroundStyle(c.ink).multilineTextAlignment(.leading)
                        if pr.weeks != nil {
                            ProgressView(value: pr.fraction).tint(c.ink).padding(.top, 4)
                        }
                        if !v.locked && !pr.finished {
                            WeekDots(done: pr.dayInWeek - 1, total: pr.daysPerWeek, ink: c.ink).padding(.top, 4)
                        }
                    }
                    Spacer(minLength: 0)
                    ProgramArtwork(art: v.program.art).frame(width: 84)
                }
                .padding(14)
                .background(c.bg, in: RoundedRectangle(cornerRadius: 16))
            } else {
                let c = artColors(.pushPullLegs)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Follow a program")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Text(tr("Pick a proven plan. The coach still suggests every weight for you.")).font(Typo.small).foregroundStyle(Brand.muted)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    ProgramArtwork(art: .pushPullLegs).padding(6).frame(width: 76).background(c.bg, in: RoundedRectangle(cornerRadius: 10))
                }
                .padding(14)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
            }
        }
        .buttonStyle(.plain)
    }

    private func status(_ v: ProgramView) -> String {
        let pr = v.progress
        if v.locked && v.active.together { return tr("Your crew's owner no longer has Pro. The coach picks your days for now.") }
        if v.locked { return tr("Part of Pro. The coach picks your days until you renew.") }
        if pr.finished { return tr("Program complete. Pick your next one.") }
        var s = pr.weeks.map { tr("Week {0} of {1} · next: {2}", pr.week, $0, pr.day.title) } ?? tr("Next: {0}", pr.day.title)
        if let d = v.trialWorkoutsLeft { s += " · " + tr("Free trial: {0} workouts left", d) }
        if v.active.together { s += " · " + tr("with your crew") }
        return s
    }
}

/// This week's program workouts: ✓ done, filled = next, ring = still to come.
struct WeekDots: View {
    let done: Int
    let total: Int
    let ink: Color
    var body: some View {
        HStack(spacing: 6) {
            Text(tr("This week")).font(Typo.caps).foregroundStyle(ink)
            ForEach(0..<min(max(total, 1), 7), id: \.self) { i in
                if i < done {
                    Circle().fill(ink).frame(width: 18, height: 18)
                        .overlay(Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white))
                } else if i == done {
                    Circle().fill(ink.opacity(0.35)).frame(width: 18, height: 18)
                } else {
                    Circle().stroke(ink.opacity(0.5), lineWidth: 1.5).frame(width: 18, height: 18)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("{0} of {1} this week", max(done, 0), total))
    }
}

// MARK: - Programs screen

/// The Programs tab: Ironcue programs, or your own routines and training block.
struct ProgramsTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onStarted: () -> Void
    @State private var mine: Bool
    @State private var showPro = false
    private let showsDone: Bool

    /// Opened from Train's Programs or My routines tile: that page only, no switcher.
    private let single: Bool

    init(onStarted: @escaping () -> Void, startOnRoutines: Bool = false, showsDone: Bool = false, single: Bool = false) {
        self.onStarted = onStarted
        self._mine = State(initialValue: startOnRoutines)
        self.showsDone = showsDone
        self.single = single
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !single {
                    Picker("", selection: $mine) {
                        Text(tr("Ironcue programs")).tag(false)
                        Text(tr("My routines")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
                if mine {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            RoutinesSection(onStarted: onStarted, openPro: { showPro = true })
                            Text(tr("TRAINING BLOCK")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 12)
                            if model.pro {
                                ProgramCard()
                            } else {
                                LockedCard(title: tr("Training blocks"), blurb: tr("4–8 week blocks: build, a lighter week, then a test week.")) { showPro = true }
                            }
                        }
                        .padding(16)
                    }
                    .background(Brand.page)
                } else {
                    ProgramsView(onStarted: onStarted)
                }
            }
            .background(Brand.page)
            .navigationTitle(single && mine ? tr("My routines") : tr("Programs"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showsDone { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
                else { ToolbarItem(placement: .primaryAction) { BellButton() }; ToolbarItem(placement: .primaryAction) { AccountButton() } }
            }
            .navigationDestination(isPresented: $showPro) { ProView() }
        }
    }
}

/// Your own routines (free; the coach fills in and adjusts the weights).
struct RoutinesSection: View {
    @Environment(AppModel.self) private var model
    let onStarted: () -> Void
    let openPro: () -> Void
    @State private var editingRoutine: Routine?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.routines.isEmpty {
                Text(tr("Build your own routine. The coach fills in the weights from your history and adjusts them as you get stronger."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            ForEach(model.routines) { r in
                HStack(spacing: 10) {
                    Button { editingRoutine = r } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(Typo.label).foregroundStyle(Brand.ink)
                            Text(tr("{0} exercises · tap to edit", r.items.count)).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    ShareRoutineButton(routine: r)
                    Button(tr("Start")) { model.startRoutine(r); onStarted() }
                        .font(Typo.label)
                        .buttonStyle(.borderedProminent)
                        .disabled(model.active != nil)
                }
                .padding(14)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
            }
            if Routine.canCreate(count: model.routines.count, pro: model.pro) {
                Button { editingRoutine = Routine() } label: {
                    Label(model.pro ? tr("New routine") : tr("New routine ({0} of {1} used)", model.routines.count, Routine.freeLimit), systemImage: "plus").font(Typo.label)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.blueBorder, style: StrokeStyle(lineWidth: 1, dash: [5])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Brand.link)
            } else {
                LockedCard(title: tr("Unlimited routines"),
                           blurb: tr("Free accounts can keep {0} routines. Go Pro to build as many as you like.", Routine.freeLimit), onUnlock: openPro)
            }
        }
        .sheet(item: $editingRoutine) { RoutineEditor(initial: $0) }
    }
}

struct ProgramsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var onStarted: (() -> Void)? = nil
    @State private var open: ProgramPick?
    @State private var openGoal: ProgramGoal?
    @State private var quiz = false
    @State private var confirmStop = false
    @State private var showPro = false
    @State private var filter: ProgramFilter = .all
    @State private var now = Int64(Date().timeIntervalSince1970 * 1000)

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private func filterLabel(_ f: ProgramFilter) -> String {
        switch f {
        case .all: return tr("All {0}", ProgramShelf.total)
        case .free: return tr("Free")
        case .gym: return tr("Gym")
        case .home: return tr("At home")
        case .short: return tr("2–3 days")
        case .new: return tr("New")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let v = model.programView {
                    ProgramCoachCard(view: v) { open = ProgramPick(v.program, v.active.daysPerWeek) }
                    Button(tr("Stop program, let the coach pick each day")) { confirmStop = true }
                        .font(Typo.label).foregroundStyle(Brand.link)
                }
                Text(tr("{0} plans · tap one to see the full plan", ProgramShelf.total)).font(Typo.body).foregroundStyle(Brand.muted).padding(.top, 4)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ProgramFilter.allCases, id: \.self) { f in
                            PillChip(label: filterLabel(f), selected: filter == f) { filter = f }
                        }
                    }
                }
                let activeId = model.programView?.program.id
                let sections = ProgramShelf.sections(filter, now: now)
                if sections.isEmpty {
                    Text(tr("Nothing matches.")).font(Typo.body).foregroundStyle(Brand.muted).padding(.vertical, 12)
                }
                ForEach(sections) { sec in
                    HStack(spacing: 8) {
                        Circle().fill(goalColor(sec.goal.id)).frame(width: 8, height: 8)
                        Text(sec.goal.title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Text("\(sec.programs.count)").font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    .padding(.top, 10)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(sec.programs) { p in
                            ProgramCube(program: p, tint: goalColor(sec.goal.id), active: p.id == activeId, pro: model.pro,
                                        isNew: ProgramShelf.isNew(p.id, now: now)) {
                                openGoal = sec.goal
                                let v = model.programView
                                open = ProgramPick(p, v?.program.id == p.id ? v!.active.daysPerWeek : p.dayOptions[0])
                            }
                        }
                    }
                }
                Button { quiz = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Find my program")).font(Typo.bodyBold)
                        Text(tr("Four quick questions and I'll suggest the best fit.")).font(Typo.small)
                    }
                    .foregroundStyle(Brand.blueInk)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.blueBorder))
                }
                .buttonStyle(.plain)
                Text(tr("Every program is our own. It sets the days, exercises, sets and reps; the coach suggests your weights and adapts them each session."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                SafetyNote().padding(.top, 6)
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Programs"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showPro) { ProView() }
        .sheet(item: $open) { pick in
            ProgramDetailSheet(pick: pick,
                               alternatives: (openGoal?.programIds ?? []).compactMap { ProgramCatalog.byId($0) }.count > 1
                                   ? (openGoal?.programIds ?? []).compactMap { ProgramCatalog.byId($0) } : [],
                               onStarted: { open = nil; if let onStarted { onStarted() } else { dismiss() } }, onOpenPro: { open = nil; showPro = true })
        }
        .sheet(isPresented: $quiz) {
            QuizSheet(experience: model.profile?.experience ?? .intermediate,
                      days: model.profile?.daysPerWeek ?? 3,
                      equipment: model.profile?.equipment ?? .fullGym) { pick in
                quiz = false
                openGoal = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { open = pick }
            }
        }
        .alert(tr("Stop this program?"), isPresented: $confirmStop) {
            Button(tr("Stop program"), role: .destructive) { model.stopProgram() }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Your workouts and weights stay. The coach goes back to picking each day for you."))
        }
    }
}

struct ProgramDetailSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var pm
    let pick: ProgramPick
    /// Other programs for the same goal (switch between them here).
    var alternatives: [TrainingProgram] = []
    let onStarted: () -> Void
    let onOpenPro: () -> Void
    @State private var days = 0
    @State private var confirmSwitch = false
    @State private var other: TrainingProgram?

    var body: some View {
        let p = other ?? pick.program
        let current = model.programView
        let isCurrent = current?.program.id == p.id
        let base = other == nil ? pick.daysPerWeek : p.dayOptions[0]
        let chosen = days == 0 ? (isCurrent ? current!.active.daysPerWeek : base) : days
        let levels = BodyMap.levels(p.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 4) {
                    VStack(spacing: 4) {
                        BodyPicture(programId: p.id, back: false).frame(maxWidth: .infinity).frame(height: 210)
                        Text(tr("FRONT")).font(Typo.caps).foregroundStyle(Brand.muted)
                    }
                    VStack(spacing: 4) {
                        BodyPicture(programId: p.id, back: true).frame(maxWidth: .infinity).frame(height: 210)
                        Text(tr("BACK")).font(Typo.caps).foregroundStyle(Brand.muted)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
                if !alternatives.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(alternatives) { a in
                                PillChip(label: a.name, selected: a.id == p.id) { other = a.id == pick.program.id ? nil : a; days = 0 }
                            }
                        }
                    }
                }
                Text(tr("YOUR PLAN")).font(Typo.caps).foregroundStyle(Brand.link)
                Text(p.name).font(Typo.title).foregroundStyle(Brand.ink)
                Text(p.line).font(Typo.body).foregroundStyle(Brand.muted)
                HStack(spacing: 12) {
                    RadarChart(series: [RadarSeries(values: Radar.program(p.id), color: Brand.blue)], size: 150,
                               description: tr("Which muscles {0} works", p.name))
                    Text(tr("Where this program puts the work. Bigger = more sets.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                if let main = BodyMap.mainText(levels) {
                    Text(tr("Works {0}", main.lowercased())).font(Typo.bodyBold).foregroundStyle(Brand.link)
                }
                if let w = p.weeks, !isCurrent {
                    let finish = Calendar.current.date(byAdding: .weekOfYear, value: w, to: Date()) ?? Date()
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(tr("Start today")).font(Typo.label)
                            Spacer()
                            Text(tr("Finish line: {0}", finish.formatted(Date.FormatStyle().day().month(.wide).locale(Locale(identifier: I18n.lang))))).font(Typo.label)
                        }
                        ProgressView(value: 0.03).tint(Brand.blue)
                        Text(tr("Miss a day and the plan moves with you.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    .padding(14)
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
                }
                Text(p.blurb).font(Typo.body).foregroundStyle(Brand.muted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach([p.goal, p.schedule, p.level.label, p.needs == .fullGym ? tr("Full gym") : tr("Gym or dumbbells"),
                                 p.free ? tr("Free") : tr("Pro")], id: \.self) { tag in
                            Text(tag).font(Typo.small).foregroundStyle(Brand.blueInk)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                if p.dayOptions.count > 1 {
                    Text(tr("DAYS PER WEEK")).font(Typo.caps).foregroundStyle(Brand.muted)
                    Picker(tr("Days per week"), selection: Binding(get: { chosen }, set: { days = $0 })) {
                        ForEach(p.dayOptions, id: \.self) { Text(tr("{0} days", $0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Text(tr("WHAT YOU'LL DO")).font(Typo.caps).foregroundStyle(Brand.muted)
                // Free users see the first day in full and the rest by name (Pro is what runs the plan for you).
                let canFollow = model.canFollow(p)
                let full = canFollow ? Int.max : ProgramCatalog.previewFullDays(p, pro: model.pro)
                ForEach(Array(uniqueDays(p, chosen).enumerated()), id: \.element) { n, idx in
                    let day = p.days[idx]
                    Card {
                        HStack {
                            Text(day.title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Spacer()
                            if n >= full {
                                Text(tr("{0} exercises", day.slots.count)).font(Typo.small).foregroundStyle(Brand.muted)
                                Image(systemName: "lock.fill").font(.caption).foregroundStyle(Brand.muted).accessibilityLabel(tr("Pro"))
                            }
                        }
                        if n < full { ForEach(Array(day.slots.enumerated()), id: \.offset) { _, s in
                            HStack {
                                Text(tr(s.names[0])).font(Typo.small).foregroundStyle(Brand.ink)
                                Spacer()
                                Text(s.repMin == s.repMax ? "\(s.sets) × \(s.repMin)" : "\(s.sets) × \(s.repMin)–\(s.repMax)")
                                    .font(Typo.small).foregroundStyle(Brand.muted)
                            }
                        } }
                    }
                }
                if p.phases.count > 1 || !p.deloadWeeks.isEmpty {
                    let parts = p.phases.map { tr("from week {0}: {1}", $0.fromWeek, $0.name) }
                        + (p.deloadWeeks.isEmpty ? [] : [tr("lighter weeks: {0}", p.deloadWeeks.sorted().map(String.init).joined(separator: ", "))])
                    let text = parts.joined(separator: " · ")
                    Text(text.prefix(1).uppercased() + text.dropFirst()).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Text(tr("Your weights carry over from your history. If you can't do an exercise, the coach swaps in the same movement."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                if !p.free && !model.pro { WhatProAdds() }
                SafetyNote()

                if !canFollow {
                    PrimaryButton(title: tr("Unlock with Pro"), action: onOpenPro)
                    Text(tr("New Pro subscribers can try it free for 1 week. Cancel anytime in the App Store before the week ends and you won't be charged."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                } else if isCurrent {
                    if chosen != current!.active.daysPerWeek {
                        PrimaryButton(title: tr("Restart with {0} days", chosen)) { start(p, chosen) }
                    } else {
                        SecondaryButton(title: tr("You're on this program")) { onStarted() }
                    }
                } else if current != nil {
                    PrimaryButton(title: tr("Switch to this program")) { confirmSwitch = true }
                } else {
                    PrimaryButton(title: tr("Start my plan")) { start(p, chosen) }
                }
                if let crew = pm.crew, crew.members.count >= 2, canFollow || crew.ownerPro, !(isCurrent && current?.active.together == true) {
                    SecondaryButton(title: tr("Follow together with {0}", crew.othersLabel(pm.myId))) {
                        model.startCrewProgram(p, daysPerWeek: chosen)
                        onStarted()
                    }
                    Text(tr("Same exercises for everyone, each at your own level with your own weights. Stronger lifters get a short bonus block."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            .padding(20)
        }
        .background(Brand.page)
        .presentationDragIndicator(.visible)
        .alert(tr("Switch to {0}?", p.name), isPresented: $confirmSwitch) {
            Button(tr("Switch")) { start(p, chosen) }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("You'll start {0} from week 1. Your workouts, records and weights all carry over.", p.name))
        }
    }

    private func uniqueDays(_ p: TrainingProgram, _ d: Int) -> [Int] {
        var seen = Set<Int>()
        return p.rotation(d).filter { seen.insert($0).inserted }
    }

    private func start(_ p: TrainingProgram, _ d: Int, trial: Bool = false) {
        if model.startProgram(p, daysPerWeek: d, trial: trial) { onStarted() } else { onOpenPro() }
    }
}

/// Why Pro: what the coach does that a copied list can't.
struct WhatProAdds: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("WHAT PRO ADDS")).font(Typo.caps).foregroundStyle(Brand.muted)
            ForEach([tr("The coach suggests every weight from your history"),
                     tr("It changes week by week, with lighter weeks to recover"),
                     tr("It keeps your place, even after a missed week")], id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark").foregroundStyle(Brand.up)
                    Text(line).font(Typo.small).foregroundStyle(Brand.ink)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}

/// Programs and weights are suggestions: lift to your own capacity.
struct SafetyNote: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle").foregroundStyle(Brand.blueInk)
            Text(tr("Programs and weights are suggestions. Lift what feels right for your body today, and stop if anything hurts.")).font(Typo.small).foregroundStyle(Brand.blueInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Quick-start quiz

struct QuizSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var experience: Experience
    @State var days: Int
    @State private var equipment: Equipment
    @State private var goal: QuizGoal?
    @State private var step = 0
    let onPick: (ProgramPick) -> Void

    init(experience: Experience, days: Int, equipment: Equipment, onPick: @escaping (ProgramPick) -> Void) {
        _experience = State(initialValue: experience)
        _days = State(initialValue: min(6, max(2, days)))
        _equipment = State(initialValue: equipment == .fullGym ? .fullGym : .dumbbells)
        self.onPick = onPick
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if step < 4 {
                        Text(tr("Question {0} of 4", step + 1)).font(Typo.caps).foregroundStyle(Brand.muted)
                    }
                    Text(title).font(Typo.title).foregroundStyle(Brand.ink).padding(.bottom, 4)
                    switch step {
                    case 0:
                        ForEach(QuizGoal.allCases, id: \.self) { g in choice(g.label, goal == g) { goal = g; step = 1 } }
                    case 1:
                        ForEach(2...6, id: \.self) { d in choice(tr("{0} days", d), days == d) { days = d; step = 2 } }
                    case 2:
                        choice(tr("A full gym"), equipment == .fullGym) { equipment = .fullGym; step = 3 }
                        choice(tr("At home, with dumbbells"), equipment == .dumbbells) { equipment = .dumbbells; step = 3 }
                    case 3:
                        ForEach(Experience.allCases, id: \.self) { x in choice("\(x.label) · \(x.blurb)", experience == x) { experience = x; step = 4 } }
                    default:
                        let r = ProgramCatalog.recommend(QuizAnswers(goal: goal ?? .general, daysPerWeek: days, equipment: equipment, experience: experience))
                        ProgramThumb(program: r.best.program, pro: true) { onPick(r.best) }
                        PrimaryButton(title: tr("See {0}", r.best.program.name)) { onPick(r.best) }
                        Text(tr("Also a good fit:")).font(Typo.label).foregroundStyle(Brand.muted).padding(.top, 6)
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(r.alternatives) { a in ProgramThumb(program: a.program, pro: true) { onPick(a) } }
                        }
                    }
                }
                .padding(20)
            }
            .background(Brand.page)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == 0 ? tr("Cancel") : tr("Back")) { if step == 0 { dismiss() } else { step -= 1 } }
                }
            }
        }
    }

    private var title: String {
        switch step {
        case 0: return tr("What's your main goal?")
        case 1: return tr("How many days a week can you train?")
        case 2: return tr("Where do you train?")
        case 3: return tr("How long have you been lifting?")
        default: return tr("Your best fit")
        }
    }

    private func choice(_ label: String, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(Typo.body).foregroundStyle(Brand.ink)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Brand.blue : Brand.line))
        }
        .buttonStyle(.plain)
    }
}


/// One goal as a tile: a man and a woman with the worked muscles coloured, the goal, and the program behind it.
/// Each goal's colour: the dot by its heading and the tint behind its programs' pictures.
func goalColor(_ id: String) -> Color {
    switch id {
    case "strong": return Color(hex: 0x3B82F6)
    case "muscle": return Color(hex: 0x6366F1)
    case "glutes": return Color(hex: 0xEC4899)
    case "arms": return Color(hex: 0x14B8A6)
    case "lean": return Color(hex: 0xF59E0B)
    case "home": return Color(hex: 0x22C55E)
    case "start": return Color(hex: 0x38BDF8)
    default: return Color(hex: 0xA78BFA)
    }
}

/// One program as a card: the body with the worked muscles coloured, its name, what it's for, days and gear.
struct ProgramCube: View {
    let program: TrainingProgram
    let tint: Color
    let active: Bool
    let pro: Bool
    let isNew: Bool
    let action: () -> Void

    var body: some View {
        let levels = BodyMap.levels(program.id)
        let badge: String? = active ? tr("Active") : (program.free ? tr("Free") : (pro ? nil : tr("Pro")))
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                BodyPicture(programId: program.id, back: BodyMap.backFirst(levels))
                    .frame(maxWidth: .infinity).frame(height: 118)
                    .padding(.top, 4)
                    .overlay(alignment: .topTrailing) {
                        if let badge {
                            Text(badge).font(Typo.small).foregroundStyle(Brand.blueInk)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                if isNew { Text(tr("NEW")).font(Typo.caps).foregroundStyle(Color(hex: 0xF5B83D)) }
                Text(program.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    .multilineTextAlignment(.leading).lineLimit(2)
                Text(program.line).font(Typo.small).foregroundStyle(Brand.muted)
                    .multilineTextAlignment(.leading).lineLimit(2, reservesSpace: true)
                Text(ProgramShelf.daysText(program) + " · " + ProgramShelf.gearText(program))
                    .font(Typo.caps).foregroundStyle(Brand.muted).lineLimit(1)
            }
            .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(LinearGradient(colors: [Brand.blue.opacity(0.26), .clear], startPoint: .top, endPoint: .bottom))
            .background(Brand.card)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(active ? Brand.blue : Brand.line, lineWidth: active ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
