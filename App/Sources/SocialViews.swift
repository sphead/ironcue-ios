import SwiftUI
import RepWiseCore

// MARK: - Level

/// Level N and the bar to the next one.
struct LevelCard: View {
    let level: Xp.Level
    var gained: Int? = nil

    var body: some View {
        Card {
            HStack {
                Text(tr("Level {0}", level.level)).font(Typo.headline).foregroundStyle(Brand.ink)
                Spacer()
                Text(gained.map { tr("+{0} XP", $0) } ?? tr("{0} XP", level.total)).font(Typo.label).foregroundStyle(Brand.link)
            }
            Meter(part: level.fraction)
            Text(tr("{0} XP to level {1}", level.needed - level.into, level.level + 1)).font(Typo.small).foregroundStyle(Brand.muted)
        }
    }
}

private func postDate(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .abbreviated, time: .omitted)
}

// MARK: - The Community tab (Feed · Boards · Challenges · Crew)

enum CommunitySection: String, CaseIterable, Identifiable {
    case feed, boards, challenges, crew, compete
    var id: String { rawValue }
    var label: String {
        switch self {
        case .compete: return tr("Compete")
        case .feed: return tr("All posts")
        case .boards: return tr("Boards")
        case .challenges: return tr("Challenges")
        case .crew: return tr("Crew")
        }
    }
}

private let avatarColors: [Color] = [Color(hex: 0x0F766E), Color(hex: 0x9333EA), Color(hex: 0xC2410C), Color(hex: 0xBE185D),
                                     Color(hex: 0xB45309), Color(hex: 0x2563EB), Color(hex: 0x4D7C0F)]

struct Avatar: View {
    let name: String
    var size: CGFloat = 40
    /// Shows their photo when they have one you may see; otherwise the letter.
    var username: String? = nil
    var body: some View {
        Group {
            if let img = Photos.shared.of(username) {
                Image(uiImage: img).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
            } else { initial }
        }
        .accessibilityHidden(true)
        .task(id: username) { Photos.shared.want(username) }
    }
    private var initial: some View {
        let letter = name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
        var h = 0
        for u in name.lowercased().unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0x7fffffff }
        return Text(letter).font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(avatarColors[h % avatarColors.count], in: Circle())
    }
}

private func muscleLabel(_ key: String) -> String { Muscle(rawValue: key.uppercased())?.label ?? key.capitalized }
private func programName(_ id: String?) -> String? { id.flatMap { ProgramCatalog.byId($0)?.name } }

func reasonText(_ p: SocialAPI.Person) -> String {
    switch p.reason {
    case "official": return tr("Weekly tips and news from Ironcue")
    case "active": return tr("Active this week")
    case "crew": return tr("In your crew")
    case "program": return programName(p.programId).map { tr("Also on {0}", $0) } ?? tr("On the same program")
    case "gym": return tr("Trains at your gym")
    case "friends": return (p.count ?? 1) == 1 ? tr("Followed by 1 person you follow") : tr("Followed by {0} people you follow", p.count ?? 1)
    case "level": return tr("Similar level and schedule")
    default: return p.level.map { tr("Level {0}", $0) } ?? ""
    }
}

/// The checkmark next to the official Ironcue account's name (set by the server only).
struct OfficialBadge: View {
    var size: CGFloat = 14
    var body: some View {
        Image(systemName: "checkmark.seal.fill").font(.system(size: size)).foregroundStyle(Brand.link)
            .accessibilityLabel(tr("Official Ironcue account"))
    }
}

/// A display name with the checkmark when it's the official account.
struct NameLine: View {
    let name: String, official: Bool
    var font: Font = Typo.bodyBold
    var body: some View {
        HStack(spacing: 4) {
            Text(name).font(font).foregroundStyle(Brand.ink).lineLimit(1)
            if official { OfficialBadge() }
        }
    }
}

private struct UserRef: Identifiable, Hashable { let id: String }

struct CommunityTab: View {
    var goToWorkout: () -> Void = {}
    var openPro: () -> Void = {}
    var openPrograms: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    @State private var invite = false
    @State private var path = NavigationPath()
    @State private var search = false
    @State private var editProfile = false
    @State private var inbox = false

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                titleRow
                if model.account != nil {
                    // One page: your crew in one slim row, one row of small buttons, then the posts.
                    FeedSection(openUser: { show($0) }, setUp: { editProfile = true }, openSearch: { search = true }, goToWorkout: goToWorkout,
                                header: AnyView(CommunityTop(openUser: { show($0) }, search: { search = true }, invite: { invite = true },
                                                             open: { path.append($0) }, goToWorkout: goToWorkout)))
                } else {
                    SignedOutCard()
                }
            }
            .tabPage()
            .navigationTitle(tr("Community"))
            .toolbar(.hidden, for: .navigationBar)
            // Someone's profile is a page of its own, like yours.
            .navigationDestination(for: UserRef.self) { u in UserPageView(username: u.id, openPrograms: openPrograms, goToWorkout: goToWorkout) }
            .navigationDestination(for: CommunitySection.self) { sct in
                Group {
                    switch sct {
                    case .crew: TogetherView(goToWorkout: goToWorkout, openPro: openPro, embedded: true)
                    case .feed: FeedSection(openUser: { show($0) }, setUp: { editProfile = true }, openSearch: { search = true }, goToWorkout: goToWorkout)
                    case .boards: BoardsSection(openUser: { show($0) }, openSettings: { editProfile = true })
                    case .challenges: ChallengesSection()
                    case .compete: CompetePage(openUser: { show($0) }, openMonthly: { path.append(CommunitySection.challenges) }, openBoards: { path.append(CommunitySection.boards) })
                    }
                }
                .background(Brand.page)
                .navigationTitle(sct.label)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbarItems }
            }
            .task(id: model.account != nil) {
                guard model.account != nil else { return }
                await model.loadSocial()
                await model.loadChallenges()
                await model.syncCommunity()
                await model.loadActivity()
            }
            .onChange(of: model.openCommunityRequest) { _, _ in if model.account != nil { inbox = true } }
            .onChange(of: model.openSearchRequest) { _, _ in if model.account != nil { path = NavigationPath(); search = true } }
            .sheet(isPresented: $invite) { NavigationStack { InviteView().toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { invite = false } } } } }
            .sheet(isPresented: $inbox) {
                ActivityInboxView(openUser: { u in inbox = false; show(u) }, openChallenges: { inbox = false; path = NavigationPath([CommunitySection.challenges]) })
            }
            .sheet(isPresented: $search) {
                SearchSheet(openUser: { u in search = false; show(u) }, openPrograms: { search = false; openPrograms() })
            }
            .sheet(isPresented: $editProfile) { ProfileEditor() }
        }
        .onChange(of: partner.pendingCode) { _, c in if c != nil { path = NavigationPath([CommunitySection.crew]) } }
        .onAppear { if partner.pendingCode != nil { path = NavigationPath([CommunitySection.crew]) } }
    }

    private func show(_ username: String) { path.append(UserRef(id: username)) }

    /// The title and the icons share one row, so the posts start higher. Saved posts are on the You page.
    private var titleRow: some View {
        HStack(spacing: 2) {
            Text(tr("Community")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if model.account != nil {
                Button { search = true } label: { Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(Brand.ink).frame(width: 44, height: 44) }
                    .accessibilityLabel(tr("Search people and routines"))
                BellButton()
            }
            AccountButton()
        }
        .padding(.leading, 18).padding(.trailing, 12).padding(.top, 10).padding(.bottom, 2)
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if model.account != nil {
            ToolbarItem(placement: .primaryAction) {
                Button { search = true } label: { Image(systemName: "magnifyingglass").foregroundStyle(Brand.ink).frame(width: 44, height: 44) }
                    .accessibilityLabel(tr("Search people and routines"))
            }
            ToolbarItem(placement: .primaryAction) { BellButton() }
        }
        ToolbarItem(placement: .primaryAction) { AccountButton() }
    }
}

