import SwiftUI
import RepWiseCore

// Duels, friends' challenges, the you-vs-friend radar, the streaks card and the who-can-duel setting.
// Same rules as Android DuelsUi.kt; the server enforces every limit.

private let day: Int64 = 86_400_000
private let pink = Color(red: 0xF4 / 255, green: 0x72 / 255, blue: 0xB6 / 255)
private func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
private func metricLabel(_ m: String, _ n: Int) -> String { m == "sets" ? tr("{0} sets", n) : tr("{0} workouts", n) }
private func metricName(_ m: String) -> String { m == "sets" ? tr("Most sets") : tr("Most workouts") }

struct DuelsCard: View {
    @Environment(AppModel.self) private var model
    let openUser: (String) -> Void

    var body: some View {
        let list = model.duels?.list ?? []
        Group {
            if !list.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("DUELS")).font(Typo.caps).foregroundStyle(Brand.muted)
                    ForEach(list) { d in row(d) }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
            }
        }
        .task { await model.loadDuels() }
    }

    @ViewBuilder private func row(_ d: SocialAPI.Duel) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Button { openUser(d.username) } label: { Text(tr("You vs {0}", d.displayName)).font(Typo.bodyBold).foregroundStyle(Brand.ink) }
                        .buttonStyle(.plain)
                    Text(metricName(d.metric) + " · " + tr("{0} days", d.days)).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                if d.status == "active" {
                    Text(tr("{0} days left", Int(max(0, (d.endsAt ?? nowMs()) - nowMs()) / day) + 1)).font(Typo.label).foregroundStyle(Brand.blue)
                } else if d.status == "done" {
                    Text(d.result == "won" ? tr("You won 🏆") : d.result == "lost" ? tr("They won") : tr("Tie"))
                        .font(Typo.bodyBold).foregroundStyle(d.result == "won" ? Brand.up : Brand.muted)
                }
            }
            if d.status == "pending" && d.incoming {
                HStack {
                    Button(tr("Accept")) { Task { await model.answerDuel(d.id, "accept") } }.buttonStyle(.borderedProminent).frame(maxWidth: .infinity)
                    Button(tr("Decline")) { Task { await model.answerDuel(d.id, "decline") } }.buttonStyle(.bordered).frame(maxWidth: .infinity)
                }
            } else if d.status == "pending" {
                HStack {
                    Text(tr("Waiting for them to accept.")).font(Typo.small).foregroundStyle(Brand.muted)
                    Spacer()
                    Button(tr("Cancel")) { Task { await model.answerDuel(d.id, "cancel") } }
                }
            } else {
                let top = Double(max(d.mine, d.theirs, 1))
                bar(tr("You"), d.mine, Double(d.mine) / top, Brand.blue, d.metric)
                bar(d.displayName, d.theirs, Double(d.theirs) / top, pink, d.metric)
            }
        }
    }

    private func bar(_ name: String, _ v: Int, _ f: Double, _ c: Color, _ metric: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack { Text(name).font(Typo.small).lineLimit(1); Spacer(); Text(metricLabel(metric, v)).font(Typo.small.weight(.bold)) }
            ProgressView(value: min(max(f, 0), 1)).tint(c)
        }
    }
}

