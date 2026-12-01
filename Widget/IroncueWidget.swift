import SwiftUI
import WidgetKit

/// Same shape as WidgetSnapshot in the app (WidgetBridge.swift).
struct TodaySnapshot: Codable {
    var label: String
    var title: String
    var muscles: String
    var workouts: Int
    var target: Int
    var weekText: String

    static let empty = TodaySnapshot(label: "IRONCUE", title: "Open Ironcue to plan today", muscles: "", workouts: 0, target: 0, weekText: "this week")

    static func load() -> TodaySnapshot {
        guard let d = UserDefaults(suiteName: "group.com.ironcue.app")?.data(forKey: "today"),
              let s = try? JSONDecoder().decode(TodaySnapshot.self, from: d) else { return .empty }
        return s
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: TodaySnapshot
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: TodaySnapshot(label: "TODAY · ABOUT 50 MIN", title: "Pull day", muscles: "Back · Biceps", workouts: 2, target: 4, weekText: "this week"))
    }
    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : TodayEntry(date: .now, snapshot: .load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        // The app reloads the widget whenever it goes to the background.
        completion(Timeline(entries: [TodayEntry(date: .now, snapshot: .load())], policy: .never))
    }
}

struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family
    private let pale = Color(red: 0xC9 / 255, green: 0xDA / 255, blue: 0xFF / 255)

    var body: some View {
        let s = entry.snapshot
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s.label).font(.system(size: 11, weight: .bold)).foregroundStyle(pale).lineLimit(1)
                Text(s.title).font(.system(size: family == .systemSmall ? 18 : 22, weight: .heavy)).foregroundStyle(.white).lineLimit(2)
                if !s.muscles.isEmpty { Text(s.muscles).font(.system(size: 12)).foregroundStyle(pale).lineLimit(1) }
                if family == .systemSmall, s.target > 0 {
                    Spacer(minLength: 0)
                    Text("\(s.workouts)/\(s.target) \(s.weekText)").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                }
            }
            if family != .systemSmall, s.target > 0 {
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 8)
                    Circle().trim(from: 0, to: min(1, Double(s.workouts) / Double(max(1, s.target))))
                        .stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(s.workouts)/\(s.target)").font(.system(size: 17, weight: .heavy)).foregroundStyle(.white)
                        Text(s.weekText).font(.system(size: 9, weight: .semibold)).foregroundStyle(pale)
                    }
                }
                .frame(width: 76, height: 76)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(s.workouts)/\(s.target) \(s.weekText)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(Color(red: 0x25 / 255, green: 0x63 / 255, blue: 0xEB / 255), for: .widget)
    }
}

@main
struct IroncueWidgets: WidgetBundle {
    var body: some Widget {
        IroncueWidget()
        WorkoutLiveActivity()
    }
}

struct IroncueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "IroncueToday", provider: TodayProvider()) { TodayWidgetView(entry: $0) }
            .configurationDisplayName("Ironcue")
            .description(NSLocalizedString("Today's workout and your weekly goal", comment: ""))
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
