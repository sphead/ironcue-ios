import SwiftUI
import StoreKit
import RepWiseCore

/// Bundle file name for an exercise's picture and video: "Barbell Bench Press" → ex_barbell_bench_press (same rule as Android).
func exerciseClipName(_ englishName: String) -> String {
    let parts = englishName.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
    return "ex_" + parts.joined(separator: "_")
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

    private var plate: PlateInfo? {
        guard let f = celebration.facts, f.sets > 0 else { return nil }
        return PlateInfo(grooves: IronPlate.grooves(f.muscleSets), volumeKg: f.volumeKg, sets: f.sets)
    }

    private var first: PersonalRecord? { celebration.records.first { $0.kind == .heaviest } ?? celebration.records.first }

    private func row<End: View>(_ title: String, _ sub: String, @ViewBuilder end: () -> End) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) { Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink); Small(sub) }
            Spacer(minLength: 0)
            end()
        }
        .padding(.vertical, 8).frame(minHeight: 62).overlay(alignment: .bottom) { Rectangle().fill(Brand.divider).frame(height: 1) }
    }

    private func words(_ i: PlateInfo, center: Bool) -> some View {
        VStack(alignment: center ? .center : .leading, spacing: 2) {
            if !center { Text(i.big + " " + i.unit).font(Typo.jakarta(23, .heavy, relativeTo: .title2)).foregroundStyle(Brand.ink) }
            ForEach([i.thing, celebration.facts.flatMap { mostly($0.muscleSets) }].compactMap { $0 }, id: \.self) { Text($0).font(Typo.body).foregroundStyle(Brand.muted).multilineTextAlignment(center ? .center : .leading) }
        }
        .frame(maxWidth: .infinity, alignment: center ? .center : .leading)
    }

    var body: some View { looks.boxed(false) }
    @ViewBuilder private var looks: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // A record takes the whole top, hot like the metal. Without one, your plate does, in red.
                    if let first { HotRecord(r: first).modifier(DropIn()) }
                    if let done = celebration.finished, let p = ProgramCatalog.byId(done.program) {
                        RedCard {
                            Text(tr("{0} is finished", p.name)).font(Typo.title).foregroundStyle(Brand.ink)
                            IronShow(act: .hot(done.piece), iron: 230).frame(maxWidth: .infinity).frame(height: 240)
                            Small(tr("{0} workouts shaped it. It goes on your shelf.", done.workouts), center: true)
                            ShelfRow { ForEach(Array(model.shelf.suffix(4)), id: \.at) { s in FinishedPiece(piece: s.piece).frame(maxWidth: 80) } }
                        }
                        .padding(.top, first == nil ? 20 : 0)
                    }
                    if first == nil { PageTitle(celebration.share.title, celebration.share.subtitle).padding(.top, celebration.finished == nil ? 24 : 0) }
                    if let i = plate {
                        if first == nil {
                            PlateView(grooves: i.grooves, big: i.big, small: i.unit, turns: true).frame(maxWidth: .infinity).frame(height: 270)
                            words(i, center: true)
                        } else {
                            HStack(spacing: 16) { PlateView(grooves: i.grooves, big: i.big, small: i.unit, turns: true).frame(width: 128, height: 128); words(i, center: false) }
                        }
                    }
                    VStack(spacing: 0) {
                        ForEach(celebration.records.filter { $0 != first }, id: \.self) { r in row(tr("New personal record"), r.text) { EmptyView() } }
                        ForEach(celebration.badges, id: \.def.id) { b in
                            row(b.def.title(), tr("New badge")) {
                                ShareImageButton(title: b.def.title(), compact: true) { StoryCard(kind: .badge(b)) }
                                HexMedal(text: b.def.medal(), tier: b.def.tier, size: 48).modifier(DropIn())
                            }
                        }
                        if let f = celebration.facts {
                            row(tr("Level {0}", f.levelAfter.level), tr("{0} XP to level {1}", f.levelAfter.needed - f.levelAfter.into, f.levelAfter.level + 1)) {
                                Text(tr("+{0} XP", f.xpGained)).font(Typo.bodyBold).foregroundStyle(f.leveledUp ? Brand.hotInk : Brand.ink)
                            }
                        }
                    }
                    if !model.celebrationTogether.isEmpty {
                        ShareImageButton(title: tr("Trained together")) {
                            StoryCard(kind: .together(names: model.celebrationTogether, title: celebration.share.title, subtitle: celebration.share.subtitle))
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 0) {
                let canPost = model.postSummary != nil && model.account != nil
                BigButton(canPost ? tr("Post to feed") : tr("Done")) {
                    if !canPost { dismiss() } else if model.socialProfile?.isPublic == true { posting = true } else { community = true }
                }
                HStack(spacing: 6) {
                    QuietWord(tr("Share picture")) {
                        let r = ImageRenderer(content: ShareCardView(summary: storyShare, plate: plate)); r.scale = 3
                        if let img = r.uiImage { ImageShare.present(img, caption: tr("Tracked with Ironcue · ironcue.app")) }
                    }
                    if let i = plate { ShareVideoButton(celebration: celebration, plate: i, user: model.socialProfile?.username) }
                    if canPost { QuietWord(tr("Done")) { dismiss() } }
                }
            }
            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 6)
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

/// "Mostly chest and back": the one or two muscles this workout trained most.
func mostly(_ sets: [(Muscle, Int)]) -> String? {
    let top = sets.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(2).map { $0.0.label.lowercased() }
    return top.isEmpty ? nil : top.count == 1 ? tr("Mostly {0}", top[0]) : tr("Mostly {0} and {1}", top[0], top[1])
}

/// A new best across the whole width, in the colour of hot metal.
private struct HotRecord: View {
    let r: PersonalRecord
    private let dark = Color(hex: 0x1A0604)
    var body: some View {
        let reps = r.kind == .mostReps || r.kind == .longestHold
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("New {0} record", r.name)).font(Typo.headline).foregroundStyle(dark)
            BreakNumber(old: reps ? "\(Int(r.previous))" : Units.num(r.previous), new: reps ? "\(Int(r.value))" : Units.num(r.value), size: 190, color: .white)
            Text(r.kind == .heaviest ? tr("{0} more than your best", Units.w(r.value - r.previous)) : r.text).font(Typo.bodyBold).foregroundStyle(dark)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.top, 30).padding(.bottom, 18)
        .background(alignment: .bottom) { LinearGradient(colors: [Color(hex: 0xFF9A4A), Color(hex: 0xDC3B2B)], startPoint: .top, endPoint: .bottom).background(alignment: .top) { Color(hex: 0xFF9A4A).frame(height: 600).offset(y: -600) } }
        .padding(.horizontal, -18)
        .accessibilityElement(children: .combine)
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
        big = lifted ? Int(Units.toDisplay(volumeKg).rounded()).formatted(.number.locale(Locale(identifier: I18n.lang))) : "\(sets)"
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
                    Text(model.pro ? tr("You have Pro") : tr("Ironcue Pro")).font(Typo.page(42)).foregroundStyle(Brand.ink)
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
                if model.pro, let g = model.proRenewal, g.gift {
                    Text(tr("Free until {0}. It stops by itself: nothing to cancel, nothing to pay.", proDate(g.endsAt))).font(Typo.body).foregroundStyle(Brand.ink)
                } else if model.pro {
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
                    if model.proRenewal?.gift != true { Text(tr("Payment is charged to your Apple Account at confirmation of purchase. The subscription renews automatically unless you cancel at least 24 hours before the end of the current period. You can manage or cancel it any time in your Apple Account settings.")) }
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

