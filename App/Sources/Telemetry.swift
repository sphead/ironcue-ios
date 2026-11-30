import Foundation
import MetricKit
import Observation
import UIKit

/// Anonymous usage numbers and crash reports — only after the user says yes.
/// A random install id (not linked to the account), the days the app is used, how many workouts are finished,
/// and crash reports from Apple's MetricKit. Nothing about workouts, weights, body or health.
@MainActor
@Observable
final class Telemetry: NSObject {
    static let shared = Telemetry()

    enum Choice: String { case yes, no }
    /// nil = not asked yet.
    private(set) var choice: Choice?

    @ObservationIgnored private let defaults = UserDefaults.standard

    private override init() {
        super.init()
        choice = defaults.string(forKey: "telemetry.choice").flatMap(Choice.init(rawValue:))
        // Apple delivers crash reports to the app (usually on the next launch). Only sent if the user said yes.
        MXMetricManager.shared.add(self)
    }

    private var install: String {
        if let id = defaults.string(forKey: "telemetry.install") { return id }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(id, forKey: "telemetry.install")
        return id
    }

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "\(v) (\(b))"
    }

    func setChoice(_ yes: Bool) {
        let was = choice
        choice = yes ? .yes : .no
        defaults.set(choice!.rawValue, forKey: "telemetry.choice")
        if yes {
            appOpened()
        } else if was == .yes {
            // Turned off: delete what this install sent, and start fresh if turned on again.
            let id = install
            defaults.removeObject(forKey: "telemetry.install")
            defaults.removeObject(forKey: "telemetry.lastPingDay")
            Task { _ = await Self.post("/v1/t/forget", ["install": id]) }
        }
    }

    /// Once per day at most.
    func appOpened() {
        guard choice == .yes else { return }
        let day = Int(Date().timeIntervalSince1970 / 86_400)
        guard defaults.integer(forKey: "telemetry.lastPingDay") != day else { return }
        Task {
            if await ping(workouts: 0) { defaults.set(day, forKey: "telemetry.lastPingDay") }
        }
    }

    func workoutFinished() {
        guard choice == .yes else { return }
        Task {
            if await ping(workouts: 1) { defaults.set(Int(Date().timeIntervalSince1970 / 86_400), forKey: "telemetry.lastPingDay") }
        }
    }

    private func ping(workouts: Int) async -> Bool {
        await Self.post("/v1/t/ping", ["install": install, "platform": "ios", "version": version, "workouts": workouts])
    }

    fileprivate func send(crash d: MXCrashDiagnostic) {
        guard choice == .yes else { return }
        var parts: [String] = []
        if let t = d.exceptionType { parts.append("exception \(t)") }
        if let c = d.exceptionCode { parts.append("code \(c)") }
        if let s = d.signal { parts.append("signal \(s)") }
        if let r = d.terminationReason { parts.append(r) }
        let message = parts.isEmpty ? "crash" : parts.joined(separator: " · ")
        let stack = String(decoding: d.callStackTree.jsonRepresentation(), as: UTF8.self)
        let body: [String: Any] = [
            "install": install, "platform": "ios", "kind": "crash",
            "version": "\(d.metaData.applicationBuildVersion)",
            "os": d.metaData.osVersion, "device": d.metaData.deviceType,
            "message": String(message.prefix(500)), "stack": String(stack.prefix(8000)),
        ]
        Task { _ = await Self.post("/v1/t/crash", body) }
    }

    private static func post(_ path: String, _ body: [String: Any]) async -> Bool {
        var r = URLRequest(url: IroncueAPI.base.appendingPathComponent(path))
        r.httpMethod = "POST"
        r.timeoutInterval = 10
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (_, resp) = try? await URLSession.shared.data(for: r) else { return false }
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
    }
}

extension Telemetry: MXMetricManagerSubscriber {
    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let crashes = payloads.flatMap { $0.crashDiagnostics ?? [] }
        guard !crashes.isEmpty else { return }
        Task { @MainActor in for c in crashes.prefix(10) { Telemetry.shared.send(crash: c) } }
    }
}
