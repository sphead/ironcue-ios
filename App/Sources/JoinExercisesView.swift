import SwiftUI
import RepWiseCore

/// Your own exercises that Ironcue now has too: pick which to join. Everything you logged moves over; Undo puts it back.
struct JoinExercisesView: View {
    @Environment(AppModel.self) private var model
    @State private var offers: [JoinOffer] = []
    @State private var joined: [JoinedExercise] = []
    @State private var off: Set<Int64> = []

    private func load() { offers = model.joinOffers; joined = model.joined }

    var body: some View {
        let on = offers.filter { !off.contains($0.id) }
        FullPage(tr("Your own exercises")) {
            if !offers.isEmpty {
                Small(tr("Ironcue now has these too. Join them to get the pictures, the how-to and one history. Your weights, reps and dates stay the same."))
                Rows(offers.map { o in
                    Line("dumbbell", o.mine.name, "→ " + o.ours.name + " · " + (o.sets == 1 ? tr("1 set") : tr("{0} sets", o.sets)),
                         action: { if off.contains(o.id) { off.remove(o.id) } else { off.insert(o.id) } }) { Tick(on: !off.contains(o.id)) }.any()
                })
            } else if joined.isEmpty { Small(tr("Nothing to join. If you're in a workout, finish it first.")) }
            if !joined.isEmpty {
                Caption(tr("JOINED"))
                Rows(joined.map { j in Line("dumbbell", model.exercises.first { $0.id == j.ours }?.name ?? j.mine.name, tr("was {0}", j.mine.name)) { EmptyView() }.any() })
                LineButton(tr("Undo")) { model.undoJoin(); load() }
            }
        } bottom: {
            if !offers.isEmpty {
                BigButton(on.count == 1 ? tr("Join 1 exercise") : tr("Join {0} exercises", on.count), enabled: !on.isEmpty) {
                    model.joinExercises(Set(on.map(\.id))); load()
                }
            }
        }
        .onAppear(perform: load)
    }
}
