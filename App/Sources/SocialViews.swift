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
            ProgressView(value: level.fraction).tint(Brand.blue)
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

private func reasonText(_ p: SocialAPI.Person) -> String {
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

private struct UserRef: Identifiable { let id: String }
private struct CodeRef: Identifiable { let id: String }

struct CommunityTab: View {
    var goToWorkout: () -> Void = {}
    var openPro: () -> Void = {}
    var openPrograms: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    @State private var invite = false
    @State private var path: [CommunitySection] = []
    @State private var search = false
    @State private var showSaved = false
    @State private var editProfile = false
    @State private var openUser: String?
    @State private var inbox = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if model.account != nil {
                    // One page: who's training now, your crew in one row, Compete and Boards, then the feed.
                    FeedSection(openUser: { openUser = $0 }, setUp: { editProfile = true }, openSearch: { search = true }, goToWorkout: goToWorkout,
                                header: AnyView(CommunityTop(openUser: { openUser = $0 }, search: { search = true }, invite: { invite = true },
                                                             open: { path.append($0) }, goToWorkout: goToWorkout)))
                } else {
                    SignedOutCard()
                }
            }
            .tabPage()
            .navigationTitle(tr("Community"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbarItems }
            .navigationDestination(for: CommunitySection.self) { sct in
                Group {
                    switch sct {
                    case .crew: TogetherView(goToWorkout: goToWorkout, openPro: openPro, embedded: true)
                    case .feed: FeedSection(openUser: { openUser = $0 }, setUp: { editProfile = true }, openSearch: { search = true }, goToWorkout: goToWorkout)
                    case .boards: BoardsSection(openUser: { openUser = $0 }, openSettings: { editProfile = true })
                    case .challenges: ChallengesSection()
                    case .compete: CompetePage(openUser: { openUser = $0 }, openMonthly: { path.append(.challenges) })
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
            .onChange(of: model.openSearchRequest) { _, _ in if model.account != nil { path = []; search = true } }
            .sheet(isPresented: $invite) { NavigationStack { InviteView().toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { invite = false } } } } }
            .sheet(isPresented: $inbox) {
                ActivityInboxView(openUser: { u in inbox = false; openUser = u }, openChallenges: { inbox = false; path = [.challenges] })
            }
            .sheet(isPresented: $search) {
                SearchSheet(openUser: { u in search = false; openUser = u }, openPrograms: { search = false; openPrograms() })
            }
            .sheet(isPresented: $editProfile) { ProfileEditor() }
            .sheet(isPresented: $showSaved) { SavedPostsView(goToWorkout: goToWorkout) }
            .sheet(item: Binding(get: { openUser.map(UserRef.init) }, set: { openUser = $0?.id })) { u in
                UserPageView(username: u.id, openPrograms: { openUser = nil; openPrograms() }, goToWorkout: { openUser = nil; goToWorkout() })
            }
        }
        .onChange(of: partner.pendingCode) { _, c in if c != nil { path = [.crew] } }
        .onAppear { if partner.pendingCode != nil { path = [.crew] } }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if model.account != nil {
            ToolbarItem(placement: .primaryAction) {
                Button { search = true } label: { Image(systemName: "magnifyingglass").frame(width: 44, height: 44) }
                    .accessibilityLabel(tr("Search people and routines"))
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showSaved = true } label: { Image(systemName: "bookmark").frame(width: 44, height: 44) }
                    .accessibilityLabel(tr("Saved"))
            }
            ToolbarItem(placement: .primaryAction) { BellButton() }
        }
        ToolbarItem(placement: .primaryAction) { AccountButton() }
    }
}

