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
                    Segments(options: [(false, tr("Ironcue programs")), (true, tr("My routines"))], selected: mine) { mine = $0 }
                        .padding(.horizontal, 18).padding(.vertical, 8)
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
                    
                } else {
                    ProgramsView(onStarted: onStarted)
                }
            }
            .background(TabPageBackground())
            .toolbarBackground(.hidden, for: .navigationBar)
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
                Rows(hot: true, [Line("sparkles", tr("Find my program"), tr("Four quick questions and I'll suggest the best fit.")) { quiz = true }.any()])
                Text(tr("Every program is our own. It sets the days, exercises, sets and reps; the coach suggests your weights and adapts them each session."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                SafetyNote().padding(.top, 6)
            }
            .padding(16)
        }
        .background(TabPageBackground())
        .navigationTitle(tr("Programs"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showPro) { ProView() }
        .sheet(item: $open) { pick in
            ProgramPage(pick: pick,
                               alternatives: (openGoal?.programIds ?? []).compactMap { ProgramCatalog.byId($0) }.count > 1
                                   ? (openGoal?.programIds ?? []).compactMap { ProgramCatalog.byId($0) } : [],
                               onStarted: { open = nil; if let onStarted { onStarted() } else { dismiss() } }, onOpenPro: { open = nil; showPro = true })
        }
        .sheet(isPresented: $quiz) {
            QuizPage(experience: model.profile?.experience ?? .intermediate,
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

// MARK: - Quick-start quiz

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
