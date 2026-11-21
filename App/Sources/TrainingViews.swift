import SwiftUI
import RepWiseCore

// MARK: - Warm-ups (workout focus card)

struct WarmupStrip: View {
    let warmups: [WarmupSet]
    @State private var done: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WARM-UP FIRST · doesn't count toward your sets").font(Typo.caps).foregroundStyle(Focus.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(warmups.enumerated()), id: \.offset) { i, w in
                        let on = done.contains(i)
                        let label = (i == 0 && w.weightKg <= 21 && w.reps == 10 ? "Bar" : Units.num(w.weightKg)) + " × \(w.reps)"
                        Button {
                            if on { done.remove(i) } else { done.insert(i) }
                        } label: {
                            Text((on ? "✓ " : "") + label)
                                .font(Typo.number(18))
                                .foregroundStyle(on ? Focus.bg : Focus.text)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(on ? Focus.done : Focus.control, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Warm-up \(label)\(on ? ", done" : "")")
                    }
                }
            }
        }
    }
}

// MARK: - How-to

struct HowToSheet: View {
    let name: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let h = ExerciseHowTo.forName(name) {
                        Text("Set up").font(Typo.headline)
                        Text(h.setup).font(Typo.body)
                        Text("Key points").font(Typo.headline)
                        ForEach(h.cues, id: \.self) { Text("• \($0)").font(Typo.body) }
                        Text("Avoid").font(Typo.headline)
                        Text(h.mistake).font(Typo.body)
                    } else {
                        Text("This is your own exercise, so there are no instructions. Move with control and stop if anything hurts.").font(Typo.body)
                    }
                    Text("General guidance only, not a substitute for in-person coaching. Stop if you feel pain.")
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Plate calculator

struct PlatesSheet: View {
    let weightKg: Double
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let load = Plates.load(weightKg)
        let unit = Units.label
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Bar \(Fmt.number(load.bar)) \(unit) + on EACH side:").font(Typo.body)
                if load.perSide.isEmpty {
                    Text("No plates: just the bar.").font(Typo.headline)
                } else {
                    HStack(alignment: .center, spacing: 6) {
                        ForEach(Array(load.perSide.enumerated()), id: \.offset) { _, p in
                            Text(Fmt.number(p))
                                .font(Typo.caps)
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 40 + p / (Units.lbs ? 45 : 25) * 60)
                                .background(Brand.blue, in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Each side: " + load.perSide.map { Fmt.number($0) }.joined(separator: ", ") + " \(unit)")
                    Text(load.perSide.map { Fmt.number($0) }.joined(separator: " + ") + " \(unit)").font(Typo.headline)
                }
                if !load.exact {
                    Text("Can't make exactly \(Fmt.number(load.total)) \(unit) with standard plates; \(Fmt.number(load.remainder)) \(unit) short. Use the closest you can.")
                        .font(Typo.small).foregroundStyle(Brand.down)
                }
                Text(Units.lbs ? "Assumes a 45 lb bar and 45/35/25/10/5/2.5 lb plates." : "Assumes a 20 kg bar and 25/20/15/10/5/2.5/1.25 kg plates.")
                    .font(Typo.small).foregroundStyle(Brand.muted)
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .navigationTitle("Load \(Fmt.number(load.total)) \(unit)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Custom exercises

struct CustomExerciseSheet: View {
    let onSave: (String, Muscle, EquipType, Bool) -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var muscle: Muscle = .chest
    @State private var equip: EquipType = .dumbbell
    @State private var compound = true
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Name", text: $name) }
                Section("Main muscle") {
                    Picker("Main muscle", selection: $muscle) {
                        ForEach(Muscle.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Section("Equipment") {
                    Picker("Equipment", selection: $equip) {
                        ForEach(EquipType.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Section {
                    Toggle("Uses several joints", isOn: $compound)
                } footer: {
                    Text("Like a press, row or squat (not a curl or raise). Bigger lifts get longer rest and warm-ups.")
                }
                if let error { Section { Text(error).foregroundStyle(Brand.down) } }
            }
            .navigationTitle("Create an exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if let e = onSave(name, muscle, equip, compound) { error = e } else { dismiss() }
                    }
                }
            }
        }
    }
}

// MARK: - Personal records + share card

struct CelebrationSheet: View {
    let celebration: Celebration
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if celebration.records.isEmpty {
                        Text("\(celebration.share.title) · \(celebration.share.subtitle)").font(Typo.body)
                        Text("Nice work. Your coach has updated the next session.").font(Typo.small).foregroundStyle(Brand.muted)
                    } else {
                        ForEach(celebration.records, id: \.self) { r in
                            Text("★ \(r.text)").font(Typo.bodyBold)
                        }
                        Text("Your coach has updated the next session.").font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    ShareCardButton(summary: celebration.share)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(celebration.records.isEmpty ? "Workout saved" : "🎉 New personal \(celebration.records.count == 1 ? "record" : "records")!")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Renders the summary card as an image and offers the iOS share sheet (Instagram, Messages, WhatsApp…).
struct ShareCardButton: View {
    let summary: ShareSummary
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                ShareLink(item: Image(uiImage: image), preview: SharePreview(summary.title, image: Image(uiImage: image))) {
                    Label("Share workout", systemImage: "square.and.arrow.up")
                        .font(Typo.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(.white)
                        .background(Brand.blue, in: RoundedRectangle(cornerRadius: 16))
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 52)
            }
        }
        .task {
            let renderer = ImageRenderer(content: ShareCardView(summary: summary))
            renderer.scale = 3
            image = renderer.uiImage
        }
    }
}

struct ShareCardView: View {
    let summary: ShareSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                LogoMark(size: 40, inverted: true)
                Text("RepWise").font(Typo.jakarta(22, .heavy)).foregroundStyle(.white)
            }
            .padding(.bottom, 18)
            Text(summary.title).font(Typo.jakarta(32, .heavy)).foregroundStyle(.white).lineLimit(1)
            Text(summary.subtitle).font(Typo.number(24)).foregroundStyle(.white.opacity(0.9))
            VStack(alignment: .leading, spacing: 6) {
                ForEach(summary.lines, id: \.self) { Text($0).font(Typo.jakarta(16)).foregroundStyle(.white).lineLimit(1) }
            }
            .padding(.top, 8)
            if !summary.records.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("★ New personal records").font(Typo.jakarta(17, .bold)).foregroundStyle(.white)
                    ForEach(summary.records.prefix(4), id: \.self) { Text($0).font(Typo.jakarta(14)).foregroundStyle(.white).lineLimit(1) }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                .padding(.top, 8)
            }
            Spacer(minLength: 20)
            Text("Planned by my AI coach · RepWise").font(Typo.jakarta(13)).foregroundStyle(.white.opacity(0.8))
        }
        .padding(28)
        .frame(width: 360, height: 450, alignment: .topLeading)
        .background(Brand.blue)
    }
}

// MARK: - Pro

struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(Typo.caps)
            .foregroundStyle(Brand.blueInk)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Brand.blueSoft, in: Capsule())
            .overlay(Capsule().stroke(Brand.blueBorder))
    }
}

