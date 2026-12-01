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
                Text(gained.map { tr("+{0} XP", $0) } ?? tr("{0} XP", level.total)).font(Typo.label).foregroundStyle(Brand.blue)
            }
            ProgressView(value: level.fraction).tint(Brand.blue)
            Text(tr("{0} XP to level {1}", level.needed - level.into, level.level + 1)).font(Typo.small).foregroundStyle(Brand.muted)
        }
    }
}

private func postDate(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .abbreviated, time: .omitted)
}

// MARK: - Community feed

/// The public feed: Following and Discover, opt-in profile, report and block.
struct CommunityView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var discover = false
    @State private var posts: [SocialAPI.Post] = []
    @State private var loading = false
    @State private var error: String?
    @State private var editProfile = false
    @State private var openUser: String?
    @State private var reload = 0

    var body: some View {
        NavigationStack {
            List {
                if model.account == nil {
                    Text(tr("Sign in (Account) to see the community and share your workouts.")).foregroundStyle(Brand.muted)
                } else {
                    Picker("", selection: $discover) {
                        Text(tr("Following")).tag(false)
                        Text(tr("Discover")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                    if model.socialProfile?.isPublic != true {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("Share your workouts with the community")).font(Typo.bodyBold).foregroundStyle(Brand.blueInk)
                            Text(tr("Pick a username to post workouts and follow people. Your profile stays off until you turn it on, and you choose every post."))
                                .font(Typo.small).foregroundStyle(Brand.blueInk)
                            Button(tr("Set up my profile")) { editProfile = true }.buttonStyle(.borderedProminent)
                        }
                        .listRowBackground(Brand.blueSoft)
                    }
                    if loading { ProgressView().frame(maxWidth: .infinity) }
                    if let error { Text(error).foregroundStyle(Brand.muted) }
                    if !loading && error == nil && posts.isEmpty {
                        Text(discover ? tr("No posts yet. Be the first: finish a workout and tap Post.")
                             : tr("Follow people from Discover to see their workouts here."))
                            .foregroundStyle(Brand.muted)
                    }
                    ForEach(posts) { p in
                        PostRow(post: p, onUser: { openUser = p.username }, onChanged: { reload += 1 }, onLike: {
                            guard let i = posts.firstIndex(where: { $0.id == p.id }) else { return }
                            posts[i].liked.toggle()
                            posts[i].likes += posts[i].liked ? 1 : -1
                            let on = posts[i].liked
                            Task { _ = await SocialAPI.like(p.id, on) }
                        })
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle(tr("Community"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } }
                if model.account != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button(model.socialProfile?.isPublic == true ? "@\(model.socialProfile!.username)" : tr("Your profile")) { editProfile = true }
                    }
                }
            }
            .task { await model.loadSocial() }
            .task(id: "\(discover)-\(reload)-\(model.account != nil)") { await load() }
            .refreshable { await load() }
            .sheet(isPresented: $editProfile, onDismiss: { reload += 1 }) { ProfileEditor() }
            .sheet(item: Binding(get: { openUser.map(UserRef.init) }, set: { openUser = $0?.id }), onDismiss: { reload += 1 }) { u in
                UserPageView(username: u.id)
            }
        }
    }

    private func load() async {
        guard model.account != nil else { return }
        loading = true; error = nil
        switch await SocialAPI.feed(discover: discover) {
        case .ok(let list): posts = list
        case .failed(let m, _): posts = []; error = m
        }
        loading = false
    }
}

private struct UserRef: Identifiable { let id: String }

struct PostRow: View {
    @Environment(AppModel.self) private var model
    let post: SocialAPI.Post
    var onUser: () -> Void
    var onChanged: () -> Void
    var onLike: () -> Void
    @State private var reporting = false
    @State private var confirmBlock = false