/// Community home: your profile, four doors (crew, challenge, boards, people), this week's tip and the latest posts.
private struct CommunityHome: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    let open: (CommunitySection) -> Void
    let openUser: (String) -> Void
    let editProfile: () -> Void
    let search: () -> Void
    var invite: () -> Void = {}
    var goToWorkout: () -> Void = {}
    @State private var posts: [SocialAPI.Post] = []
    @State private var loading = true
    @State private var reload = 0
    @State private var myRank: Int?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if model.socialProfile?.official == true { OfficialToolsCard(onPosted: { reload += 1 }) }
                StoriesRow(posts: posts)
                FriendRequestBanner()
                TrainingNowStrip(onAdd: search, goToWorkout: goToWorkout)
                DuelsCard(openUser: openUser)
                StreakBoardCard(openUser: openUser, more: { open(.boards) })
                me
                tiles
                if let t = posts.first(where: { $0.kind == "tip" && $0.official }) { tipCard(t) }
                HStack {
                    Text(tr("LATEST FROM PEOPLE YOU FOLLOW")).font(Typo.caps).foregroundStyle(Brand.muted)
                    Spacer()
                    Button(tr("See all")) { open(.feed) }.font(Typo.label).frame(minHeight: 44)
                }
                let latest = Array(posts.filter { $0.kind == "workout" }.prefix(3))
                if loading && posts.isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                } else if latest.isEmpty {
                    EmptyStateCard(title: tr("Your feed starts here"),
                                   message: tr("Follow a few people to see their workouts. Same program or same gym is a good start."),
                                   action: tr("Find people"), onAction: search, secondary: tr("Log a workout"), onSecondary: goToWorkout)
                } else {
                    ForEach(latest) { p in
                        Button { openUser(p.username) } label: {
                            HStack(spacing: 10) {
                                Avatar(name: p.displayName, size: 36, username: p.username)
                                VStack(alignment: .leading, spacing: 2) {
                                    NameLine(name: p.displayName, official: p.official)
                                    Text(storyLine(p)).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(2).multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 24)
        }
        .refreshable { reload += 1 }
        .task(id: reload) {
            loading = true
            if case .ok(let list) = await SocialAPI.feed(discover: false) { posts = list; TipCache.save(list) } else { posts = [] }
            loading = false
            _ = await model.loadInvite()
            if case .ok(let b) = await SocialAPI.board(improvers: false, scope: "everyone") { myRank = b.youRank }
        }
    }

    @ViewBuilder private var me: some View {
        if let p = model.socialProfile, p.isPublic {
            HStack(spacing: 12) {
                Button { openUser(p.username) } label: {
                    HStack(spacing: 12) {
                        Avatar(name: p.displayName, size: 52, username: p.username)
                        VStack(alignment: .leading, spacing: 2) {
                            NameLine(name: p.displayName, official: p.official, font: Typo.headline)
                            Text("@\(p.username)").font(Typo.small).foregroundStyle(Brand.muted)
                            if let n = p.founder { FounderBadge(number: n) }
                            Text(tr("My profile")).font(Typo.label).foregroundStyle(Brand.link)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button(action: editProfile) { Image(systemName: "pencil").foregroundStyle(Brand.muted).frame(width: 44, height: 44) }
                    .accessibilityLabel(tr("Edit profile"))
            }
            .padding(14)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("Share your workouts with the community")).font(Typo.bodyBold).foregroundStyle(Brand.blueInk)
                Text(tr("Pick a username to post workouts and follow people. Your profile stays off until you turn it on, and you choose every post."))
                    .font(Typo.small).foregroundStyle(Brand.blueInk)
                Button(tr("Set up my profile"), action: editProfile).buttonStyle(.borderedProminent).frame(minHeight: 44)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var tiles: some View {
        let crew = partner.crew
        let main = model.communityChallenges?.list.first { $0.kind == "workouts" } ?? model.communityChallenges?.list.first
        let local = model.monthProgress()
        let week = crew.map { c in
            CrewGoals.compute(partner.feed.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) },
                              members: c.members.map(\.id), weeklyGoal: c.weeklyGoal,
                              now: Int64(Date().timeIntervalSince1970 * 1000), since: c.createdAt)
        }
        let crewTitle: String = partner.liveAvailable != nil ? tr("Training now")
            : crew.map { c in c.members.count > 1 ? tr("{0} of {1} this week", week?.total ?? 0, week?.weeklyGoal ?? c.weeklyGoal) : tr("Just you so far") } ?? tr("Train together")
        let crewSub: String? = partner.liveAvailable != nil ? tr("Tap to join live")
            : crew.map { c in c.members.count <= 1 ? tr("Invite someone to your crew") : c.othersLabel(partner.myId) } ?? tr("Up to {0} people", 3)
        let fw = model.firstWeek.flatMap { $0.phase == .active ? $0 : nil }
        let chTitle = fw.map { "\($0.done) / \($0.target)" }
            ?? main.map { c in c.joined ? "\(min(local[c.kind] ?? c.progress, c.target)) / \(c.target)" : challengeTitle(c.kind, c.target) } ?? tr("This month")
        let chSub = fw != nil ? tr("First week") : main.map { c in c.joined ? challengeTitle(c.kind, c.target) : tr("Not joined yet") }
        let inv = model.invite
        let invTitle = inv.flatMap { i in i.nextMilestone.map { tr("{0} of {1} friends", i.friendsQualified, $0.friends) } } ?? tr("Invite friends")
        let invSub = inv?.nextMilestone != nil ? tr("to your next reward") : tr("Pro time for you both")
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                homeTile(tr("Crew"), crewTitle, crewSub, blue: true) { open(.crew) }
                homeTile(tr("Challenge"), chTitle, chSub) { open(.challenges) }
            }
            HStack(spacing: 10) {
                homeTile(tr("Boards"), myRank.map { "#\($0)" } ?? tr("Most consistent"), myRank != nil ? tr("Most consistent") : tr("See where you rank")) { open(.boards) }
                homeTile(tr("Invite"), invTitle, invSub, action: invite)
            }
        }
    }

    private func homeTile(_ label: String, _ title: String, _ sub: String?, blue: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(label.uppercased()).font(Typo.caps).foregroundStyle(blue ? Brand.blueInk : Brand.muted)
                Spacer(minLength: 0)
                Text(title).font(Typo.headline).foregroundStyle(blue ? Brand.blueInk : Brand.ink).lineLimit(2).multilineTextAlignment(.leading)
                if let sub { Text(sub).font(Typo.small).foregroundStyle(blue ? Brand.blueInk : Brand.muted).lineLimit(2) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .background(blue ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(blue ? Brand.blueBorder : Brand.line))
        }
        .buttonStyle(.plain)
    }

    private func tipCard(_ t: SocialAPI.Post) -> some View {
        Button { openUser(t.username) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    OfficialBadge()
                    Text(tr("TIP OF THE WEEK")).font(Typo.caps).foregroundStyle(Brand.link)
                }
                Text(t.tip.flatMap { OfficialTips.text($0) } ?? tr("Update Ironcue to see this tip.")).font(Typo.bodyBold).foregroundStyle(Brand.ink).multilineTextAlignment(.leading)
                Text(OfficialTips.disclaimer).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        }
        .buttonStyle(.plain)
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

private struct FeedSection: View {
    var openUser: (String) -> Void
    var setUp: () -> Void
    var openSearch: () -> Void
    var goToWorkout: () -> Void
    /// Community's top part (training now, crew row, Compete and Boards) above the feed.
    var header: AnyView? = nil
    @Environment(AppModel.self) private var model
    @State private var forYou = false
    @State private var posts: [SocialAPI.Post] = []
    @State private var suggested: [SocialAPI.Person] = []
    @State private var loading = false
    @State private var error: String?
    @State private var reload = 0
    @State private var copying: SocialAPI.Post?
    @State private var opened: SocialAPI.Post?

    var body: some View {
        List {
            if let header { header.listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)).listRowBackground(Color.clear) }
            Picker("", selection: $forYou) {
                Text(tr("Following")).tag(false)
                Text(tr("For you")).tag(true)
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            if model.socialProfile?.official == true {
                OfficialToolsCard(onPosted: { reload += 1 }).listRowSeparator(.hidden)
            }
            if model.socialProfile?.isPublic != true {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Share your workouts with the community")).font(Typo.bodyBold).foregroundStyle(Brand.blueInk)
                    Text(tr("Pick a username to post workouts and follow people. Your profile stays off until you turn it on, and you choose every post."))
                        .font(Typo.small).foregroundStyle(Brand.blueInk)
                    Button(tr("Set up my profile"), action: setUp).buttonStyle(.borderedProminent)
                }
                .listRowBackground(Brand.blueSoft)
            }
            if !suggested.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(tr("Suggested for you")).font(Typo.bodyBold)
                        Spacer()
                        Button(tr("See all"), action: openSearch).font(Typo.label)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(suggested) { p in
                                VStack(spacing: 4) {
                                    Button { openUser(p.username) } label: { Avatar(name: p.displayName, username: p.username) }.buttonStyle(.plain)
                                    NameLine(name: p.displayName, official: p.official, font: Typo.label)
                                    Text(reasonText(p)).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(2)
                                        .multilineTextAlignment(.center).frame(height: 34)
                                    Button(tr("Follow")) {
                                        suggested.removeAll { $0.username == p.username }
                                        Task { _ = await SocialAPI.follow(p.username, true) }
                                    }
                                    .buttonStyle(.borderedProminent).controlSize(.small)
                                }
                                .padding(10).frame(width: 132)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.line))
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            if loading { ProgressView().frame(maxWidth: .infinity) }
            if let error { Text(error).foregroundStyle(Brand.muted) }
            if !loading && error == nil && posts.isEmpty {
                if forYou {
                    EmptyStateCard(title: tr("No posts yet"), message: tr("Be the first: finish a workout and tap Post. You choose every post."),
                                   action: tr("Start a workout"), onAction: goToWorkout)
                } else {
                    EmptyStateCard(title: tr("Nothing from people you follow yet"), message: tr("Follow a few people to see their workouts here, or look at For you."),
                                   action: tr("Find people"), onAction: openSearch, secondary: tr("For you"), onSecondary: { forYou = true })
                }
            }
            ForEach(posts) { p in
                StoryPostRow(post: p, onUser: { openUser(p.username) }, onChanged: { reload += 1 }, onCopy: { copying = p }, onOpen: { opened = p })
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Brand.page)
        .task(id: "\(forYou)-\(reload)") { await load() }
        .task(id: reload) { if case .ok(let list) = await SocialAPI.suggestions() { suggested = Array(list.prefix(6)) } }
        .refreshable { reload += 1 }
        .sheet(item: $copying) { p in CopyWorkoutSheet(post: p, goToWorkout: goToWorkout) }
        .sheet(item: $opened) { p in
            PostDetailView(post: p, onUser: { opened = nil; openUser(p.username) }, onCopy: { opened = nil; copying = p }, onChanged: { reload += 1 })
        }
    }

    private func load() async {
        loading = true; error = nil
        switch await SocialAPI.feed(discover: forYou) {
        case .ok(let list): posts = list
        case .failed(let m, _): posts = []; error = m
        }
        loading = false
    }
}