struct ProFeature { let title: String; let blurb: String }

let proFeatures = [
    ProFeature(title: "Programs", blurb: "4–8 week blocks with a planned lighter week and a test week."),
    ProFeature(title: "Goals", blurb: "\"Bench 100 kg by June\": know every week if you're on track."),
    ProFeature(title: "Ask the coach", blurb: "Plain-language answers from your own training logs."),
    ProFeature(title: "Plateau forecast", blurb: "When you'll hit your next milestone at your current pace."),
    ProFeature(title: "Monthly recap", blurb: "Your month in numbers: volume, records, biggest gains."),
]

struct ProView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.pro ? "You have Pro" : "Train smarter with Pro").font(Typo.title)
                Text("Free always includes logging, your adaptive coach, warm-ups, plate calculator, history, streaks, records and data export.")
                    .font(Typo.body).foregroundStyle(Brand.muted)
                ForEach(proFeatures, id: \.title) { f in
                    Card {
                        Text(f.title).font(Typo.label)
                        Text(f.blurb).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Subscriptions aren't connected yet").font(Typo.label).foregroundStyle(Brand.blueInk)
                    Text("App Store billing is added before launch. For testing, switch Pro on here. Nothing is charged.")
                        .font(Typo.small).foregroundStyle(Brand.blueInk)
                    Toggle("Pro (testing)", isOn: Binding(get: { model.pro }, set: { model.setPro($0) })).font(Typo.body)
                }
                .padding(14)
                .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.blueBorder))
            }
            .padding(20)
        }
        .background(Brand.page)
        .navigationTitle("RepWise Pro")
    }
}