private struct SignedOutCard: View {
    var body: some View {
        ScrollView {
            Card {
                Text(tr("Sign in to see the community")).font(Typo.headline)
                Text(tr("Follow people, see boards and join monthly challenges. Your workouts stay private unless you post them."))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                Text(tr("Sign in with Apple from Account to use partner mode.")).font(Typo.small).foregroundStyle(Brand.muted)
            }
            .padding(16)
        }
    }
}

// MARK: - Feed

/// The picture or number on top of a post.
struct PostCover: View {
    @Environment(AppModel.self) private var model
    let post: SocialAPI.Post
    /// The composer asks for one cover; nil = the post's own.
    var cover: String? = nil

    static func big(_ p: SocialAPI.Post) -> (String, String) {
        let w = p.workout, t = PostUnits.whole(w.volumeKg, postUnit: w.unit)
        guard w.volumeKg > 0 else { return ("\(w.sets)", w.sets == 1 ? tr("set") : tr("sets")) }
        let cut = t.lastIndex(of: " ") ?? t.endIndex
        return (String(t[..<cut]), t[cut...].trimmingCharacters(in: .whitespaces))
    }
    static func line(_ p: SocialAPI.Post) -> String {
        let thing = p.workout.volumeKg > 0 ? RealThing.text(p.workout.volumeKg) : nil
        guard let pct = p.extras.changePct, pct != 0 else { return thing ?? "" }
        let change = pct > 0 ? tr("{0}% more than last time", pct) : tr("{0}% less than last time", -pct)
        return thing.map { $0 + " · " + change } ?? change
    }

