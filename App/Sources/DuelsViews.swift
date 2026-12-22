import SwiftUI
import RepWiseCore

// Duels, friends' challenges, the you-vs-friend radar, the streaks card and the who-can-duel setting.
// Same rules as Android DuelsUi.kt; the server enforces every limit.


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
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
            }
        }
        .task { if case .ok(let b) = await SocialAPI.board(improvers: false, scope: "following") { board = b } }
    }
}

