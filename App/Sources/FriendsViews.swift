import SwiftUI
import RepWiseCore

/// "22 min" since a session started (server time, so a rough clock difference is fine).
func minutesSince(_ ms: Int64) -> Int { max(0, Int((Int64(Date().timeIntervalSince1970 * 1000) - ms) / 60_000)) }

/// "Legs · 22 min" for a friend training now.
func liveLine(_ s: IroncueAPI.LiveSession) -> String {
    [s.title.isEmpty ? nil : s.title, tr("{0} min", minutesSince(s.createdAt))].compactMap { $0 }.joined(separator: " · ")
}

/// "Asked 2 min ago" / "Asked just now".
func askedAgo(_ at: Int64) -> String {
    guard at > 0 else { return tr("Waiting for you") }
    let m = minutesSince(at)
    return m < 1 ? tr("Asked just now") : tr("Asked {0} min ago", m)
}

func visibilityLabel(_ v: String) -> String {
    switch v { case "all": return tr("Friends"); case "close": return tr("Close friends"); default: return tr("Off") }
}

/// A friendly empty screen: what this is for, and one thing to do next.
struct EmptyStateCard: View {
    let title: String
    let message: String
    var action: String?
    var onAction: () -> Void = {}
    var secondary: String?
    var onSecondary: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Typo.headline).foregroundStyle(Brand.ink)
            Text(message).font(Typo.body).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            if action != nil || secondary != nil {
                HStack(spacing: 8) {
                    if let action { Button(action, action: onAction).buttonStyle(.borderedProminent) }
                    if let secondary { Button(secondary, action: onSecondary).buttonStyle(.bordered) }
                }
                .padding(.top, 4)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}

/// "Maya wants to train with you · Answer" (Community) or "Maya wants to join · Accept ✕" (workout). Closing only
/// hides the banner: the request waits on the Requests screen.
struct FriendRequestBanner: View {
    @Environment(FriendsModel.self) private var friends
    @Environment(AppModel.self) private var model
    var dark = false

    var body: some View {
        VStack(spacing: 8) {
            ForEach(friends.bannerRequests) { r in
                HStack(spacing: 10) {
                    Avatar(name: r.name, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name).font(Typo.label).foregroundStyle(dark ? Focus.text : Brand.blueInk).lineLimit(1)
                        Text(dark ? tr("wants to join") : tr("wants to train with you")).font(Typo.small).foregroundStyle(dark ? Focus.muted : Brand.blueInk)
                    }
                    Spacer(minLength: 4)
                    if dark {
                        Button(tr("Accept")) { model.answerFriend(r.userId, accept: true) }
                            .buttonStyle(.borderedProminent).tint(Focus.accent).foregroundStyle(Focus.onAccent)
                        NoMenu(name: r.name, dark: true) { never in model.answerFriend(r.userId, accept: false, never: never) }
                        Button { friends.hideRequest(r.userId) } label: {
                            Image(systemName: "xmark").foregroundStyle(Focus.muted).frame(width: 36, height: 36)
                        }
                        .accessibilityLabel(tr("Hide request from {0}", r.name))
                    } else {
                        Button(tr("Answer")) { friends.showRequests = true }.buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(dark ? Focus.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(dark ? Focus.border : Brand.blueBorder))
                .contentShape(Rectangle())
                .onTapGesture { friends.showRequests = true }
            }
            UndoNoBar(dark: dark)
        }
    }
}

/// "You said no to Sam · Undo", for a few seconds after saying no.
struct UndoNoBar: View {
    @Environment(FriendsModel.self) private var friends
    var dark = false