private func storyLine(_ p: SocialAPI.Post) -> String {
    let w = p.workout
    let title = w.title.isEmpty ? tr("their workout") : w.title
    if w.volumeKg <= 0 { return tr("{0} sets on {1}.", w.sets, title) }
    let total = PostUnits.whole(w.volumeKg, postUnit: w.unit)
    guard let pct = p.extras.changePct, pct != 0 else { return tr("Lifted {0} on {1}.", total, title) }
    return pct > 0 ? tr("Lifted {0} on {1}, {2}% more than last time.", total, title, pct)
                   : tr("Lifted {0} on {1}, {2}% less than last time.", total, title, -pct)
}

private let muscleShades: [Color] = [Color(hex: 0x2563EB), Color(hex: 0x60A5FA), Color(hex: 0xBFDBFE)]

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
    /// Your profile only: your 30-day average per group, drawn behind this workout's spider chart.
    var avg30: [Double]? = nil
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
        let muscles = Array(post.extras.muscles.prefix(3))
        let total = max(1, muscles.reduce(0) { $0 + $1.sets })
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
                    Text(storyLine(post)).font(Typo.headline).foregroundStyle(Brand.ink)
                    if !muscles.isEmpty {
                        GeometryReader { g in
                            HStack(spacing: 3) {
                                ForEach(Array(muscles.enumerated()), id: \.offset) { i, m in
                                    Capsule().fill(Brand.blue.opacity([1, 0.6, 0.3][i])).frame(width: max(4, (g.size.width - 6) * CGFloat(m.sets) / CGFloat(total)))
                                }
                            }
                        }
                        .frame(height: 8)
                        .accessibilityLabel(muscles.map { "\(muscleLabel($0.key)) \($0.sets)" }.joined(separator: ", ") + " " + tr("sets"))
                    }
                    if let avg30 { OwnSpider(post: post, avg: avg30) }
                    if compact {
                        ForEach(Array(w.exercises.filter { !$0.best.isEmpty }.prefix(3).enumerated()), id: \.offset) { _, e in
                            HStack(spacing: 10) {
                                ExerciseThumb(name: tr(e.name), size: 34)
                                Text(tr(e.name)).font(Typo.body).foregroundStyle(Brand.ink).lineLimit(1)
                                Spacer(minLength: 6)
                                Text(PostUnits.best(e.best, postUnit: w.unit)).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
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
        .padding(.vertical, 6)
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

/// The post page: the whole workout. Muscle chart, every exercise with its picture, records, badges, Copy this
/// workout and comments. Everything the feed card leaves out lives here.
struct PostDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let post: SocialAPI.Post
    var onUser: () -> Void = {}
    var onCopy: () -> Void = {}
    var onChanged: () -> Void = {}
    var startComments = false
    @State private var showComments = false

    /// "37 min · 15 sets · Back 7 · Biceps 5" (and "Added later" / watch).
    private var summaryLine: String {
        let w = post.workout
        var parts: [String] = [tr("{0} min · {1} sets", w.minutes, w.sets)]
        for m in post.extras.muscles.prefix(3) { parts.append(muscleLabel(m.key) + " \(m.sets)") }
        if !post.extras.live { parts.append(tr("Added later")) }
        if post.extras.watch { parts.append("✓ " + tr("Tracked with watch")) }
        return parts.joined(separator: " · ")
    }

    private func exerciseLine(_ e: IroncueAPI.FeedExercise) -> String {
        var parts: [String] = [e.sets == 1 ? tr("1 set") : tr("{0} sets", e.sets)]
        if !e.best.isEmpty { parts.append(tr("best {0}", PostUnits.best(e.best, postUnit: post.workout.unit))) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let w = post.workout
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    StoryPostRow(post: post, onUser: onUser, onChanged: { onChanged(); dismiss() }, onCopy: onCopy)
                    Text(summaryLine).font(Typo.small).foregroundStyle(Brand.muted)
                    PostRadarAndLifts(post: post, liftsToo: false)
                    if !w.exercises.isEmpty {
                        Text(tr("ALL EXERCISES")).font(Typo.caps).foregroundStyle(Brand.muted)
                        ForEach(Array(w.exercises.enumerated()), id: \.offset) { _, e in
                            HStack(spacing: 12) {
                                ExerciseThumb(name: tr(e.name), size: 40)
                                Text(tr(e.name)).font(Typo.body).foregroundStyle(Brand.ink).lineLimit(2)
                                Spacer(minLength: 6)
                                Text(exerciseLine(e)).font(Typo.small).foregroundStyle(Brand.muted)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    if !w.records.isEmpty { FlowTags(items: Array(w.records.prefix(6))) }
                    PostBadgesRow(keys: post.extras.badges)
                    if post.copyable && !w.exercises.isEmpty && !post.mine {
                        PrimaryButton(title: tr("Copy this workout"), action: onCopy)
                    }
                    if post.canComment || post.comments > 0 {
                        Button { showComments = true } label: {
                            Text(post.comments > 0 ? tr("Comments · {0}", post.comments) : tr("Add a comment")).font(Typo.label)
                        }
                        .frame(minHeight: 44)
                    }
                }
                .padding(16)
            }
            .background(Brand.page)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
            .sheet(isPresented: $showComments, onDismiss: onChanged) { CommentsSheet(post: post) }
            .onAppear { if startComments { showComments = true } }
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

private let goldInk = Color(red: 0.96, green: 0.72, blue: 0.24)
private let goldFill = Color(red: 0.16, green: 0.14, blue: 0.07)

/// Records as gold tags (kept apart from badges so the two never look alike).
struct FlowTags: View {
    let items: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, r in
                Text("★ " + r).font(Typo.small.weight(.bold)).foregroundStyle(goldInk).lineLimit(1)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(goldFill, in: RoundedRectangle(cornerRadius: 8))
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
                .padding(18)
            }
            .background(Brand.card)
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle(list.isEmpty ? tr("Comments") : list.count == 1 ? tr("1 comment") : tr("{0} comments", list.count))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() }.tint(Brand.link) } }
            .task(id: reload) { if case .ok(let l) = await SocialAPI.comments(post.id) { list = l } }
            .sheet(item: $reporting) { c in ReportSheet { reason in Task { _ = await SocialAPI.reportComment(c.id, reason: reason) } } }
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

/// Copy a posted workout: their exercises, sets and reps; your own weights.
struct CopyWorkoutSheet: View {
    let post: SocialAPI.Post
    var goToWorkout: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Array(post.workout.exercises.prefix(20).enumerated()), id: \.offset) { i, e in
                        let reps = i < post.extras.reps.count && post.extras.reps[i] > 0 ? post.extras.reps[i] : 10
                        HStack { Text(e.name); Spacer(); Text("\(e.sets) × \(reps)").foregroundStyle(Brand.muted) }
                    }
                }
                Section {
                    Text(tr("Their weights stay theirs. Your coach picks a starting weight for you from your own history; lift by your own capacity."))
                        .font(Typo.small).foregroundStyle(Brand.blueInk)
                    if saved { Text(tr("Saved to My routines (Programs tab).")).font(Typo.small).foregroundStyle(Brand.up) }
                    if let error { Text(error).font(Typo.small).foregroundStyle(Brand.down) }
                }
                Section {
                    Button(tr("Start now")) {
                        if let e = model.copyWorkout(post, start: true) { error = e } else { dismiss(); goToWorkout() }
                    }
                    if !saved {
                        Button(tr("Save as routine")) { if let e = model.copyWorkout(post, start: false) { error = e } else { saved = true } }
                    }
                }
            }
            .navigationTitle(tr("Copy \"{0}\"", post.workout.title.isEmpty ? tr("workout") : post.workout.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Search and suggestions

private struct SearchSheet: View {
    var openUser: (String) -> Void
    var openPrograms: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var kind = 0 // 0 people, 1 routines, 2 programs
    @State private var people: [SocialAPI.Person] = []
    @State private var routines: [SocialAPI.FoundRoutine] = []
    @State private var suggested: [SocialAPI.Person] = []
    @State private var following: [String: Bool] = [:]
    @State private var loading = false
    @State private var openRoutine: String?

    private var q: String {
        var t = query.trimmingCharacters(in: .whitespaces)
        while t.hasPrefix("@") { t.removeFirst() }
        return String(t.prefix(40))
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("", selection: $kind) {
                    Text(tr("People")).tag(0)
                    Text(tr("Routines")).tag(1)
                    Text(tr("Programs")).tag(2)
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
                if loading { ProgressView().frame(maxWidth: .infinity) }
                switch kind {
                case 0:
                    if q.count >= 2 {
                        if !loading && people.isEmpty { Text(tr("No one found.")).foregroundStyle(Brand.muted) }
                        ForEach(people) { p in personRow(p, detail: p.level.map { tr("Level {0}", $0) } ?? "", isFollowing: following[p.username] ?? p.isFollowing) }
                    } else {
                        Section(tr("People you may know")) {
                            if suggested.isEmpty { Text(tr("Suggestions appear as more people join and post.")).foregroundStyle(Brand.muted) }
                            ForEach(suggested) { p in personRow(p, detail: reasonText(p), isFollowing: following[p.username] ?? false) }
                        }
                    }
                case 1:
                    if q.count < 2 {
                        Text(tr("Type a routine name, like \"push\" or \"legs\".")).foregroundStyle(Brand.muted)
                    } else if !loading && routines.isEmpty {
                        Text(tr("No shared routines found.")).foregroundStyle(Brand.muted)
                    }
                    ForEach(routines) { r in
                        Button { openRoutine = r.code } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                                Text(tr("{0} exercises · by @{1}", r.exercises, r.by)).font(Typo.small).foregroundStyle(Brand.muted)
                            }
                        }
                    }
                default:
                    ForEach(ProgramCatalog.all.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }, id: \.id) { prog in
                        Button(action: openPrograms) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(prog.name).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                                Text(tr("Open in Programs")).font(Typo.small).foregroundStyle(Brand.link)
                            }
                        }
                    }
                }
                Text(tr("Private profiles and people you've blocked never show up in search or suggestions."))
                    .font(Typo.small).foregroundStyle(Brand.muted).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("Search people and routines"))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle(tr("Search"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
            .task { if case .ok(let list) = await SocialAPI.suggestions() { suggested = list } }
            .task(id: "\(q)|\(kind)") { await search() }
            .sheet(item: Binding(get: { openRoutine.map(CodeRef.init) }, set: { openRoutine = $0?.id })) { c in SharedRoutineSheet(code: c.id) }
        }
    }

    private func search() async {
        people = []; routines = []
        guard q.count >= 2, kind != 2 else { return }
        try? await Task.sleep(nanoseconds: 350_000_000) // wait for typing to pause
        if Task.isCancelled { return }
        loading = true
        if kind == 0 { if case .ok(let list) = await SocialAPI.searchPeople(q) { people = list } }
        else { if case .ok(let list) = await SocialAPI.searchRoutines(q) { routines = list } }
        loading = false
    }

    @ViewBuilder
    private func personRow(_ p: SocialAPI.Person, detail: String, isFollowing: Bool) -> some View {
        HStack(spacing: 10) {
            Button { openUser(p.username) } label: {
                HStack(spacing: 10) {
                    Avatar(name: p.displayName, username: p.username)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.displayName).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                        Text(["@\(p.username)", detail].filter { !$0.isEmpty }.joined(separator: " · ")).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button(isFollowing ? tr("Following") : tr("Follow")) {
                following[p.username] = !isFollowing
                let on = !isFollowing
                Task { _ = await SocialAPI.follow(p.username, on) }
            }
            .buttonStyle(.bordered)
            .tint(isFollowing ? Brand.muted : Brand.blue)
        }
        .frame(minHeight: 52)
    }
}

