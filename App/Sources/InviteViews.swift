import SwiftUI
import StoreKit
import RepWiseCore

/// Invite a friend: your code and link, a field to use a friend's code (new accounts), your progress, and your
/// 2-week Pro code once earned (redeemed in the App Store's own sheet).
struct InviteView: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false
    @State private var reward: SocialAPI.InviteReward?
    @State private var rewardNote: String?
    @State private var redeeming = false

    var body: some View {
        List {
            Section {
                Text(tr("When a friend signs up with your code and finishes 2 workouts on 2 different days (20+ minutes and 6+ sets each), you both get 2 weeks of Ironcue Pro."))
                    .font(Typo.body)
            }
            if let i = model.invite {
                Section(tr("Your code")) {
                    Text(i.code).font(.system(size: 26, weight: .bold, design: .monospaced)).textSelection(.enabled)
                    ShareLink(item: tr("Train with me on Ironcue. Sign up and enter my code {0} in Account → Invite a friend: {1}", i.code, i.url)) {
                        Label(tr("Share my invite"), systemImage: "square.and.arrow.up")
                    }
                    if i.friendsJoined > 0 {
                        Text(tr("{0} joined with your code, {1} finished their 2 workouts.", i.friendsJoined, i.friendsQualified))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    if i.inviterRewarded {
                        Text(tr("You've earned your invite reward. Thanks for spreading the word!")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                if let j = i.joined {
                    Section(tr("Your invite")) {
                        if j.qualified {
                            Text(tr("Done! You both earned 2 weeks of Pro."))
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
                if let rw = i.reward {
                    Section(tr("Your reward")) {
                        if let shown = reward ?? (rw.code != nil ? rw : nil), let c = shown.code {
                            Text(c).font(.system(.title3, design: .monospaced)).textSelection(.enabled)
                            if shown.platform == "android" {
                                Text(tr("This is a Google Play code: redeem it on your Android phone.")).font(Typo.small).foregroundStyle(Brand.muted)
                            } else {
                                Button(tr("Redeem in the App Store")) { redeeming = true }
                                Text(tr("Paste the code when the App Store asks for it.")).font(Typo.small).foregroundStyle(Brand.muted)
                            }
                        } else {
                            Button(tr("Get my 2-week code")) { Task { await getReward() } }.disabled(busy)
                        }
                        if let rewardNote { Text(rewardNote).font(Typo.small).foregroundStyle(Brand.muted) }
                    }
                }
            } else {
                Text(error ?? tr("Loading…")).foregroundStyle(Brand.muted)
            }
            if model.invite != nil, let error { Text(error).foregroundStyle(Brand.down).font(Typo.small) }
        }
        .navigationTitle(tr("Invite a friend"))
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
        if status == 429 { error = tr("Too many tries. Wait a minute and try again.") }
        else if m == SocialAPI.message("not_allowed", code: status) { error = tr("This code can't be used with your account.") }   // same server word, invite meaning
        else { error = m }
    }

    private func getReward() async {
        busy = true; rewardNote = nil
        let r = await SocialAPI.rewardCode()
        busy = false
        switch r {
        case .ok(let rw): reward = rw
        case .failed(let m, let status): rewardNote = status == 409 ? tr("Your reward is ready, and codes are on their way. Check back soon.") : m
        }
    }
}
