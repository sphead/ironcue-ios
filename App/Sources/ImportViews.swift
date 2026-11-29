import SwiftUI
import UniformTypeIdentifiers
import RepWiseCore

/// Import workout history from a CSV (another app's export, or Ironcue's own). Attach with `.csvImport(isPresented:)`;
/// the review (units, exercise matches) and the import itself happen here.
struct CsvImportModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool
    var onFinished: (Int) -> Void = { _ in }
    @State private var parsed: ParsedBox?
    @State private var error: String?
    @State private var done: Int?

    struct ParsedBox: Identifiable { let id = UUID(); let value: CsvImport.Parsed }

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.commaSeparatedText, .plainText, .text, .data]) { result in
                switch result {
                case .success(let url): read(url)
                case .failure: break
                }
            }
            .sheet(item: $parsed) { box in
                ImportReviewView(parsed: box.value, defaultLbs: model.useLbs) { mapping, lbs in
                    parsed = nil
                    let n = model.importCsv(box.value, mapping: mapping, lbs: lbs)
                    done = n
                }
            }
            .alert(tr("Couldn't import"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(tr("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
            .alert(tr("Import finished"), isPresented: Binding(get: { done != nil }, set: { if !$0 { let n = done ?? 0; done = nil; onFinished(n) } })) {
                Button(tr("OK"), role: .cancel) {}
            } message: {
                Text((done ?? 0) > 0 ? tr("Added {0} workouts. Your coach now uses them for your weights.", done ?? 0)
                     : tr("Nothing new to add. These workouts are already in Ironcue."))
            }
    }

    private func read(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > CsvImport.maxBytes { throw CsvImport.ImportError.tooBig }
            let data = try Data(contentsOf: url)
            if data.count > CsvImport.maxBytes { throw CsvImport.ImportError.tooBig }
            let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            parsed = ParsedBox(value: try CsvImport.parse(text))
        } catch CsvImport.ImportError.tooBig {
            error = tr("That file is too big to import.")
        } catch CsvImport.ImportError.empty {
            error = tr("That file is empty.")
        } catch {
            self.error = tr("That file doesn't look like a workout export. Export your workouts as CSV from your other app, then try again.")
        }
    }
}

extension View {
    func csvImport(isPresented: Binding<Bool>, onFinished: @escaping (Int) -> Void = { _ in }) -> some View {
        modifier(CsvImportModifier(isPresented: isPresented, onFinished: onFinished))
    }
}

struct ImportReviewView: View {
    @Environment(\.dismiss) private var dismiss
    let parsed: CsvImport.Parsed
    let onImport: ([String: String?], Bool) -> Void
    @State private var mapping: [String: String?]
    @State private var lbs: Bool

    init(parsed: CsvImport.Parsed, defaultLbs: Bool, onImport: @escaping ([String: String?], Bool) -> Void) {
        self.parsed = parsed
        self.onImport = onImport
        var m: [String: String?] = [:]
        for e in parsed.exercises { m[e] = CsvImport.match(e) }
        _mapping = State(initialValue: m)
        _lbs = State(initialValue: defaultLbs)
    }

    private var ours: [String] { ExerciseCatalog.byName.keys.sorted { tr($0) < tr($1) } }
    private func day(_ ms: Int64) -> String { Date(timeIntervalSince1970: TimeInterval(ms) / 1000).formatted(date: .abbreviated, time: .omitted) }

    var body: some View {
        let unmatched = parsed.exercises.filter { (mapping[$0] ?? nil) == nil }.count
        NavigationStack {
            List {
                Section {
                    Text(tr("Found {0} workouts and {1} sets, from {2} to {3}.", parsed.workouts.count, parsed.setCount,
                            day(parsed.workouts.first!.startedAt), day(parsed.workouts.last!.startedAt)))
                        .font(Typo.body)
                    if parsed.skippedRows > 0 {
                        Text(tr("{0} rows skipped (warm-ups, cardio or empty sets).", parsed.skippedRows)).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                if parsed.lbs == nil {
                    Section(tr("WEIGHTS IN THIS FILE ARE IN")) {
                        Picker(tr("Units"), selection: $lbs) {
                            Text("kg").tag(false)
                            Text("lb").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section {
                    ForEach(parsed.exercises, id: \.self) { name in
                        let match = mapping[name] ?? nil
                        Menu {
                            Button(tr("Add as my own exercise")) { mapping[name] = .some(nil) }
                            ForEach(ours, id: \.self) { o in Button(tr(o)) { mapping[name] = .some(o) } }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).font(Typo.body).foregroundStyle(Brand.ink).lineLimit(1)
                                Text(match.map { "→ " + tr($0) } ?? tr("→ Add as my own exercise"))
                                    .font(Typo.small).foregroundStyle(match == nil ? Brand.blueInk : Brand.up)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } header: {
                    Text(tr("EXERCISES"))
                } footer: {
                    Text(unmatched == 0 ? tr("All exercises matched. Tap one to change it.")
                         : tr("{0} not recognised: they'll be added as your own exercises, or tap to pick one of ours.", unmatched))
                }
                Section {
                    Text(tr("Workouts already in Ironcue aren't added twice.")).font(Typo.small).foregroundStyle(Brand.muted)
                    PrimaryButton(title: tr("Import {0} workouts", parsed.workouts.count)) { onImport(mapping, lbs) }
                }
                .listRowBackground(Color.clear)
            }
            .navigationTitle(tr("Import your workouts"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
        }
    }
}

/// First-time setup: offer to bring in history from another app before the setup questions.
struct ImportOfferView: View {
    let onContinue: () -> Void
    @State private var picking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer()
            Text(tr("Coming from another app?")).font(Typo.title).foregroundStyle(Brand.ink)
            Text(tr("Import your workout history from a CSV export, and your coach starts with your real weights instead of guessing."))
                .font(Typo.body).foregroundStyle(Brand.muted)
            Text(tr("Most workout apps can export a CSV in their settings.")).font(Typo.small).foregroundStyle(Brand.muted)
            Spacer()
            PrimaryButton(title: tr("Import a CSV file")) { picking = true }
            SecondaryButton(title: tr("Skip for now")) { onContinue() }
            Text(tr("You can also import later in Account → Your data.")).font(Typo.small).foregroundStyle(Brand.muted)
        }
        .padding(24)
        .background(Brand.page)
        .csvImport(isPresented: $picking) { _ in onContinue() }
    }
}