    var body: some View {
        if let no = friends.lastNo, let at = friends.lastNoAt {
            let ink = dark ? Focus.text : Brand.card
            HStack(spacing: 12) {
                // Seconds left to undo.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = max(0, FriendsModel.undoSeconds - Int(ctx.date.timeIntervalSince(at)))
                    ZStack {
                        Circle().stroke(ink.opacity(0.25), lineWidth: 2.5)
                        Circle().trim(from: 0, to: CGFloat(left) / CGFloat(FriendsModel.undoSeconds))
                            .stroke(dark ? Focus.accent : Brand.blueSoft, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                        Text("\(left)").font(Typo.caps).foregroundStyle(ink)
                    }
                    .frame(width: 28, height: 28)
                    .accessibilityLabel(tr("{0} seconds to undo", left))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("You said no to {0}", no.name)).font(Typo.label).foregroundStyle(ink)
                    Text(tr("Mistake? You can still let them in later.")).font(Typo.small).foregroundStyle(ink.opacity(0.8))
                }
                Spacer()
                Button(tr("Undo")) { friends.undoNo(no.userId) }.font(Typo.bodyBold).foregroundStyle(dark ? Focus.accent : Brand.blueSoft)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(dark ? Focus.control : Brand.ink, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

/// "No ▾": "No, not now" or "No, and don't ask me again" (stops their requests until you turn them back on in Privacy).
struct NoMenu: View {
    let name: String
    var dark = false
    let onNo: (_ never: Bool) -> Void

    var body: some View {
        Menu {
            Button(tr("No, not now")) { onNo(false) }
            Button(tr("No, and don't ask me again"), role: .destructive) { onNo(true) }
        } label: {
            HStack(spacing: 3) {
                Text(tr("No"))
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(Typo.label).foregroundStyle(dark ? Focus.text : Brand.ink)
            .padding(.horizontal, 10).frame(minHeight: 36)
            .background(dark ? Focus.control : Brand.card, in: RoundedRectangle(cornerRadius: 10))
        }
        .accessibilityLabel(tr("Say no to {0}", name))
        .accessibilityHint(tr("Choose not now, or don't ask me again. Don't ask again stops their requests until you turn them back on in Privacy."))
    }
}

/// "Priya moved on to Barbell Row." while training live with a friend.
struct LivePromptBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let text = model.livePrompt {
            HStack {
                Text(text).font(Typo.body).foregroundStyle(Focus.text)
                Spacer()
                Button(tr("OK")) { model.livePrompt = nil }.foregroundStyle(Focus.text)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Focus.card, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Focus.border))
            // Stays 4 seconds, like the other banners.
            .task(id: text) { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled && model.livePrompt == text { model.livePrompt = nil } }
        }
    }
}

/// "First week: 3 workouts": dots for each workout, days left, and a short "done" card for a few days after. Hidden
/// for anyone who isn't new, and when the week ends without 3 (it just goes away).
struct FirstWeekCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let s = model.firstWeek {
            let done = s.phase == .done
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("FIRST WEEK CHALLENGE")).font(Typo.caps).foregroundStyle(done ? Brand.up : Brand.blueInk)
                    Text(done ? tr("Done! 3 workouts in your first week.") : tr("{0} workouts this week", s.target))
                        .font(Typo.headline).foregroundStyle(done ? Brand.ink : Brand.blueInk)
                    Text(done ? tr("That's a habit starting. Keep the rhythm going.")
                         : s.done == 0 ? tr("{0} days left. Your first one counts.", s.daysLeft)
                         : s.daysLeft == 1 ? tr("{0} of {1} done · last day", s.done, s.target)
                         : tr("{0} of {1} done · {2} days left", s.done, s.target, s.daysLeft))
                        .font(Typo.small).foregroundStyle(done ? Brand.muted : Brand.blueInk)
                }
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    ForEach(0..<s.target, id: \.self) { i in
                        let filled = i < s.done
                        let c = done ? Brand.up : Brand.blue
                        ZStack {
                            Circle().fill(filled ? c : Color.clear)
                            Circle().stroke(filled ? c : Brand.blueBorder, lineWidth: 2)
                            if filled { Image(systemName: "checkmark").font(.caption2.bold()).foregroundStyle(.white) }
                        }
                        .frame(width: 22, height: 22)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("{0} of {1} workouts", s.done, s.target))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(done ? Brand.card : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(done ? Brand.line : Brand.blueBorder))
        }
    }
}

