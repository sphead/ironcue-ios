import SwiftUI
import RepWiseCore

/// The wins of one workout, waiting to be shown.
struct WinBatch: Identifiable { let id = UUID(); let wins: [Win] }

/// What you just earned, one full screen each: pour the metal (your week), crack the crust (a strength goal) or polish
/// the steel (a badge). The finished slab is the picture you share. `startAt`: pictures for checking the look only.
struct WinView: View {
    let wins: [Win]
    var startAt: CGFloat?
    var share = false
    let done: () -> Void
    @Environment(AppModel.self) private var model
    @State private var at = 0
    @State private var badges: [SlabBadge]?
    @State private var records: [WinRecord] = []

    var body: some View {
        ZStack {
            Brand.page.ignoresSafeArea()
            if let badges, wins.indices.contains(at) {
                OneWin(win: wins[at], badges: badges, records: records, last: at == wins.count - 1, startAt: startAt, sharing: share) { if at == wins.count - 1 { done() } else { at += 1 } }.id(at)
            }
        }
        .onAppear {
            guard badges == nil else { return }
            badges = model.trophies.earned.sorted { ($0.def.tier, $0.earnedAt) > ($1.def.tier, $1.earnedAt) }.prefix(6).map { SlabBadge(tier: $0.def.tier, text: $0.def.medal()) }
            records = Wins.records(model.completedSets, names: Dictionary(model.exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }))
        }
    }
}

private struct OneWin: View {
    let win: Win, badges: [SlabBadge], records: [WinRecord], last: Bool, startAt: CGFloat?
    @State var sharing: Bool
    let next: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var fx: SlabFx?
    @State private var art: SlabArt?
    @State private var page = 0
    @State private var hide = false
    @State private var done = false
    @State private var touched = false
    @State private var down = false
    @State private var running = false
    @State private var hint: String?
    @State private var making = false
    @State private var note: String?
    @State private var posting = false
    @State private var setUp = false
    @State private var clock = SlabClock()

    private var pages: [SlabPage] { [.win] + (badges.isEmpty ? [] : [.badges]) + (records.isEmpty ? [] : [.records]) }
    private var content: SlabContent { SlabContent(win: win, page: pages[min(page, pages.count - 1)], hide: hide, badges: badges, records: records) }
    private var words: String { ([win.top] + (hide ? win.hiddenLines + [win.hiddenSub] : win.lines + [win.sub])).joined(separator: ", ") }
    private struct Need: Hashable { let content: SlabContent, sharing: Bool, w: CGFloat, h: CGFloat }