struct LockedCard: View {
    let title: String
    let blurb: String
    let onUnlock: () -> Void

    var body: some View {
        Button(action: onUnlock) {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill").foregroundStyle(Brand.blue)
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text(title).font(Typo.headline).foregroundStyle(Brand.ink); ProBadge() }
                    Text(blurb).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Progress cards

struct StreakCard: View {
    let s: Streak
    var body: some View {
        Card {
            HStack(spacing: 12) {
                Text("🔥").font(.largeTitle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.weeks == 0 ? "Start a streak this week" : "\(s.weeks)-week streak").font(Typo.headline)
                    Text("This week \(s.thisWeek)/\(s.target) sessions\(s.thisWeekDone ? " ✓" : "") · Best \(s.best) weeks")
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    Text("Weeks count, not days: hit your \(s.target) sessions any time this week.").font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
    }
}

struct RecapCard: View {
    let r: MonthlyRecap
    var body: some View {
        Card {
            Text("\(Date().formatted(.dateTime.month(.wide))) so far").font(Typo.headline)
            Text(r.headline()).font(Typo.body)
            if r.records > 0 { Text("★ \(r.records) personal \(r.records == 1 ? "record" : "records")").font(Typo.body).foregroundStyle(Brand.up) }
            if let b = r.bestLift { Text("Biggest gain: \(b.name), +\(Int(b.pct.rounded()))% estimated max").font(Typo.small) }
            if let m = r.topMuscle { Text("Most trained: \(m.label.lowercased())").font(Typo.small).foregroundStyle(Brand.muted) }
        }
    }
}

struct ProgramCard: View {
    @Environment(AppModel.self) private var model
    @State private var choose = false
    @State private var confirmEnd = false

    var body: some View {
        Card {
            Text("Program").font(Typo.headline)
            if let s = model.blockStatus {
                Text("Week \(s.week) of \(s.weeks) · " + (s.phase == .build ? "building" : (s.phase == .lighter ? "lighter week" : "test week")))
                    .font(Typo.bodyBold)
                HStack(spacing: 4) {
                    ForEach(1...s.weeks, id: \.self) { w in
                        Capsule().fill(w < s.week ? Brand.blue : (w == s.week ? Brand.blueBorder : Brand.line)).frame(height: 8)
                    }
                }
                Text("Your coach adjusts each session to the week you're in.").font(Typo.small).foregroundStyle(Brand.muted)
                Button("End program") { confirmEnd = true }.font(Typo.label)
            } else {
                Text("Run a 4–8 week block: build weeks, a planned lighter week to recover, then a test week to set new bests.")
                    .font(Typo.small).foregroundStyle(Brand.muted)
                Button("Start a program") { choose = true }.font(Typo.label).buttonStyle(.borderedProminent)
            }
        }
        .confirmationDialog("How long?", isPresented: $choose, titleVisibility: .visible) {
            Button("4 weeks · 2 build, lighter, test") { model.startBlock(weeks: 4) }
            Button("6 weeks · recommended") { model.startBlock(weeks: 6) }
            Button("8 weeks · longest build") { model.startBlock(weeks: 8) }
        }
        .alert("End this program?", isPresented: $confirmEnd) {
            Button("Keep going", role: .cancel) {}
            Button("End program", role: .destructive) { model.endBlock() }
        } message: {
            Text("Your workouts are kept. The coach goes back to normal week-to-week planning.")
        }
    }
}

struct GoalsCard: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        Card {
            HStack {
                Text("Goals").font(Typo.headline)
                Spacer()
                Button("+ Add goal") { adding = true }.font(Typo.label)
            }
            if model.goals.isEmpty {
                Text("Set a target like \"Bench 100 kg by June\" and I'll tell you each week if you're on track.")
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            ForEach(model.goals) { g in
                let color: Color = {
                    switch g.status.state {
                    case .achieved, .onTrack: return Brand.up
                    case .behind, .missed: return Brand.down
                    case .needData: return Brand.muted
                    }
                }()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(g.name) \(Units.w(g.goal.targetKg))").font(Typo.label)
                            Text("by \(dateText(g.goal.deadline, .dateTime.month(.abbreviated).day().year()))").font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        Spacer()
                        Button { model.removeGoal(g.goal.exerciseId) } label: {
                            Image(systemName: "trash").foregroundStyle(Brand.muted).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Remove goal")
                    }
                    if let c = g.status.currentKg, g.goal.targetKg > 0 {
                        ProgressView(value: min(1, c / g.goal.targetKg)).tint(color)
                    }
                    Text(g.status.message).font(Typo.small).foregroundStyle(color)
                }
                Divider()
            }
        }
        .sheet(isPresented: $adding) { AddGoalSheet() }
    }
}

struct AddGoalSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var exId: Int64?
    @State private var target = ""
    @State private var deadline = Calendar.current.date(byAdding: .weekOfYear, value: 12, to: Date()) ?? Date()
    @State private var error: String?

    private var options: [ExerciseInfo] {
        model.stats.tracked.isEmpty ? model.exercises.filter { $0.isCompound && $0.equipType != .bodyweight } : model.stats.tracked
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Exercise", selection: Binding(get: { exId ?? options.first?.id ?? 0 }, set: { exId = $0 })) {
                    ForEach(options) { Text($0.name).tag($0.id) }
                }
                Section {
                    TextField("Target estimated max (\(Units.label))", text: $target).keyboardType(.decimalPad)
                    if let id = exId ?? options.first?.id, let last = model.stats.e1rmSeries[id]?.last {
                        Text("Your current estimated max: \(Units.w(last.value))").font(Typo.small).foregroundStyle(Brand.muted)
                    }
                } footer: {
                    Text("Estimated max is what you could lift once, worked out from your sets. You never need to actually test it.")
                }
                DatePicker("By", selection: $deadline, in: Date()..., displayedComponents: .date)
                if let error { Text(error).foregroundStyle(Brand.down) }
            }
            .navigationTitle("New strength goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let id = exId ?? options.first?.id else { error = "Pick an exercise."; return }
                        guard let t = Double(target.replacingOccurrences(of: ",", with: ".")), t > 0 else { error = "Enter a target weight."; return }
                        model.addGoal(exerciseId: id, targetDisplay: t, deadline: deadline)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Ask the coach

struct AskCoachSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Text("Answers come from your own logs, on your phone. I can't assess pain or give diet plans.")
                    .font(Typo.small).foregroundStyle(Brand.muted).frame(maxWidth: .infinity, alignment: .leading)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(model.chat) { line in
                                if line.fromUser {
                                    UserBubble(text: line.text)
                                } else {
                                    CoachBubble(line.text)
                                }
                            }
                        }
                    }
                    .onChange(of: model.chat.count) { _, _ in
                        if let last = model.chat.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(model.chatSuggestions, id: \.self) { s in QuickReply(label: s) { model.ask(s) } }
                    }
                }
                HStack {
                    TextField("Ask about your training…", text: $text)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit { model.ask(text); text = "" }
                    Button {
                        model.ask(text)
                        text = ""
                    } label: {
                        Image(systemName: "paperplane.fill").frame(width: 44, height: 44)
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Send")
                }
            }
            .padding(16)
            .background(Brand.page)
            .navigationTitle("Ask the coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if !model.chat.isEmpty { ToolbarItem(placement: .primaryAction) { Button("Clear") { model.clearChat() } } }
            }
        }
    }
}

