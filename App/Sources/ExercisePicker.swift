import SwiftUI
import RepWiseCore

/// Build workout: pick several exercises at once (numbered in the order you pick; the tray at the top can be
/// reordered by dragging), with muscle tabs, equipment buttons and search together. Each card shows your own numbers:
/// a little trend of recent workouts and your best set last time.
///
/// With `onPickMany` it's the multi-pick "Build workout"; without, tapping + picks one exercise right away.
struct ExercisePicker: View {
    let exercises: [ExerciseInfo]
    let onPick: (ExerciseInfo) -> Void
    var onCreate: (() -> Void)? = nil
    /// Your setup from your profile; shows the "My gym" button that hides equipment you don't have.
    var equipment: Equipment? = nil
    var onPickMany: (([ExerciseInfo]) -> Void)? = nil
    var title: String? = nil

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var tab = MuscleTab.all
    @State private var gears: Set<Gear> = []
    @State private var myGym = true
    @State private var picked: [Int64] = []
    @State private var details: ExerciseInfo?
    @Namespace private var fluid
    @State private var trends: [Int64: ExerciseTrend] = [:]
    @State private var offers = 0
    @State private var joining = false

    private var multi: Bool { onPickMany != nil }
    private var gym: Equipment? { myGym && equipment != nil && equipment != .fullGym ? equipment : nil }
    private var byId: [Int64: ExerciseInfo] { Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
    private var results: [ExerciseInfo] { ExerciseSearch.filterMany(exercises, query: query, tab: tab, gears: gears, myGym: gym) }
    /// Counts per equipment button: what's left with the other filters (ignoring the equipment choice itself).
    private var counts: [Gear: Int] {
        Dictionary(grouping: ExerciseSearch.filterMany(exercises, query: query, tab: tab, gears: [], myGym: gym), by: \.gear).mapValues(\.count)
    }
    private var filtering: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty || tab != .all || !gears.isEmpty }

    private func toggle(_ e: ExerciseInfo) {
        guard multi else { onPick(e); return }
        if let i = picked.firstIndex(of: e.id) { picked.remove(at: i) } else { picked.append(e.id) }
    }