// MARK: - Boards

private struct BoardsSection: View {
    var openUser: (String) -> Void
    var openSettings: () -> Void
    @Environment(AppModel.self) private var model
    @State private var improvers = false
    @State private var scope = "everyone"
    @State private var board: SocialAPI.Board?
    @State private var error: String?

    var body: some View {
        List {
            Picker("", selection: $improvers) {
                Text(tr("Most consistent")).tag(false)
                Text(tr("Biggest improvers")).tag(true)
            }
            .pickerStyle(.segmented).listRowSeparator(.hidden)
            Picker(tr("Who"), selection: $scope) {
                Text(tr("Everyone")).tag("everyone")
                Text(tr("Following")).tag("following")
                Text(tr("My gym")).tag("gym")
                Text(tr("My level")).tag("level")
            }
            .pickerStyle(.segmented).listRowSeparator(.hidden)
            if board?.onBoards == false {
                HStack {
                    Text(model.socialProfile?.isPublic == true
                         ? tr("You're not on the boards. Turn on \"Show me on boards\" in your profile to join.")
                         : tr("Make a public profile and turn on \"Show me on boards\" to join."))
                        .font(Typo.small).foregroundStyle(Brand.blueInk)
                    Spacer()
                    Button(tr("Settings"), action: openSettings).buttonStyle(.borderedProminent)
                }
                .listRowBackground(Brand.blueSoft)
            }
            if scope == "gym" && model.socialProfile?.gym == nil {
                Text(tr("Add your gym in your profile to see people who train there.")).font(Typo.small).foregroundStyle(Brand.muted)
            }
            // Your place, and what it takes to pass the next person.
            if let b = board, let rank = b.youRank {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("You're #{0}", rank)).font(Typo.title).foregroundStyle(Brand.blueInk)
                        Text(passText(b)).font(Typo.body).foregroundStyle(Brand.blueInk)
                    }
                    Spacer()
                    Text(value(b.youValue ?? 0)).font(Typo.headline).foregroundStyle(Brand.blueInk)
                }
                .padding(.vertical, 6)
                .listRowBackground(Brand.blueSoft)
            }
            Section(improvers ? tr("Stronger in 30 days") : tr("Weeks in a row on goal")) {
                if let error { Text(error).foregroundStyle(Brand.muted) }
                else if let b = board {
                    if b.entries.isEmpty {
                        Text(tr("No one here yet. You could be the first.")).foregroundStyle(Brand.muted)
                        if !b.onBoards { Button(tr("Show me on the boards"), action: openSettings).buttonStyle(.bordered) }
                    }
                    let podium = b.entries.count >= 3
                    if podium { podiumView(Array(b.entries.prefix(3))) }
                    ForEach(podium ? Array(b.entries.dropFirst(3)) : b.entries) { e in
                        row(rank: e.rank, name: e.displayName, detail: improvers ? "" : tr("Goal {0}×/week", e.goal), value: value(e.value), mine: e.mine,
                            weeks: improvers ? nil : Int(e.value)) {
                            openUser(e.username)
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            if !improvers {
                Text(tr("Weeks in a row hitting your own weekly goal. Miss a week and it starts again, so anyone can climb. Only people who opt in are shown."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            if improvers {
                Text(tr("Ranks the % gain in estimated strength over 30 days, against your own start. A beginner adding 20% beats a strong lifter adding 2%. Impossible jumps are left out."))
                    .font(Typo.small).foregroundStyle(Brand.blueInk).listRowBackground(Brand.blueSoft)
            }
        }
        .listStyle(.insetGrouped)
        .task(id: "\(improvers)-\(scope)-\(model.socialProfile?.onBoards == true)") {
            error = nil
            switch await SocialAPI.board(improvers: improvers, scope: scope) {
            case .ok(let b): board = b
            case .failed(let m, _): error = m
            }
        }
    }

    private func value(_ v: Double) -> String {
        if improvers {
            let r = (v * 10).rounded() / 10
            return "+" + (r == r.rounded() ? String(Int(r)) : String(r)) + "%"
        }
        return tr("{0} wk", Int(v))
    }

    /// "1 more week on goal to pass #13" / "+2.5% more to pass #13" / "You're on top. Keep it going."
    private func passText(_ b: SocialAPI.Board) -> String {
        guard let next = b.nextValue, let rank = b.nextRank else { return tr("You're on top. Keep it going.") }
        let you = b.youValue ?? 0
        if improvers {
            let gap = ((next - you + 0.1) * 10).rounded() / 10
            return tr("+{0}% more to pass #{1}", gap == gap.rounded() ? String(Int(gap)) : String(gap), rank)
        }
        let weeks = Int(next - you) + 1
        return weeks == 1 ? tr("1 more week on goal to pass #{0}", rank) : tr("{0} more weeks on goal to pass #{1}", weeks, rank)
    }

    /// The top 3: second, first, third, on steps of different heights.
    private func podiumView(_ top: [SocialAPI.BoardEntry]) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach([(1, CGFloat(72)), (0, CGFloat(96)), (2, CGFloat(56))], id: \.0) { i, h in
                let e = top[i]
                Button { openUser(e.username) } label: {
                    VStack(spacing: 4) {
                        Avatar(name: e.displayName, size: i == 0 ? 52 : 42, username: e.username)
                        Text(e.mine ? tr("You") : e.displayName).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(1)
                        Text(value(e.value)).font(Typo.small).foregroundStyle(Brand.muted)
                        Text("\(e.rank)").font(Typo.title).foregroundStyle(i == 0 ? Color.white : Brand.blueInk)
                            .frame(maxWidth: .infinity, minHeight: h)
                            .background(i == 0 ? Brand.blue : Brand.blueSoft, in: UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12))
                    }
                }
                .buttonStyle(.plain)
                .disabled(e.mine)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func row(rank: Int, name: String, detail: String, value: String, mine: Bool, weeks: Int? = nil, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Text("\(rank)").font(.system(size: 15, weight: .heavy)).foregroundStyle(Brand.muted).frame(width: 28)
                Avatar(name: name, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                    if !detail.isEmpty { Text(detail).font(Typo.small).foregroundStyle(Brand.muted) }
                    // Weeks on goal as dots (up to 8), easier to compare than a bare number.
                    if let weeks, weeks > 0 {
                        HStack(spacing: 3) {
                            ForEach(0..<min(weeks, 8), id: \.self) { _ in Circle().fill(Brand.up).frame(width: 7, height: 7) }
                            if weeks > 8 { Text("+\(weeks - 8)").font(Typo.caps).foregroundStyle(Brand.muted) }
                        }
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    }
                }
                Spacer()
                Text(value).font(Typo.bodyBold).foregroundStyle(Brand.link)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(mine)
        .listRowBackground(mine ? Brand.blueSoft : Brand.card)
    }
}

// MARK: - Monthly challenges

private func challengeTitle(_ kind: String, _ target: Int) -> String {
    switch kind {
    case "workouts": return tr("{0} workouts this month", target)
    case "sets": return tr("{0} sets this month", target)
    default: return tr("Set {0} records this month", target)
    }
}
private func challengeBlurb(_ kind: String, _ target: Int) -> String {
    switch kind {
    case "workouts": return tr("Any workout counts. Finish {0} to earn this month's badge.", target)
    case "sets": return tr("Every completed set counts, across all your workouts.")
    default: return tr("Any new personal record counts: heavier, more reps, or a higher estimated max.")
    }
}
private func badgeLabel(_ id: String) -> String {
    let parts = id.split(separator: "-")
    guard parts.count >= 2, let m = Int(parts[1]), (1...12).contains(m) else { return "?" }
    return DateFormatter().shortMonthSymbols[m - 1].uppercased()
}

private struct ChallengesSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let local = model.monthProgress()
        ScrollView {
            VStack(spacing: 12) {
                FirstWeekCard()
                OwnChallengesBlock()
                if let d = model.communityChallenges {
                    if let c = d.list.first(where: { $0.kind == "workouts" }) {
                        let progress = c.joined ? (local[c.kind] ?? c.progress) : 0
                        let daysLeft = max(0, (c.endsAt - Int64(Date().timeIntervalSince1970 * 1000)) / 86_400_000)
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(tr("THIS MONTH'S CHALLENGE")).font(Typo.small.weight(.bold)).foregroundStyle(Color(hex: 0xC3D4FF))
                                Spacer()
                                Text(tr("{0} days left", Int(daysLeft))).font(Typo.small).foregroundStyle(Color(hex: 0xC3D4FF))
                            }
                            Text(challengeTitle(c.kind, c.target)).font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                            Text(challengeBlurb(c.kind, c.target)).font(Typo.small).foregroundStyle(Color(hex: 0xE0E7FF))
                            HStack {
                                Text(c.joined ? tr("{0} of {1} done", min(progress, c.target), c.target) : tr("Not joined yet")).font(Typo.bodyBold)
                                Spacer()
                                Text(tr("{0} joined", c.members)).font(Typo.bodyBold)
                            }
                            .foregroundStyle(.white)
                            if c.joined {
                                HStack(spacing: 4) {
                                    ForEach(0..<c.target, id: \.self) { i in
                                        RoundedRectangle(cornerRadius: 6).fill(i < progress ? Color(hex: 0x8AB4FF) : Color(hex: 0x2E3D66)).frame(height: 26)
                                    }
                                }
                                .accessibilityElement().accessibilityLabel(tr("{0} of {1} done", min(progress, c.target), c.target))
                            }
                            if c.following > 0 {
                                Text(c.following == 1 ? tr("1 person you follow is in it.") : tr("{0} people you follow are in it.", c.following))
                                    .font(Typo.small).foregroundStyle(Color(hex: 0xE0E7FF))
                            }
                            if c.joined {
                                Button(tr("Leave")) { Task { await model.joinChallenge(c.id, false) } }.foregroundStyle(Color(hex: 0xC3D4FF))
                            } else {
                                Button(tr("Join")) { Task { await model.joinChallenge(c.id, true) } }.buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(16)
                        .background(Color(hex: 0x1E3A8A), in: RoundedRectangle(cornerRadius: 16))
                    }
                    Card {
                        Text(tr("Also this month")).font(Typo.bodyBold)
                        ForEach(d.list.filter { $0.kind != "workouts" }) { c in
                            let progress = c.joined ? (local[c.kind] ?? c.progress) : 0
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(challengeTitle(c.kind, c.target)).font(Typo.bodyBold)
                                    Text(c.joined ? tr("{0} of {1} · {2} joined", min(progress, c.target), c.target, c.members) : tr("{0} joined", c.members))
                                        .font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                Spacer()
                                if c.joined {
                                    Button(tr("Leave")) { Task { await model.joinChallenge(c.id, false) } }.buttonStyle(.bordered)
                                } else {
                                    Button(tr("Join")) { Task { await model.joinChallenge(c.id, true) } }.buttonStyle(.borderedProminent)
                                }
                            }
                            .frame(minHeight: 52)
                        }
                    }
                    Card {
                        Text(tr("Your badges")).font(Typo.bodyBold)
                        if d.badges.isEmpty {
                            Text(tr("Finish a challenge to earn its badge.")).font(Typo.small).foregroundStyle(Brand.muted)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(d.badges, id: \.self) { id in
                                        Text(badgeLabel(id)).font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                                            .frame(width: 52, height: 52).background(Color(hex: 0x1E3A8A), in: RoundedRectangle(cornerRadius: 14))
                                    }
                                }
                            }
                        }
                    }
                    Text(tr("Joining shares only your count for this month (workouts, sets or records), never your workouts."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                } else {
                    ProgressView().padding(24)
                }
            }
            .padding(16)
        }
        .task { await model.loadChallenges() }
    }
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
        if asPage { page } else { NavigationStack { page } }
    }

    private var page: some View {
            Form {
                if asPage || model.socialProfile?.isPublic == true {
                    Section { PhotoEditor() }.listRowBackground(Color.clear)
                }
                Section {
                    HStack(spacing: 2) {
                        Text("@").foregroundStyle(Brand.muted)
                        TextField(tr("Username"), text: $username)
                            .disabled(model.socialProfile?.official == true)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onChange(of: username) { _, v in
                                let clean = String(v.lowercased().filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "." }.prefix(20))
                                if clean != v { username = clean }
                            }
                    }
                    TextField(tr("Display name"), text: $name)
                        .onChange(of: name) { _, v in if v.count > 40 { name = String(v.prefix(40)) } }
                    VStack(alignment: .leading, spacing: 2) {
                        TextField(tr("Gym (optional)"), text: $gym)
                            .onChange(of: gym) { _, v in if v.count > 40 { gym = String(v.prefix(40)) } }
                        Text(tr("Just a name you type. Ironcue never uses your location.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                Section(tr("Who can find you")) {
                    toggle(tr("Public profile"), tr("Anyone on Ironcue can see your profile and the workouts you post."), $isPublic, enabled: true)
                    toggle(tr("Show up in search and suggestions"), tr("People can find you by name, program or gym."), $discoverable, enabled: isPublic)
                    toggle(tr("Show me on boards"), tr("Most consistent and Biggest improvers. Shares your streak and 30-day change only."), $onBoards, enabled: isPublic)
                    toggle(tr("Show my program"), tr("Lets people see and start the program you follow."), $showProgram, enabled: isPublic)
                    toggle(tr("Let people copy my workouts"), tr("Shows Copy workout on your posts. Off: people see your posts but can't copy them."), $allowCopy, enabled: isPublic)
                }
                if model.socialProfile?.isPublic == true { DuelSettingSection() }
                if model.socialProfile == nil {
                    Section {
                        Toggle(isOn: $agreed) {
                            Text(tr("I agree to the community rules: no offensive, hateful, sexual or dangerous content, no harassment, no ads or links. Breaking them gets posts removed or accounts banned."))
                                .font(Typo.small)
                        }
                    }
                }
                if let error { Text(error).foregroundStyle(Brand.down).font(Typo.small) }
                if !model.blockedUsers.isEmpty {
                    Section(tr("Blocked")) {
                        ForEach(model.blockedUsers, id: \.self) { u in
                            HStack {
                                Text("@\(u)")
                                Spacer()
                                Button(tr("Unblock")) { Task { _ = await SocialAPI.block(u, false); await model.loadSocial() } }
                            }
                        }
                    }
                }
                if model.socialProfile != nil {
                    Section { Button(tr("Delete my profile and posts"), role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(asPage ? tr("Profile") : tr("Your public profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !asPage { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) { Task { await save() } }.disabled(busy || !loaded || name.trimmingCharacters(in: .whitespaces).isEmpty || !(agreed || model.socialProfile != nil))
                }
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

    @ViewBuilder
    private func toggle(_ title: String, _ sub: String, _ on: Binding<Bool>, enabled: Bool) -> some View {
        Toggle(isOn: Binding(get: { on.wrappedValue && enabled }, set: { on.wrappedValue = $0 })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
        .disabled(!enabled)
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

struct UserPageView: View {
    let username: String
    var openPrograms: () -> Void = {}
    var goToWorkout: () -> Void = {}
    /// Embedded = your own profile as the You tab: no sheet chrome (the tab has its own bar).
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
    @State private var duelWith = false
    @State private var comparing = false

    var body: some View {
        if embedded { core } else {
            NavigationStack {
                core
                    .navigationTitle("@\(username)")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } }
                        if page?.mine == false {
                            ToolbarItem(placement: .primaryAction) { Button(tr("Report")) { reporting = true } }
                        }
                    }
            }
        }
    }

    private var core: some View {
            List {
                if let p = page {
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
                        .listRowSeparator(.hidden)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        if p.mine { LifterCard(p: p, program: programName(p.programId)) } else { HStack(spacing: 14) {
                            Avatar(name: p.displayName, size: 64, username: p.username)
                            VStack(alignment: .leading, spacing: 2) {
                                NameLine(name: p.displayName, official: p.official, font: Typo.title)
                                let sub = [p.level.map { tr("Level {0}", $0) }, programName(p.programId)].compactMap { $0 }.joined(separator: " · ")
                                if !sub.isEmpty { Text(sub).foregroundStyle(Brand.muted) }
                                if let g = p.gym { Text(tr("Trains at {0}", g)).font(Typo.small).foregroundStyle(Brand.muted) }
                                if let n = p.founder { FounderBadge(number: n) }
                            }
                        } }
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
                            HStack {
                                if p.isFollowing {
                                    Button(tr("Following")) { Task { _ = await SocialAPI.follow(username, false); reload += 1 } }.buttonStyle(.bordered)
                                } else {
                                    Button(tr("Follow")) { Task { _ = await SocialAPI.follow(username, true); reload += 1 } }.buttonStyle(.borderedProminent)
                                }
                                if programName(p.programId) != nil {
                                    Button(tr("See program"), action: openPrograms).buttonStyle(.bordered)
                                }
                            }
                            HStack {
                                Button(tr("Duel")) { duelWith = true }.buttonStyle(.bordered)
                                Button(tr("Compare")) { comparing = true }.buttonStyle(.bordered)
                            }
                            .sheet(isPresented: $duelWith) { StartDuelSheet(username: username, displayName: p.displayName) }
                            .sheet(isPresented: $comparing) { CompareSheet(username: username) }
                        }
                    }
                    .padding(.vertical, 4)
                    if !p.mine, !p.topLifts.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr("TOP LIFTS")).font(Typo.caps).foregroundStyle(Brand.muted)
                            HStack(spacing: 8) {
                                ForEach(p.topLifts, id: \.self) { l in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tr(l.name).uppercased()).font(Typo.caps).foregroundStyle(Color(red: 0.96, green: 0.72, blue: 0.24)).lineLimit(1)
                                        Text(Units.w(l.kg)).font(Typo.number(20)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                                        Text("× \(l.reps)").font(Typo.small).foregroundStyle(Brand.muted)
                                    }
                                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(red: 0.16, green: 0.14, blue: 0.07), in: RoundedRectangle(cornerRadius: 14))
                                }
                            }
                        }
                    }
                    if let pinnedPost = p.pinned {
                        StoryPostRow(post: pinnedPost, onUser: {}, onChanged: { reload += 1 }, onCopy: { copying = pinnedPost },
                                     onOpen: { opened = pinnedPost }, onPin: pinAction(p, pinnedPost), pinned: true, avg30: average30(p))
                    }
                    Segments(options: [(true, tr("Grid")), (false, tr("List"))], selected: grid) { grid = $0 }.listRowSeparator(.hidden)
                    if grid {
                        // Profile grid (approved Dec 14): one tile per workout; tap to open it.
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(p.posts.filter { $0.id != p.pinned?.id && $0.kind == "workout" }) { post in
                                Button { opened = post } label: { PostTile(post: post) }.buttonStyle(.plain)
                            }
                        }
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(p.posts.filter { $0.id != p.pinned?.id }) { post in
                            StoryPostRow(post: post, onUser: {}, onChanged: { reload += 1 }, onCopy: { copying = post },
                                         onOpen: { opened = post }, onPin: pinAction(p, post), avg30: average30(p))
                        }
                    }
                } else {
                    Text(error ?? tr("Loading…")).foregroundStyle(Brand.muted)
                }
            }
            .listStyle(.plain)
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
            .sheet(item: $opened) { p in PostDetailView(post: p, onCopy: { opened = nil; copying = p }, onChanged: { reload += 1 }) }
    }

    /// Your own posts: the average of the last 30 days, drawn behind each workout's chart.
    private func average30(_ p: SocialAPI.UserPage) -> [Double]? {
        guard embedded, p.mine else { return nil }
        let since = Int64((Date().timeIntervalSince1970 - 30 * 86_400) * 1000)
        let mine = p.posts.filter { $0.kind == "workout" && $0.createdAt >= since }
        guard !mine.isEmpty else { return nil }
        var sums = [Double](repeating: 0, count: 6)
        for post in mine { for (i, v) in groupRaw(post).enumerated() { sums[i] += Double(v) } }
        return sums.map { $0 / Double(mine.count) }
    }

    /// You can pin any one of your own posts (a second tap unpins).
    private func pinAction(_ p: SocialAPI.UserPage, _ post: SocialAPI.Post) -> (() -> Void)? {
        guard p.mine else { return nil }
        let target: String? = p.pinned?.id == post.id ? nil : post.id
        return { Task { _ = await SocialAPI.pinPost(target); reload += 1 } }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 1) {
            Text(v).font(.system(size: 17, weight: .bold))
            Text(l).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ReportSheet: View {
    var photo = false
    var onReport: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pick = "offensive"
    @State private var sent = false

    private var reasons: [(String, String)] { (photo ? [("photo", tr("Their photo"))] : []) + [
        ("spam", tr("Spam or advertising")), ("offensive", tr("Offensive or hateful")), ("harassment", tr("Harassment or bullying")),
        ("unsafe", tr("Dangerous advice or content")), ("fake", tr("Looks fake (impossible numbers)")), ("other", tr("Something else")),
    ] }

    var body: some View {
        NavigationStack {
            Form {
                if sent {
                    Text(tr("We'll review it within 24 hours. You can also block this person so you don't see their posts."))
                } else {
                    Picker(tr("Reason"), selection: $pick) {
                        ForEach(reasons, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .pickerStyle(.inline)
                }
            }
            .navigationTitle(sent ? tr("Thanks for reporting") : tr("Report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if sent {
                    ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } }
                } else {
                    ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button(tr("Send report")) { sent = true; onReport(pick) } }
                }
            }
        }
        .presentationDetents([.medium])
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
        return s
    }
    @State private var showBadges = true
    @State private var audience = "everyone"
    @State private var commentsMode = "followers"
    private var badgeCount: Int { ((summary["badges"] as? [Any]) ?? []).count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if postedId != nil || undone {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(undone ? tr("Post removed.") : tr("Your workout is on your profile.")).font(Typo.bodyBold)
                                .foregroundStyle(undone ? Brand.ink : Brand.blueInk)
                            if !undone {
                                HStack {
                                    Button(tr("View on profile")) { viewProfile = true }.buttonStyle(.borderedProminent)
                                    if undoLeft > 0 {
                                        Button(tr("Undo ({0})", undoLeft)) {
                                            guard let id = postedId else { return }
                                            Task { _ = await SocialAPI.deletePost(id); undone = true; postedId = nil }
                                        }
                                        .buttonStyle(.bordered)
                                    }
                                }
                            }
                            Button(tr("Done")) { dismiss() }
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(undone ? Brand.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 16))
                    } else {
                        Text(tr("Preview")).font(Typo.label).foregroundStyle(Brand.muted)
                        if let p = SocialAPI.previewPost(shown, username: model.socialProfile?.username ?? "you",
                                                         displayName: model.socialProfile?.displayName ?? tr("You"),
                                                         caption: caption.trimmingCharacters(in: .whitespacesAndNewlines)) {
                            StoryPostRow(post: p, onUser: {}, onChanged: {}, onCopy: {}, preview: true)
                                .padding(14)
                                .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
                        }
                        VStack(alignment: .trailing, spacing: 4) {
                            TextField(tr("Caption (optional)"), text: $caption, axis: .vertical)
                                .lineLimit(2...4)
                                .padding(12)
                                .background(Brand.card, in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.line))
                                .onChange(of: caption) { _, v in if v.count > 140 { caption = String(v.prefix(140)) } }
                            Text("\(caption.count)/140").font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        Card {
                            Text(tr("Show on the post")).font(Typo.bodyBold)
                            Toggle(tr("Exercises and best sets"), isOn: $showExercises)
                            if hasRecords { Toggle(tr("Records"), isOn: $showRecords) }
                            if hasMuscles { Toggle(tr("Muscle chart"), isOn: $showMuscles) }
                            if badgeCount > 0 { Toggle(tr("Badges ({0} earned in this workout)", badgeCount), isOn: $showBadges) }
                        }
                        Text(tr("Who can see this")).font(Typo.label).foregroundStyle(Brand.muted)
                        Picker(tr("Who can see this"), selection: $audience) {
                            Text(tr("Everyone")).tag("everyone"); Text(tr("Followers")).tag("followers"); Text(tr("Close friends")).tag("close")
                        }
                        .pickerStyle(.segmented)
                        Text(tr("Who can comment")).font(Typo.label).foregroundStyle(Brand.muted)
                        Picker(tr("Who can comment"), selection: $commentsMode) {
                            Text(tr("Everyone")).tag("everyone"); Text(tr("Followers")).tag("followers")
                            Text(tr("Close friends")).tag("close"); Text(tr("Off")).tag("off")
                        }
                        .pickerStyle(.segmented)
                        Label(audience == "followers" ? tr("Only your followers see this. No body or health data.")
                              : audience == "close" ? tr("Only your close friends see this. No body or health data.")
                              : tr("Public · anyone on Ironcue can see this. No body or health data."), systemImage: "globe")
                            .font(Typo.small).foregroundStyle(Brand.muted)
                        if let error { Text(error).font(Typo.small).foregroundStyle(Brand.down) }
                    }
                }
                .padding(16)
            }
            .background(Brand.page)
            .safeAreaInset(edge: .bottom) {
                if postedId == nil && !undone {
                    VStack(spacing: 8) {
                        Button {
                            busy = true; error = nil
                            Task {
                                let r = await SocialAPI.createPost(shown, caption: caption.trimmingCharacters(in: .whitespacesAndNewlines), audience: audience, comments: commentsMode)
                                busy = false
                                switch r {
                                case .ok(let id): postedId = id
                                case .failed(let m, _): error = m
                                }
                            }
                        } label: {
                            Text(busy ? tr("Posting…") : tr("Post")).font(Typo.bodyBold).frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy)
                        if let share {
                            ShareCardButton(summary: share)
                        }
                    }
                    .padding(16)
                    .background(.bar)
                }
            }
            .navigationTitle(postedId != nil ? tr("Posted") : tr("Post to the community"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() } } }
            .task(id: postedId) {
                guard postedId != nil else { return }
                undoLeft = 10
                while undoLeft > 0 {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if Task.isCancelled { return }
                    undoLeft -= 1
                }
            }
            .sheet(isPresented: $viewProfile) {
                if let u = model.socialProfile?.username { UserPageView(username: u) }
            }
        }
    }
}

