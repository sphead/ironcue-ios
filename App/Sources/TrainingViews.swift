import SwiftUI
import StoreKit
import RepWiseCore

/// Bundle file name for an exercise's pictures: "Barbell Bench Press" → ex_barbell_bench_press (same rule as Android).
func exerciseClipName(_ englishName: String) -> String {
    let parts = englishName.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
    return "ex_" + parts.joined(separator: "_")
}

/// The exercise's start and peak positions, switching every second so you see the movement.
/// Pictures are RepDB's (downloaded at build time into the app bundle; credit shown under them).
/// Nothing is shown for exercises without pictures (your own exercises).
struct ExerciseClip: View {
    let name: String
    @State private var peak = false

    var body: some View {
        let base = exerciseClipName(I18n.english(name))
        let frames = ["start", "peak"].compactMap { pose in
            Bundle.main.path(forResource: "\(base)_\(pose)", ofType: "webp").flatMap(UIImage.init(contentsOfFile:))
        }
        if !frames.isEmpty {
            VStack(spacing: 4) {
                Image(uiImage: frames[peak && frames.count > 1 ? 1 : 0])
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .animation(.easeInOut(duration: 0.35), value: peak)
                    .accessibilityLabel(tr("Demonstration of {0}", name))
                Text(tr("Illustration: RepDB (repdb.co)")).font(Typo.small).foregroundStyle(Brand.muted)
            }
            .frame(maxWidth: .infinity)
            .task(id: base) {
                while !Task.isCancelled && frames.count > 1 {
                    try? await Task.sleep(for: .seconds(1))
                    peak.toggle()
                }
            }
        }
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
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                PlateLoadView(load: load)
                Text(tr("Uses your bar and plates from Account → Plate calculator.")).font(Typo.small).foregroundStyle(Brand.muted)
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .navigationTitle(tr("Load {0} {1}", Fmt.number(load.total), Units.label))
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
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var posting = false
    @State private var community = false

    private var title: String {
        let c = celebration
        if let f = c.facts, f.leveledUp { return tr("🎉 Level {0}!", f.levelAfter.level) }
        if !c.badges.isEmpty && !c.records.isEmpty { return tr("🎉 New records and badges!") }
        if !c.badges.isEmpty { return c.badges.count == 1 ? tr("🎉 New badge!") : tr("🎉 New badges!") }
        if !c.records.isEmpty { return tr("🎉 New personal {0}!", c.records.count == 1 ? tr("record") : tr("records")) }
        return tr("Workout done")
    }

    private func summaryStat(_ v: Double, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            CountUpText(target: v) { Fmt.number(($0).rounded()) }.font(Typo.number(48)).foregroundStyle(Brand.ink)
            Text(label).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        let g = model.weekGoal
        let plates = g.map { PlateCount.on(done: $0.workouts, target: $0.target) }
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BarbellPicture(name: String(format: "l%02d", (plates ?? 4) * 9)).frame(maxWidth: .infinity).frame(height: 190).padding(.top, 20)
                    HStack {
                        Text(title.uppercased()).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link)
                        Spacer()
                        if let plates {
                            Text(tr("{0} of 4 plates on", plates)).font(Typo.label).foregroundStyle(Brand.ink)
                                .padding(.horizontal, 12).padding(.vertical, 8).background(Brand.card, in: Capsule())
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(celebration.share.title).font(Typo.jakarta(34, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink)
                        Text(celebration.share.subtitle).font(Typo.body).foregroundStyle(Brand.muted)
                    }
                    // Summary count-up: the totals count up from zero.
                    if let f = celebration.facts, f.sets > 0 {
                        HStack(spacing: 10) {
                            summaryStat(Double(f.sets), tr("sets"))
                            if f.volumeKg > 0 { summaryStat(Units.toDisplay(f.volumeKg), tr("{0} lifted", Units.label)) }
                        }
                    }
                    ForEach(celebration.records, id: \.self) { r in
                        HStack(spacing: 14) {
                            IconTile(icon: "trophy.fill")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("New personal record")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                                Text(r.text).font(Typo.small).foregroundStyle(Brand.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: 0x8A6A1E)))
                        .modifier(DropIn())
                    }
                    ForEach(celebration.badges, id: \.def.id) { b in
                        RedCard {
                            HStack(spacing: 14) {
                                HexMedal(text: b.def.medal(), tier: b.def.tier, size: 72).modifier(DropIn())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(b.def.title()).font(Typo.headline).foregroundStyle(Brand.ink)
                                    Text(b.def.description()).font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                Spacer(minLength: 0)
                                ShareImageButton(title: b.def.title(), compact: true) { StoryCard(kind: .badge(b)) }
                            }
                        }
                    }
                    // What you just trained fills in on the 3D body.
                    RedCard {
                        if let f = celebration.facts, !f.muscleSets.isEmpty { WorkoutReveal(muscleSets: f.muscleSets) }
                        ForEach(model.celebrationStory, id: \.self) { Text($0).font(Typo.body).foregroundStyle(Brand.ink) }
                        Text(tr("Your coach has updated the next session.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    if let f = celebration.facts { LevelCard(level: f.levelAfter, gained: f.xpGained) }
                    if !model.celebrationTogether.isEmpty {
                        ShareImageButton(title: tr("Trained together")) {
                            StoryCard(kind: .together(names: model.celebrationTogether, title: celebration.share.title, subtitle: celebration.share.subtitle))
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 10) {
                if model.postSummary != nil && model.account != nil {
                    PrimaryButton(title: tr("Post to feed")) {
                        if model.socialProfile?.isPublic == true { posting = true } else { community = true }
                    }
                }
                HStack(spacing: 12) {
                    QuietButton(title: tr("Share image")) {
                        let r = ImageRenderer(content: ShareCardView(summary: storyShare)); r.scale = 3
                        if let img = r.uiImage { ImageShare.present(img, caption: tr("Tracked with Ironcue · ironcue.app")) }
                    }
                    Button { dismiss() } label: {
                        Text(tr("Done")).font(Typo.bodyBold).foregroundStyle(Brand.ink).frame(maxWidth: .infinity, minHeight: 48)
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line, lineWidth: 1.5)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
        .background(TabPageBackground())
        // New record or badge: confetti in your colour.
        .overlay { ConfettiBurst(trigger: celebration.records.isEmpty && celebration.badges.isEmpty ? 0 : 1) }
        .task { await model.loadSocial() }
        .sheet(isPresented: $posting) { if let s = model.postSummary { PostComposer(summary: s, share: storyShare) } }
        .sheet(isPresented: $community, onDismiss: { if model.socialProfile?.isPublic == true { posting = true } }) { ProfileEditor() }
    }

    /// The share image with the story lines on it.
    private var storyShare: ShareSummary {
        var s = celebration.share
        s.lines = Array((model.celebrationStory + s.lines).prefix(6))
        return s
    }
}

/// Renders the summary card as an image and offers the iOS share sheet (Instagram, Messages, WhatsApp…).
struct ShareCardButton: View {
    let summary: ShareSummary
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Button { ImageShare.present(image, caption: tr("Tracked with Ironcue · ironcue.app")) } label: {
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
                Text(tr("Ironcue")).font(Typo.jakarta(22, .heavy)).foregroundStyle(.white)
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
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Planned by my AI coach · Ironcue")).font(Typo.jakarta(13)).foregroundStyle(.white.opacity(0.8))
                    Text("ironcue.app").font(Typo.jakarta(13, .heavy)).foregroundStyle(.white)
                }
                Spacer()
                ShareQR(size: 48)
            }
        }
        .padding(28)
        .frame(width: 360, height: 450, alignment: .topLeading)
        .background(BarbellArt.night)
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

func monthName(_ date: Date = Date()) -> String { date.formatted(.dateTime.month(.wide)) }

/// Short benefit lines for the Pro screen (same on Android).
var proBenefits: [String] { [
    tr("Advanced charts and rep maxes"),
    tr("Unlimited programs (3 on the free plan)"),
    tr("Training blocks with lighter and test weeks"),
    tr("Goals and plateau forecasts"),
    tr("Monthly recap"),
    tr("Ask the coach about your training"),
    tr("Training crews of up to 6 (members join free)"),
] }

struct ProView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedId = Purchases.yearlyId
    @State private var doc: LegalDoc?
    @State private var buying = false
    @State private var manage = false

    private var purchases: Purchases { model.purchases }
    private var selected: Product? {
        purchases.products.first { $0.id == selectedId } ?? purchases.products.first
    }
    private var teaser: String? {
        ProTeasers.forecast(model.stats) ?? ProTeasers.recap(model.recap, month: monthName())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BarbellPicture(name: "low").frame(maxWidth: .infinity).frame(height: 180)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.pro ? tr("You have Pro") : tr("Ironcue Pro")).font(Typo.jakarta(30, .heavy)).foregroundStyle(Brand.ink)
                    Text(tr("Plans, charts and forecasts that grow with you.")).font(Typo.body).foregroundStyle(Brand.muted)
                }
                if !model.pro, let teaser {
                    Label(teaser, systemImage: "lock.fill")
                        .font(Typo.small).foregroundStyle(Brand.blueInk)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 12))
                }
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(proBenefits, id: \.self) { b in
                        Label { Text(b).font(Typo.body).foregroundStyle(Brand.ink) } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.up)
                        }
                    }
                }
                if model.pro {
                    // Apple's own sheet, inside the app: works for App Store, TestFlight and sandbox purchases
                    // (the web page can't show TestFlight ones).
                    SecondaryButton(title: tr("Manage or cancel subscription")) { manage = true }
                } else {
                    plans
                }
                if let m = purchases.message {
                    Text(m).font(Typo.small).foregroundStyle(Brand.up)
                        .task { try? await Task.sleep(for: .seconds(5)); purchases.message = nil }
                }
                HStack(spacing: 16) {
                    Button(tr("Restore")) { Task { await purchases.restore() } }
                    Button(tr("Terms")) { doc = .terms }
                    Button(tr("Privacy")) { doc = .privacy }
                }
                .font(Typo.label)
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Logging, the coach and your basic charts stay free."))
                    Text(tr("Payment is charged to your Apple Account at confirmation of purchase. The subscription renews automatically unless you cancel at least 24 hours before the end of the current period. You can manage or cancel it any time in your Apple Account settings."))
                }
                .font(.caption).foregroundStyle(Brand.muted)
            }
            .padding(20)
        }
        .background(Brand.page)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
        .manageSubscriptionsSheet(isPresented: $manage)
        .onChange(of: manage) { _, open in
            // After a change in the sheet (cancel, switch plan), re-read what the phone is entitled to.
            if !open { Task { await purchases.refreshEntitlement() } }
        }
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
            HStack(spacing: 10) {
                ForEach(purchases.products, id: \.id) { p in planTile(p, monthly: monthly) }
            }
            if let p = selected {
                let period = p.id == Purchases.yearlyId ? tr("year") : tr("month")
                let trial = purchases.trialDays[p.id]
                PrimaryButton(title: trial.map { tr("Start {0}-day free trial", $0) } ?? tr("Subscribe"), enabled: !buying) {
                    buying = true
                    Task { await purchases.buy(p); buying = false }
                }
                Text(trial.map { tr("{0} days free, then {1} a {2}. Cancel anytime.", $0, p.displayPrice, period) }
                     ?? tr("{0} a {1}. Cancel anytime.", p.displayPrice, period))
                    .font(Typo.small).foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            if let life = purchases.lifetime {
                Button {
                    buying = true
                    Task { await purchases.buy(life); buying = false }
                } label: {
                    Text(tr("Pro for life · {0}", life.displayPrice)).font(Typo.label).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(buying)
                Text(tr("Pay once, no subscription.")).font(Typo.small).foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
        }
    }

    private func planTile(_ p: Product, monthly: Product?) -> some View {
        let yearly = p.id == Purchases.yearlyId
        let on = p.id == (selected?.id ?? "")
        var save = 0
        if yearly, let m = monthly, m.price > 0 {
            save = Int((1 - NSDecimalNumber(decimal: p.price / (m.price * 12)).doubleValue) * 100)
        }
        return Button { selectedId = p.id } label: {
            VStack(spacing: 4) {
                Text(save >= 10 ? tr("Save {0}%", save) : " ").font(Typo.caps).foregroundStyle(Brand.up)
                Text(yearly ? tr("Yearly") : tr("Monthly")).font(Typo.label).foregroundStyle(Brand.ink)
                Text(p.displayPrice).font(Typo.jakarta(20, .heavy)).foregroundStyle(Brand.ink)
                Text(yearly ? tr("{0} a month", (p.price / 12).formatted(p.priceFormatStyle)) : tr("per month"))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(on ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(on ? Brand.blue : Brand.line, lineWidth: on ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct LockedCard: View {
    let title: String
    let blurb: String
    let onUnlock: () -> Void

    var body: some View {
        Button(action: onUnlock) {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill").foregroundStyle(Brand.link)
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text(title).font(Typo.headline).foregroundStyle(Brand.ink); ProBadge() }
                    Text(blurb).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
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
            Text(tr("Training block")).font(Typo.headline)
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

/// A post waiting in the composer (a sheet needs something Identifiable).
struct PostDraft: Identifiable {
    let id = UUID()
    let summary: [String: Any]
}

struct WorkoutDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workoutId: Int64
    @State private var editing: WorkoutSet?
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var confirmDelete = false
    @State private var moving: WorkoutSet?
    @State private var movingToNew: WorkoutSet?
    @State private var composing: PostDraft?
    @State private var setUpFirst: PostDraft?
    @State private var afterSetUp: PostDraft?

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
                        if model.account != nil, w.finishedAt != nil {
                            Button {
                                guard let s = model.postSummary(for: workoutId) else { return }
                                if model.socialProfile?.isPublic == true { composing = PostDraft(summary: s) } else { setUpFirst = PostDraft(summary: s) }
                            } label: { Label(tr("Post to feed"), systemImage: "person.2") }
                        }
                    }
                    ForEach(w.blocks.map { DetailBlock(order: $0.order, sets: $0.sets) }) { block in
                        Section(model.exercise(block.sets[0].exerciseId)?.name ?? tr("Exercise")) {
                            ForEach(Array(block.sets.enumerated()), id: \.element.id) { i, s in
                                Button { editing = s } label: {
                                    HStack {
                                        Text("\(i + 1)").font(Typo.label).foregroundStyle(Brand.muted).frame(width: 24)
                                        Text((model.exercise(s.exerciseId)?.timed == true ? tr("{0} s", s.reps)
                                              : s.weightKg > 0 ? "\(Units.w(s.weightKg)) × \(s.reps)" : "\(s.reps) reps") + (s.rir.map { tr("  ·  {0} left", $0) } ?? ""))
                                            .font(Typo.number(20)).foregroundStyle(Brand.ink)
                                        Spacer()
                                        Text(tr("Edit")).font(Typo.label)
                                    }
                                    .frame(minHeight: 44)
                                }
                                .contextMenu {
                                    Button { editing = s } label: { Label(tr("Edit weight and reps"), systemImage: "pencil") }
                                    Button { moving = s } label: { Label(tr("Move to another exercise"), systemImage: "arrow.right.arrow.left") }
                                    if w.sets.count > 1 {
                                        Button(role: .destructive) { model.deleteSet(workoutId: workoutId, setId: s.id) } label: { Label(tr("Delete set"), systemImage: "trash") }
                                    }
                                }
                                .swipeActions(edge: .trailing) {
                                    if w.sets.count > 1 {
                                        Button(role: .destructive) { model.deleteSet(workoutId: workoutId, setId: s.id) } label: { Label(tr("Delete set"), systemImage: "trash") }
                                    }
                                    Button { moving = s } label: { Label(tr("Move"), systemImage: "arrow.right.arrow.left") }.tint(Brand.blue)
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
        .task { if model.account != nil && model.socialProfile == nil { await model.loadSocial() } }
        .sheet(item: $composing) { d in PostComposer(summary: d.summary) }
        .sheet(item: $setUpFirst, onDismiss: {
            if model.socialProfile?.isPublic == true, let d = afterSetUp { composing = d }
            afterSetUp = nil
        }) { d in
            ProfileEditor().onAppear { afterSetUp = d }
        }
        .sheet(item: $editing) { s in
            EditSetSheet(set: s, timed: model.exercise(s.exerciseId)?.timed == true, canDelete: (model.workout(workoutId)?.sets.count ?? 0) > 1,
                         onSave: { model.editSet(workoutId: workoutId, $0) },
                         onDelete: { model.deleteSet(workoutId: workoutId, setId: s.id) })
        }
        .confirmationDialog(tr("Move to which exercise?"), isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
            if let s = moving, let w = model.workout(workoutId) {
                ForEach(w.blocks.map(\.order).filter { $0 != s.order }, id: \.self) { o in
                    let first = w.sets.first { $0.order == o }
                    Button(first.flatMap { model.exercise($0.exerciseId)?.name } ?? tr("Exercise")) {
                        model.moveSet(workoutId: workoutId, s, toOrder: o)
                    }
                }
                Button(tr("Another exercise…")) { movingToNew = s }
                Button(tr("Cancel"), role: .cancel) {}
            }
        }
        .sheet(item: $movingToNew) { s in
            ExercisePicker(exercises: model.exercises, onPick: { ex in
                model.moveSetToNewExercise(workoutId: workoutId, s, exerciseId: ex.id)
                movingToNew = nil
            }, equipment: model.profile?.equipment, title: tr("Move set to…"))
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
    var timed = false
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
                if !timed { TextField(tr("Weight ({0})", Units.label), text: $weight).keyboardType(.decimalPad) }
                TextField(timed ? tr("Seconds") : tr("Reps"), text: $reps).keyboardType(.numberPad)
                if !timed { TextField(tr("Reps left (optional)"), text: $left).keyboardType(.numberPad) }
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
                        if timed {
                            guard let r = Int(reps), r > 0, r <= 3600 else { error = tr("Enter the time in seconds."); return }
                            var s = set
                            s.weightKg = 0
                            s.reps = r
                            s.rir = nil
                            onSave(s)
                            dismiss()
                            return
                        }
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

// MARK: - Your own programs (free)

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
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 12) {
                                ExerciseThumb(name: name(routine.items[i].exerciseId))
                                Text(name(routine.items[i].exerciseId)).font(Typo.label)
                            }
                            StepperRow(label: tr("Sets"), value: $routine.items[i].sets, range: Routine.setRange)
                            StepperRow(label: tr("Reps"), value: $routine.items[i].reps, range: Routine.repRange)
                        }
                        .padding(.vertical, 6)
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
                        Button(tr("Delete routine"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(routine.id == 0 ? tr("New routine") : tr("Edit routine"))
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
                }, equipment: model.profile?.equipment, onPickMany: { list in
                    routine.items += list.map { RoutineItem(exerciseId: $0.id) }
                    picking = false
                }, title: tr("Add to routine"))
            }
            .alert(tr("Delete this routine?"), isPresented: $confirmDelete) {
                Button(tr("Cancel"), role: .cancel) {}
                Button(tr("Delete"), role: .destructive) { model.deleteRoutine(routine.id); dismiss() }
            } message: {
                Text(tr("Workouts you already did with it stay in your history."))
            }
        }
    }
}

/// Top of Progress: this month at a glance.
struct HighlightsCard: View {
    let r: MonthlyRecap
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("THIS MONTH").uppercased()).font(Typo.caps).foregroundStyle(Color(hex: 0xC9DAFF))
            Text(([tr("{0} workouts", r.workouts)] + (r.records > 0 ? [tr("{0} records", r.records)] : [])).joined(separator: " · "))
                .font(Typo.title).foregroundStyle(.white)
            if let b = r.bestLift, b.now > b.before {
                Text(tr("+{0} estimated max on {1}", Units.w(b.now - b.before), b.name)).font(Typo.body).foregroundStyle(.white)
            }
            Text(Date().formatted(.dateTime.month(.wide))).font(Typo.small).foregroundStyle(Color(hex: 0xDBE6FF))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blue, in: RoundedRectangle(cornerRadius: 18))
    }
}