    var body: some View {
        let kind = cover ?? post.extras.cover, big = Self.big(post), line = Self.line(post)
        VStack(alignment: .leading, spacing: 10) {
            if kind == "record", let b = post.extras.broken {
                panel {
                    Text(tr(b.name)).font(Typo.bodyBold)
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        CrackedNumber(text: Units.num(b.from), cracks: 13, size: 72, behind: Color(hex: 0x2A0C14)).frame(width: 118)
                        Text(Units.num(b.to)).font(.custom("BarlowCondensed-Bold", fixedSize: 124)).foregroundStyle(IronArt.ember).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .frame(height: 130)
                    Text("\(Units.label) × \(b.reps)").font(Typo.bodyBold)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(tr("New record: {0}, before {1}", "\(tr(b.name)) \(Units.w(b.to))", Units.w(b.from)))
            } else if kind == "program", let p = post.extras.piece {
                panel {
                    HStack(spacing: 10) {
                        IronImage(name: IronArt.forge(p.kind, 0)).frame(width: 84, height: 84).brightness(0.09)
                        Image(systemName: "arrow.right").font(.title3.weight(.heavy))
                        FinishedPiece(piece: p.kind, hot: true).frame(width: 168, height: 168)
                    }
                    Text(tr("{0} weeks, {1} workouts", p.weeks, p.workouts)).font(Typo.jakarta(22, .heavy)).multilineTextAlignment(.center)
                    if let n = ProgramCatalog.byId(p.program)?.name { Text(n).font(Typo.small) }
                }
            } else if kind == "plate" {
                panel { PlateView(grooves: model.postGrooves(post), big: big.0, small: big.1).frame(height: 236) }
                if !line.isEmpty { Text(line).font(Typo.bodyBold).foregroundStyle(Brand.ink) }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(big.0).font(Typo.number(80)).lineLimit(1).minimumScaleFactor(0.5)
                        Text(big.1).font(Typo.number(28))
                    }
                    if !line.isEmpty { Text(line).font(Typo.bodyBold) }
                }
                .foregroundStyle(Brand.ink).accessibilityElement(children: .combine)
                MuscleStrip(muscles: post.extras.muscles.map { (muscleLabel($0.key), $0.sets) })
            }
        }
    }

    private func panel<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 6, content: c).foregroundStyle(.white).padding(16).frame(maxWidth: .infinity)
            .background(IronArt.night, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// A post in the feed, kept short: who and when, "Lifted 6,506 lb on Legs", a bar of sets per muscle, the top 3
/// exercises with their pictures, and reactions. Tap it for the post page (muscle chart, every exercise, records,
/// Copy workout, comments). No likes: reactions say more.
struct StoryPostRow: View {
    @Environment(AppModel.self) private var model
    let post: SocialAPI.Post
    var onUser: () -> Void
    var onChanged: () -> Void
    var onCopy: () -> Void
    /// Opens the post page. Nil = this is the post page (everything shown).
    var onOpen: (() -> Void)? = nil
    var preview = false
    /// The official account's own posts: pin to / unpin from the top of its page.
    var onPin: (() -> Void)? = nil
    var pinned = false
    @State private var reporting = false
    @State private var confirmBlock = false
    @State private var doubleTaps = 0
    @State private var showComments = false

    /// "Dec 10 · Legs · 45 min"
    private var headerLine: String {
        var parts: [String] = [postDate(post.createdAt)]
        if post.kind == "workout" {
            if !post.workout.title.isEmpty { parts.append(post.workout.title) }
            parts.append(tr("{0} min", post.workout.minutes))
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let w = post.workout
        let compact = onOpen != nil
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(action: onUser) {
                    HStack(spacing: 10) {
                        Avatar(name: post.displayName, size: 36, username: post.username)
                        VStack(alignment: .leading, spacing: 1) {
                            NameLine(name: post.displayName, official: post.official)
                            Text(headerLine).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                if !preview { Menu {
                    if post.mine, let onPin {
                        Button(pinned ? tr("Unpin from profile") : tr("Pin to profile"), action: onPin)
                    }
                    if post.mine {
                        Button(tr("Delete post"), role: .destructive) { Task { _ = await SocialAPI.deletePost(post.id); onChanged() } }
                    } else {
                        Button(tr("Report")) { reporting = true }
                        Button(tr("Mute @{0}", post.username)) { Task { _ = await SocialAPI.mute(post.username, true); onChanged() } }
                        Button(tr("Block @{0}", post.username), role: .destructive) { confirmBlock = true }
                    }
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Brand.muted).frame(width: 44, height: 44)
                }
                .accessibilityLabel(tr("More")) }
            }
            if pinned { Text(tr("PINNED")).font(Typo.small.weight(.bold)).foregroundStyle(Brand.link) }
            if post.kind == "text" {
                Text(post.text ?? "").font(Typo.body)
            } else if post.kind == "tip" {
                Text(tr("TIP OF THE WEEK")).font(Typo.small.weight(.bold)).foregroundStyle(Brand.link)
                Text(post.tip.flatMap { OfficialTips.text($0) } ?? tr("Update Ironcue to see this tip.")).font(Typo.bodyBold)
                Text(OfficialTips.disclaimer).font(Typo.small).foregroundStyle(Brand.muted)
            }
            if post.kind == "workout" {
                Group {
                    if !post.caption.isEmpty { Text(post.caption).font(Typo.body).lineLimit(compact ? 3 : nil) }
                    if compact || preview { PostCover(post: post) }
                    // The best three lifts (the post page lists every exercise).
                    if compact || preview, post.extras.cover != "record", post.extras.cover != "program" {
                        VStack(spacing: 0) {
                            ForEach(Array(w.exercises.filter { !$0.best.isEmpty }.prefix(3).enumerated()), id: \.offset) { n, e in
                                if n > 0 { Rectangle().fill(Brand.line).frame(height: 1) }
                                HStack(spacing: 8) {
                                    Text(tr(e.name)).font(Typo.body).foregroundStyle(Brand.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 4)
                                    Text(PostUnits.best(e.best, postUnit: w.unit)).font(Typo.number(20)).foregroundStyle(Brand.ink).lineLimit(1).fixedSize()
                                }
                                .padding(.vertical, 7).accessibilityElement(children: .combine)
                            }
                        }
                    }
                    if !compact && !preview { PostPlate(post: post) }
                }
                .contentShape(Rectangle())
                // Double-tap: react 💪 (moves your reaction there; never stacks). Single tap opens the post.
                .onTapGesture(count: 2) { if !post.mine && post.kind == "workout" { doubleTaps += 1 } }
                .onTapGesture { onOpen?() }
            }
            if !preview && post.kind == "workout" {
                ReactionRow(post: post, doubleTaps: doubleTaps, onComments: { if let onOpen { onOpen() } else { showComments = true } })
            }
            if compact && !preview && post.kind == "workout" {
                Button { onOpen?() } label: { Text(tr("See the whole workout")).font(Typo.label).foregroundStyle(Brand.link) }
                    .buttonStyle(.plain).frame(minHeight: 32)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        .sheet(isPresented: $reporting) {
            ReportSheet { reason in Task { _ = await SocialAPI.report(postId: post.id, username: nil, reason: reason) } }
        }
        .sheet(isPresented: $showComments, onDismiss: onChanged) { CommentsSheet(post: post) }
        .alert(tr("Block @{0}?", post.username), isPresented: $confirmBlock) {
            Button(tr("Block"), role: .destructive) {
                Task { _ = await SocialAPI.block(post.username, true); await model.loadSocial(); onChanged() }
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("You won't see each other's posts or profiles, and any follows between you are removed. You can unblock in your profile."))
        }
    }
}

/// One-tap 🔥 for a friend's record (from the inbox).
struct KudosButton: View {
    let postId: String
    @State private var sent = false
    var body: some View {
        Button(sent ? "🔥 ✓" : "🔥 " + tr("Kudos")) {
            sent = true
            Task { _ = await SocialAPI.react(postId, "fire", true) }
        }
        .buttonStyle(.bordered).disabled(sent)
    }
}

/// Records as hot metal tags (kept apart from badges so the two never look alike).
struct FlowTags: View {
    let items: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, r in
                Text("★ " + r).font(Typo.small.weight(.bold)).foregroundStyle(Brand.hotOn).lineLimit(1)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Brand.hot, in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}

/// Muscle spider chart beside the top 3 lifts.
struct PostRadarAndLifts: View {
    let post: SocialAPI.Post
    var liftsToo = true
    var body: some View {
        let by = Dictionary(post.extras.muscles.map { ($0.key, $0.sets) }, uniquingKeysWith: +)
        let g: ([String]) -> Int = { $0.reduce(0) { $0 + (by[$1] ?? 0) } }
        let raw = [g(["chest"]), g(["back"]), g(["shoulders"]), g(["biceps", "triceps", "arms"]), g(["quads", "hamstrings", "glutes", "calves", "legs"]), g(["core"])]
        let top = max(raw.max() ?? 0, 1)
        let values = raw.map { min(max(Double($0) / Double(top), 0.06), 1) }
        let lifts = liftsToo ? Array(post.workout.exercises.filter { !$0.best.isEmpty }.prefix(3)) : []
        // A focused day (legs only) makes a thin line, not a shape: the muscle bar above already says it.
        let showRadar = Radar.worthShowing(raw)
        if showRadar || !lifts.isEmpty {
            HStack(spacing: 12) {
                if showRadar {
                    RadarChart(series: [RadarSeries(values: values, color: Brand.blue)], size: 112,
                               description: post.extras.muscles.map { "\($0.key) \($0.sets)" }.joined(separator: ", "))
                }
                if !lifts.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("TOP LIFTS")).font(Typo.caps).foregroundStyle(Brand.muted)
                        ForEach(Array(lifts.enumerated()), id: \.offset) { _, e in
                            HStack {
                                Text(tr(e.name)).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(PostUnits.best(e.best, postUnit: post.workout.unit)).font(Typo.small.weight(.bold)).lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// The post page: the plate, and every exercise under it. Tap one and its muscle lights up on the plate.
struct PostPlate: View {
    @Environment(AppModel.self) private var model
    let post: SocialAPI.Post
    @State private var at: Int?
    var body: some View {
        let w = post.workout, big = PostCover.big(post)
        let muscle = at.flatMap { w.exercises.indices.contains($0) ? model.muscle(named: w.exercises[$0].name) : nil }
        let best = at.flatMap { w.exercises.indices.contains($0) ? w.exercises[$0].best : nil } ?? ""
        VStack(spacing: 8) {
            if post.extras.cover == "record" || post.extras.cover == "program" { PostCover(post: post) }
            PlateView(grooves: model.postGrooves(post), big: muscle == nil || best.isEmpty ? big.0 : String(PostUnits.best(best, postUnit: w.unit).prefix { $0 != " " }), small: muscle?.label ?? big.1, lit: muscle.map(IronPlate.part))
                .frame(maxWidth: .infinity).frame(height: 250)
            ForEach(Array(w.exercises.enumerated()), id: \.offset) { i, e in
                Button { at = at == i ? nil : i } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr(e.name)).font(Typo.bodyBold).foregroundStyle(Brand.ink).multilineTextAlignment(.leading)
                            Small([e.sets == 1 ? tr("1 set") : tr("{0} sets", e.sets), model.muscle(named: e.name)?.label].compactMap { $0 }.joined(separator: " · "))
                        }
                        Spacer(minLength: 0)
                        if !e.best.isEmpty { Text(PostUnits.best(e.best, postUnit: w.unit)).font(Typo.number(22)).foregroundStyle(Brand.ink).lineLimit(1).fixedSize() }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 56)
                    .background(at == i ? Brand.blueSoft : .clear, in: RoundedRectangle(cornerRadius: 14)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(at == i ? .isSelected : [])
            }
        }
    }
}

/// Badges earned in that workout: at most 2 figures and a "+N" chip; tap one for its card.
struct PostBadgesRow: View {
    let keys: [String]
    @State private var open: BadgeDef?
    @State private var all = false
    var body: some View {
        let defs = keys.compactMap(PostBadges.fromKey)
        if !defs.isEmpty {
            HStack(spacing: 12) {
                ForEach(defs.prefix(2), id: \.self) { d in
                    Button { open = d } label: {
                        HStack(spacing: 8) {
                            HexMedal(text: d.medal(), tier: d.tier, size: 34)
                            Text(d.title()).font(Typo.small.weight(.bold)).foregroundStyle(Brand.ink).lineLimit(2).frame(maxWidth: 96, alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("{0} badge", d.title()))
                }
                if defs.count > 2 {
                    Button("+\(defs.count - 2)") { all = true }.font(Typo.label.weight(.heavy)).buttonStyle(.bordered)
                }
            }
            .alert(open?.title() ?? "", isPresented: Binding(get: { open != nil }, set: { if !$0 { open = nil } })) {
                Button(tr("Close"), role: .cancel) { open = nil }
            } message: { Text(open?.description() ?? "") }
            .alert(tr("Badges from this workout"), isPresented: $all) {
                Button(tr("Close"), role: .cancel) {}
            } message: { Text(defs.map { $0.title() }.joined(separator: "\n")) }
        }
    }
}

/// 💪 🔥 👏 (not on your own post) and the comments button.
struct ReactionRow: View {
    let post: SocialAPI.Post
    /// Bumped by a double-tap on the post: react 💪.
    var doubleTaps = 0
    var onComments: () -> Void
    @State private var mine: Set<String> = []
    @State private var counts: [String: Int] = [:]
    @State private var saved = false
    /// Bumped on each tap: the reaction pops and a copy floats up (not when un-reacting).
    @State private var bumps: [String: Int] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private struct FloatUp: Equatable { var y = 0.0, o = 0.0 }
    var body: some View {
        HStack(spacing: 6) {
            ForEach(SocialAPI.reactionKinds, id: \.0) { k, emoji in
                let on = mine.contains(k)
                Button { tap(k) } label: {
                    Text("\(emoji) \(counts[k] ?? 0)").font(Typo.label.weight(.bold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(on ? Brand.blueSoft : Color.clear, in: Capsule())
                        .overlay(Capsule().stroke(on ? Brand.blueBorder : Brand.line))
                        .keyframeAnimator(initialValue: 1.0, trigger: bumps[k] ?? 0) { v, s in v.scaleEffect(s) } keyframes: { _ in
                            SpringKeyframe(1.3, duration: 0.12); SpringKeyframe(1.0, duration: 0.3)
                        }
                        .background { Splash(trigger: bumps[k] ?? 0) }
                        .overlay(alignment: .top) {
                            Text(emoji).font(.title3)
                                .keyframeAnimator(initialValue: FloatUp(), trigger: bumps[k] ?? 0) { v, f in v.offset(y: f.y).opacity(f.o) } keyframes: { _ in
                                    KeyframeTrack(\.o) { LinearKeyframe(1, duration: 0.01); LinearKeyframe(0, duration: 0.9) }
                                    KeyframeTrack(\.y) { LinearKeyframe(0, duration: 0.01); CubicKeyframe(-48, duration: 0.9) }
                                }
                                .allowsHitTesting(false)
                        }
                }
                .buttonStyle(.plain)
                .disabled(post.mine)
                .accessibilityLabel(tr("{0} reactions: {1}", emoji, counts[k] ?? 0))
            }
            Spacer()
            if !post.mine {
                Button { saved.toggle(); let on = saved; Task { _ = await SocialAPI.save(post.id, on) } } label: {
                    Image(systemName: saved ? "bookmark.fill" : "bookmark").foregroundStyle(saved ? Brand.blue : Brand.muted).frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(saved ? tr("Saved") : tr("Save post"))
            }
            if post.canComment || post.comments > 0 {
                Button(post.comments == 0 ? tr("Comment") : post.comments == 1 ? tr("View 1 comment") : tr("View all {0} comments", post.comments),
                       action: onComments).font(Typo.label)
            }
        }
        .onAppear { mine = post.myReactions; counts = post.reactions; saved = post.saved }
        .onChange(of: doubleTaps) { _, _ in if !mine.contains("strong") { tap("strong") } else if !reduceMotion { bumps["strong", default: 0] += 1 } }
    }

    /// One reaction per person: tapping another moves yours there; tapping yours again removes it. Counts update at once.
    private func tap(_ k: String) {
        guard !post.mine else { return }
        let on = mine.contains(k)
        if on {
            mine.remove(k); counts[k] = max((counts[k] ?? 0) - 1, 0)
        } else {
            for old in mine { counts[old] = max((counts[old] ?? 0) - 1, 0) }
            mine = [k]; counts[k] = (counts[k] ?? 0) + 1
            if !reduceMotion { bumps[k, default: 0] += 1 }
        }
        Task { _ = await SocialAPI.react(post.id, k, !on) }
    }
}

/// Comments: read, write (if the post allows you), delete your own or any on your post, report, and the owner's setting.
struct CommentsSheet: View {
    let post: SocialAPI.Post
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var list: [SocialAPI.Comment] = []
    @State private var stamps: [SocialAPI.Stamp] = []
    @State private var stamping = false
    @State private var text = ""
    @State private var error: String?
    @State private var reporting: SocialAPI.Comment?
    @State private var reload = 0
    @State private var sending = false

    // Comments like Instagram (approved Dec 14): caption on top, avatar + bold @username + text + time, the input bar
    // pinned at the bottom, long-press to delete or report. "Who can comment" lives in You → Privacy now.
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !post.caption.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Avatar(name: post.displayName, size: 36, username: post.username)
                            (Text(post.username).font(Typo.bodyBold) + Text("  ") + Text(post.caption).font(Typo.body)).foregroundStyle(Brand.ink)
                        }
                        Divider()
                    }
                    if post.kind == "workout" { stampBoard }
                    if list.isEmpty { Text(tr("No comments yet.")).font(Typo.body).foregroundStyle(Brand.muted) }
                    ForEach(list) { c in
                        HStack(alignment: .top, spacing: 10) {
                            Avatar(name: c.displayName, size: 36, username: c.username)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(c.username).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                                    if c.official { OfficialBadge() }
                                    Text(ShortAgo.text(c.at)).font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                Text(c.text).font(Typo.body).foregroundStyle(Brand.ink)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                        .contextMenu {
                            if c.canDelete {
                                Button(tr("Delete"), role: .destructive) { Task { _ = await SocialAPI.deleteComment(c.id); reload += 1 } }
                            }
                            if !c.mine { Button(tr("Report")) { reporting = c } }
                        }
                    }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Brand.card)
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle(list.isEmpty ? tr("Comments") : list.count == 1 ? tr("1 comment") : tr("{0} comments", list.count))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() }.tint(Brand.link) } }
            .task(id: reload) { if case .ok(let t) = await SocialAPI.comments(post.id) { list = t.comments; stamps = t.stamps } }
            .sheet(item: $reporting) { c in ReportSheet { reason in Task { _ = await SocialAPI.reportComment(c.id, reason: reason) } } }
        }
    }

    /// Stamps people left, and the ones you can leave.
    @ViewBuilder private var stampBoard: some View {
        if !stamps.isEmpty {
            VStack(spacing: 12) {
                ForEach(stamps.sorted { $0.count > $1.count }.prefix(3), id: \.stamp) { s in StampView(stamp: s.stamp, count: s.count) }
                let names = stamps.flatMap(\.names).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                if !names.isEmpty { Small(tr("Stamped by {0}", names.prefix(3).joined(separator: ", ")), center: true) }
            }
            .frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        // Stamps are for other people's workouts; on your own post you see the ones you got.
        if post.canComment && !post.mine {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Stamp it")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 8)], spacing: 8) {
                    ForEach(StampWord.allCases) { w in
                        let on = stamps.contains { $0.stamp == w && $0.mine }
                        Button { stamp(w, !on) } label: {
                            Text(w.word).font(Typo.number(20)).foregroundStyle(on ? .white : Brand.blueInk).lineLimit(1).minimumScaleFactor(0.6)
                                .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 44).background(on ? Brand.blue : Brand.blueSoft, in: Capsule())
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            Divider()
        }
    }

    private func stamp(_ w: StampWord, _ on: Bool) {
        guard !stamping else { return }
        stamping = true; error = nil
        Task {
            let r = await SocialAPI.stamp(post.id, w, on)
            stamping = false
            switch r {
            case .ok: if on { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }; reload += 1
            // Offline, signed out or a private profile: say so. Anything else: the plain message.
            case .failed(let why, let code): error = [0, 401, 403].contains(code) ? why : tr("Couldn't stamp it. Try again.")
            }
        }
    }

    @ViewBuilder private var inputBar: some View {
        if post.canComment {
            VStack(spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["💪", "🔥", "👏", "😅", "🎉"], id: \.self) { e in
                            Button { if text.count < 300 { text += e } } label: {
                                Text(e).font(.title3).padding(.horizontal, 16).frame(height: 44)
                                    .background(Brand.page, in: Capsule()).overlay(Capsule().stroke(Brand.line))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if let error { Text(error).font(Typo.small).foregroundStyle(Brand.down) }
                HStack(spacing: 10) {
                    Avatar(name: model.socialProfile?.displayName ?? "?", size: 36, username: model.socialProfile?.username)
                    TextField(tr("Add a comment…"), text: $text, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(Brand.page, in: RoundedRectangle(cornerRadius: 26)).overlay(RoundedRectangle(cornerRadius: 26).stroke(Brand.line))
                        .onChange(of: text) { _, t in if t.count > 300 { text = String(t.prefix(300)) } }
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    Button(tr("Post")) {
                        error = nil; sending = true
                        Task {
                            if case .ok = await SocialAPI.addComment(post.id, t) { text = ""; reload += 1 } else { error = tr("Couldn't post that comment.") }
                            sending = false
                        }
                    }
                    .font(Typo.bodyBold).foregroundStyle(t.isEmpty ? Brand.muted : Brand.link)
                    .disabled(t.isEmpty || sending)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Brand.card)
        } else if !post.mine {
            Text(tr("Comments are limited on this post.")).font(Typo.small).foregroundStyle(Brand.muted).padding(12).frame(maxWidth: .infinity).background(.bar)
        }
    }
}

// MARK: - Search and suggestions

// MARK: - Boards

// MARK: - Monthly challenges

func challengeTitle(_ kind: String, _ target: Int) -> String {
    switch kind {
    case "workouts": return tr("{0} workouts this month", target)
    case "sets": return tr("{0} sets this month", target)
    default: return tr("Set {0} records this month", target)
    }
}
func challengeBadgeLabel(_ id: String) -> String {
    let parts = id.split(separator: "-")
    guard parts.count >= 2, let m = Int(parts[1]), (1...12).contains(m) else { return "?" }
    return DateFormatter().shortMonthSymbols[m - 1].uppercased()
}

// MARK: - Profile and privacy

struct ProfileEditor: View {
    /// Pushed from You → Profile as a full page (no sheet, no Cancel).
    var asPage = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var name = ""
    @State private var gym = ""
    @State private var isPublic = true
    @State private var discoverable = true
    @State private var onBoards = false
    @State private var showProgram = true
    @State private var allowCopy = true
    @State private var agreed = false
    @State private var error: String?
    @State private var busy = false
    @State private var confirmDelete = false
    @State private var loaded = false
    @State private var pickToFollow = false

    var body: some View {
        Group {
            if asPage { RedPage(tr("Edit profile")) { fields }.toolbar { ToolbarItem(placement: .confirmationAction) { saveButton } } }
            else { FullPage(tr("Your public profile")) { fields } actions: { saveButton } }
        }
        .task {
            guard !loaded else { return }
            if model.socialProfile == nil && model.account != nil { await model.loadSocial() }
            loaded = true
            if let p = model.socialProfile {
                username = p.username; name = p.displayName; isPublic = p.isPublic; agreed = true
                discoverable = p.discoverable; onBoards = p.onBoards; showProgram = p.showProgram; gym = p.gym ?? ""
                allowCopy = p.allowCopy
            } else {
                name = String((model.account?.name ?? "").split(separator: " ").first ?? "")
            }
        }
        .sheet(isPresented: $pickToFollow, onDismiss: { dismiss() }) { PickToFollowSheet() }
        .alert(tr("Delete your public profile?"), isPresented: $confirmDelete) {
            Button(tr("Delete"), role: .destructive) {
                Task { _ = await SocialAPI.deleteProfile(); model.socialProfile = nil; dismiss() }
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Your profile, posts, likes, follows, board numbers and challenge entries are deleted. Your workouts in the app aren't affected."))
        }
}

    private var saveButton: some View {
        Button(tr("Save")) { Task { await save() } }.fontWeight(.bold)
            .disabled(busy || !loaded || name.trimmingCharacters(in: .whitespaces).isEmpty || !(agreed || model.socialProfile != nil))
    }

    @ViewBuilder private var fields: some View {
        if asPage || model.socialProfile?.isPublic == true { PhotoEditor() }
        Small(tr("Username"))
        HStack(spacing: 2) {
            Text("@").foregroundStyle(Brand.muted)
            TextField(tr("Username"), text: Binding(get: { username }, set: { v in username = String(v.lowercased().filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "." }.prefix(20)) }))
                .disabled(model.socialProfile?.official == true).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
        .box()
        Small(tr("Display name"))
        TextField(tr("Display name"), text: Binding(get: { name }, set: { name = String($0.filter { !$0.isNewline }.prefix(40)) })).box()
        Small(tr("Gym (optional)"))
        TextField(tr("Gym (optional)"), text: Binding(get: { gym }, set: { gym = String($0.filter { !$0.isNewline }.prefix(40)) })).box()
        Small(tr("Just a name you type. Ironcue never uses your location."))
        if let error { Small(error, Brand.down) }
        // Setting up: all choices here. Later they're in Privacy and safety only.
        if model.socialProfile == nil {
            Rows([
                SwitchLine(nil, tr("Public profile"), tr("Anyone on Ironcue can see your profile and the workouts you post."), on: isPublic) { isPublic = $0 }.any(),
                SwitchLine(nil, tr("Show up in search and suggestions"), tr("People can find you by name, program or gym."), on: discoverable && isPublic, enabled: isPublic) { discoverable = $0 }.any(),
                SwitchLine(nil, tr("Show me on boards"), tr("Most consistent and Biggest improvers. Shares your streak and 30-day change only."), on: onBoards && isPublic, enabled: isPublic) { onBoards = $0 }.any(),
                SwitchLine(nil, tr("Show my program"), tr("Lets people see and start the program you follow."), on: showProgram && isPublic, enabled: isPublic) { showProgram = $0 }.any(),
                SwitchLine(nil, tr("Let people copy my workouts"), tr("Shows Copy workout on your posts. Off: people see your posts but can't copy them."), on: allowCopy && isPublic, enabled: isPublic) { allowCopy = $0 }.any(),
            ])
        } else if model.socialProfile?.isPublic == false {
            Rows([SwitchLine(nil, tr("Public profile"), tr("Anyone on Ironcue can see your profile and the workouts you post."), on: isPublic) { isPublic = $0 }.any()])
        } else { Small(tr("Who can see you: Settings, Privacy and safety.")) }
        if model.socialProfile == nil { Rows([SwitchLine(nil, tr("I agree to the community rules: no offensive, hateful, sexual or dangerous content, no harassment, no ads or links. Breaking them gets posts removed or accounts banned."), nil, on: agreed) { agreed = $0 }.any()]) }
        if model.socialProfile != nil { LineButton(tr("Delete my profile and posts")) { confirmDelete = true } }
    }

    private func save() async {
        guard SocialAPI.validUsername(username) else {
            error = tr("Usernames are 3–20 letters, numbers, dots or underscores.")
            return
        }
        busy = true; error = nil
        let firstTime = model.socialProfile == nil
        let trimmedGym = gym.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = SocialAPI.Profile(username: username, displayName: String(name.trimmingCharacters(in: .whitespaces).prefix(40)), isPublic: isPublic,
                                  discoverable: discoverable, onBoards: onBoards, showProgram: showProgram, gym: trimmedGym.isEmpty ? nil : trimmedGym,
                                  allowCopy: allowCopy, commentsMode: model.socialProfile?.commentsMode ?? "followers")
        let r = await SocialAPI.setProfile(p)
        busy = false
        switch r {
        case .ok(let saved):
            model.socialProfile = saved
            model.syncLocalName(saved.displayName)
            await model.syncCommunity(force: true)
            if firstTime && saved.isPublic && !PickToFollowSheet.shown { pickToFollow = true } else { dismiss() }
        case .failed(let m, _): error = m
        }
    }
}

/// A profile over the whole screen, for places that have no page to push it from.
struct ProfileCover: View {
    let username: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            UserPageView(username: username)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "chevron.left").fontWeight(.semibold) }.accessibilityLabel(tr("Back")) } }
        }
        .tint(Brand.link)
    }
}

struct UserPageView: View {
    let username: String
    var openPrograms: () -> Void = {}
    var goToWorkout: () -> Void = {}
    /// Embedded = your own profile as the You tab (the tab has its own bar). Anyone else's is pushed as a page.
    var embedded = false
    var onEdit: (() -> Void)? = nil
    var onBadges: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var page: SocialAPI.UserPage?
    @State private var error: String?
    @State private var reload = 0
    @State private var reporting = false
    @State private var copying: SocialAPI.Post?
    @State private var grid = true
    @State private var opened: SocialAPI.Post?
    @Namespace private var fluid
    @State private var duelWith = false
    @State private var comparing = false
    @State private var menu = false
    @State private var blocking = false
    @Environment(AppModel.self) private var model

    var body: some View {
        if embedded { core } else {
            core
                .navigationTitle("@\(username)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if page?.mine == false {
                        ToolbarItem(placement: .primaryAction) {
                            Button { menu = true } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }.accessibilityLabel(tr("More"))
                        }
                    }
                }
                .sheet(isPresented: $menu) {
                    OptionsSheet(title: "@\(username)", options: [
                        SheetOption("flag.fill", tr("Report")) { reporting = true },
                        SheetOption("hand.raised.fill", tr("Block @{0}", username)) { blocking = true },
                    ])
                }
                .alert(tr("Block @{0}?", username), isPresented: $blocking) {
                    Button(tr("Block"), role: .destructive) { Task { _ = await SocialAPI.block(username, true); await model.loadSocial(); dismiss() } }
                    Button(tr("Cancel"), role: .cancel) {}
                } message: { Text(tr("You won't see each other's posts or profiles, and any follows between you are removed. You can unblock in your profile.")) }
        }
    }

    private var core: some View {
            ScrollView { LazyVStack(alignment: .leading, spacing: 12) {
                // Your own page: the copy from last time shows at once while the new one loads.
                if let p = page ?? (embedded ? MyPage.saved(username) : nil) {
                    if p.official {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(.white)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("Official Ironcue account")).font(Typo.bodyBold).foregroundStyle(.white)
                                Text(tr("Weekly tips and news from the Ironcue team.")).font(Typo.small).foregroundStyle(.white.opacity(0.85))
                            }
                            Spacer()
                        }
                        .padding(14).background(Brand.blue, in: RoundedRectangle(cornerRadius: 16))
                        
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        LifterCard(p: p, program: programName(p.programId))
                        HStack {
                            if let s = p.streak, s > 0 { stat(tr("{0} wk", s), tr("Streak")) }
                            stat("\(p.followers)", tr("Followers"))
                            stat("\(p.following)", tr("Following"))
                            stat("\(p.posts.count)", tr("Posts"))
                        }
                        if p.mine, let onEdit {
                            HStack(spacing: 12) {
                                QuietButton(title: tr("Edit profile"), action: onEdit)
                                QuietButton(title: tr("Share card")) {
                                    let r = ImageRenderer(content: StoryCard(kind: .lifter(name: p.displayName, username: p.username, level: p.level ?? 1, program: programName(p.programId),
                                                                                           lifts: p.topLifts.map { (tr($0.name), "\(Units.w($0.kg)) × \($0.reps)") })))
                                    r.scale = 3
                                    if let img = r.uiImage { ImageShare.present(img, caption: tr("Tracked with Ironcue · ironcue.app")) }
                                }
                            }
                        }
                        if p.mine, let onBadges { BadgeShelf(all: onBadges) }
                        if !p.mine {
                            HStack(spacing: 10) {
                                BigButton(p.isFollowing ? tr("Following") : tr("Follow"), quiet: p.isFollowing) { Task { _ = await SocialAPI.follow(username, !p.isFollowing); reload += 1 } }
                                BigButton(tr("Duel"), quiet: true) { duelWith = true }
                                BigButton(tr("Compare"), quiet: true) { comparing = true }
                            }
                            .sheet(isPresented: $duelWith) { StartDuelSheet(username: username, displayName: p.displayName) }
                            .sheet(isPresented: $comparing) { CompareSheet(username: username) }
                        }
                    }
                    .padding(.vertical, 4)
                    if !p.official { Small(p.mine && p.weeks.allSatisfy { $0 == 0 } ? tr("Your first ring starts this week. The more you train, the thicker it gets.") : tr("Rings: one for each week. Thick means a lot of training; thin and grey is a week off.")) }
                    if !p.mine, let prog = programName(p.programId) { Rows([Line("dumbbell.fill", prog, tr("The program they follow"), action: openPrograms).any()]) }
                    if let pinnedPost = p.pinned {
                        StoryPostRow(post: pinnedPost, onUser: {}, onChanged: { reload += 1 }, onCopy: { copying = pinnedPost },
                                     onOpen: { opened = pinnedPost }, onPin: pinAction(p, pinnedPost), pinned: true)
                    }
                    Segments(options: [(true, tr("Grid")), (false, tr("List"))], selected: grid) { grid = $0 }
                    if grid {
                        // Profile grid (approved Dec 14): one tile per workout; tap to open it.
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(p.posts.filter { $0.id != p.pinned?.id && $0.kind == "workout" }) { post in
                                Button { opened = post } label: { PostTile(post: post) }.buttonStyle(.plain).fluidSource(post.id, fluid)
                            }
                        }
                        
                    } else {
                        ForEach(p.posts.filter { $0.id != p.pinned?.id }) { post in
                            StoryPostRow(post: post, onUser: {}, onChanged: { reload += 1 }, onCopy: { copying = post },
                                         onOpen: { opened = post }, onPin: pinAction(p, post))
                        }
                    }
                } else {
                    if let error { EmptyBox(tr("Can't open this profile"), error) } else { Skeleton() }
                }
            }
            .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 28) }
            .background(TabPageBackground())
            .task(id: reload) {
                switch await SocialAPI.user(username) {
                case .ok(let p): page = p
                case .failed(let m, _): error = m
                }
            }
            .sheet(isPresented: $reporting) {
                ReportSheet(photo: Photos.shared.of(username) != nil) { reason in
                    Task { _ = reason == "photo" ? await SocialAPI.reportPhoto(username) : await SocialAPI.report(postId: nil, username: username, reason: reason) }
                }
            }
            .sheet(item: $copying) { p in CopyWorkoutSheet(post: p, goToWorkout: { dismiss(); goToWorkout() }) }
            .sheet(item: $opened) { p in PostDetailView(post: p, onCopy: { opened = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { copying = p } }, onChanged: { reload += 1 }).fluidPage(p.id, fluid) }
    }

    /// You can pin any one of your own posts (a second tap unpins).
    private func pinAction(_ p: SocialAPI.UserPage, _ post: SocialAPI.Post) -> (() -> Void)? {
        guard p.mine else { return nil }
        let target: String? = p.pinned?.id == post.id ? nil : post.id
        return { Task { _ = await SocialAPI.pinPost(target); reload += 1 } }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 1) {
            Text(v).font(Typo.number(34))
            Text(l).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Post a finished workout

/// Post a workout: a live preview of the post exactly as others see it, what to show, a caption, then Post.
/// Afterwards: view it on your profile, or undo for 10 seconds.
struct PostComposer: View {
    let summary: [String: Any]
    var share: ShareSummary? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var showExercises = true
    @State private var showRecords = true
    @State private var showMuscles = true
    @State private var busy = false
    @State private var error: String?
    @State private var postedId: String?
    @State private var undoLeft = 0
    @State private var undone = false
    @State private var viewProfile = false

    private var hasRecords: Bool { !((summary["records"] as? [Any]) ?? []).isEmpty }
    private var hasMuscles: Bool { !((summary["muscles"] as? [Any]) ?? []).isEmpty }
    private var shown: [String: Any] {
        var s = summary
        if !showExercises { s["exercises"] = [Any]() }
        if !showRecords { s["records"] = [Any]() }
        if !showMuscles { s["muscles"] = [Any]() }
        if !showBadges { s["badges"] = [Any]() }
        s["cover"] = cover
        if !showWeights {
            // Only sets and reps leave the phone.
            s["volumeKg"] = 0; s["records"] = [Any](); s["changePct"] = nil; s["broken"] = nil
            s["exercises"] = ((s["exercises"] as? [[String: Any]]) ?? []).map { e in
                var e = e
                if let b = e["best"] as? String, let r = b.components(separatedBy: " × ").last, b.contains(" × ") { e["best"] = r + " reps" }
                return e
            }
        }
        if !letCopy { s["noCopy"] = true }
        return s
    }
    @State private var showBadges = true
    @State private var picked: String?
    @State private var showWeights = true
    @State private var letCopy = true
    private var covers: [(String, String)] {
        [("plate", tr("Plate")), ("number", tr("Big number"))]
            + (summary["broken"] != nil && showWeights ? [("record", tr("Record"))] : []) + (summary["piece"] != nil ? [("program", tr("Program"))] : [])
    }
    /// What you picked, or the best thing this workout has to show.
    private var cover: String {
        let all = covers.map(\.0)
        if let picked, all.contains(picked) { return picked }
        return all.contains("program") ? "program" : all.contains("record") ? "record" : "plate"
    }
    @State private var audience = "everyone"
    @State private var commentsMode = "followers"
    private var badgeCount: Int { ((summary["badges"] as? [Any]) ?? []).count }

    var body: some View {
        FullPage(postedId != nil ? tr("Posted") : tr("Post to the community")) {
            if postedId != nil || undone { posted } else { form }
        } bottom: {
            if postedId == nil && !undone {
                BigButton(busy ? tr("Posting…") : tr("Post"), enabled: !busy) { send() }
                if let share { ShareCardButton(summary: share, plate: PlateInfo(summary: summary)) }
            }
        }
        .task(id: postedId) {
            guard postedId != nil else { return }
            undoLeft = 10
            while undoLeft > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                undoLeft -= 1
            }
        }
        .fullScreenCover(isPresented: $viewProfile) { if let u = model.socialProfile?.username { ProfileCover(username: u) } }
    }

    @ViewBuilder private var posted: some View {
        RingIcon(icon: undone ? "arrow.uturn.backward" : "checkmark", color: undone ? Brand.muted : Brand.up).frame(maxWidth: .infinity)
        MiddleTitle(undone ? tr("Post removed.") : tr("Your workout is on your profile."))
        if !undone {
            BigButton(tr("View on profile")) { viewProfile = true }
            if undoLeft > 0 {
                BigButton(tr("Undo ({0})", undoLeft), quiet: true) {
                    guard let id = postedId else { return }
                    Task { _ = await SocialAPI.deletePost(id); undone = true; postedId = nil }
                }
            }
        }
        LineButton(tr("Done")) { dismiss() }
    }

    @ViewBuilder private var form: some View {
        if let p = SocialAPI.previewPost(shown, username: model.socialProfile?.username ?? "you", displayName: model.socialProfile?.displayName ?? tr("You"),
                                         caption: caption.trimmingCharacters(in: .whitespacesAndNewlines)) {
            StoryPostRow(post: p, onUser: {}, onChanged: {}, onCopy: {}, preview: true)
        }
        Segments(options: covers, selected: cover) { picked = $0 }
        TextField(tr("Caption (optional)"), text: Binding(get: { caption }, set: { caption = String($0.prefix(140)) }), axis: .vertical).lineLimit(2...4).box()
        Small("\(caption.count)/140")
        Rows([
            SwitchLine(nil, tr("Show my weights"), nil, on: showWeights) { showWeights = $0 }.any(),
            SwitchLine(nil, tr("Let people copy it"), nil, on: letCopy) { letCopy = $0 }.any(),
            SwitchLine(nil, tr("Exercises and best sets"), nil, on: showExercises) { showExercises = $0 }.any(),
            hasMuscles ? SwitchLine(nil, tr("Muscle chart"), nil, on: showMuscles) { showMuscles = $0 }.any() : nil,
            hasRecords && showWeights ? SwitchLine(nil, tr("Records"), nil, on: showRecords) { showRecords = $0 }.any() : nil,
            badgeCount > 0 ? SwitchLine(nil, tr("Badges ({0} earned in this workout)", badgeCount), nil, on: showBadges) { showBadges = $0 }.any() : nil,
        ])
        Caption(tr("Who can see this"))
        Segments(options: [("everyone", tr("Everyone")), ("followers", tr("Followers")), ("close", tr("Close friends"))], selected: audience) { audience = $0 }
        Small(audience == "followers" ? tr("Only your followers see this. No body or health data.")
              : audience == "close" ? tr("Only your close friends see this. No body or health data.")
              : tr("Public · anyone on Ironcue can see this. No body or health data."))
        Caption(tr("Who can comment"))
        Segments(options: [("everyone", tr("Everyone")), ("followers", tr("Followers")), ("close", tr("Close friends")), ("off", tr("Off"))], selected: commentsMode) { commentsMode = $0 }
        if let error { Small(error, Brand.down) }
    }

    private func send() {
        busy = true; error = nil
        Task {
            let r = await SocialAPI.createPost(shown, caption: caption.trimmingCharacters(in: .whitespacesAndNewlines), audience: audience, comments: commentsMode)
            busy = false
            switch r {
            case .ok(let id): postedId = id
            case .failed(let m, _): error = m
            }
        }
    }
}

