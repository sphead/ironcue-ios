import SwiftUI
import Charts
import RepWiseCore

private func dayText(_ ms: Int64) -> String {
    Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .abbreviated, time: .omitted)
}

private func changeText(_ metric: BodyMetric, _ change: Double?) -> String? {
    guard let c = change else { return nil }
    let sign = c > 0 ? "+" : c < 0 ? "−" : "±"
    return tr("{0} in 30 days", sign + BodyLog.format(metric, abs(c)))
}

/// Progress tab: latest bodyweight (or an invitation to log it).
struct BodyCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let log = model.bodyLog
        let latest = BodyLog.latest(log, .weight)
        NavigationLink { BodyView() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Body")).font(Typo.headline).foregroundStyle(Brand.ink)
                    Text(latest.map { l in
                        [BodyLog.format(.weight, l.value),
                         changeText(.weight, BodyLog.change(log, .weight, days: 30, now: Int64(Date().timeIntervalSince1970 * 1000)))]
                            .compactMap { $0 }.joined(separator: " · ")
                    } ?? tr("Log your bodyweight and measurements to see the trend."))
                    .font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Brand.muted)
            }
            .padding(16)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

struct BodyView: View {
    @Environment(AppModel.self) private var model
    @State private var metric: BodyMetric = .weight
    @State private var adding = false

    var body: some View {
        let log = model.bodyLog
        let series = BodyLog.series(log, metric)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(BodyMetric.allCases, id: \.self) { m in
                            QuickReply(label: m.label, selected: m == metric) { metric = m }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(metric.label).font(Typo.label).foregroundStyle(Brand.muted)
                    Text(series.last.map { BodyLog.format(metric, $0.value) } ?? tr("Nothing logged yet"))
                        .font(Typo.jakarta(28, .heavy)).foregroundStyle(Brand.ink)
                    if let c = changeText(metric, BodyLog.change(log, metric, days: 30, now: Int64(Date().timeIntervalSince1970 * 1000))) {
                        Text(c).font(Typo.body).foregroundStyle(Brand.muted)
                    }
                    if series.count >= 2 {
                        Chart(series.suffix(30)) { e in
                            LineMark(x: .value("Date", Date(timeIntervalSince1970: Double(e.takenAt) / 1000)), y: .value(metric.label, metric.toDisplay(e.value)))
                                .foregroundStyle(Brand.blue)
                            PointMark(x: .value("Date", Date(timeIntervalSince1970: Double(e.takenAt) / 1000)), y: .value(metric.label, metric.toDisplay(e.value)))
                                .foregroundStyle(Brand.blue)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 160)
                    } else if series.count == 1 {
                        Text(tr("Log one more to see the trend.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    Button { adding = true } label: {
                        Label(tr("Log {0}", metric.label.lowercased()), systemImage: "plus")
                            .font(Typo.headline).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Brand.blue, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                if !series.isEmpty {
                    Text(tr("HISTORY")).font(Typo.caps).foregroundStyle(Brand.muted)
                }
                ForEach(series.reversed()) { e in
                    HStack {
                        Text(dayText(e.takenAt)).font(Typo.body).foregroundStyle(Brand.ink)
                        Spacer()
                        Text(BodyLog.format(metric, e.value)).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                        Button { model.deleteBody(e.id) } label: {
                            Image(systemName: "trash").foregroundStyle(Brand.muted).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(tr("Delete"))
                    }
                    .padding(.leading, 4)
                }
                Text(tr("Stays on your phone. Logging a bodyweight also keeps your starting-weight estimates current."))
                    .font(Typo.small).foregroundStyle(Brand.muted).padding(.top, 8)
            }
            .padding(16)
        }
        .background(Brand.page)
        .navigationTitle(tr("Body"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding) { AddBodySheet(metric: metric) }
    }
}

private struct AddBodySheet: View {
    let metric: BodyMetric
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date()
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("\(metric.label) (\(metric.unit()))", text: $text).keyboardType(.decimalPad)
                    DatePicker(tr("Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                }
                if let error { Text(error).font(Typo.small).foregroundStyle(Brand.down) }
            }
            .navigationTitle(tr("Log {0}", metric.label.lowercased()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        error = model.addBody(metric, shown: Double(text.replacingOccurrences(of: ",", with: ".")), takenAt: date)
                        if error == nil { dismiss() }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