    var body: some View {
        let w = post.workout
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button(action: onUser) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(post.displayName).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Text("@\(post.username) · \(postDate(post.createdAt))").font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Menu {
                    if post.mine {
                        Button(tr("Delete post"), role: .destructive) { Task { _ = await SocialAPI.deletePost(post.id); onChanged() } }
                    } else {
                        Button(tr("Report")) { reporting = true }
                        Button(tr("Block @{0}", post.username), role: .destructive) { confirmBlock = true }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }
                .accessibilityLabel(tr("More"))
            }
            if !post.caption.isEmpty { Text(post.caption).font(Typo.body) }
            Text(w.title).font(Typo.headline)
            Text(tr("{0} min · {1} sets · {2}", w.minutes, w.sets, Units.whole(w.volumeKg))).font(Typo.small).foregroundStyle(Brand.muted)
            ForEach(Array(w.exercises.prefix(4).enumerated()), id: \.offset) { _, e in
                Text("\(e.name) · \(e.best)").font(Typo.small)
            }
            ForEach(Array(w.records.prefix(3).enumerated()), id: \.offset) { _, r in
                Text("★ \(r)").font(Typo.small.weight(.semibold)).foregroundStyle(Brand.blue)
            }
            HStack(spacing: 6) {
                Button(action: onLike) {
                    Image(systemName: post.liked ? "heart.fill" : "heart").foregroundStyle(post.liked ? Brand.down : Brand.muted)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(post.mine)
                .accessibilityLabel(post.liked ? tr("Unlike") : tr("Like"))
                Text(post.likes == 1 ? tr("1 like") : tr("{0} likes", post.likes)).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
        .padding(.vertical, 6)
        .sheet(isPresented: $reporting) {
            ReportSheet { reason in Task { _ = await SocialAPI.report(postId: post.id, username: nil, reason: reason) } }
        }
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

struct ReportSheet: View {
    var onReport: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pick = "offensive"
    @State private var sent = false

    private let reasons: [(String, String)] = [
        ("spam", tr("Spam or advertising")), ("offensive", tr("Offensive or hateful")), ("harassment", tr("Harassment or bullying")),
        ("unsafe", tr("Dangerous advice or content")), ("other", tr("Something else")),
    ]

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

struct ProfileEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var name = ""
    @State private var isPublic = true
    @State private var agreed = false
    @State private var error: String?
    @State private var busy = false
    @State private var confirmDelete = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 2) {
                        Text("@").foregroundStyle(Brand.muted)
                        TextField(tr("Username"), text: $username)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onChange(of: username) { _, v in
                                let clean = String(v.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }.prefix(20))
                                if clean != v { username = clean }
                            }
                    }
                    TextField(tr("Display name"), text: $name)
                    Toggle(isOn: $isPublic) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Public"))
                            Text(tr("Anyone using Ironcue can see your profile and the workouts you post.")).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                    }
                }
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
                    Section {
                        Button(tr("Delete my profile and posts"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(tr("Your public profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) { Task { await save() } }.disabled(busy || !(agreed || model.socialProfile != nil))
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let p = model.socialProfile { username = p.username; name = p.displayName; isPublic = p.isPublic; agreed = true }
                else { name = String((model.account?.name ?? "").split(separator: " ").first ?? "") }
            }
            .alert(tr("Delete your public profile?"), isPresented: $confirmDelete) {
                Button(tr("Delete"), role: .destructive) {
                    Task { _ = await SocialAPI.deleteProfile(); model.socialProfile = nil; dismiss() }
                }
                Button(tr("Cancel"), role: .cancel) {}
            } message: {
                Text(tr("Your profile, posts, likes and follows are deleted. Your workouts in the app aren't affected."))
            }
        }
    }

    private func save() async {
        busy = true; error = nil
        let r = await SocialAPI.setProfile(username: username, displayName: String(name.prefix(40)), isPublic: isPublic)
        busy = false
        switch r {
        case .ok(let p): model.socialProfile = p; dismiss()
        case .failed(let m, _): error = m
        }
    }
}

struct UserPageView: View {
    let username: String
    @Environment(\.dismiss) private var dismiss
    @State private var page: SocialAPI.UserPage?
    @State private var error: String?
    @State private var reload = 0
    @State private var reporting = false

    var body: some View {
        NavigationStack {
            List {
                if let p = page {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(p.displayName).font(Typo.title)
                        Text(tr("{0} followers · {1} following", p.followers, p.following)).foregroundStyle(Brand.muted)
                        if !p.mine {
                            if p.isFollowing {
                                Button(tr("Following")) { Task { _ = await SocialAPI.follow(username, false); reload += 1 } }.buttonStyle(.bordered)
                            } else {
                                Button(tr("Follow")) { Task { _ = await SocialAPI.follow(username, true); reload += 1 } }.buttonStyle(.borderedProminent)
                            }
                        }
                    }
                    ForEach(p.posts) { post in
                        PostRow(post: post, onUser: {}, onChanged: { reload += 1 }, onLike: {
                            Task { _ = await SocialAPI.like(post.id, !post.liked); reload += 1 }
                        })
                    }
                } else {
                    Text(error ?? tr("Loading…")).foregroundStyle(Brand.muted)
                }
            }
            .listStyle(.plain)
            .navigationTitle("@\(username)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } }
                if page?.mine == false {
                    ToolbarItem(placement: .primaryAction) { Button(tr("Report")) { reporting = true } }
                }
            }
            .task(id: reload) {
                switch await SocialAPI.user(username) {
                case .ok(let p): page = p
                case .failed(let m, _): error = m
                }
            }
            .sheet(isPresented: $reporting) {
                ReportSheet { reason in Task { _ = await SocialAPI.report(postId: nil, username: username, reason: reason) } }
            }
        }
    }
}

// MARK: - Post a finished workout

struct PostWorkoutSheet: View {
    let summary: [String: Any]
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var error: String?
    @State private var busy = false
    @State private var done = false

    var body: some View {
        NavigationStack {
            Form {
                if done {
                    Text(tr("Your workout is on your profile."))
                } else {
                    TextField(tr("Caption (optional)"), text: $caption, axis: .vertical)
                        .lineLimit(1...3)
                        .onChange(of: caption) { _, v in if v.count > 140 { caption = String(v.prefix(140)) } }
                    Text(tr("Shows the workout summary: exercises, best sets, total and records. No body or health data."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    if let error { Text(error).foregroundStyle(Brand.down).font(Typo.small) }
                }
            }
            .navigationTitle(done ? tr("Posted") : tr("Post to the community"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if done {
                    ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } }
                } else {
                    ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("Post")) {
                            busy = true; error = nil
                            Task {
                                let r = await SocialAPI.createPost(summary, caption: caption.trimmingCharacters(in: .whitespacesAndNewlines))
                                busy = false
                                switch r {
                                case .ok: done = true
                                case .failed(let m, _): error = m
                                }
                            }
                        }
                        .disabled(busy)
                    }
                }
            }
        }
        .presentationDetents([.medium])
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
        .foregroundStyle(Brand.blue)
        .accessibilityLabel(tr("Share {0}", routine.name))
        .alert(tr("Couldn't share"), isPresented: $failed) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(tr("Sign in to share routines, and check your connection."))
        }
    }
}