// MARK: - Shared routines

/// Shares a routine as a link through the share sheet.
struct ShareRoutineButton: View {
    let routine: Routine
    @Environment(AppModel.self) private var model
    @State private var url: URL?
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        Group {
            if let url {
                ShareLink(item: url, message: Text(tr("Try my \"{0}\" routine on Ironcue: {1}", routine.name, url.absoluteString))) {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
                }
            } else {
                Button {
                    busy = true
                    Task {
                        let link = await model.shareRoutineLink(routine)
                        busy = false
                        if let link, let u = URL(string: link) { url = u } else { failed = true }
                    }
                } label: {
                    Image(systemName: busy ? "hourglass" : "link").frame(width: 44, height: 44)
                }
                .disabled(busy)
            }
        }
        .foregroundStyle(Brand.link)
        .accessibilityLabel(tr("Share {0}", routine.name))
        .alert(tr("Couldn't share"), isPresented: $failed) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(tr("Sign in to share routines, and check your connection."))
        }
    }
}

// MARK: - Day one: pick people to follow

/// Shown once, right after you create your public profile: the official account and a few active people.
struct PickToFollowSheet: View {
    static var shown: Bool { UserDefaults.standard.bool(forKey: "pickToFollowShown") }
    @Environment(\.dismiss) private var dismiss
    @State private var people: [SocialAPI.Person] = []
    @State private var picked: Set<String> = []
    @State private var loading = true
    @State private var busy = false

