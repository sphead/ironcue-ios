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