    var body: some View { looks.boxed() }
    @ViewBuilder private var looks: some View {
        let res = results
        let ok = Set(res.map(\.id))
        let often = ExerciseTrends.often(trends).filter { ok.contains($0) }
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Brand.muted)
                    TextField(tr("Bench, squat, row…"), text: $query).submitLabel(.search).autocorrectionDisabled()
                        .onChange(of: query) { _, q in if q.count > 40 { query = String(q.prefix(40)) } }
                }
                .box().padding(.horizontal, 18).padding(.top, 6)
                if multi && !picked.isEmpty { tray }
                filters
                if filtering { summary(res.count) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if !filtering && offers > 0 {
                            Rows([Line("dumbbell", offers == 1 ? tr("1 of your own exercises is now in Ironcue") : tr("{0} of your own exercises are now in Ironcue", offers), tr("Join them and keep one history")) { joining = true }.any()])
                        }
                        if !filtering && !often.isEmpty {
                            Caption(tr("You do these often"))
                            Rows(often.compactMap { byId[$0] }.map { card($0).any() })
                            Caption(tr("All · A–Z"))
                        }
                        if res.isEmpty { Small(tr("No exercises match. Try fewer filters.")) }
                        // Groups of ten, so a long list still opens at once.
                        ForEach(groups(filtering ? res : res.filter { !often.contains($0.id) }), id: \.first?.id) { g in Rows(g.map { card($0).any() }) }
                        if let onCreate {
                            let q = query.trimmingCharacters(in: .whitespaces)
                            LineButton(q.isEmpty ? tr("Can't find it? Make your own exercise") : tr("Can't find it? Make your own \"{0}\" exercise", q), action: onCreate)
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 8)
                }
                if multi && !picked.isEmpty { footer }
            }
            .background(TabPageBackground())
            .navigationTitle(title ?? (multi ? tr("Build workout") : tr("Pick an exercise"))).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "chevron.left").fontWeight(.semibold) }.accessibilityLabel(tr("Back")) }
                if let onCreate { ToolbarItem(placement: .confirmationAction) { Button(tr("+ Own"), action: onCreate) } }
            }
        }
        .tint(Brand.link)
        .task { trends = model.exerciseTrends(); offers = model.joinOffers.count }
        .sheet(isPresented: $joining, onDismiss: { offers = model.joinOffers.count; trends = model.exerciseTrends() }) { JoinExercisesView() }
        .sheet(item: $details) { e in
            ExercisePage(exercise: e, onAdd: { toggle(e); details = nil }, added: picked.contains(e.id)).fluidPage("pick-\(e.id)", fluid)
        }
    }

    // MARK: your workout so far (drag to reorder)
    private var tray: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("YOUR WORKOUT · {0}", picked.count)).font(Typo.caps).foregroundStyle(Brand.muted)
                Spacer()
                if picked.count > 1 { Text(tr("Hold and drag to reorder")).font(Typo.caps).foregroundStyle(Brand.muted) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(picked.enumerated()), id: \.element) { i, id in
                        if let e = byId[id] {
                            HStack(spacing: 8) {
                                Text("\(i + 1)").font(Typo.number(17)).foregroundStyle(.white)
                                    .frame(width: 28, height: 28).background(Brand.blue, in: RoundedRectangle(cornerRadius: 8))
                                Text(e.name).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(1)
                                Text("⋮⋮").foregroundStyle(Brand.muted)
                            }
                            .padding(.leading, 4).padding(.trailing, 8).frame(minHeight: 40)
                            .background(Brand.page, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.line))
                            .draggable(String(id))
                            .dropDestination(for: String.self) { items, _ in
                                guard let s = items.first, let moved = Int64(s), let from = picked.firstIndex(of: moved),
                                      let to = picked.firstIndex(of: id), from != to else { return false }
                                withAnimation { picked.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to) }
                                return true
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel(tr("{0}, number {1}", e.name, i + 1))
                            .accessibilityActions {
                                if i > 0 { Button(tr("Move earlier")) { picked.swapAt(i, i - 1) } }
                                if i < picked.count - 1 { Button(tr("Move later")) { picked.swapAt(i, i + 1) } }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Brand.card.opacity(0.6))
    }

    // MARK: one row of chips: your gym and muscles, then equipment
    private var filters: some View {
        let c = counts
        return VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let equipment, equipment != .fullGym { Chip(tr("My gym"), myGym) { myGym.toggle(); if myGym { gears = gears.filter { equipment.allowsGear($0) } } } }
                    ForEach(MuscleTab.allCases) { t in Chip(t.label, tab == t) { tab = t } }
                }
                .padding(.horizontal, 18)
            }
            if filtering {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Gear.allCases.filter { (c[$0] ?? 0) > 0 }, id: \.self) { g in
                            Chip(g.label + "  \(c[g] ?? 0)", gears.contains(g)) { if gears.contains(g) { gears.remove(g) } else { gears.insert(g) } }
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func groups(_ l: [ExerciseInfo]) -> [[ExerciseInfo]] { stride(from: 0, to: l.count, by: 10).map { Array(l[$0..<min($0 + 10, l.count)]) } }

    private func summary(_ n: Int) -> some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        var t = Text(tr("{0} results", n))
        if !q.isEmpty { t = t + Text(tr(" for ")) + Text("\"\(q)\"").bold().foregroundColor(Brand.ink) }
        if tab != .all { t = t + Text(" · " + tab.label) }
        if !gears.isEmpty { t = t + Text(" · " + gears.map(\.label).sorted().joined(separator: tr(" or "))) }
        return HStack {
            t.font(Typo.small).foregroundStyle(Brand.muted)
            Spacer()
            Button(tr("Clear")) { query = ""; tab = .all; gears = [] }.font(Typo.label).frame(minHeight: 44)
        }
        .padding(.horizontal, 18)
    }

    // MARK: cards
    private func card(_ e: ExerciseInfo) -> some View {
        let n = multi ? picked.firstIndex(of: e.id).map { $0 + 1 } : nil
        let trend = trends[e.id]
        let last = trend.map { t in e.timed ? tr("{0} s", t.last.reps) : t.last.weightKg > 0 ? "\(Units.w(t.last.weightKg)) × \(t.last.reps)" : tr("{0} reps", t.last.reps) }
        return HStack(spacing: 12) {
            Button { details = e } label: {
                HStack(spacing: 12) {
                    LiftPic(name: e.name, size: 48).fluidSource("pick-\(e.id)", fluid)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.name + (e.id >= 100_000 ? " " + tr("(yours)") : "")).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(2).multilineTextAlignment(.leading)
                        Small(e.muscle.label + " · " + (last ?? e.gear.label))
                    }
                    Spacer(minLength: 0)
                    if let t = trend, t.tops.count >= 2 { TrendChart(values: t.tops).frame(width: 52, height: 30).accessibilityHidden(true) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint(tr("Details for {0}", e.name))
            Button { toggle(e) } label: {
                Group { if let n { Text("\(n)").font(Typo.number(22)).foregroundStyle(.white) } else { Image(systemName: "plus").font(.headline).foregroundStyle(Brand.ink) } }
                    .frame(width: 44, height: 44).background(n != nil ? Brand.blue : Brand.quiet, in: Circle())
            }
            .buttonStyle(.plain).accessibilityLabel(n.map { tr("Number {0}, tap to remove", $0) } ?? tr("Add {0}", e.name))
        }
        .padding(.vertical, 8).frame(minHeight: 66)
    }

    // MARK: footer
    private var footer: some View {
        RedCard(hot: true) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(picked.count == 1 ? tr("1 exercise") : tr("{0} exercises", picked.count)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Small(tr("about {0} min · coach sets weights", picked.count * 9))
                }
                Spacer(minLength: 0)
                SmallButton(tr("Add to workout")) { onPickMany?(picked.compactMap { byId[$0] }) }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
    }
}

/// A little line of the top of your recent workouts, the last one marked.
struct TrendLine: View {
    let values: [Double]
    var body: some View {
        GeometryReader { g in
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let r = hi - lo > 0 ? hi - lo : 1
            let pts = values.enumerated().map { i, v in
                CGPoint(x: 3 + CGFloat(i) * (g.size.width - 6) / CGFloat(max(values.count - 1, 1)),
                        y: g.size.height - 3 - CGFloat((v - lo) / r) * (g.size.height - 6))
            }
            ZStack {
                Path { p in p.addLines(pts) }.stroke(Brand.blue, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let l = pts.last { Circle().fill(Brand.blue).frame(width: 5.6, height: 5.6).position(l) }
            }
        }
        .accessibilityHidden(true)
    }
}
