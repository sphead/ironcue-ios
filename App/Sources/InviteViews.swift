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

/// Invite friends: founder spots left, your code and Share, what your friend gets and the three steps you earn at,
/// your progress, your rewards (one store code each), and a friend's code for new accounts.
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let i = model.invite { content(i) } else { Text(error ?? tr("Loading…")).foregroundStyle(Brand.muted) }
                if model.invite != nil, let error { Text(error).foregroundStyle(Brand.down).font(Typo.small) }
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Invite friends"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if case .failed(let m, _) = await model.loadInvite() { error = m }
        }
        .offerCodeRedemption(isPresented: $redeeming) { _ in Task { model.refreshServerPro() } }
        .sheet(isPresented: $how) {
            NavigationStack {
                List {
                    if let f = model.invite?.founder { FounderSection(founder: f) }
                    Section {
                        Text(tr("When a friend signs up with your code and finishes 2 workouts on 2 different days (20+ minutes and 6+ sets each), they get 2 weeks of Ironcue Pro, and you earn Pro time at 1, 3 and 6 friends."))
                    }
                }
                .navigationTitle(tr("How it works"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("OK")) { how = false } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private func content(_ i: SocialAPI.InviteInfo) -> some View {
        if let f = i.founder {
            HStack {
                Text(f.number.map { tr("You're founding member #{0}", $0) }
                     ?? (f.left > 0 ? tr("{0} of {1} founder spots left", f.left, f.total) : tr("All {0} founder spots are taken", f.total)))
                    .font(Typo.label).foregroundStyle(Brand.blueInk)
                Spacer()
                Button(tr("How")) { how = true }.font(Typo.label)
            }
        }
        VStack(spacing: 10) {
            Text(tr("Your code")).font(Typo.label).foregroundStyle(Brand.muted)
            Text(i.code).font(.system(size: 30, weight: .bold, design: .monospaced)).kerning(3).textSelection(.enabled)
            ShareLink(item: tr("Train with me on Ironcue. Sign up and enter my code {0} in Account → Invite friends: {1}", i.code, i.url)) {
                Label(tr("Share my invite"), systemImage: "square.and.arrow.up").font(Typo.bodyBold).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))

        (Text(tr("Your friend gets ")) + Text(tr("2 weeks of Pro")).bold() + Text(tr(" after 2 workouts. You earn more at each step:"))).font(Typo.body)
        let milestones = i.milestones.isEmpty
            ? [SocialAPI.Milestone(friends: 1, days: 14, reached: false), SocialAPI.Milestone(friends: 3, days: 30, reached: false), SocialAPI.Milestone(friends: 6, days: 90, reached: false)]
            : i.milestones
        HStack(spacing: 8) {
            ForEach(Array(milestones.enumerated()), id: \.element.friends) { idx, m in
                VStack(spacing: 2) {
                    Text("\(m.friends)").font(Typo.title).foregroundStyle(m.reached ? Brand.blueInk : Brand.ink)
                    Text(m.friends == 1 ? tr("friend") : tr("friends")).font(Typo.caps).foregroundStyle(Brand.muted)
                    Text((idx > 0 ? "+" : "") + proLength(m.days)).font(Typo.label).foregroundStyle(m.reached ? Brand.blueInk : Brand.ink)
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(m.reached ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(m.reached ? Brand.blue : Brand.line))
            }
        }
        if let n = i.nextMilestone {
            Text(i.friendsQualified == 0 ? tr("No friends done yet · {0} to your first reward", n.friends)
                 : tr("{0} done · {1} more to your next reward", i.friendsQualified == 1 ? tr("1 friend") : tr("{0} friends", i.friendsQualified), n.friends - i.friendsQualified))
                .font(Typo.small).foregroundStyle(Brand.muted)
        } else if i.friendsQualified >= 6 {
            Text(tr("You've earned every invite reward. Thanks for spreading the word!")).font(Typo.small).foregroundStyle(Brand.muted)
        }
        if i.friendsJoined > i.friendsQualified {
            Text(tr("{0} joined and still need their 2 workouts.", i.friendsJoined - i.friendsQualified)).font(Typo.small).foregroundStyle(Brand.muted)
        }

        if let j = i.joined, !j.qualified {
            Text(tr("YOUR INVITE")).font(Typo.caps).foregroundStyle(Brand.muted)
            ProgressView(value: Double(min(j.progress, j.needed)), total: Double(max(j.needed, 1)))
            Text(tr("{0} of {1} workouts. Each needs 20+ minutes and 6+ sets, on different days.", j.progress, j.needed))
                .font(Typo.small).foregroundStyle(Brand.muted)
        }

        if !i.rewards.isEmpty {
            Text(tr("YOUR REWARDS")).font(Typo.caps).foregroundStyle(Brand.muted)
            VStack(spacing: 0) {
                ForEach(Array(i.rewards.enumerated()), id: \.element.kind) { idx, rw in
                    if idx > 0 { Divider() }
                    let (title, sub) = rewardShort(rw)
                    let shown = fetched[rw.kind] ?? (rw.code != nil ? rw : nil)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(Typo.label)
                            if let c = shown?.code { Text(c).font(.system(.footnote, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled) }
                            else { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
                        }
                        Spacer()
                        if shown?.code != nil {
                            if shown?.platform == "android" { Text(tr("On Android")).font(Typo.small).foregroundStyle(Brand.muted) }
                            else { Button(tr("Redeem")) { redeeming = true }.buttonStyle(.bordered) }
                        } else {
                            Button(tr("Get code")) { Task { await getReward(rw.kind) } }.buttonStyle(.borderedProminent).disabled(busy)
                        }
                    }
                    .frame(minHeight: 56)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 4)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
            if i.rewards.contains(where: { (fetched[$0.kind] ?? $0).platform == "android" }) {
                Text(tr("This is a Google Play code: redeem it on your Android phone.")).font(Typo.small).foregroundStyle(Brand.muted)
            }
            if let rewardNote { Text(rewardNote).font(Typo.small).foregroundStyle(Brand.muted) }
        }

        if i.joined == nil {
            Text(tr("Have a friend's code?")).font(Typo.label)
            HStack {
                TextField(tr("Friend's code"), text: $code)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))
                    .padding(12)
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.line))
                    .onChange(of: code) { _, v in
                        let clean = String(v.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
                        if clean != v { code = clean }
                    }
                Button(tr("Use")) { Task { await claim() } }
                    .buttonStyle(.bordered).disabled(busy || code.count != 8)
            }
        }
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
            VStack(spacing: 14) {
                Spacer()
                Text("🏅").font(.system(size: 72))
                Text(tr("FOUNDING MEMBER #{0}", number)).font(Typo.label).foregroundStyle(Brand.blueInk)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Capsule().fill(Brand.blueSoft))
                    .overlay(Capsule().stroke(Brand.blueBorder))
                Text(tr("You're one of the first 100")).font(Typo.title).multilineTextAlignment(.center)
                Text(tr("3 months of Pro are yours, and a badge on your profile.")).font(Typo.body).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
                Spacer()
                NavigationLink { InviteView() } label: { Text(tr("Get my Pro code")).font(Typo.bodyBold).frame(maxWidth: .infinity, minHeight: 44) }
                    .buttonStyle(.borderedProminent)
                Button(tr("Later")) { dismiss() }.frame(minHeight: 44)
            }
            .padding(24)
            .background(Brand.page)
        }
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
