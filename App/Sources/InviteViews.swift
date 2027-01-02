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

private func rewardShort(_ r: SocialAPI.InviteReward) -> (String, String) {
    let title = proLength(r.days) + tr(" of Pro")
    switch r.kind {
    case "friend": return (title, tr("Joined with a friend"))
    case "inviter1": return (title, tr("1st friend"))
    case "inviter3": return (title, tr("3rd friend"))
    case "inviter6": return (title, tr("6th friend"))
    case "founder": return (title, tr("Founding member"))
    default: return (proLength(r.days), "")
    }
}

/// Invite friends: your code on the bar, what you both get, your rewards, and a friend's code.
struct InviteView: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false
    @State private var how = false
    /// Codes fetched in this screen, by reward kind.
    @State private var fetched: [String: SocialAPI.InviteReward] = [:]
    @State private var rewardNote: String?
    @State private var redeeming = false

    var body: some View { looks.boxed() }
    @ViewBuilder private var looks: some View {
        RedPage(tr("Invite friends")) {
            if let i = model.invite { content(i); if let error { Small(error, Brand.down) } }
            else if let error { OfflineCard(message: error) { self.error = nil; Task { await load() } } }
            else { Skeleton() }
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { Button(tr("How")) { how = true } } }
        .task { await load() }
        .offerCodeRedemption(isPresented: $redeeming) { _ in Task { model.refreshServerPro() } }
        .sheet(isPresented: $how) { InviteHow() }
    }

    private func load() async { if case .failed(let m, _) = await model.loadInvite() { error = m } }

    /// A reward that waits for you comes first (as loaded, so nothing jumps when you tap).
    private func waiting(_ i: SocialAPI.InviteInfo) -> Bool { i.rewards.contains { $0.code == nil && $0.until == nil } }

    @ViewBuilder private func rewards(_ i: SocialAPI.InviteInfo) -> some View {
        if !i.rewards.isEmpty {
            Caption(tr("Your rewards"))
            Rows(i.rewards.map { reward($0).any() })
            if i.rewards.contains(where: { (fetched[$0.kind] ?? $0).platform == "android" }) { Small(tr("This is a Google Play code: redeem it on your Android phone.")) }
            if let rewardNote { Small(rewardNote) }
        }
    }

    @ViewBuilder private func content(_ i: SocialAPI.InviteInfo) -> some View {
        if let f = i.founder {
            Small(f.number.map { tr("You're founding member #{0}", $0) } ?? (f.left > 0 ? tr("{0} of {1} founder spots left", f.left, f.total) : tr("All {0} founder spots are taken", f.total)), Brand.hotInk)
        }
        if waiting(i) { rewards(i) }
        VStack(alignment: .leading, spacing: 0) {
            HalvesView(joined: i.friendsQualified > 0).frame(maxWidth: .infinity).frame(height: 200).padding(.top, 14)
            VStack(alignment: .leading, spacing: 0) {
                Caption(tr("Your code"), Brand.link)
                Text(i.code).font(Typo.number(54)).foregroundStyle(Brand.ink).textSelection(.enabled).accessibilityLabel(i.code.map(String.init).joined(separator: " "))
            }
            .padding(.horizontal, 18).padding(.bottom, 14)
        }
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.blueBorder))
        ShareLink(item: tr("Train with me on Ironcue. Sign up and enter my code {0} in Account → Invite friends: {1}", i.code, i.url)) {
            Text(tr("Share my invite")).font(Typo.jakarta(16, .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 54).background(Brand.blue, in: RoundedRectangle(cornerRadius: 17))
        }
        Small(tr("Your friend gets 2 weeks of Pro after 2 workouts."))
        earn(i)
        if let j = i.joined, !j.qualified {
            Caption(tr("Your invite"))
            RedCard { Meter(part: Double(min(j.progress, j.needed)) / Double(max(j.needed, 1))); Small(tr("{0} of {1} workouts. Each needs 20+ minutes and 6+ sets, on different days.", j.progress, j.needed)) }
        }
        if !waiting(i) { rewards(i) }
        if i.joined == nil {
            RedCard {
                Text(tr("Have a friend's code?")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                HStack(spacing: 10) {
                    TextField(tr("Friend's code"), text: Binding(get: { code }, set: { code = String($0.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8)) }))
                        .textInputAutocapitalization(.characters).autocorrectionDisabled().box()
                    SmallButton(tr("Use"), enabled: !busy && code.count == 8, quiet: true) { Task { await claim() } }
                }
            }
        }
    }

    @ViewBuilder private func earn(_ i: SocialAPI.InviteInfo) -> some View {
        let steps = i.milestones.isEmpty
            ? [SocialAPI.Milestone(friends: 1, days: 14, reached: false), SocialAPI.Milestone(friends: 3, days: 30, reached: false), SocialAPI.Milestone(friends: 6, days: 90, reached: false)]
            : i.milestones
        Caption(tr("What you earn"))
        RedCard {
            HStack(alignment: .top) {
                ForEach(Array(steps.enumerated()), id: \.element.friends) { idx, m in
                    VStack(spacing: 4) {
                        Text("\(m.friends)").font(Typo.number(28)).foregroundStyle(m.reached ? Color.white : Brand.ink).frame(width: 54, height: 54).background(m.reached ? Brand.blue : Brand.quiet, in: Circle())
                        Text((idx > 0 ? "+" : "") + proLength(m.days)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Small(m.friends == 1 ? tr("1 friend") : tr("{0} friends", m.friends))
                    }
                    .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }
            if let line = nextLine(i) { Text(line).font(Typo.bodyBold).foregroundStyle(Brand.ink).multilineTextAlignment(.center).frame(maxWidth: .infinity) }
            if i.friendsJoined > i.friendsQualified { Small(tr("{0} joined and still need their 2 workouts.", i.friendsJoined - i.friendsQualified), center: true) }
        }
    }

    private func nextLine(_ i: SocialAPI.InviteInfo) -> String? {
        guard let n = i.nextMilestone else { return i.friendsQualified >= 6 ? tr("You've earned every invite reward. Thanks for spreading the word!") : nil }
        if i.friendsQualified == 0 { return tr("No friends done yet · {0} to your first reward", n.friends) }
        return tr("{0} done · {1} more to your next reward", i.friendsQualified == 1 ? tr("1 friend") : tr("{0} friends", i.friendsQualified), n.friends - i.friendsQualified)
    }

    private func reward(_ rw: SocialAPI.InviteReward) -> some View {
        let (title, sub) = rewardShort(rw)
        let shown = fetched[rw.kind] ?? (rw.code != nil || rw.until != nil ? rw : nil)
        let on = (shown?.until ?? 0) > Int64(Date().timeIntervalSince1970 * 1000)
        let gift = shown?.until.map { on ? tr("Free until {0}", proDate($0)) : tr("Ended on {0}", proDate($0)) }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) { Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink); Small(shown?.code ?? gift ?? sub).textSelection(.enabled) }
            Spacer(minLength: 0)
            if gift != nil { if on { Small(tr("On")) } }
            else if shown?.code == nil { SmallButton(tr("Get code"), enabled: !busy) { Task { await getReward(rw.kind) } } }
            else if shown?.platform == "android" { Small(tr("On Android")) }
            else { SmallButton(tr("Redeem"), quiet: true) { redeeming = true } }
        }
        .padding(.vertical, 8).frame(minHeight: 60)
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