    var body: some View {
        FullPage(tr("Pick 3 people to follow")) {
            Small(tr("Their workouts show up in your feed. You can unfollow any time."))
            if loading { Skeleton() }
            if !people.isEmpty {
                Rows(people.map { p in
                    let on = picked.contains(p.username)
                    return PersonLine(p.displayName, reasonText(p), username: p.username, action: { if on { picked.remove(p.username) } else { picked.insert(p.username) } }) { Tick(on: on) }.accessibilityAddTraits(on ? .isSelected : []).any()
                })
            }
        } bottom: {
            BigButton(picked.count == 1 ? tr("Follow 1") : tr("Follow {0}", picked.count), enabled: !busy && !picked.isEmpty) {
                busy = true
                Task { for u in picked { _ = await SocialAPI.follow(u, true) }; busy = false; dismiss() }
            }
            LineButton(tr("Skip")) { dismiss() }
        }
        .task {
            UserDefaults.standard.set(true, forKey: "pickToFollowShown")
            if case .ok(let list) = await SocialAPI.suggestions() { people = Array(list.prefix(8)); picked = Set(list.prefix(3).map(\.username)) }
            loading = false
            if people.isEmpty { dismiss() }
        }
    }
}

// MARK: - The official account's tools

/// Only for the official Ironcue account: post an announcement, see and skip the upcoming weekly tips.
struct OfficialToolsCard: View {
    var onPosted: () -> Void
    @State private var announcing = false
    @State private var tips = false

