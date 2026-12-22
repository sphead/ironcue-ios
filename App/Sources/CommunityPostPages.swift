import SwiftUI
import RepWiseCore

// A post on its own page, copying a workout, finding people, saved posts, a shared routine, reporting, boards and your
// public profile, as approved on Dec 21. Same as Android CommunityPostPages.kt.

private struct CodeRef: Identifiable { let id: String }

/// Someone to follow: name, why they're suggested, and Follow.
private struct FollowLine: View {
    let p: SocialAPI.Person, detail: String, following: Bool
    let open: () -> Void, toggle: () -> Void
    var body: some View {
        PersonLine(p.displayName, detail.isEmpty ? "@\(p.username)" : detail, username: p.username, action: open) { SmallButton(following ? tr("Following") : tr("Follow"), quiet: following, action: toggle) }
    }
}

/// A row for an exercise: its picture, its name, and a line.
private struct ExerciseLine<End: View>: View {
    let name: String, sub: String
    @ViewBuilder let end: () -> End
    init(_ name: String, _ sub: String, @ViewBuilder end: @escaping () -> End = { EmptyView() }) { self.name = name; self.sub = sub; self.end = end }
    var body: some View {
        HStack(spacing: 14) {
            ExerciseThumb(name: tr(name), size: 44)
            VStack(alignment: .leading, spacing: 2) { Text(tr(name)).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(2); Small(sub) }
            Spacer(minLength: 0)
            end()
        }
        .padding(.vertical, 8).frame(minHeight: 60).accessibilityElement(children: .combine)
    }
}

/// One post on its own page: the post, all exercises with Copy, and its comments.
struct PostDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let post: SocialAPI.Post
    var onUser: () -> Void = {}
    var onCopy: () -> Void = {}
    var onChanged: () -> Void = {}
    var startComments = false
    @State private var showComments = false

    var body: some View {
        let w = post.workout
        FullPage(tr("Post")) {
            StoryPostRow(post: post, onUser: onUser, onChanged: { onChanged(); dismiss() }, onCopy: onCopy)
            if !w.exercises.isEmpty {
                RedCard {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("All exercises")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Small(tr("{0} exercises", w.exercises.count) + " · " + tr("{0} min · {1} sets", w.minutes, w.sets))
                        }
                        Spacer(minLength: 0)
                        if post.copyable && !post.mine { SmallButton(tr("Copy this workout"), action: onCopy) }
                    }
                    ForEach(Array(w.exercises.enumerated()), id: \.offset) { _, e in
                        Rectangle().fill(Brand.line).frame(height: 1)
                        ExerciseLine(e.name, e.sets == 1 ? tr("1 set") : tr("{0} sets", e.sets)) {
                            if !e.best.isEmpty { Text(PostUnits.best(e.best, postUnit: w.unit)).font(Typo.bodyBold).foregroundStyle(Brand.ink) }
                        }
                    }
                }
            }
            let extra = [post.extras.live ? nil : tr("Added later"), post.extras.watch ? "✓ " + tr("Tracked with watch") : nil].compactMap { $0 }
            if !extra.isEmpty { Small(extra.joined(separator: " · ")) }
            PostRadarAndLifts(post: post, liftsToo: false)
            PostBadgesRow(keys: post.extras.badges)
            if post.canComment || post.comments > 0 {
                Caption(tr("Comments · {0}", post.comments))
                BigButton(post.comments > 0 ? tr("See the comments") : tr("Add a comment"), quiet: true) { showComments = true }
            }
        }
        .sheet(isPresented: $showComments, onDismiss: onChanged) { CommentsSheet(post: post) }
        .onAppear { if startComments { showComments = true } }
    }
}