/// How inviting works, and where the founding-member spots stand.
private struct InviteHow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        BottomSheet(tr("How it works")) {
            if let f = model.invite?.founder { FounderSection(founder: f) }
            Text(tr("When a friend signs up with your code and finishes 2 workouts on 2 different days (20+ minutes and 6+ sets each), they get 2 weeks of Ironcue Pro, and you earn Pro time at 1, 3 and 6 friends.")).font(Typo.body).foregroundStyle(Brand.ink)
            BigButton(tr("OK"), quiet: true) { dismiss() }
        }
    }
}

/// Where the founding-member spots stand: your progress, or your number.
struct FounderSection: View {
    let founder: SocialAPI.Founder
    var body: some View {
        Caption(tr("Founding members"), Brand.hotInk)
        if let n = founder.number { Small(tr("You're founding member #{0}. Thank you for being here from the start!", n)) }
        else if founder.left > 0 {
            Small(tr("{0} of {1} spots left. Finish 2 workouts on 2 different days (20+ minutes and 6+ sets each) to get 3 months of Pro and the Founding member badge.", founder.left, founder.total))
            Meter(part: Double(min(founder.progress, founder.needed)) / Double(max(founder.needed, 1)), color: Brand.hotInk)
            Small(tr("{0} of {1} workouts", founder.progress, founder.needed))
        } else { Small(tr("All {0} founding-member spots are taken.", founder.total)) }
    }
}

/// You're one of the first 500: a gold plate with your number. Shown once.
struct FounderCelebrationView: View {
    let number: Int
    @Environment(\.dismiss) private var dismiss
    @State private var rewards = false
    var body: some View {
        MomentView(tier: 4, plate: "#\(number)", label: tr("Founding member #{0}", number), title: tr("You're one of the first 500"), sub: tr("3 months of Pro are yours, and a gold plate on your profile.")) {
            BigButton(tr("Get my 3 months")) { rewards = true }
            LineButton(tr("Later")) { dismiss() }
        }
        .sheet(isPresented: $rewards) { NavigationStack { InviteView().toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Done")) { rewards = false } } } } }
    }
}

/// "Founding member #12": a small blue pill on Community profiles.
struct FounderBadge: View {
    let number: Int
    var body: some View {
        Text("🏅 " + tr("Founding member #{0}", number))
            .font(Typo.small.weight(.semibold)).foregroundStyle(Brand.link)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(Capsule().fill(Brand.blue.opacity(0.12)))
            .overlay(Capsule().stroke(Brand.blue.opacity(0.4), lineWidth: 1))
    }
}
