import XCTest

/// Opens every page with test data and taps its buttons, one after the other. It fails when a page doesn't open or the app
/// stops. It can't judge the look, and it can't buy, sign in with Apple or read Apple Health.
final class RobotTests: XCTestCase {
    private var pages: [String] {
        let all = ProcessInfo.processInfo.environment["ROBOT_PAGES"] ?? ""
        return all.split(separator: " ").map(String.init)
    }

    func testTapEveryPage() {
        continueAfterFailure = true
        for page in pages {
            let app = XCUIApplication()
            let env = ProcessInfo.processInfo.environment
            app.launchArguments = ["-gallery", page, "-galleryToken", env["ROBOT_TOKEN"] ?? "", "-galleryUser", env["ROBOT_USER"] ?? "", "-AppleLanguages", "(en)", "-AppleLocale", "en_CA"]
            app.launch()
            guard app.wait(for: .runningForeground, timeout: 40) else { XCTFail("\(page): didn't open"); continue }
            sleep(6)
            var tapped: [String] = [], seen = Set<String>()
            for _ in 0..<14 {
                guard app.state == .runningForeground else { break }
                let keys = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.insetBy(dx: 0, dy: -60) : .null
                let buttons = app.buttons.allElementsBoundByIndex.prefix(40).filter { !keys.intersects($0.frame) }
                // A button not tapped yet; leaving the page is fine, the next look finds what's there.
                guard let b = buttons.first(where: { !seen.contains($0.label + "|" + $0.identifier) && $0.exists && $0.isEnabled && $0.isHittable }) else { break }
                let name = b.label, spot = b.frame
                seen.insert(name + "|" + b.identifier)
                // Tap the place, not the button: a button that leaves at that moment is no error.
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: spot.midX, dy: spot.midY)).tap()
                tapped.append(name)
                usleep(350_000)
                if app.state == .runningBackground || app.state == .runningBackgroundSuspended { app.activate(); sleep(1) }
                if app.state == .notRunning { XCTFail("\(page): the app stopped after \"\(name)\""); break }
            }
            print("ROBOT \(page): \(tapped.count) taps, \(app.state == .notRunning ? "STOPPED" : "ok")")
            fflush(stdout)
            app.terminate()
        }
        XCTAssertFalse(pages.isEmpty, "no pages given")
    }
}
