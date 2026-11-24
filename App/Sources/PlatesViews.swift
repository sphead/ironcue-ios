import SwiftUI
import RepWiseCore

/// The user's bar and plates, kept on the phone.
enum PlatePrefs {
    private static let key = "plateSetup"

    static func load() -> PlateSetup {
        guard let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode(PlateSetup.self, from: d) else { return PlateSetup() }
        return s
    }

    static func save(_ s: PlateSetup) {
        UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: key)
        Plates.setup = s
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
        Plates.setup = PlateSetup()
    }
}

/// Plates drawn to scale, one side of the bar.
struct PlateLoadView: View {
    let load: PlateLoad

    var body: some View {
        let unit = Units.label
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Bar {0} {1} + on EACH side:", Fmt.number(load.bar), unit)).font(Typo.body)
            if load.perSide.isEmpty {
                Text(tr("No plates: just the bar.")).font(Typo.headline)
            } else {
                HStack(alignment: .center, spacing: 6) {
                    ForEach(Array(load.perSide.enumerated()), id: \.offset) { _, p in
                        Text(Fmt.number(p))
                            .font(Typo.caps)
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 40 + p / (Units.lbs ? 45 : 25) * 60)
                            .background(Brand.blue, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("Each side: ") + load.perSide.map { Fmt.number($0) }.joined(separator: ", ") + " \(unit)")
                Text(load.perSide.map { Fmt.number($0) }.joined(separator: " + ") + " \(unit)").font(Typo.headline)
            }
            if !load.exact {
                Text(tr("Can't make exactly {0} {1} with your plates; {2} {3} short. Use the closest you can.",
                        Fmt.number(load.total), unit, Fmt.number(load.remainder), unit))
                    .font(Typo.small).foregroundStyle(Brand.down)
            }
        }
    }
}

struct PlateCalculatorView: View {
    @State private var setup = PlatePrefs.load()
    @State private var text = Units.lbs ? "135" : "60"

    var body: some View {
        let lbs = Units.lbs
        let shown = Double(text.replacingOccurrences(of: ",", with: "."))
        Form {
            Section {
                TextField(tr("Total weight ({0})", Units.label), text: $text).keyboardType(.decimalPad)
                if let shown, shown > 0 {
                    PlateLoadView(load: Plates.load(Units.fromDisplay(shown), lbs: lbs, bar: setup.bar(lbs), available: setup.plates(lbs)))
                        .padding(.vertical, 6)
                } else {
                    Text(tr("Enter a weight.")).foregroundStyle(Brand.muted)
                }
            }
            Section(tr("Your bar")) {
                Picker(tr("Your bar"), selection: Binding(
                    get: { setup.bar(lbs) },
                    set: { b in if lbs { setup.barLb = b } else { setup.barKg = b }; PlatePrefs.save(setup) }
                )) {
                    ForEach(lbs ? Plates.barsLb : Plates.barsKg, id: \.self) { Text("\(Fmt.number($0)) \(Units.label)").tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                ForEach(lbs ? Plates.lb : Plates.kg, id: \.self) { p in
                    Toggle("\(Fmt.number(p)) \(Units.label)", isOn: Binding(
                        get: { (lbs ? setup.plateLb : setup.plateKg).contains(p) },
                        set: { on in
                            if lbs { if on { setup.plateLb.insert(p) } else { setup.plateLb.remove(p) } }
                            else { if on { setup.plateKg.insert(p) } else { setup.plateKg.remove(p) } }
                            PlatePrefs.save(setup)
                        }
                    ))
                }
            } header: { Text(tr("Your plates")) } footer: {
                Text(tr("Your bar and plates are also used for warm-ups and the plate helper during workouts."))
            }
        }
        .navigationTitle(tr("Plate calculator"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