// MARK: - Shared routines

/// A shared-routine link was opened: show it and offer to add it.
struct SharedRoutineSheet: View {
    let code: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var shared: SocialAPI.Shared?
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Text(error)
                } else if saved {
                    Text(tr("Added to My routines (Programs tab). The coach fills in the weights from your history."))
                } else if case .routine(let r) = shared {
                    if let by = r.by { Text(tr("Shared by {0}", by)).font(Typo.small).foregroundStyle(Brand.muted) }
                    ForEach(Array(r.items.enumerated()), id: \.offset) { _, i in
                        Text("\(i.name) · \(i.sets) × \(i.reps)")
                    }
                } else if case .program(_, let days) = shared {
                    Text(tr("An Ironcue program, {0} days a week. Open the Programs tab to start it.", days))
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if case .routine(let r) = shared, !saved, error == nil {
                    ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("Add to my routines")) {
                            if let e = model.importShared(r) { error = e } else { saved = true }
                        }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } }
                }
            }
            .task {
                switch await SocialAPI.open(code) {
                case .ok(let s): shared = s
                case .failed(_, let c): error = c == 0 ? tr("No connection. Try again.") : tr("This link has expired or doesn't exist.")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var title: String {
        switch shared {
        case .routine(let r): return r.name
        case .program(let id, _): return ProgramCatalog.byId(id)?.name ?? tr("Shared routine")
        case nil: return tr("Shared routine")
        }
    }
}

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
        NavigationStack {
            List {
                Text(tr("Their workouts show up in your feed. You can unfollow any time.")).font(Typo.small).foregroundStyle(Brand.muted)
                if loading { ProgressView().frame(maxWidth: .infinity) }
                ForEach(people) { p in
                    Button {
                        if picked.contains(p.username) { picked.remove(p.username) } else { picked.insert(p.username) }
                    } label: {
                        HStack(spacing: 10) {
                            Avatar(name: p.displayName, username: p.username)
                            VStack(alignment: .leading, spacing: 2) {
                                NameLine(name: p.displayName, official: p.official)
                                Text(reasonText(p)).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: picked.contains(p.username) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(picked.contains(p.username) ? Brand.blue : Brand.muted).font(.system(size: 22))
                        }
                        .frame(minHeight: 52)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked.contains(p.username) ? .isSelected : [])
                }
            }
            .listStyle(.plain)
            .navigationTitle(tr("Pick 3 people to follow"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Skip")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.count == 1 ? tr("Follow 1") : tr("Follow {0}", picked.count)) {
                        busy = true
                        Task {
                            for u in picked { _ = await SocialAPI.follow(u, true) }
                            busy = false
                            dismiss()
                        }
                    }
                    .disabled(busy || picked.isEmpty)
                }
            }
            .task {
                UserDefaults.standard.set(true, forKey: "pickToFollowShown")
                if case .ok(let list) = await SocialAPI.suggestions() {
                    people = Array(list.prefix(8))
                    picked = Set(list.prefix(3).map(\.username))
                }
                loading = false
                if people.isEmpty { dismiss() }
            }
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


/// Saved posts (bookmarks): open one to copy its workout into a routine (free routine limit still applies).
struct SavedPostsView: View {
    var goToWorkout: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var posts: [SocialAPI.Post]?
    @State private var copying: SocialAPI.Post?
    @State private var reload = 0
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    Text(tr("Posts you saved. Open one to copy its workout into a routine.")).font(Typo.small).foregroundStyle(Brand.muted)
                    if let posts, posts.isEmpty {
                        EmptyStateCard(title: tr("Nothing saved yet"), message: tr("Tap the bookmark on a post to keep it here."), action: nil, onAction: {})
                    }
                    ForEach(posts ?? []) { p in
                        StoryPostRow(post: p, onUser: {}, onChanged: { reload += 1 }, onCopy: { copying = p })
                    }
                }
                .padding(16)
            }
            .background(Brand.page)
            .navigationTitle(tr("Saved"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() }.tint(Brand.blue) } }
            .task(id: reload) { if case .ok(let l) = await SocialAPI.saved() { posts = l } else if posts == nil { posts = [] } }
            .sheet(item: $copying) { CopyWorkoutSheet(post: $0, goToWorkout: { dismiss(); goToWorkout() }) }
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
    let post: SocialAPI.Post
    var body: some View {
        let w = post.workout
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 2) {
                ForEach(Array(post.extras.muscles.prefix(3).enumerated()), id: \.offset) { i, _ in
                    Capsule().fill(Brand.blue.opacity([1, 0.6, 0.3][i])).frame(height: 6)
                }
            }
            Text(w.title.isEmpty ? tr("Workout") : w.title).font(Typo.label.weight(.bold)).foregroundStyle(Brand.ink).lineLimit(2)
            Spacer(minLength: 0)
            Text(tr("{0} sets", w.sets)).font(Typo.small).foregroundStyle(Brand.muted)
            Text(ShortAgo.text(post.createdAt)).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}


