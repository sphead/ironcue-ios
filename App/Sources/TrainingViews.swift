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
    @Environment(AppModel.self) private var model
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
                            if on { done.remove(i) } else { done.insert(i); if done.count == warmups.count { model.warmedUp = true } }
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

// MARK: - Plate calculator

// MARK: - Custom exercises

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

    private var plate: PlateInfo? {
        guard let f = celebration.facts, f.sets > 0 else { return nil }
        return PlateInfo(grooves: IronPlate.grooves(f.muscleSets), volumeKg: f.volumeKg, sets: f.sets)
    }

    private func summaryStat(_ v: Double, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            CountUpText(target: v) { Fmt.number(($0).rounded()) }.font(Typo.number(48)).foregroundStyle(Brand.ink)
            Text(label).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // The plate this workout made. When it finished a program, the piece comes first.
                    if let done = celebration.finished, let p = ProgramCatalog.byId(done.program) {
                        RedCard {
                            Text(tr("{0} is finished", p.name)).font(Typo.title).foregroundStyle(Brand.ink)
                            ForgeView(piece: done.piece, stage: Forge.stages).frame(maxWidth: .infinity).frame(height: 210)
                            Small(tr("{0} workouts shaped it. It goes on your shelf.", done.workouts), center: true)
                            ShelfRow { ForEach(Array(model.shelf.suffix(4)), id: \.at) { s in IronImage(name: IronArt.forge(s.piece, Forge.stages)).frame(maxWidth: 80) } }
                        }
                        .padding(.top, 20)
                    }
                    if let i = plate {
                        PlateView(grooves: i.grooves, big: i.big, small: i.unit, turns: true).frame(maxWidth: .infinity).frame(height: 270).padding(.top, celebration.finished == nil ? 20 : 0)
                        Small([tr("A groove for every set"), i.thing].compactMap { $0 }.joined(separator: " · "), center: true)
                    }
                    if let r = celebration.records.first(where: { $0.kind == .heaviest }) {
                        RedCard {
                            Text(r.name).font(Typo.title).foregroundStyle(Brand.ink)
                            BreakNumber(old: Units.num(r.previous), new: Units.num(r.value), size: 130)
                            Small(tr("{0} more than your best", Units.w(r.value - r.previous)), center: true)
                        }
                    }
                    Text(title.uppercased()).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link)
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
                if let i = plate { ShareVideoButton(celebration: celebration, plate: i, user: model.socialProfile?.username) }
                HStack(spacing: 12) {
                    QuietButton(title: tr("Share image")) {
                        let r = ImageRenderer(content: ShareCardView(summary: storyShare, plate: plate)); r.scale = 3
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
    var plate: PlateInfo? = nil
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
            let renderer = ImageRenderer(content: ShareCardView(summary: summary, plate: plate))
            renderer.scale = 3
            image = renderer.uiImage
        }
    }
}

/// What the plate says: grooves per muscle, the total, and that total as a real thing ("About one elephant").
struct PlateInfo {
    let grooves: [Int], big: String, unit: String, thing: String?
    init(grooves: [Int], volumeKg: Double, sets: Int) {
        self.grooves = grooves
        let lifted = volumeKg > 0
        big = lifted ? Int(Units.toDisplay(volumeKg).rounded()).formatted() : "\(sets)"
        unit = lifted ? Units.label : tr("sets")
        thing = lifted ? RealThing.text(volumeKg) : nil
    }
    /// From a post's summary.
    init(summary: [String: Any]) {
        self.init(grooves: IronPlate.grooves(keys: (summary["muscles"] as? [[String: Any]] ?? []).compactMap { m in (m["key"] as? String).map { ($0, m["sets"] as? Int ?? 0) } }),
                  volumeKg: (summary["volumeKg"] as? NSNumber)?.doubleValue ?? 0, sets: summary["sets"] as? Int ?? 0)
    }
}

struct ShareCardView: View {
    let summary: ShareSummary
    var plate: PlateInfo? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                LogoMark(size: 40, inverted: true)
                Text(tr("Ironcue")).font(Typo.jakarta(22, .heavy)).foregroundStyle(.white)
            }
            .padding(.bottom, plate == nil ? 18 : 4)
            if let plate { PlateView(grooves: plate.grooves, big: plate.big, small: plate.unit).frame(maxWidth: .infinity).frame(height: 196) }
            Text(summary.title).font(Typo.jakarta(plate == nil ? 32 : 26, .heavy)).foregroundStyle(.white).lineLimit(1)
            if let t = plate?.thing { Text(t).font(Typo.jakarta(17, .bold)).foregroundStyle(Color(hex: 0xFFB27A)).lineLimit(1) }
            Text(summary.subtitle).font(Typo.number(24)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).minimumScaleFactor(0.7)
            if plate == nil { VStack(alignment: .leading, spacing: 6) {
                ForEach(summary.lines, id: \.self) { Text($0).font(Typo.jakarta(16)).foregroundStyle(.white).lineLimit(1) }
            }
            .padding(.top, 8) }
            if plate == nil || summary.records.count == 1, !summary.records.isEmpty {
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
        .background(IronArt.night)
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
                HStack(spacing: 0) { ForEach(IronPiece.allCases, id: \.self) { IronImage(name: IronArt.forge($0, Forge.stages)) } }.frame(maxWidth: .infinity).frame(height: 110)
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

// MARK: - Progress cards

// MARK: - Ask the coach

// MARK: - Edit a past workout

/// A post waiting in the composer (a sheet needs something Identifiable).
struct PostDraft: Identifiable {
    let id = UUID()
    let summary: [String: Any]
}

struct DetailBlock: Identifiable {
    let order: Int
    let sets: [WorkoutSet]
    var id: Int { order }
}

// MARK: - Your own programs (free)

