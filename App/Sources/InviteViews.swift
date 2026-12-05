import SwiftUI
import StoreKit
import RepWiseCore

/// "2 weeks", "1 month", "3 months" for a reward length in days.
func proLength(_ days: Int) -> String {
    if days >= 60 && days % 30 == 0 { return tr("{0} months", days / 30) }
    if days == 30 { return tr("1 month") }
    if days % 7 == 0 { return days == 7 ? tr("1 week") : tr("{0} weeks", days / 7) }
    return tr("{0} days", days)
}

private func rewardTitle(_ r: SocialAPI.InviteReward) -> String {
    switch r.kind {
    case "friend": return tr("Joined with a friend's code: {0} of Pro", proLength(r.days))
    case "inviter1": return tr("1st friend: {0} of Pro", proLength(r.days))
    case "inviter3": return tr("3rd friend: {0} of Pro", proLength(r.days))
    case "inviter6": return tr("6th friend: {0} of Pro", proLength(r.days))
    case "founder": return tr("Founding member: {0} of Pro", proLength(r.days))
    default: return proLength(r.days)
    }
}

/// Invite friends and founding members: your code and link, the milestones, a field to use a friend's code (new
/// accounts), your progress, the founding-member counter, and each Pro code you've earned (redeemed in the App
/// Store's own sheet).
struct InviteView: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false
    /// Codes fetched in this screen, by reward kind.
    @State private var fetched: [String: SocialAPI.InviteReward] = [:]
    @State private var rewardNote: String?
    @State private var redeeming = false

    var body: some View {
        List {
            if let i = model.invite {
                if let f = i.founder { FounderSection(founder: f) }
                Section {
                    Text(tr("When a friend signs up with your code and finishes 2 workouts on 2 different days (20+ minutes and 6+ sets each), they get 2 weeks of Ironcue Pro, and you earn:"))
                        .font(Typo.body)
                    let milestones = i.milestones.isEmpty
                        ? [SocialAPI.Milestone(friends: 1, days: 14, reached: false), SocialAPI.Milestone(friends: 3, days: 30, reached: false), SocialAPI.Milestone(friends: 6, days: 90, reached: false)]
                        : i.milestones
                    ForEach(milestones, id: \.friends) { m in
                        Label(m.friends == 1 ? tr("1 friend: {0} of Pro", proLength(m.days)) : tr("{0} friends: {1} more of Pro", m.friends, proLength(m.days)),
                              systemImage: m.reached ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(m.reached ? Brand.up : Brand.ink)
                    }
                }
                Section(tr("Your code")) {
                    Text(i.code).font(.system(size: 26, weight: .bold, design: .monospaced)).textSelection(.enabled)
                    ShareLink(item: tr("Train with me on Ironcue. Sign up and enter my code {0} in Account → Invite friends: {1}", i.code, i.url)) {
                        Label(tr("Share my invite"), systemImage: "square.and.arrow.up")
                    }
                    if i.friendsJoined > 0 {
                        Text(tr("{0} joined with your code, {1} finished their 2 workouts.", i.friendsJoined, i.friendsQualified))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    if let n = i.nextMilestone, i.friendsQualified > 0 {
                        Text(tr("Next: {0} at {1} friends.", proLength(n.days), n.friends)).font(Typo.small).foregroundStyle(Brand.muted)
                    } else if i.nextMilestone == nil && i.friendsQualified >= 6 {
                        Text(tr("You've earned every invite reward. Thanks for spreading the word!")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                if let j = i.joined {
                    Section(tr("Your invite")) {
                        if j.qualified {
                            Text(tr("Done! You earned 2 weeks of Pro."))
                        } else {
                            ProgressView(value: Double(min(j.progress, j.needed)), total: Double(max(j.needed, 1)))
                            Text(tr("{0} of {1} workouts. Each needs 20+ minutes and 6+ sets, on different days.", j.progress, j.needed))
                                .font(Typo.small).foregroundStyle(Brand.muted)
                        }
                    }
                } else {
                    Section(tr("Have a friend's code?")) {
                        HStack {
                            TextField("ABCD2345", text: $code)
                                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                                .font(.system(.body, design: .monospaced))
                                .onChange(of: code) { _, v in
                                    let clean = String(v.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
                                    if clean != v { code = clean }
                                }
                            Button(tr("Use")) { Task { await claim() } }
                                .buttonStyle(.bordered).disabled(busy || code.count != 8)
                        }
                    }
                }
                if !i.rewards.isEmpty {
                    Section(tr("Your rewards")) {
                        ForEach(i.rewards, id: \.kind) { rw in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(rewardTitle(rw)).font(Typo.body.weight(.semibold))
                                if let shown = fetched[rw.kind] ?? (rw.code != nil ? rw : nil), let c = shown.code {
                                    Text(c).font(.system(.title3, design: .monospaced)).textSelection(.enabled)
                                    if shown.platform == "android" {
                                        Text(tr("This is a Google Play code: redeem it on your Android phone.")).font(Typo.small).foregroundStyle(Brand.muted)
                                    } else {
                                        Button(tr("Redeem in the App Store")) { redeeming = true }.buttonStyle(.bordered)
                                        Text(tr("Paste the code when the App Store asks for it.")).font(Typo.small).foregroundStyle(Brand.muted)
                                    }
                                } else {
                                    Button(tr("Get my code")) { Task { await getReward(rw.kind) } }.buttonStyle(.borderedProminent).disabled(busy)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        if let rewardNote { Text(rewardNote).font(Typo.small).foregroundStyle(Brand.muted) }
                    }
                }
            } else {
                Text(error ?? tr("Loading…")).foregroundStyle(Brand.muted)
            }
            if model.invite != nil, let error { Text(error).foregroundStyle(Brand.down).font(Typo.small) }
        }
        .navigationTitle(tr("Invite friends"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if case .failed(let m, _) = await model.loadInvite() { error = m }
        }
        .offerCodeRedemption(isPresented: $redeeming) { _ in Task { model.refreshServerPro() } }
    }

    private func claim() async {
        busy = true; error = nil
        let r = await model.claimInvite(code)
        busy = false
        guard case .failed(let m, let status) = r else { return }
        if m == SocialAPI.message("limit_reached", code: status) { error = m }
        else if status == 429 { error = tr("Too many tries. Wait a minute and try again.") }
        else if m == SocialAPI.message("not_allowed", code: status) { error = tr("This code can't be used with your account.") }   // same server word, invite meaning
        else { error = m }
    }

    private func getReward(_ kind: String) async {
        busy = true; rewardNote = nil
        let r = await SocialAPI.rewardCode(kind: kind)
        busy = false
        switch r {
        case .ok(let rw): fetched[kind] = rw
        case .failed(let m, let status): rewardNote = status == 409 ? tr("Your reward is ready, and codes are on their way. Check back soon.") : m
        }
    }
}

/// "Founding members: 37 of 100 spots left", your progress, or your number.
struct FounderSection: View {
    let founder: SocialAPI.Founder
    var body: some View {
        Section(tr("Founding members")) {
            if let n = founder.number {
                Text(tr("You're founding member #{0}. Thank you for being here from the start!", n))
            } else if founder.left > 0 {
                Text(tr("{0} of {1} spots left. Finish 2 workouts on 2 different days (20+ minutes and 6+ sets each) to get 3 months of Pro and the Founding member badge.", founder.left, founder.total))
                ProgressView(value: Double(min(founder.progress, founder.needed)), total: Double(max(founder.needed, 1)))
                Text(tr("{0} of {1} workouts", founder.progress, founder.needed)).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                Text(tr("All {0} founding-member spots are taken.", founder.total)).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
    }
}

/// Shown once, right after the account becomes a founding member.
struct FounderCelebrationView: View {
    let number: Int
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("🏅").font(.system(size: 64))
                Text(tr("You're founding member #{0}!", number)).font(Typo.title).multilineTextAlignment(.center)
                Text(tr("You finished 2 workouts on 2 different days, early on. You get 3 months of Ironcue Pro and the Founding member badge on your Community profile."))
                    .font(Typo.body).multilineTextAlignment(.center)
                NavigationLink { InviteView() } label: { Text(tr("Get my code")).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button(tr("Later")) { dismiss() }
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
    }
}

/// "Founding member #12": a small blue pill on Community profiles.
struct FounderBadge: View {
    let number: Int
    var body: some View {
        Text("🏅 " + tr("Founding member #{0}", number))
            .font(Typo.small.weight(.semibold)).foregroundStyle(Brand.blue)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(Capsule().fill(Brand.blue.opacity(0.12)))
            .overlay(Capsule().stroke(Brand.blue.opacity(0.4), lineWidth: 1))
    }
}