// MARK: - Edit a past workout

struct WorkoutDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workoutId: Int64
    @State private var editing: WorkoutSet?
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let w = model.workout(workoutId) {
                List {
                    Section {
                        Text("\(dateText(w.startedAt)) · tap a set to fix it").font(Typo.small).foregroundStyle(Brand.muted)
                        Button("Rename workout") { newTitle = w.title; renaming = true }
                        if let item = model.history.first(where: { $0.id == workoutId }) {
                            ShareCardButton(summary: model.shareSummary(item)).listRowBackground(Color.clear)
                        }
                    }
                    ForEach(w.blocks.map { DetailBlock(order: $0.order, sets: $0.sets) }) { block in
                        Section(model.exercise(block.sets[0].exerciseId)?.name ?? "Exercise") {
                            ForEach(Array(block.sets.enumerated()), id: \.element.id) { i, s in
                                Button { editing = s } label: {
                                    HStack {
                                        Text("\(i + 1)").font(Typo.label).foregroundStyle(Brand.muted).frame(width: 24)
                                        Text((s.weightKg > 0 ? "\(Units.w(s.weightKg)) × \(s.reps)" : "\(s.reps) reps") + (s.rir.map { "  ·  \($0) left" } ?? ""))
                                            .font(Typo.number(20)).foregroundStyle(Brand.ink)
                                        Spacer()
                                        Text("Edit").font(Typo.label)
                                    }
                                    .frame(minHeight: 44)
                                }
                            }
                        }
                    }
                    Section {
                        Text("Changes update your stats and your coach's next plan.").font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .navigationTitle(w.title)
            } else {
                Text("This workout was deleted.").padding()
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Delete workout")
            }
        }
        .sheet(item: $editing) { s in
            EditSetSheet(set: s, canDelete: (model.workout(workoutId)?.sets.count ?? 0) > 1,
                         onSave: { model.editSet(workoutId: workoutId, $0) },
                         onDelete: { model.deleteSet(workoutId: workoutId, setId: s.id) })
        }
        .alert("Rename workout", isPresented: $renaming) {
            TextField("Name", text: $newTitle)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.renameWorkout(workoutId, newTitle) }
        }
        .alert("Delete workout?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                model.deleteWorkout(workoutId)
                dismiss()
            }
        } message: {
            Text("This also removes it from your stats and the coach's history.")
        }
    }
}

