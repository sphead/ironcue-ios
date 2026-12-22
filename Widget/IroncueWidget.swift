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
    var piece: Data?
    var minutes: [Int]?
    var grooves: [Int]?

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

private let red = Color(red: 0xB8 / 255, green: 0x2A / 255, blue: 0x43 / 255)
private let page = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.106, green: 0.11, blue: 0.13, alpha: 1) : .white })

/// Small: the piece you're forging. Wide: today's workout as a strip, with the piece beside it.
struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family
    private var pic: UIImage? { entry.snapshot.piece.flatMap { UIImage(data: $0) }?.preparingThumbnail(of: CGSize(width: 360, height: 360)) }

    var body: some View {
        let s = entry.snapshot
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 2) {
                    if let pic { Image(uiImage: pic).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity) } else { Spacer() }
                    Text(s.title).font(.system(size: 15, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.8)
                    if s.target > 0 { Text("\(s.workouts)/\(s.target) \(s.weekText)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1) }
                }
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.label).font(.system(size: 11, weight: .bold)).foregroundStyle(red).lineLimit(1)
                        Text(s.title).font(.system(size: 22, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.7)
                        if let m = s.minutes, !m.isEmpty { strip(m) }
                        if s.target > 0 { Text("\(s.workouts)/\(s.target) \(s.weekText)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                    if let pic { Image(uiImage: pic).resizable().scaledToFit().frame(width: 104, height: 104) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(for: .widget) { page }
    }

    private func strip(_ m: [Int]) -> some View {
        GeometryReader { g in
            let total = CGFloat(m.reduce(0) { $0 + max($1, 1) }), w = g.size.width - 4 * CGFloat(m.count - 1)
            HStack(spacing: 4) {
                ForEach(Array(m.enumerated()), id: \.offset) { i, n in RoundedRectangle(cornerRadius: 5).fill(i == 0 ? red : red.opacity(0.42)).frame(width: max(2, w * CGFloat(max(n, 1)) / max(total, 1))) }
            }
        }
        .frame(height: 20).accessibilityHidden(true)
    }
}

/// The plate from your last workout, with your week in the middle.
struct PlateWidgetView: View {
    let entry: TodayEntry
    var body: some View {
        let s = entry.snapshot
        ZStack {
            Canvas { c, size in PlateDrawing.face(&c, size, s.grooves ?? [], nil); PlateDrawing.rim(&c, size) }.aspectRatio(1, contentMode: .fit)
            VStack(spacing: 0) {
                Text("\(s.workouts)/\(max(s.target, s.workouts))").font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                Text(s.weekText).font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.6).frame(width: 44)
            }
        }
        .containerBackground(for: .widget) { page }
    }
}

@main
struct IroncueWidgets: WidgetBundle {
    var body: some Widget {
        IroncueWidget()
        PlateWidget()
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

struct PlateWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "IroncuePlate", provider: TodayProvider()) { PlateWidgetView(entry: $0) }
            .configurationDisplayName(NSLocalizedString("Your plate", comment: ""))
            .description(NSLocalizedString("Your last workout as a plate, and your week", comment: ""))
            .supportedFamilies([.systemSmall])
    }
}