/// Copy someone's workout: what's in it, their weights stay theirs, start now or keep it as a routine.
struct CopyWorkoutSheet: View {
    let post: SocialAPI.Post
    var goToWorkout: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        let w = post.workout
        FullPage(tr("Copy \"{0}\"", w.title.isEmpty ? tr("workout") : w.title)) {
            HStack(spacing: 14) {
                Avatar(name: post.displayName, size: 56, username: post.username)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("{0}'s workout", post.displayName)).font(Typo.title).foregroundStyle(Brand.ink)
                    Small(tr("{0} exercises", w.exercises.count) + " · " + tr("{0} sets", w.sets))
                }
                Spacer(minLength: 0)
                BodyThumb(heat: heatOfMuscles(post.extras.muscles.map { ($0.key, $0.sets) }), female: model.bodyFemale).frame(width: 96)
            }
            Rows(Array(w.exercises.prefix(20).enumerated()).map { i, e in
                let reps = i < post.extras.reps.count && post.extras.reps[i] > 0 ? post.extras.reps[i] : 10
                return ExerciseLine(e.name, "\(e.sets) × \(reps)").any()
            })
            NoteBox("sparkles", tr("Their weights stay theirs."), tr("Your coach picks a starting weight for you from your own history; lift by your own capacity."))
            if let error { Small(error, Brand.down) }
        } bottom: {
            BigButton(tr("Start now")) { if let e = model.copyWorkout(post, start: true) { error = e } else { dismiss(); goToWorkout() } }
            BigButton(saved ? tr("Saved to My routines") : tr("Save as routine"), enabled: !saved, quiet: true) { if let e = model.copyWorkout(post, start: false) { error = e } else { saved = true } }
        }
    }
}

