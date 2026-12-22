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
    private let rose = Color(red: 0xF0 / 255, green: 0x63 / 255, blue: 0x7A / 255)
    private let muted = Color(red: 0xA8 / 255, green: 0xA9 / 255, blue: 0xB2 / 255)
    private static let bar: UIImage? = Bundle.main.url(forResource: "bar_low", withExtension: "webp").flatMap { try? Data(contentsOf: $0) }.flatMap { UIImage(data: $0) }

    var body: some View {
        let s = entry.snapshot
        let small = family == .systemSmall
        VStack(alignment: .leading, spacing: 4) {
            if small { Spacer(minLength: 0) }
            Text(s.label).font(.system(size: 11, weight: .bold)).foregroundStyle(rose).lineLimit(1)
            Text(s.title).font(.system(size: small ? 18 : 22, weight: .heavy)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8)
            if !small, !s.muscles.isEmpty { Text(s.muscles).font(.system(size: 12)).foregroundStyle(muted).lineLimit(1) }
            if s.target > 0 { Text("\(s.workouts)/\(s.target) \(s.weekText)").font(.system(size: 13, weight: .semibold)).foregroundStyle(muted) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.trailing, small ? 0 : 110)
        .containerBackground(for: .widget) {
            ZStack(alignment: small ? .topTrailing : .trailing) {
                Color(red: 0x16 / 255, green: 0x17 / 255, blue: 0x1B / 255)
                if let bar = Self.bar { Image(uiImage: bar).resizable().scaledToFit().frame(width: small ? 130 : 190).offset(x: small ? 24 : 30, y: small ? -10 : 0) }
            }
        }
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