struct DetailBlock: Identifiable {
    let order: Int
    let sets: [WorkoutSet]
    var id: Int { order }
}

struct EditSetSheet: View {
    let set: WorkoutSet
    let canDelete: Bool
    let onSave: (WorkoutSet) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var weight = ""
    @State private var reps = ""
    @State private var left = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Weight (\(Units.label))", text: $weight).keyboardType(.decimalPad)
                TextField("Reps", text: $reps).keyboardType(.numberPad)
                TextField("Reps left (optional)", text: $left).keyboardType(.numberPad)
                if let error { Text(error).foregroundStyle(Brand.down) }
                if canDelete {
                    Button("Delete this set", role: .destructive) { onDelete(); dismiss() }
                }
            }
            .navigationTitle("Edit set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let w = Double(weight.replacingOccurrences(of: ",", with: ".")), w >= 0,
                              let r = Int(reps), r > 0, r <= 200 else {
                            error = "Enter a weight (0 for bodyweight) and at least 1 rep."
                            return
                        }
                        var s = set
                        s.weightKg = Units.fromDisplay(w)
                        s.reps = r
                        s.rir = Int(left)
                        onSave(s)
                        dismiss()
                    }
                }
            }
            .onAppear {
                weight = set.weightKg > 0 ? Units.num(set.weightKg) : "0"
                reps = String(set.reps)
                left = set.rir.map(String.init) ?? ""
            }
        }
        .presentationDetents([.medium])
    }
}