    var body: some View {
        // Restyled to the new design (canvas F18Official), shown near the top of Community.
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "megaphone.fill").foregroundStyle(Brand.link).frame(width: 40, height: 40).background(Brand.blueSoft, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) { Text(tr("Official tools")).font(Typo.headline).foregroundStyle(Brand.ink); OfficialBadge() }
                    Text(tr("Weekly tips post themselves once a week. Pin a post from your profile page.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            HStack(spacing: 8) {
                Button(tr("New announcement")) { announcing = true }.buttonStyle(.borderedProminent).tint(Brand.blue)
                Button(tr("Upcoming tips")) { tips = true }.buttonStyle(.bordered).tint(Brand.blue)
            }
            .font(Typo.label)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        .sheet(isPresented: $announcing) { AnnounceSheet(onPosted: onPosted) }
        .sheet(isPresented: $tips) { UpcomingTipsSheet() }
    }
}

private struct AnnounceSheet: View {
    var onPosted: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text).frame(minHeight: 140)
                        .onChange(of: text) { _, v in
                            let clean = String(String(v.unicodeScalars.filter { $0 == "\n" || !CharacterSet.controlCharacters.contains($0) }).prefix(500))
                            if clean != v { text = clean }
                        }
                } footer: { Text("\(text.count)/500 · " + tr("Text only, no links.")) }
                if let error { Text(error).foregroundStyle(Brand.down).font(Typo.small) }
            }
            .navigationTitle(tr("New announcement"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Post")) {
                        busy = true; error = nil
                        Task {
                            let r = await SocialAPI.announce(text.trimmingCharacters(in: .whitespacesAndNewlines))
                            busy = false
                            switch r {
                            case .ok: onPosted(); dismiss()
                            case .failed(let m, let code):
                                error = code == 403 ? tr("For safety, sign out and sign in again to post as Ironcue.")
                                    : code == 429 ? tr("Up to 3 announcements a day. Try again tomorrow.") : m
                            }
                        }
                    }
                    .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
                }
            }
        }
    }
}