/// Find people, shared routines and programs.
struct SearchSheet: View {
    var openUser: (String) -> Void
    var openPrograms: () -> Void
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
        FullPage(tr("Find people")) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Brand.muted)
                TextField(tr("Search people and routines"), text: Binding(get: { query }, set: { query = String($0.filter { !$0.isNewline }.prefix(40)) }))
                    .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
            }
            .box()
            Segments(options: [(0, tr("People")), (1, tr("Routines")), (2, tr("Programs"))], selected: kind) { kind = $0 }
            switch kind {
            case 0: peopleList
            case 1: routineList
            default:
                let list = ProgramCatalog.all.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }
                if !list.isEmpty { Rows(list.map { Line("dumbbell.fill", $0.name, tr("Open in Programs"), action: openPrograms).any() }) }
            }
            Small(tr("Private profiles and people you've blocked never show up in search or suggestions."))
        }
        .task { if case .ok(let list) = await SocialAPI.suggestions() { suggested = list } }
        .task(id: "\(q)|\(kind)") { await search() }
        .sheet(item: Binding(get: { openRoutine.map(CodeRef.init) }, set: { openRoutine = $0?.id })) { c in SharedRoutineSheet(code: c.id) }
    }

    @ViewBuilder private var peopleList: some View {
        if q.count >= 2 {
            if loading && people.isEmpty { Skeleton(cards: 1) }
            if !loading && people.isEmpty { EmptyBox(tr("No one found"), tr("Check the spelling, or try their username.")) }
            if !people.isEmpty { Rows(people.map { p in line(p, p.level.map { tr("Level {0}", $0) } ?? "", following[p.username] ?? p.isFollowing).any() }) }
        } else {
            Caption(tr("People you may know"))
            if suggested.isEmpty { Small(tr("Suggestions appear as more people join and post.")) }
            else { Rows(suggested.map { p in line(p, reasonText(p), following[p.username] ?? false).any() }) }
        }
    }

    @ViewBuilder private var routineList: some View {
        if q.count < 2 { Small(tr("Type a routine name, like \"push\" or \"legs\".")) }
        else if loading { Skeleton(cards: 1) }
        else if routines.isEmpty { EmptyBox(tr("No shared routines found"), tr("Try a shorter word.")) }
        if !routines.isEmpty { Rows(routines.map { r in Line("list.bullet", r.name, tr("{0} exercises · by @{1}", r.exercises, r.by)) { openRoutine = r.code }.any() }) }
    }

    private func line(_ p: SocialAPI.Person, _ detail: String, _ on: Bool) -> some View {
        FollowLine(p: p, detail: detail, following: on, open: { openUser(p.username) }) {
            following[p.username] = !on
            Task { _ = await SocialAPI.follow(p.username, !on) }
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
}

/// Posts you saved, one line each; open one to see it or copy its workout.
struct SavedPostsView: View {
    var goToWorkout: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var posts: [SocialAPI.Post]?
    @State private var failed = false
    @State private var opened: SocialAPI.Post?
    @State private var copying: SocialAPI.Post?
    @State private var reload = 0
    var body: some View {
        FullPage(tr("Saved")) {
            Small(tr("Open one to copy its workout into a routine."))
            if failed { OfflineCard { reload += 1 } } else if posts == nil { Skeleton(cards: 1) }
            if posts?.isEmpty == true { EmptyBox(tr("Nothing saved yet"), tr("Tap the bookmark on a post to keep it here.")) }
            if let list = posts, !list.isEmpty { Rows(list.map { row($0).any() }) }
        }
        .task(id: reload) { if case .ok(let l) = await SocialAPI.saved() { posts = l; failed = false } else { failed = posts == nil } }
        .sheet(item: $opened) { p in
            PostDetailView(post: p, onCopy: { opened = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { copying = p } }, onChanged: { reload += 1 })
        }
        .sheet(item: $copying) { CopyWorkoutSheet(post: $0, goToWorkout: { dismiss(); goToWorkout() }) }
    }

    private func row(_ p: SocialAPI.Post) -> some View {
        let best = p.workout.exercises.first { !$0.best.isEmpty }.map { tr($0.name) + " " + PostUnits.best($0.best, postUnit: p.workout.unit) }
        return PersonLine(p.displayName + ": " + (p.workout.title.isEmpty ? tr("Workout") : p.workout.title), [best, tr("{0} sets", p.workout.sets)].compactMap { $0 }.joined(separator: " · "), username: p.username, action: { opened = p }) {
            Button { Task { _ = await SocialAPI.save(p.id, false); reload += 1 } } label: { Image(systemName: "bookmark.fill").foregroundStyle(Brand.link).frame(width: 44, height: 44) }
                .buttonStyle(.plain).accessibilityLabel(tr("Remove from saved"))
        }
    }
}

/// A routine someone shared: its muscles and exercises, then Add to my routines.
struct SharedRoutineSheet: View {
    let code: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var shared: SocialAPI.Shared?
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        FullPage(tr("Shared routine")) {
            if let error {
                EmptyBox(tr("Can't open this routine"), error)
                LineButton(tr("Close")) { dismiss() }
            } else if case .routine(let r) = shared {
                BodyThumb(heat: heatOf(r.items.compactMap { i in model.exercises.first { $0.name.caseInsensitiveCompare(i.name) == .orderedSame } }), female: model.bodyFemale).frame(width: 150).frame(maxWidth: .infinity)
                MiddleTitle(r.name, [r.by.map { tr("Shared by {0}", $0) }, tr("{0} exercises", r.items.count)].compactMap { $0 }.joined(separator: " · "))
                Rows(r.items.map { ExerciseLine($0.name, "\($0.sets) × \($0.reps)").any() })
                if saved {
                    NoteBox("checkmark", tr("Added to My routines"), tr("The coach fills in the weights from your history."))
                    BigButton(tr("Done")) { dismiss() }
                } else {
                    BigButton(tr("Add to my routines")) { if let e = model.importShared(r) { error = e } else { saved = true } }
                    LineButton(tr("Cancel")) { dismiss() }
                }
            } else if case .program(let id, let days) = shared {
                MiddleTitle(ProgramCatalog.byId(id)?.name ?? tr("Ironcue program"), tr("An Ironcue program, {0} days a week. Open Programs to start it.", days))
                BigButton(tr("Done")) { dismiss() }
            } else { Skeleton() }
        }
        .task {
            switch await SocialAPI.open(code) {
            case .ok(let s): shared = s
            case .failed(_, let c): error = c == 0 ? tr("No connection. Try again.") : tr("This link has expired or doesn't exist.")
            }
        }
    }
}

/// Report a post or a person: pick what's wrong.
struct ReportSheet: View {
    var photo = false
    var onReport: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pick: String?
    @State private var sent = false

    private var reasons: [(String, String)] { (photo ? [("photo", tr("Their photo"))] : []) + [
        ("spam", tr("Spam or advertising")), ("offensive", tr("Offensive or hateful")), ("harassment", tr("Harassment or bullying")),
        ("unsafe", tr("Dangerous advice or content")), ("fake", tr("Looks fake (impossible numbers)")), ("other", tr("Something else")),
    ] }

