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