private struct UpcomingTipsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var tools: SocialAPI.OfficialTools?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let t = tools {
                    Text(t.nextAt.map { tr("Next one goes out {0}.", postDate($0)) }
                         ?? tr("Next one goes out next week, at a random time between 9:00 and 19:00 New York time."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    ForEach(Array(t.upcoming.enumerated()), id: \.element.tip) { i, u in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(i == 0 ? tr("Next: tip {0}", u.tip) : tr("Tip {0}", u.tip)).font(Typo.label).foregroundStyle(Brand.link)
                                Text(OfficialTips.text(u.tip) ?? u.english).font(Typo.small)
                            }
                            Spacer()
                            Button(tr("Skip")) { Task { await toggle(u.tip, true) } }.buttonStyle(.borderless)
                        }
                    }
                    if !t.skipped.isEmpty {
                        Section(tr("Skipped")) {
                            ForEach(t.skipped, id: \.self) { n in
                                HStack {
                                    Text(tr("Tip {0}", n)).font(Typo.small)
                                    Spacer()
                                    Button(tr("Undo")) { Task { await toggle(n, false) } }.buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                } else {
                    Text(error ?? tr("Loading…")).foregroundStyle(Brand.muted)
                }
                if tools != nil, let error { Text(error).foregroundStyle(Brand.down).font(Typo.small) }
            }
            .navigationTitle(tr("Upcoming tips"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
            .task {
                switch await SocialAPI.officialTools() {
                case .ok(let t): tools = t
                case .failed(let m, _): error = m
                }
            }
        }
    }

    private func toggle(_ tip: Int, _ skip: Bool) async {
        switch await SocialAPI.skipTip(tip, skip: skip) {
        case .ok(let t): tools = t; error = nil
        case .failed(let m, _): error = m
        }
    }
}

/// Training stories (approved Dec 14): people you follow who posted a workout in the last 24 h; ring = not seen yet.
struct StoriesRow: View {
    let posts: [SocialAPI.Post]
    @State private var open: SocialAPI.Post?
    @AppStorage("stories_seen") private var seenRaw = ""
    private var seen: Set<String> { Set(seenRaw.split(separator: ",").map(String.init)) }

    static func stories(_ posts: [SocialAPI.Post], now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> [SocialAPI.Post] {
        var byUser: [String: SocialAPI.Post] = [:]
        for p in posts where !p.mine && p.kind == "workout" && now - p.createdAt < 86_400_000 {
            if (byUser[p.username]?.createdAt ?? 0) < p.createdAt { byUser[p.username] = p }
        }
        return byUser.values.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        let list = Self.stories(posts)
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(list) { p in
                        let new = !seen.contains(p.id)
                        Button {
                            open = p
                            if new { seenRaw = (Array(seen.suffix(200)) + [p.id]).joined(separator: ",") }
                        } label: {
                            VStack(spacing: 4) {
                                Avatar(name: p.displayName, size: 56, username: p.username)
                                    .padding(3)
                                    .overlay(Circle().stroke(new ? Brand.blue : Brand.line, lineWidth: new ? 2.5 : 1))
                                Text(p.username).font(Typo.small).foregroundStyle(Brand.ink).lineLimit(1).frame(width: 66)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("{0} trained: {1}", p.displayName, p.workout.title))
                    }
                }
                .padding(.horizontal, 2).padding(.vertical, 4)
            }
            .sheet(item: $open) { p in
                NavigationStack {
                    ScrollView { StoryPostRow(post: p, onUser: {}, onChanged: {}, onCopy: {}).padding(16) }
                        .background(Brand.page)
                        .navigationTitle(p.displayName).navigationBarTitleDisplayMode(.inline)
                }
                .presentationDetents([.medium, .large])
            }
        }
    }
}

/// One tile of the profile grid: the workout's muscles, title and date.
struct PostTile: View {
    @Environment(AppModel.self) private var model
    let post: SocialAPI.Post
    var body: some View {
        let w = post.workout
        VStack(alignment: .leading, spacing: 4) {
            PlateView(grooves: model.postGrooves(post), big: "\(w.sets)", small: tr("sets")).frame(maxWidth: .infinity)
            Text(w.title.isEmpty ? tr("Workout") : w.title).font(Typo.label.weight(.bold)).foregroundStyle(Brand.ink).lineLimit(1)
            Text(tr("{0} sets", w.sets) + " · " + ShortAgo.text(post.createdAt)).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}


// MARK: - your profile as a page (You tab)

/// Your lifter card: level, name, program. Tap it to see your top lifts on the back.
private struct LifterCard: View {
    let p: SocialAPI.UserPage
    let program: String?
    @State private var back = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let dark = Color(hex: 0x2A0C14), rose = Color(hex: 0xF3D3D9)

    var body: some View {
        Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.55)) { back.toggle() } } label: {
            ZStack {
                front.opacity(back ? 0 : 1)
                rear.opacity(back ? 1 : 0).rotation3DEffect(.degrees(180), axis: (0, 1, 0))
            }
            .frame(maxWidth: .infinity).frame(height: 226)
            .background(dark).clipShape(RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color(hex: 0x7A2436)))
            .rotation3DEffect(.degrees(back ? 180 : 0), axis: (0, 1, 0), perspective: 0.35)
        }
        .buttonStyle(.plain)
    }

    private var front: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { g in
                RingsView(weeks: p.weeks.isEmpty ? [0] : p.weeks, seed: p.username).frame(width: 330, height: 330).position(x: g.size.width - 96, y: 128)
            }
            LinearGradient(stops: [.init(color: dark, location: 0.22), .init(color: dark.opacity(0.2), location: 0.75)], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: dark, location: 0.95)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Avatar(name: p.displayName, size: 52, username: p.username)
                    Spacer()
                    VStack(spacing: 0) {
                        Text("\(p.level ?? 1)").font(Typo.number(54)).foregroundStyle(.white)
                        Text(tr("Level")).font(Typo.small).foregroundStyle(rose)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6).background(dark.opacity(0.86), in: RoundedRectangle(cornerRadius: 16)).padding(.trailing, -8).padding(.top, -6)
                }
                Spacer(minLength: 0)
                Text(p.displayName).font(Typo.jakarta(28, .heavy, relativeTo: .title)).foregroundStyle(.white).lineLimit(1)
                let line = [program, p.gym.map { tr("Trains at {0}", $0) }].compactMap { $0 }.joined(separator: " · ")
                if !line.isEmpty { Text(line).font(Typo.body).foregroundStyle(rose).lineLimit(1) }
                if let n = p.founder { FounderBadge(number: n) }
            }
            .padding(20)
        }
        .accessibilityElement(children: .combine)
    }

    private var rear: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("TOP LIFTS")).font(Typo.small.weight(.heavy)).foregroundStyle(Color(hex: 0xF0637A))
            if p.topLifts.isEmpty {
                Text(p.mine ? tr("Turn on \"Show my top 3 on my public profile\" in Records to see your lifts here.") : tr("{0} doesn't show their top lifts.", p.displayName)).font(Typo.body).foregroundStyle(rose)
            }
            ForEach(p.topLifts.prefix(3), id: \.self) { l in
                HStack {
                    Text(tr(l.name)).font(Typo.bodyBold).foregroundStyle(.white).lineLimit(1)
                    Spacer()
                    Text("\(Units.num(l.kg)) × \(l.reps)").font(Typo.number(28)).foregroundStyle(.white)
                }
            }
            Spacer(minLength: 0)
            Text(tr("Tap to turn back")).font(Typo.small).foregroundStyle(rose)
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
