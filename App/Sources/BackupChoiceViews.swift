import SwiftUI
import StoreKit
import RepWiseCore

/// Right after the first sign-in: nothing is backed up until this is answered. Both answers look the same on purpose.
struct BackupChoiceView: View {
    let onAnswer: (Bool) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(tr("Back up your workouts?")).font(Typo.title).foregroundStyle(Brand.ink)
                Text(tr("We can keep a copy in your Ironcue account, so you don't lose your workouts if you lose or change your phone. If you've backed up before, this also brings them back."))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("What we'd keep")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text("• " + tr("Your workouts, sets, routines and weight feedback")).font(Typo.body).foregroundStyle(Brand.ink)
                    Text("• " + tr("Your training profile, with your name, sex, age and bodyweight if you entered them")).font(Typo.body).foregroundStyle(Brand.ink)
                    Text(tr("Never: your body measurements or health check answers.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                SecondaryButton(title: tr("Yes, back up")) { onAnswer(true) }
                SecondaryButton(title: tr("No, keep them on this phone")) { onAnswer(false) }
                Text(tr("You can change this any time in Account → Backup.")).font(Typo.small).foregroundStyle(Brand.muted)
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TabPageBackground())
    }
}

/// "April 2, 2027", in the app's language.
func proDate(_ at: Int64) -> String {
    Date(timeIntervalSince1970: Double(at) / 1000).formatted(Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: I18n.lang)))
}

/// Title and text of the renewal reminder (the card and the notification say the same).
func proReminderText(_ p: ProReminder.Plan) -> (title: String, body: String) {
    let date = proDate(p.endsAt)
    if p.gift { return (tr("Your free Pro ends on {0}", date), tr("It stops by itself: nothing to cancel, nothing to pay. Your workouts stay, and logging stays free.")) }
    let body = p.price.map {
        tr("Your current Pro period ends on {0}. After that it's {1} a {2}, unless you cancel before.", date, $0, p.yearly ? tr("year") : tr("month"))
    } ?? tr("Your current Pro period ends on {0}. It then renews, unless you cancel before. The App Store shows the price.", date)
    return (tr("Pro renews on {0}", date), body)
}

/// Home: Pro is about to renew. Also keeps the phone notification up to date.
struct ProRenewalCard: View {
    @Environment(AppModel.self) private var model
    @AppStorage("proReminderClosed") private var closed = ""
    @State private var manage = false

    var body: some View {
        let plan = model.proRenewal
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        Group {
            if let p = plan, ProReminder.due(p, now: now), closed != ProReminder.key(p) {
                let text = proReminderText(p)
                VStack(alignment: .leading, spacing: 6) {
                    Text(text.title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text(text.body).font(Typo.small).foregroundStyle(Brand.muted)
                    HStack {
                        if !p.gift { Button(tr("Manage or cancel")) { manage = true }.frame(minHeight: 44) }
                        Spacer()
                        Button(tr("Got it")) { closed = ProReminder.key(p) }.frame(minHeight: 44)
                    }
                    .font(Typo.label)
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .manageSubscriptionsSheet(isPresented: $manage)
        .onChange(of: manage) { _, open in if !open { Task { await model.purchases.refreshEntitlement() } } }
        .task(id: plan) {
            let at = ProReminder.notifyAt(plan, now: now)
            Notifier.scheduleProRenewal(at: at, text: plan.flatMap { at == nil ? nil : proReminderText($0) })
        }
    }
}
