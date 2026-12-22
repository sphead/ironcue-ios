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
    @State private var searching = false
    @State private var tab = MuscleTab.all
    @State private var gears: Set<Gear> = []
    @State private var myGym = true
    @State private var picked: [Int64] = []
    @State private var details: ExerciseInfo?
    @State private var trends: [Int64: ExerciseTrend] = [:]
    @FocusState private var searchFocused: Bool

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

    var body: some View {
        let res = results
        let ok = Set(res.map(\.id))
        let often = ExerciseTrends.often(trends).filter { ok.contains($0) }
        VStack(spacing: 0) {
            header
            if multi && !picked.isEmpty { tray }
            tabs
            equipmentRow
            if filtering { summary(res.count) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if !filtering && !often.isEmpty {
                        caps(tr("You do these often"))
                        ForEach(often.compactMap { byId[$0] }) { card($0) }
                        caps(tr("All · A–Z")).padding(.top, 8)
                        ForEach(res.filter { !often.contains($0.id) }) { card($0) }
                    } else {
                        if res.isEmpty {
                            Text(tr("No exercises match. Try fewer filters.")).font(Typo.body).foregroundStyle(Brand.muted).padding(.vertical, 8)
                        }
                        ForEach(res) { card($0) }
                    }
                    if let onCreate {
                        Button(action: onCreate) {
                            let q = query.trimmingCharacters(in: .whitespaces)
                            Text(q.isEmpty ? tr("Can't find it? Make your own exercise") : tr("Can't find it? Make your own \"{0}\" exercise", q))
                                .font(Typo.body).foregroundStyle(Brand.link)
                                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
            }
            if multi { footer }
        }
        .background(Brand.page)
        .task { trends = model.exerciseTrends() }
        .sheet(item: $details) { e in
            ExercisePage(exercise: e, onAdd: { toggle(e); details = nil }, added: picked.contains(e.id))
        }
    }

    // MARK: header / search
    @ViewBuilder private var header: some View {
        if searching {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Brand.muted)
                    TextField(tr("Bench, squat, row…"), text: $query)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .onChange(of: query) { _, q in if q.count > 40 { query = String(q.prefix(40)) } }
                }
                .padding(.horizontal, 14).frame(minHeight: 46)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.blue, lineWidth: 1.5))
                Button(tr("Done")) { searching = false }.font(Typo.label).frame(minHeight: 44)
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 6)
            .onAppear { searchFocused = true }
        } else {
            HStack(spacing: 4) {
                Button(tr("Cancel")) { dismiss() }.font(Typo.label).padding(.horizontal, 8).frame(minHeight: 44)
                Text(title ?? (multi ? tr("Build workout") : tr("Pick an exercise"))).font(Typo.title).foregroundStyle(Brand.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { searching = true } label: {
                    Image(systemName: "magnifyingglass").foregroundStyle(Brand.ink)
                        .frame(width: 44, height: 44).background(Brand.card, in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityLabel(tr("Search"))
                if let onCreate { Button(tr("+ Own"), action: onCreate).font(Typo.label).padding(.horizontal, 8).frame(minHeight: 44) }
            }
            .padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 4)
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

    // MARK: muscle tabs and equipment
    private var tabs: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(MuscleTab.allCases) { t in
                        let on = tab == t
                        Button { tab = t } label: {
                            VStack(spacing: 8) {
                                Text(t.label).font(on ? Typo.bodyBold : Typo.label).foregroundStyle(on ? Brand.ink : Brand.muted)
                                Capsule().fill(on ? (t == .all ? Brand.ink : tabColor(t)) : Color.clear).frame(width: 28, height: 3)
                            }
                            .padding(.top, 12).frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? [.isSelected] : [])
                    }
                }
                .padding(.horizontal, 18)
            }
            Divider()
        }
    }

    private var equipmentRow: some View {
        let c = counts
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let equipment, equipment != .fullGym {
                    pill(tr("My gym"), on: myGym) {
                        myGym.toggle()
                        if myGym { gears = gears.filter { equipment.allowsGear($0) } }
                    }
                }
                pill(tr("Any equipment"), on: gears.isEmpty) { gears = [] }
                ForEach(Gear.allCases.filter { (c[$0] ?? 0) > 0 }, id: \.self) { g in
                    pill(g.label, on: gears.contains(g), count: c[g]) {
                        if gears.contains(g) { gears.remove(g) } else { gears.insert(g) }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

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
        let t = MuscleTab.of(e.muscle)
        let n = multi ? picked.firstIndex(of: e.id).map { $0 + 1 } : nil
        let selected = n != nil
        let trend = trends[e.id]
        return HStack(spacing: 12) {
            ExerciseThumb(name: e.name, size: 48)
                .overlay(alignment: .leading) { Capsule().fill(tabColor(t)).frame(width: 4, height: 28).offset(x: -8) }
            VStack(alignment: .leading, spacing: 3) {
                Text(e.name + (e.id >= 100_000 ? " " + tr("(yours)") : "")).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(2)
                HStack(spacing: 4) {
                    Text(e.muscle.label).font(Typo.caps).foregroundStyle(tabColor(t))
                    Text("· " + e.gear.label).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                    Button(tr("Details")) { details = e }
                        .font(Typo.small).underline().foregroundStyle(Brand.muted).buttonStyle(.plain)
                        .padding(.vertical, 6).padding(.leading, 4)
                        .accessibilityLabel(tr("Details for {0}", e.name))
                }
            }
            Spacer(minLength: 4)
            if let trend {
                VStack(alignment: .trailing, spacing: 2) {
                    if trend.tops.count >= 2 { TrendLine(values: trend.tops).frame(width: 60, height: 20) }
                    Text(e.timed ? tr("{0} s", trend.last.reps) : trend.last.weightKg > 0 ? "\(Units.w(trend.last.weightKg)) × \(trend.last.reps)" : tr("{0} reps", trend.last.reps))
                        .font(Typo.caps).foregroundStyle(Brand.muted).lineLimit(1)
                }
            } else {
                Text(tr("New for you")).font(Typo.caps).foregroundStyle(Brand.blueInk)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 8))
            }
            Button { toggle(e) } label: {
                Group {
                    if let n { Text("\(n)").font(Typo.number(20)).foregroundStyle(.white) }
                    else { Image(systemName: "plus").font(.headline).foregroundStyle(Brand.ink) }
                }
                .frame(width: 40, height: 40)
                .background(selected ? Brand.blue : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color.clear : Brand.line, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(n.map { tr("Number {0}, tap to remove", $0) } ?? tr("Add {0}", e.name))
        }
        .padding(12)
        .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Brand.blueBorder : Brand.line))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { toggle(e) }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: footer
    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(picked.count == 1 ? tr("1 exercise") : tr("{0} exercises", picked.count)).font(Typo.label).foregroundStyle(Brand.ink)
                    Text(picked.isEmpty ? tr("Tap + to add") : tr("about {0} min · coach sets weights", picked.count * 9)).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                Button { onPickMany?(picked.compactMap { byId[$0] }) } label: {
                    Text(tr("Add to workout")).font(Typo.bodyBold).foregroundStyle(.white)
                        .padding(.horizontal, 22).frame(minHeight: 52)
                        .background(picked.isEmpty ? Brand.muted : Brand.blue, in: RoundedRectangle(cornerRadius: 16))
                }
                .disabled(picked.isEmpty)
            }
            .padding(16)
        }
    }

    private func caps(_ t: String) -> some View {
        Text(t.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted).padding(.horizontal, 2)
    }

    private func pill(_ label: String, on: Bool, count: Int? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            (Text(label) + (count.map { Text("  \($0)").fontWeight(.regular) } ?? Text("")))
                .font(Typo.label)
                .foregroundStyle(on ? Brand.blueInk : Brand.muted)
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background(on ? Brand.blueSoft : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Brand.blueBorder : Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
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
