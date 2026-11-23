import SwiftUI
import StoreKit
import AVFoundation
import RepWiseCore

/// Bundle file name for an exercise clip: "Barbell Bench Press" → ex_barbell_bench_press (same rule as Android).
func exerciseClipName(_ englishName: String) -> String {
    let parts = englishName.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
    return "ex_" + parts.joined(separator: "_")
}

/// Looping, muted exercise demo if a clip is bundled; nothing otherwise.
/// Clips are RepWise's own animations (shared/media/anim in the Android repo). Some also ship a front view (…_front).
struct ExerciseClip: View {
    let name: String
    @State private var front = false

    var body: some View {
        let base = exerciseClipName(I18n.english(name))
        let side = Bundle.main.url(forResource: base, withExtension: "mp4")
        let frontURL = Bundle.main.url(forResource: base + "_front", withExtension: "mp4")
        if let url = (front ? frontURL : side) ?? side ?? frontURL {
            VStack(spacing: 8) {
                LoopingVideo(url: url)
                    .id(url)
                    .frame(maxWidth: 260)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityLabel(tr("Demonstration of {0}", name))
                if side != nil && frontURL != nil {
                    Picker("", selection: $front) {
                        Text(tr("Side view")).tag(false)
                        Text(tr("Front view")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 260)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct LoopingVideo: UIViewRepresentable {
    let url: URL

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var looper: AVPlayerLooper?
    }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        let player = AVQueuePlayer()
        player.isMuted = true
        view.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        (view.layer as? AVPlayerLayer)?.player = player
        (view.layer as? AVPlayerLayer)?.videoGravity = .resizeAspect
        player.play()
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    static func dismantleUIView(_ uiView: PlayerView, coordinator: ()) {
        (uiView.layer as? AVPlayerLayer)?.player?.pause()
    }
}

// MARK: - Warm-ups (workout focus card)

struct WarmupStrip: View {
    let warmups: [WarmupSet]
    @State private var done: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("WARM-UP FIRST · doesn't count toward your sets")).font(Typo.caps).foregroundStyle(Focus.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(warmups.enumerated()), id: \.offset) { i, w in
                        let on = done.contains(i)
                        let label = (i == 0 && w.weightKg <= 21 && w.reps == 10 ? tr("Bar") : Units.num(w.weightKg)) + " × \(w.reps)"
                        Button {
                            if on { done.remove(i) } else { done.insert(i) }
                        } label: {
                            Text((on ? "✓ " : "") + label)
                                .font(Typo.number(18))
                                .foregroundStyle(on ? Focus.bg : Focus.text)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(on ? Focus.done : Focus.control, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Warm-up {0}{1}", label, on ? tr(", done") : ""))
                    }
                }
            }
        }
    }
}

// MARK: - How-to

struct HowToSheet: View {
    let name: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ExerciseClip(name: name)
                    if let h = ExerciseHowTo.forName(name) {
                        Text(tr("Set up")).font(Typo.headline)
                        Text(h.setup).font(Typo.body)
                        Text(tr("Key points")).font(Typo.headline)
                        ForEach(h.cues, id: \.self) { Text("• \($0)").font(Typo.body) }
                        Text(tr("Avoid")).font(Typo.headline)
                        Text(h.mistake).font(Typo.body)
                    } else {
                        Text(tr("This is your own exercise, so there are no instructions. Move with control and stop if anything hurts.")).font(Typo.body)
                    }
                    Text(tr("General guidance only, not a substitute for in-person coaching. Stop if you feel pain."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Plate calculator

struct PlatesSheet: View {
    let weightKg: Double
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let load = Plates.load(weightKg)
        let unit = Units.label
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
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
                    Text(tr("Can't make exactly {0} {1} with standard plates; {2} {3} short. Use the closest you can.", Fmt.number(load.total), unit, Fmt.number(load.remainder), unit))
                        .font(Typo.small).foregroundStyle(Brand.down)
                }
                Text(Units.lbs ? tr("Assumes a 45 lb bar and 45/35/25/10/5/2.5 lb plates.") : tr("Assumes a 20 kg bar and 25/20/15/10/5/2.5/1.25 kg plates."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .navigationTitle(tr("Load {0} {1}", Fmt.number(load.total), unit))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Custom exercises

struct CustomExerciseSheet: View {
    let onSave: (String, Muscle, EquipType, Bool) -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var muscle: Muscle = .chest
    @State private var equip: EquipType = .dumbbell
    @State private var compound = true
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField(tr("Name"), text: $name) }
                Section(tr("Main muscle")) {
                    Picker(tr("Main muscle"), selection: $muscle) {
                        ForEach(Muscle.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Section(tr("Equipment")) {
                    Picker(tr("Equipment"), selection: $equip) {
                        ForEach(EquipType.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Section {
                    Toggle(tr("Uses several joints"), isOn: $compound)
                } footer: {
                    Text(tr("Like a press, row or squat (not a curl or raise). Bigger lifts get longer rest and warm-ups."))
                }
                if let error { Section { Text(error).foregroundStyle(Brand.down) } }
            }
            .navigationTitle(tr("Create an exercise"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Add")) {
                        if let e = onSave(name, muscle, equip, compound) { error = e } else { dismiss() }
                    }
                }
            }
        }
    }
}

// MARK: - Personal records + share card

struct CelebrationSheet: View {
    let celebration: Celebration
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if celebration.records.isEmpty {
                        Text("\(celebration.share.title) · \(celebration.share.subtitle)").font(Typo.body)
                        Text(tr("Nice work. Your coach has updated the next session.")).font(Typo.small).foregroundStyle(Brand.muted)
                    } else {
                        ForEach(celebration.records, id: \.self) { r in
                            Text("★ \(r.text)").font(Typo.bodyBold)
                        }
                        Text(tr("Your coach has updated the next session.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    ShareCardButton(summary: celebration.share)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(celebration.records.isEmpty ? tr("Workout saved") : tr("🎉 New personal {0}!", celebration.records.count == 1 ? tr("record") : tr("records")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Renders the summary card as an image and offers the iOS share sheet (Instagram, Messages, WhatsApp…).
struct ShareCardButton: View {
    let summary: ShareSummary
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                ShareLink(item: Image(uiImage: image), preview: SharePreview(summary.title, image: Image(uiImage: image))) {
                    Label(tr("Share workout"), systemImage: "square.and.arrow.up")
                        .font(Typo.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(.white)
                        .background(Brand.blue, in: RoundedRectangle(cornerRadius: 16))
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 52)
            }
        }
        .task {
            let renderer = ImageRenderer(content: ShareCardView(summary: summary))
            renderer.scale = 3
            image = renderer.uiImage
        }
    }
}

struct ShareCardView: View {
    let summary: ShareSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                LogoMark(size: 40, inverted: true)
                Text(tr("RepWise")).font(Typo.jakarta(22, .heavy)).foregroundStyle(.white)
            }
            .padding(.bottom, 18)
            Text(summary.title).font(Typo.jakarta(32, .heavy)).foregroundStyle(.white).lineLimit(1)
            Text(summary.subtitle).font(Typo.number(24)).foregroundStyle(.white.opacity(0.9))
            VStack(alignment: .leading, spacing: 6) {
                ForEach(summary.lines, id: \.self) { Text($0).font(Typo.jakarta(16)).foregroundStyle(.white).lineLimit(1) }
            }
            .padding(.top, 8)
            if !summary.records.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("★ New personal records")).font(Typo.jakarta(17, .bold)).foregroundStyle(.white)
                    ForEach(summary.records.prefix(4), id: \.self) { Text($0).font(Typo.jakarta(14)).foregroundStyle(.white).lineLimit(1) }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                .padding(.top, 8)
            }
            Spacer(minLength: 20)
            Text(tr("Planned by my AI coach · RepWise")).font(Typo.jakarta(13)).foregroundStyle(.white.opacity(0.8))
        }
        .padding(28)
        .frame(width: 360, height: 450, alignment: .topLeading)
        .background(Brand.blue)
    }
}

// MARK: - Pro

struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(Typo.caps)
            .foregroundStyle(Brand.blueInk)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Brand.blueSoft, in: Capsule())
            .overlay(Capsule().stroke(Brand.blueBorder))
    }
}

struct ProFeature { let title: String; let blurb: String }

var proFeatures: [ProFeature] { [
    ProFeature(title: tr("Your own programs"), blurb: tr("Build routines with your exercises, sets and reps, and start them in one tap.")),
    ProFeature(title: tr("Advanced charts"), blurb: tr("Heaviest weight, most reps and volume for each lift, rep maxes, weekly sets per muscle and your training calendar.")),
    ProFeature(title: tr("Programs"), blurb: tr("4–8 week blocks with a planned lighter week and a test week.")),
    ProFeature(title: tr("Goals"), blurb: tr("\"Bench 100 kg by June\": know every week if you're on track.")),
    ProFeature(title: tr("Ask the coach"), blurb: tr("Plain-language answers from your own training logs.")),
    ProFeature(title: tr("Plateau forecast"), blurb: tr("When you'll hit your next milestone at your current pace.")),
    ProFeature(title: tr("Monthly recap"), blurb: tr("Your month in numbers: volume, records, biggest gains.")),
] }

func monthName(_ date: Date = Date()) -> String { date.formatted(.dateTime.month(.wide)) }

struct ProView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var selectedId = Purchases.yearlyId
    @State private var doc: LegalDoc?
    @State private var buying = false

    private var purchases: Purchases { model.purchases }
    private var selected: Product? {
        purchases.products.first { $0.id == selectedId } ?? purchases.products.first
    }
    private var teaser: String? {
        ProTeasers.forecast(model.stats) ?? ProTeasers.recap(model.recap, month: monthName())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.pro ? tr("You have Pro") : tr("Train smarter with Pro")).font(Typo.title).foregroundStyle(Brand.ink)
                if !model.pro, let teaser {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill").foregroundStyle(Brand.blue)
                        Text(teaser).font(Typo.body).foregroundStyle(Brand.blueInk)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.blueBorder))
                }
                Text(tr("Free always includes logging, your adaptive coach, warm-ups, plate calculator, history, streaks, records and data export."))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                ForEach(proFeatures, id: \.title) { f in
                    Card {
                        Text(f.title).font(Typo.label)
                        Text(f.blurb).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }

                if model.pro {
                    Text(tr("Manage or cancel your subscription in your Apple Account settings.")).font(Typo.body).foregroundStyle(Brand.ink)
                    SecondaryButton(title: tr("Manage subscription")) {
                        if let url = URL(string: "https://apps.apple.com/account/subscriptions") { openURL(url) }
                    }
                } else {
                    plans
                }

                if let m = purchases.message {
                    Text(m).font(Typo.small).foregroundStyle(Brand.up)
                        .task { try? await Task.sleep(for: .seconds(5)); purchases.message = nil }
                }
                Text(tr("Payment is charged to your Apple Account at confirmation of purchase. The subscription renews automatically unless you cancel at least 24 hours before the end of the current period. You can manage or cancel it any time in your Apple Account settings."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                HStack(spacing: 16) {
                    Button(tr("Restore purchases")) { Task { await purchases.restore() } }
                    Button(tr("Terms of Use")) { doc = .terms }
                    Button(tr("Privacy Policy")) { doc = .privacy }
                }
                .font(Typo.label)
            }
            .padding(20)
        }
        .background(Brand.page)
        .navigationTitle(tr("RepWise Pro"))
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
        .task { if purchases.status != .ready { await purchases.load() } }
    }

    @ViewBuilder private var plans: some View {
        switch purchases.status {
        case .loading:
            HStack(spacing: 8) { ProgressView(); Text(tr("Loading prices…")).font(Typo.body).foregroundStyle(Brand.muted) }
        case .unavailable:
            Text(tr("Subscriptions can't be bought right now. Check that you're signed in to the App Store, then try again."))
                .font(Typo.body).foregroundStyle(Brand.muted)
        case .ready:
            let monthly = purchases.products.first { $0.id == Purchases.monthlyId }
            ForEach(purchases.products, id: \.id) { p in
                planRow(p, monthly: monthly)
            }
            if let p = selected {
                let yearly = p.id == Purchases.yearlyId
                let period = yearly ? tr("year") : tr("month")
                let trial = purchases.trialDays[p.id]
                PrimaryButton(title: trial.map { tr("Start {0}-day free trial", $0) } ?? tr("Subscribe"), enabled: !buying) {
                    buying = true
                    Task { await purchases.buy(p); buying = false }
                }
                Text(trial.map { tr("{0} days free, then {1} a {2}. Cancel anytime.", $0, p.displayPrice, period) }
                     ?? tr("{0} a {1}. Cancel anytime.", p.displayPrice, period))
                    .font(Typo.small).foregroundStyle(Brand.ink)
            }
        }
    }

    private func planRow(_ p: Product, monthly: Product?) -> some View {
        let yearly = p.id == Purchases.yearlyId
        let on = p.id == (selected?.id ?? "")
        var detail = yearly ? tr("{0} a year", p.displayPrice) : tr("{0} a month", p.displayPrice)
        var save = 0
        if yearly {
            let perMonth = (p.price / 12).formatted(p.priceFormatStyle)
            detail += " · " + tr("{0} a month", perMonth)
            if let m = monthly, m.price > 0 {
                let ratio = NSDecimalNumber(decimal: p.price / (m.price * 12)).doubleValue
                save = Int((1 - ratio) * 100)
            }
        }
        return Button { selectedId = p.id } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "largecircle.fill.circle" : "circle").foregroundStyle(on ? Brand.blue : Brand.muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(yearly ? tr("Yearly") : tr("Monthly")).font(Typo.label).foregroundStyle(Brand.ink)
                    Text(detail).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                if save >= 10 {
                    Text(tr("Save {0}%", save)).font(Typo.caps).foregroundStyle(Brand.up)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Brand.up.opacity(0.15), in: Capsule())
                }
            }
            .padding(14)
            .background(on ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? Brand.blue : Brand.line, lineWidth: on ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

struct LockedCard: View {
    let title: String
    let blurb: String
    let onUnlock: () -> Void

    var body: some View {
        Button(action: onUnlock) {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill").foregroundStyle(Brand.blue)
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text(title).font(Typo.headline).foregroundStyle(Brand.ink); ProBadge() }
                    Text(blurb).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Progress cards

struct StreakCard: View {
    let s: Streak
    var body: some View {
        Card {
            HStack(spacing: 12) {
                Text("🔥").font(.largeTitle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.weeks == 0 ? tr("Start a streak this week") : tr("{0}-week streak", s.weeks)).font(Typo.headline)
                    Text(tr("This week {0}/{1} sessions{2} · Best {3} weeks", s.thisWeek, s.target, s.thisWeekDone ? " ✓" : "", s.best))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    Text(tr("Weeks count, not days: hit your {0} sessions any time this week.", s.target)).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
    }
}

struct RecapCard: View {
    let r: MonthlyRecap
    var body: some View {
        Card {
            Text(tr("{0} so far", Date().formatted(.dateTime.month(.wide)))).font(Typo.headline)
            Text(r.headline()).font(Typo.body)
            if r.records > 0 { Text(tr("★ {0} personal {1}", r.records, r.records == 1 ? tr("record") : tr("records"))).font(Typo.body).foregroundStyle(Brand.up) }
            if let b = r.bestLift { Text(tr("Biggest gain: {0}, +{1}% estimated max", b.name, Int(b.pct.rounded()))).font(Typo.small) }
            if let m = r.topMuscle { Text(tr("Most trained: {0}", m.label.lowercased())).font(Typo.small).foregroundStyle(Brand.muted) }
        }
    }
}

struct ProgramCard: View {
    @Environment(AppModel.self) private var model
    @State private var choose = false
    @State private var confirmEnd = false

    var body: some View {
        Card {
            Text(tr("Program")).font(Typo.headline)
            if let s = model.blockStatus {
                Text(tr("Week {0} of {1} · ", s.week, s.weeks) + (s.phase == .build ? tr("building") : (s.phase == .lighter ? tr("lighter week") : tr("test week"))))
                    .font(Typo.bodyBold)
                HStack(spacing: 4) {
                    ForEach(1...s.weeks, id: \.self) { w in
                        Capsule().fill(w < s.week ? Brand.blue : (w == s.week ? Brand.blueBorder : Brand.line)).frame(height: 8)
                    }
                }
                Text(tr("Your coach adjusts each session to the week you're in.")).font(Typo.small).foregroundStyle(Brand.muted)
                Button(tr("End program")) { confirmEnd = true }.font(Typo.label)
            } else {
                Text(tr("Run a 4–8 week block: build weeks, a planned lighter week to recover, then a test week to set new bests."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                Button(tr("Start a program")) { choose = true }.font(Typo.label).buttonStyle(.borderedProminent)
            }
        }
        .confirmationDialog(tr("How long?"), isPresented: $choose, titleVisibility: .visible) {
            Button(tr("4 weeks · 2 build, lighter, test")) { model.startBlock(weeks: 4) }
            Button(tr("6 weeks · recommended")) { model.startBlock(weeks: 6) }
            Button(tr("8 weeks · longest build")) { model.startBlock(weeks: 8) }
        }
        .alert(tr("End this program?"), isPresented: $confirmEnd) {
            Button(tr("Keep going"), role: .cancel) {}
            Button(tr("End program"), role: .destructive) { model.endBlock() }
        } message: {
            Text(tr("Your workouts are kept. The coach goes back to normal week-to-week planning."))
        }
    }
}

struct GoalsCard: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        Card {
            HStack {
                Text(tr("Goals")).font(Typo.headline)
                Spacer()
                Button(tr("+ Add goal")) { adding = true }.font(Typo.label)
            }
            if model.goals.isEmpty {
                Text(tr("Set a target like \"Bench 100 kg by June\" and I'll tell you each week if you're on track."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            ForEach(model.goals) { g in
                let color: Color = {
                    switch g.status.state {
                    case .achieved, .onTrack: return Brand.up
                    case .behind, .missed: return Brand.down
                    case .needData: return Brand.muted
                    }
                }()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(g.name) \(Units.w(g.goal.targetKg))").font(Typo.label)
                            Text("by \(dateText(g.goal.deadline, .dateTime.month(.abbreviated).day().year()))").font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        Spacer()
                        Button { model.removeGoal(g.goal.exerciseId) } label: {
                            Image(systemName: "trash").foregroundStyle(Brand.muted).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(tr("Remove goal"))
                    }
                    if let c = g.status.currentKg, g.goal.targetKg > 0 {
                        ProgressView(value: min(1, c / g.goal.targetKg)).tint(color)
                    }
                    Text(g.status.message).font(Typo.small).foregroundStyle(color)
                }
                Divider()
            }
        }
        .sheet(isPresented: $adding) { AddGoalSheet() }
    }
}

struct AddGoalSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var exId: Int64?
    @State private var target = ""
    @State private var deadline = Calendar.current.date(byAdding: .weekOfYear, value: 12, to: Date()) ?? Date()
    @State private var error: String?

    private var options: [ExerciseInfo] {
        model.stats.tracked.isEmpty ? model.exercises.filter { $0.isCompound && $0.equipType != .bodyweight } : model.stats.tracked
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker(tr("Exercise"), selection: Binding(get: { exId ?? options.first?.id ?? 0 }, set: { exId = $0 })) {
                    ForEach(options) { Text($0.name).tag($0.id) }
                }
                Section {
                    TextField(tr("Target estimated max ({0})", Units.label), text: $target).keyboardType(.decimalPad)
                    if let id = exId ?? options.first?.id, let last = model.stats.e1rmSeries[id]?.last {
                        Text(tr("Your current estimated max: {0}", Units.w(last.value))).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                } footer: {
                    Text(tr("Estimated max is what you could lift once, worked out from your sets. You never need to actually test it."))
                }
                DatePicker(tr("By"), selection: $deadline, in: Date()..., displayedComponents: .date)
                if let error { Text(error).foregroundStyle(Brand.down) }
            }
            .navigationTitle(tr("New strength goal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        guard let id = exId ?? options.first?.id else { error = tr("Pick an exercise."); return }
                        guard let t = Double(target.replacingOccurrences(of: ",", with: ".")), t > 0 else { error = tr("Enter a target weight."); return }
                        model.addGoal(exerciseId: id, targetDisplay: t, deadline: deadline)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Ask the coach

struct AskCoachSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Text(tr("Answers come from your own logs, on your phone. I can't assess pain or give diet plans."))
                    .font(Typo.small).foregroundStyle(Brand.muted).frame(maxWidth: .infinity, alignment: .leading)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(model.chat) { line in
                                if line.fromUser {
                                    UserBubble(text: line.text)
                                } else {
                                    CoachBubble(line.text)
                                }
                            }
                        }
                    }
                    .onChange(of: model.chat.count) { _, _ in
                        if let last = model.chat.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(model.chatSuggestions, id: \.self) { s in QuickReply(label: s) { model.ask(s) } }
                    }
                }
                HStack {
                    TextField(tr("Ask about your training…"), text: $text)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit { model.ask(text); text = "" }
                    Button {
                        model.ask(text)
                        text = ""
                    } label: {
                        Image(systemName: "paperplane.fill").frame(width: 44, height: 44)
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel(tr("Send"))
                }
            }
            .padding(16)
            .background(Brand.page)
            .navigationTitle(tr("Ask the coach"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() } }
                if !model.chat.isEmpty { ToolbarItem(placement: .primaryAction) { Button(tr("Clear")) { model.clearChat() } } }
            }
        }
    }
}

// MARK: - Edit a past workout

struct WorkoutDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workoutId: Int64
    @State private var editing: WorkoutSet?
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let w = model.workout(workoutId) {
                List {
                    Section {
                        Text(tr("{0} · tap a set to fix it", dateText(w.startedAt))).font(Typo.small).foregroundStyle(Brand.muted)
                        Button(tr("Rename workout")) { newTitle = w.title; renaming = true }
                        if let item = model.history.first(where: { $0.id == workoutId }) {
                            ShareCardButton(summary: model.shareSummary(item)).listRowBackground(Color.clear)
                        }
                    }
                    ForEach(w.blocks.map { DetailBlock(order: $0.order, sets: $0.sets) }) { block in
                        Section(model.exercise(block.sets[0].exerciseId)?.name ?? tr("Exercise")) {
                            ForEach(Array(block.sets.enumerated()), id: \.element.id) { i, s in
                                Button { editing = s } label: {
                                    HStack {
                                        Text("\(i + 1)").font(Typo.label).foregroundStyle(Brand.muted).frame(width: 24)
                                        Text((s.weightKg > 0 ? "\(Units.w(s.weightKg)) × \(s.reps)" : "\(s.reps) reps") + (s.rir.map { tr("  ·  {0} left", $0) } ?? ""))
                                            .font(Typo.number(20)).foregroundStyle(Brand.ink)
                                        Spacer()
                                        Text(tr("Edit")).font(Typo.label)
                                    }
                                    .frame(minHeight: 44)
                                }
                            }
                        }
                    }
                    Section {
                        Text(tr("Changes update your stats and your coach's next plan.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .navigationTitle(w.title)
            } else {
                Text(tr("This workout was deleted.")).padding()
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                    .accessibilityLabel(tr("Delete workout"))
            }
        }
        .sheet(item: $editing) { s in
            EditSetSheet(set: s, canDelete: (model.workout(workoutId)?.sets.count ?? 0) > 1,
                         onSave: { model.editSet(workoutId: workoutId, $0) },
                         onDelete: { model.deleteSet(workoutId: workoutId, setId: s.id) })
        }
        .alert(tr("Rename workout"), isPresented: $renaming) {
            TextField(tr("Name"), text: $newTitle)
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Save")) { model.renameWorkout(workoutId, newTitle) }
        }
        .alert(tr("Delete workout?"), isPresented: $confirmDelete) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete"), role: .destructive) {
                model.deleteWorkout(workoutId)
                dismiss()
            }
        } message: {
            Text(tr("This also removes it from your stats and the coach's history."))
        }
    }
}

struct DetailBlock: Identifiable {
    let order: Int
    let sets: [WorkoutSet]
    var id: Int { order }
}

struct EditSetSheet: View {
    let set: WorkoutSet
    let canDelete: Bool
    let onSave: (WorkoutSet) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var weight = ""
    @State private var reps = ""
    @State private var left = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField(tr("Weight ({0})", Units.label), text: $weight).keyboardType(.decimalPad)
                TextField(tr("Reps"), text: $reps).keyboardType(.numberPad)
                TextField(tr("Reps left (optional)"), text: $left).keyboardType(.numberPad)
                if let error { Text(error).foregroundStyle(Brand.down) }
                if canDelete {
                    Button(tr("Delete this set"), role: .destructive) { onDelete(); dismiss() }
                }
            }
            .navigationTitle(tr("Edit set"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        guard let w = Double(weight.replacingOccurrences(of: ",", with: ".")), w >= 0,
                              let r = Int(reps), r > 0, r <= 200 else {
                            error = tr("Enter a weight (0 for bodyweight) and at least 1 rep.")
                            return
                        }
                        var s = set
                        s.weightKg = Units.fromDisplay(w)
                        s.reps = r
                        s.rir = Int(left)
                        onSave(s)
                        dismiss()
                    }
                }
            }
            .onAppear {
                weight = set.weightKg > 0 ? Units.num(set.weightKg) : "0"
                reps = String(set.reps)
                left = set.rir.map(String.init) ?? ""
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Your own programs (Pro)

struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var routine: Routine
    @State private var picking = false
    @State private var error: String?
    @State private var confirmDelete = false

    init(initial: Routine) { _routine = State(initialValue: initial) }

    private func name(_ id: Int64) -> String { model.exercise(id)?.name ?? tr("Exercise") }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Name")) {
                    TextField(tr("e.g. Push day"), text: $routine.name)
                }
                Section {
                    ForEach(routine.items.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(name(routine.items[i].exerciseId)).font(Typo.label)
                            Stepper(tr("{0} sets", routine.items[i].sets), value: $routine.items[i].sets, in: Routine.setRange)
                            Stepper(tr("{0} reps", routine.items[i].reps), value: $routine.items[i].reps, in: Routine.repRange)
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { routine.items.remove(atOffsets: $0) }
                    .onMove { routine.items.move(fromOffsets: $0, toOffset: $1) }
                    if routine.items.count < Routine.maxItems {
                        Button { picking = true } label: { Label(tr("Add exercise"), systemImage: "plus") }
                    }
                } header: {
                    Text(tr("Exercises"))
                } footer: {
                    Text(tr("The coach fills in the weights from your history when you start."))
                }
                if let error {
                    Text(error).font(Typo.small).foregroundStyle(Brand.down)
                }
                if routine.id != 0 {
                    Section {
                        Button(tr("Delete program"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(routine.id == 0 ? tr("New program") : tr("Edit program"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        if let e = model.saveRoutine(routine) { error = e } else { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $picking) {
                ExercisePicker(exercises: model.exercises, onPick: { ex in
                    routine.items.append(RoutineItem(exerciseId: ex.id))
                    picking = false
                })
            }
            .alert(tr("Delete this program?"), isPresented: $confirmDelete) {
                Button(tr("Cancel"), role: .cancel) {}
                Button(tr("Delete"), role: .destructive) { model.deleteRoutine(routine.id); dismiss() }
            } message: {
                Text(tr("Workouts you already did with it stay in your history."))
            }
        }
    }
}