    var body: some View {
        FullPage(tr("Report")) {
            if sent {
                RingIcon(icon: "checkmark", color: Brand.up).frame(maxWidth: .infinity)
                MiddleTitle(tr("Thanks for reporting"), tr("We'll review it within 24 hours. You can also block this person so you don't see their posts."))
                BigButton(tr("Done")) { dismiss() }
            } else {
                Text(tr("What's wrong?")).font(Typo.title).foregroundStyle(Brand.ink)
                Rows(reasons.map { k, label in
                    Button { pick = k } label: { HStack { Text(label).font(Typo.bodyBold).foregroundStyle(Brand.ink); Spacer(); Tick(on: pick == k) }.frame(minHeight: 54).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityAddTraits(pick == k ? .isSelected : []).any()
                })
                Small(tr("We review it within 24 hours."))
                BigButton(tr("Send report"), enabled: pick != nil) { if let p = pick { sent = true; onReport(p) } }
                LineButton(tr("Cancel")) { dismiss() }
            }
        }
    }
}

// MARK: - Boards

/// Boards: weeks in a row on goal, or who got stronger; the top three on steps, you, and everyone else.
struct BoardsSection: View {
    var openUser: (String) -> Void
    var openSettings: () -> Void
    @Environment(AppModel.self) private var model
    @State private var improvers = false
    @State private var scope = "everyone"
    @State private var board: SocialAPI.Board?
    @State private var error: String?
    @State private var reload = 0

    var body: some View {
        RedPage(tr("Boards")) {
            Segments(options: [(false, tr("Most consistent")), (true, tr("Biggest improvers"))], selected: improvers) { improvers = $0 }
            Chips(options: [("everyone", tr("Everyone")), ("following", tr("Following")), ("gym", tr("My gym")), ("level", tr("My level"))], selected: { $0 == scope }) { scope = $0 }
            if board?.onBoards == false {
                RedCard(hot: true) {
                    Text(model.socialProfile?.isPublic == true ? tr("You're not on the boards. Turn on \"Show me on boards\" in your profile to join.") : tr("Make a public profile and turn on \"Show me on boards\" to join.")).font(Typo.body).foregroundStyle(Brand.ink)
                    BigButton(tr("Settings"), action: openSettings)
                }
            }
            if scope == "gym" && model.socialProfile?.gym == nil { Small(tr("Add your gym in your profile to see people who train there.")) }
            if let error { OfflineCard(message: error) { reload += 1 } }
            else if let b = board { list(b) }
            else { Skeleton() }
            Small(improvers ? tr("Ranks the % gain in estimated strength over 30 days, against your own start. A beginner adding 20% beats a strong lifter adding 2%. Impossible jumps are left out.")
                  : tr("Weeks in a row hitting your own weekly goal. Miss a week and it starts again, so anyone can climb. Only people who opt in are shown."))
        }
        .task(id: "\(improvers)-\(scope)-\(reload)-\(model.socialProfile?.onBoards == true)") {
            error = nil
            switch await SocialAPI.board(improvers: improvers, scope: scope) {
            case .ok(let b): board = b
            case .failed(let m, _): error = m
            }
        }
    }

    @ViewBuilder private func list(_ b: SocialAPI.Board) -> some View {
        if b.entries.isEmpty { EmptyBox(tr("No one here yet"), tr("You could be the first.")) }
        let podium = b.entries.count >= 3
        if podium { steps(Array(b.entries.prefix(3))) }
        // Your place, and what it takes to pass the next person.
        if let rank = b.youRank {
            RedCard(hot: true) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) { Text(tr("You're #{0}", rank)).font(Typo.title).foregroundStyle(Brand.ink); Small(passText(b)) }
                    Spacer()
                    Text(value(b.youValue ?? 0)).font(Typo.number(30)).foregroundStyle(Brand.link)
                }
            }
        }
        let rest = podium ? Array(b.entries.dropFirst(3)) : b.entries
        if !rest.isEmpty { Rows(rest.map { row($0).any() }) }
    }

    private func row(_ e: SocialAPI.BoardEntry) -> some View {
        Button { openUser(e.username) } label: {
            HStack(spacing: 12) {
                Text("\(e.rank)").font(Typo.number(28)).foregroundStyle(e.mine ? Brand.link : Brand.ink).frame(minWidth: 30, alignment: .leading)
                Avatar(name: e.displayName, size: 38, username: e.username)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.mine ? tr("You") : e.displayName).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                    if !improvers { Small(tr("Goal {0}×/week", e.goal)) }
                }
                Spacer(minLength: 0)
                Text(value(e.value)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
            }
            .frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain).allowsHitTesting(!e.mine)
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
    private func steps(_ top: [SocialAPI.BoardEntry]) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach([(1, CGFloat(96)), (0, CGFloat(132)), (2, CGFloat(74))], id: \.0) { i, h in
                let e = top[i]
                Button { openUser(e.username) } label: {
                    VStack(spacing: 4) {
                        Avatar(name: e.displayName, size: i == 0 ? 58 : 48, username: e.username)
                        Text(e.mine ? tr("You") : e.displayName).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(1)
                        VStack(spacing: 0) { Text("\(e.rank)").font(Typo.number(40)); Text(value(e.value)).font(Typo.small) }
                            .foregroundStyle(i == 0 ? Color.white : Brand.blueInk)
                            .frame(maxWidth: .infinity, minHeight: h)
                            .background(i == 0 ? Brand.blue : Brand.blueSoft, in: UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18))
                    }
                }
                .buttonStyle(.plain).allowsHitTesting(!e.mine).frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - The feed