struct StartDuelSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let username: String
    let displayName: String
    @State private var metric = "workouts"
    @State private var days = 7
    @State private var busy = false
    @State private var error: String?
    @State private var sent = false

    var body: some View {
        NavigationStack {
            Form {
                if sent {
                    Text(tr("They have 3 days to accept. Only workouts logged live count."))
                } else {
                    Section(tr("Who does more in the time?")) {
                        Picker(tr("Duel"), selection: $metric) {
                            Text(metricName("workouts")).tag("workouts"); Text(metricName("sets")).tag("sets")
                        }.pickerStyle(.segmented)
                        Picker(tr("Duel"), selection: $days) {
                            ForEach([3, 7, 14], id: \.self) { Text(tr("{0} days", $0)).tag($0) }
                        }.pickerStyle(.segmented)
                    }
                    if let error { Text(error).foregroundStyle(Brand.down) }
                }
            }
            .navigationTitle(sent ? tr("Duel sent") : tr("Duel {0}", displayName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(sent ? tr("Done") : tr("Cancel")) { dismiss() } }
                if !sent {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("Send duel")) {
                            busy = true; error = nil
                            Task { let e = await model.startDuel(username, metric: metric, days: days); busy = false; if e == nil { sent = true } else { error = e } }
                        }.disabled(busy)
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct CompareSheet: View {
    @Environment(\.dismiss) private var dismiss
    let username: String
    @State private var data: SocialAPI.Compare?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                if failed {
                    Text(tr("You can't compare with this person. They choose who can, in their profile.")).foregroundStyle(Brand.muted)
                } else if let d = data {
                    let you = groups(d.you), them = groups(d.them)
                    if you.values.reduce(0, +) + them.values.reduce(0, +) == 0 {
                        Text(tr("No sets logged by either of you this week yet.")).foregroundStyle(Brand.muted)
                    } else {
                        let s = Radar.scaled([you, them])
                        RadarChart(series: [RadarSeries(values: s[1], color: pink, filled: false), RadarSeries(values: s[0], color: Brand.blue)], size: 240,
                                   description: Radar.axes.map { "\($0.label): \(you[$0] ?? 0) / \(them[$0] ?? 0)" }.joined(separator: ", "))
                        RadarKey(items: [(Brand.blue, tr("You")), (pink, d.displayName)])
                        Text(tr("Sets this week per muscle group.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                } else {
                    ProgressView()
                }
                Spacer()
            }
            .padding()
            .navigationTitle(data.map { tr("You vs {0}", $0.displayName) } ?? tr("Compare"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { dismiss() } } }
            .task {
                switch await SocialAPI.compare(username) {
                case .ok(let c): data = c
                case .failed: failed = true
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func groups(_ m: [String: Int]) -> [MuscleGroup: Int] {
        var out: [MuscleGroup: Int] = [:]
        for g in Radar.axes { out[g] = m[g.rawValue] ?? 0 }
        return out
    }
}

struct DuelSettingSection: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Section(tr("Who can duel and compare with me")) {
            Picker(tr("Who can duel and compare with me"), selection: Binding(
                get: { model.duels?.setting ?? "followers" },
                set: { v in Task { await model.setDuelMode(v) } })) {
                Text(tr("Everyone")).tag("everyone")
                Text(tr("People who follow me")).tag("followers")
                Text(tr("Only friends (we follow each other)")).tag("mutual")
                Text(tr("No one")).tag("off")
            }
            .pickerStyle(.inline).labelsHidden()
        }
        .task { await model.loadDuels() }
    }
}

struct OwnChallengesBlock: View {
    @Environment(AppModel.self) private var model
    @State private var creating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("Friends' challenges")).font(Typo.bodyBold)
                Spacer()
                if model.socialProfile?.isPublic == true { Button(tr("Make one")) { creating = true } }
            }
            let list = model.ownChallenges ?? []
            if list.isEmpty {
                Text(tr("Make a challenge for you and your friends. People who follow you can join.")).font(Typo.small).foregroundStyle(Brand.muted)
            }
            ForEach(list) { c in card(c) }
        }
        .task { await model.loadOwnChallenges() }
        .sheet(isPresented: $creating) { CreateChallengeSheet() }
    }

    private func card(_ c: SocialAPI.OwnChallenge) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(c.title).font(Typo.bodyBold)
            Text([metricLabel(c.metric, c.target), tr("{0} days left", Int(max(0, c.endsAt - nowMs()) / day) + 1), tr("by {0}", c.ownerName), tr("{0} joined", c.members)]
                .joined(separator: " · ")).font(Typo.small).foregroundStyle(Brand.muted)
            if c.joined { ProgressView(value: min(Double(c.progress) / Double(max(c.target, 1)), 1)) }
            ForEach(Array(c.top.prefix(5).enumerated()), id: \.offset) { i, e in
                HStack {
                    Text("\(i + 1). " + (e.you ? tr("You") : e.displayName)).font(e.you ? Typo.small.weight(.bold) : Typo.small)
                    Spacer()
                    Text("\(min(e.progress, c.target))/\(c.target)").font(Typo.small)
                }
            }
            HStack {
                if c.mine {
                    Button(tr("Delete"), role: .destructive) { Task { await model.deleteOwnChallenge(c.id) } }
                } else if c.joined {
                    Button(tr("Leave")) { Task { await model.joinOwnChallenge(c.id, false) } }
                } else {
                    Button(tr("Join")) { Task { await model.joinOwnChallenge(c.id, true) } }.buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
    }
}

private struct CreateChallengeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var metric = "workouts"
    @State private var days = 14
    @State private var target = 8
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let maxTarget = (metric == "sets" ? 90 : 3) * days
        NavigationStack {
            Form {
                TextField(tr("Name"), text: Binding(get: { title }, set: { title = String($0.filter { !$0.isNewline }.prefix(40)) }))
                Picker(tr("Goal"), selection: $metric) { Text(tr("Workouts")).tag("workouts"); Text(tr("Sets")).tag("sets") }.pickerStyle(.segmented)
                Picker(tr("Goal"), selection: $days) { ForEach([7, 14, 30], id: \.self) { Text(tr("{0} days", $0)).tag($0) } }.pickerStyle(.segmented)
                Stepper(metricLabel(metric, target), value: $target, in: 1...maxTarget, step: metric == "sets" ? 10 : 1)
                Text(tr("1 to {0}", maxTarget)).font(Typo.small).foregroundStyle(Brand.muted)
                if let error { Text(error).foregroundStyle(Brand.down) }
            }
            .onChange(of: maxTarget) { _, m in target = min(target, m) }
            .navigationTitle(tr("New challenge"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Create")) {
                        busy = true; error = nil
                        let t = title.trimmingCharacters(in: .whitespaces)
                        Task {
                            let e = await model.createOwnChallenge(title: t, metric: metric, target: min(max(target, 1), maxTarget), days: days)
                            busy = false
                            if e == nil { dismiss() } else { error = e }
                        }
                    }
                    .disabled(busy || title.trimmingCharacters(in: .whitespaces).count < 3)
                }
            }
        }
    }
}

/// Weeks in a row on goal, among people you follow.
struct StreakBoardCard: View {
    let openUser: (String) -> Void
    let more: () -> Void
    @State private var board: SocialAPI.Board?

    var body: some View {
        Group {
            if let b = board, b.entries.count >= 2 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(tr("STREAKS · FRIENDS")).font(Typo.caps).foregroundStyle(Brand.muted)
                        Spacer()
                        Button(tr("All boards"), action: more).font(Typo.label)
                    }
                    ForEach(b.entries.prefix(5)) { e in
                        Button { if !e.mine { openUser(e.username) } } label: {
                            HStack {
                                Text("\(e.rank)").font(Typo.bodyBold).foregroundStyle(Brand.muted).frame(width: 24, alignment: .leading)
                                Text(e.mine ? tr("You") : e.displayName).font(e.mine ? Typo.bodyBold : Typo.body).foregroundStyle(Brand.ink)
                                Spacer()
                                Text("🔥 " + tr("{0} wk", Int(e.value))).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            }
                            .frame(minHeight: 36)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
            }
        }
        .task { if case .ok(let b) = await SocialAPI.board(improvers: false, scope: "following") { board = b } }
    }
}