// MARK: - your profile as a page (You tab)

/// Sets per chart axis (chest, back, shoulders, arms, legs, core) in a fixed order.
private func groupRaw(_ post: SocialAPI.Post) -> [Int] {
    let by = Dictionary(post.extras.muscles.map { ($0.key, $0.sets) }, uniquingKeysWith: +)
    let g: ([String]) -> Int = { $0.reduce(0) { $0 + (by[$1] ?? 0) } }
    return [g(["chest"]), g(["back"]), g(["shoulders"]), g(["biceps", "triceps", "arms"]), g(["quads", "hamstrings", "glutes", "calves", "legs"]), g(["core"])]
}

/// This workout's spider chart over a faint outline of your 30-day average, with the top muscles under it.
struct OwnSpider: View {
    let post: SocialAPI.Post
    let avg: [Double]
    var body: some View {
        let raw = groupRaw(post)
        if Radar.worthShowing(raw) {
            let top = max(Double(raw.max() ?? 0), avg.max() ?? 0, 1)
            VStack(spacing: 4) {
                RadarChart(series: [RadarSeries(values: avg.map { min(max($0 / top, 0.04), 1) }, color: Brand.muted.opacity(0.5), dashed: true, filled: false),
                                    RadarSeries(values: raw.map { min(max(Double($0) / top, 0.06), 1) }, color: Brand.blue)], size: 170,
                           description: post.extras.muscles.map { "\(muscleLabel($0.key)) \($0.sets)" }.joined(separator: ", "))
                Text(post.extras.muscles.prefix(3).map { "\(muscleLabel($0.key)) \($0.sets)" }.joined(separator: " · "))
                    .font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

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
                BarbellPicture(name: "face").frame(width: 380, height: 342).position(x: g.size.width - 90, y: 150)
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
                Text(tr("Turn on \"Show my top 3 on my public profile\" in Records to see your lifts here.")).font(Typo.body).foregroundStyle(rose)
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