/// The feed under Community's top part: people you follow, or everyone.
struct FeedSection: View {
    var openUser: (String) -> Void
    var setUp: () -> Void
    var openSearch: () -> Void
    var goToWorkout: () -> Void
    /// Community's top part above the feed.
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
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if let header { header }
                StoriesRow(posts: posts)
                Segments(options: [(false, tr("Following")), (true, tr("For you"))], selected: forYou) { forYou = $0 }
                if model.socialProfile?.official == true { OfficialToolsCard(onPosted: { reload += 1 }) }
                if model.socialProfile?.isPublic != true {
                    RedCard(hot: true) {
                        Text(tr("Share your workouts with the community")).font(Typo.headline).foregroundStyle(Brand.ink)
                        Small(tr("Pick a username to post workouts and follow people. Your profile stays off until you turn it on, and you choose every post."))
                        BigButton(tr("Set up my profile"), action: setUp)
                    }
                }
                if !suggested.isEmpty { people }
                if loading && posts.isEmpty { Skeleton() }
                if let error { OfflineCard(message: error) { reload += 1 } }
                if !loading && error == nil && posts.isEmpty {
                    if forYou {
                        EmptyBox(tr("No posts yet"), tr("Be the first: finish a workout and tap Post. You choose every post."))
                        BigButton(tr("Start a workout"), action: goToWorkout)
                    } else {
                        EmptyBox(tr("Nothing from people you follow yet"), tr("Follow a few people to see their workouts here, or look at For you."))
                        BigButton(tr("Find people"), action: openSearch)
                    }
                }
                ForEach(posts) { p in StoryPostRow(post: p, onUser: { openUser(p.username) }, onChanged: { reload += 1 }, onCopy: { copying = p }, onOpen: { opened = p }) }
            }
            .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 28)
        }
        .task(id: "\(forYou)-\(reload)") { await load() }
        .task(id: reload) { if case .ok(let list) = await SocialAPI.suggestions() { suggested = Array(list.prefix(3)) } }
        .refreshable { reload += 1 }
        .sheet(item: $copying) { p in CopyWorkoutSheet(post: p, goToWorkout: goToWorkout) }
        .sheet(item: $opened) { p in
            PostDetailView(post: p, onUser: { opened = nil; after { openUser(p.username) } }, onCopy: { opened = nil; after { copying = p } }, onChanged: { reload += 1 })
        }
    }

    /// Once the sheet that's up is gone (two can't be up at once).
    private func after(_ go: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: go) }

    private var people: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Caption(tr("Suggested for you")); Button(tr("See all"), action: openSearch).font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).fixedSize() }
            Rows(suggested.map { p in
                FollowLine(p: p, detail: reasonText(p), following: false, open: { openUser(p.username) }) {
                    suggested.removeAll { $0.username == p.username }
                    Task { _ = await SocialAPI.follow(p.username, true) }
                }.any()
            })
        }
    }

    private func load() async {
        loading = true; error = nil
        switch await SocialAPI.feed(discover: forYou) {
        case .ok(let list): posts = list; if !forYou { TipCache.save(list) }
        case .failed(let m, _): posts = []; error = m
        }
        loading = false
    }
}