    var body: some View {
        GeometryReader { outer in
            let safe = outer.safeAreaInsets
            let size = CGSize(width: outer.size.width, height: outer.size.height + safe.top + safe.bottom)
            ZStack {
                slab(size)
                    .clipShape(RoundedRectangle(cornerRadius: sharing ? 34 : 0))
                    .scaleEffect(sharing ? 0.66 : 1, anchor: .top)
                    .offset(y: sharing ? safe.top + 14 : 0)
                    .animation(still ? nil : .spring(duration: 0.45, bounce: 0.12), value: sharing)
                controls.padding(.top, safe.top).padding(.bottom, max(safe.bottom, 14))
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .task(id: Need(content: content, sharing: sharing, w: size.width, h: size.height)) { await build(size, safe) }
        }
        .statusBarHidden(false)
        .preferredColorScheme(sharing ? nil : .dark)
        .sheet(isPresented: $posting) { if let s = model.postSummary { PostComposer(summary: s) } }
        .sheet(isPresented: $setUp, onDismiss: { if model.socialProfile?.isPublic == true { posting = true } }) { ProfileEditor() }
    }

    private func build(_ size: CGSize, _ safe: EdgeInsets) async {
        let c = content, top = safe.top + 10, bottom: CGFloat = sharing ? 70 : safe.bottom + 190
        let made = await Task.detached(priority: .userInitiated) { Slab.build(c, size: size, scale: 2, insetTop: top, insetBottom: bottom) }.value
        guard !Task.isCancelled else { return }
        if fx == nil {
            let f = SlabFx(win.kind, still: still)
            let light = UIImpactFeedbackGenerator(style: .light), big = UIImpactFeedbackGenerator(style: .heavy)
            f.onBuzz = { if $0 { big.impactOccurred() } else { light.impactOccurred() } }
            // Not while the picture is being drawn.
            f.onDone = { DispatchQueue.main.async { done = true } }
            if let startAt {
                f.play(made)
                var t: CGFloat = 0
                while t < startAt { f.step(0.02, made); t += 0.02 }
                f.auto = false
            }
            fx = f
        }
        art = made
    }

    @ViewBuilder private func slab(_ size: CGSize) -> some View {
        if let art, let fx {
            TimelineView(.animation(minimumInterval: nil, paused: !running)) { line in
                Canvas(opaque: true) { g, s in
                    // One step per picture; the clock stands still while nothing moves.
                    let dt = clock.tick(line.date)
                    if running { fx.step(dt, art) }
                    if s.width > 0 { g.scaleBy(x: s.width / art.size.width, y: s.width / art.size.width) }
                    fx.draw(&g, art)
                    if running, !fx.moving { DispatchQueue.main.async { if !fx.moving { running = false } } }
                }
            }
            .contentShape(Rectangle())
            .gesture(touch(art, fx))
            .accessibilityElement(children: .ignore).accessibilityLabel(words)
            .accessibilityAction(named: tr("Show it")) { fx.play(art); touched = true; go() }
        } else { Color(hex: 0x1B1417) }
    }

    private func go() { clock.reset(); running = true }

    private func touch(_ art: SlabArt, _ fx: SlabFx) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard !fx.done else { return }
                if down { fx.move(v.location, art); return }
                down = true; touched = true
                fx.press(v.startLocation, art)
                hint = win.kind == .week ? tr("Keep pouring") : win.kind == .strength ? (fx.taps == 1 ? tr("Two more") : tr("One more")) : nil
                go()
            }
            .onEnded { v in
                let first = down
                down = false
                fx.lift()
                if fx.done {
                    if !first, !sharing, abs(v.translation.width) > 40 { swipe(v.translation.width < 0 ? 1 : -1, art, fx) }
                } else if win.kind == .week { hint = tr("Hold again to keep pouring"); touched = false }
                else if win.kind == .badge { hint = tr("Keep rubbing") }
            }
    }

    private func swipe(_ by: Int, _ art: SlabArt, _ fx: SlabFx) {
        guard pages.count > 1 else { return }
        page = (page + by + pages.count) % pages.count
        fx.swap(art); go()
    }

    private var hold: String { win.kind == .week ? tr("Hold to pour") : win.kind == .strength ? tr("Tap to crack it open") : tr("Rub to polish") }

    @ViewBuilder private var controls: some View {
        if !done {
            ZStack {
                if !touched, art != nil {
                    TouchHere(kind: win.kind, still: still).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: win.kind == .week ? .bottom : .center).padding(.bottom, win.kind == .week ? 44 : 0)
                }
                Text(hint ?? hold).font(Typo.bodyBold).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 18).padding(.bottom, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false).accessibilityHidden(true)
                // Not everyone can hold or rub: this shows it at once.
                Button(tr("Skip")) { fx?.finish(); go() }.font(Typo.label).foregroundStyle(Color(hex: 0xE9DFE1)).buttonStyle(.plain)
                    .frame(minWidth: 64, minHeight: 44).contentShape(Rectangle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 8)
            }
        } else if !sharing {
            VStack(spacing: 4) {
                Spacer()
                if pages.count > 1 {
                    HStack(spacing: 0) {
                        ForEach(Array(pages.enumerated()), id: \.offset) { i, p in
                            Button { if i != page, let art, let fx { swipe(i - page, art, fx) } } label: {
                                Capsule().fill(i == page ? Color(hex: 0xFF9F45) : .white.opacity(0.5)).frame(width: i == page ? 24 : 8, height: 8).frame(width: 44, height: 40).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(p == .win ? win.top : p == .badges ? tr("My badges") : tr("My records")).accessibilityAddTraits(i == page ? .isSelected : [])
                        }
                    }
                }
                BigButton(tr("Share")) { sharing = true }
                Button(last ? tr("Done") : tr("Next"), action: next).font(Typo.bodyBold).foregroundStyle(Color(hex: 0xF1E9EB)).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 48)
            }
            .padding(.horizontal, 18)
        } else {
            VStack(spacing: 8) {
                Spacer()
                if let note { Text(note).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center) }
                HStack(spacing: 8) {
                    way(tr("Picture"), main: true) {
                        if let i = Slab.picture(content) { ImageShare.present(i, caption: tr("Tracked with Ironcue · ironcue.app")) } else { note = tr("Couldn't make the picture. Try again.") }
                    }
                    way(tr("Video")) {
                        guard !making else { return }
                        making = true; note = tr("Making your video…")
                        let c = content
                        Task {
                            let url = await ShareVideo.slab(c)
                            making = false; note = url == nil ? tr("Couldn't make the video. Try again, or share the image.") : nil
                            if let url { ImageShare.present(video: url) }
                        }
                    }
                    if model.postSummary != nil, model.account != nil { way(tr("My feed")) { if model.socialProfile?.isPublic == true { posting = true } else { setUp = true } } }
                }
                HStack {
                    if content.page == .records || (content.page == .win && win.kind == .strength) { Button(hide ? tr("Show weights") : tr("Hide weights")) { hide.toggle() }.frame(minHeight: 48) }
                    Spacer()
                    Button(tr("Go back")) { sharing = false; note = nil }.frame(minHeight: 48)
                }
                .font(Typo.bodyBold).foregroundStyle(Brand.link).buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
        }
    }

    private func way(_ title: String, main: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Typo.bodyBold).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(main ? .white : Brand.ink).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 52)
                .background(main ? Brand.blue : Brand.card, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(main ? .clear : Brand.line)).contentShape(Rectangle())
        }
        .buttonStyle(SquishStyle())
    }
}

/// Time between two pictures, at most 0.04 s, so a pause never makes a jump.
private final class SlabClock {
    private var last: Date?
    func reset() { last = nil }
    func tick(_ now: Date) -> CGFloat {
        defer { last = now }
        guard let last else { return 0 }
        return min(0.04, max(0, now.timeIntervalSince(last)))
    }
}

/// A soft glowing ring where your thumb goes.
private struct TouchHere: View {
    let kind: WinKind, still: Bool
    @State private var up = false
    var body: some View {
        Circle().stroke(Color(hex: 0xFFB27A), lineWidth: 3).frame(width: 62, height: 62)
            .frame(width: 112, height: 112)
            .background(RadialGradient(colors: [Color(hex: 0xFF7A3A).opacity(0.4), Color(hex: 0xFF7A3A).opacity(0)], center: .center, startRadius: 0, endRadius: 56))
            .scaleEffect(up ? 1.14 : 1).offset(x: kind == .badge && !still ? (up ? 90 : -90) : 0)
            .animation(still ? nil : .easeInOut(duration: 0.85).repeatForever(autoreverses: true), value: up)
            .onAppear { up = !still }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
