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
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = page; shot.lifetime = .keepAlways; add(shot)
            var tapped: [String] = [], seen = Set<String>()
            for _ in 0..<14 {
                guard app.state == .runningForeground else { break }
                // One picture of the page's buttons, so nothing can go missing while the robot is still choosing.
                guard let page = try? app.snapshot() else { sleep(1); continue }
                let screen = page.frame.insetBy(dx: 2, dy: 2)
                var found: [(String, CGPoint)] = []
                func look(_ e: XCUIElementSnapshot) {
                    if e.elementType == .keyboard { return }
                    let middle = CGPoint(x: e.frame.midX, y: e.frame.midY)
                    if e.elementType == .button, e.isEnabled, e.frame.width > 4, e.frame.height > 4, screen.contains(middle) { found.append((e.label + "|" + e.identifier, middle)) }
                    e.children.forEach(look)
                }
                look(page)
                guard let next = found.first(where: { !seen.contains($0.0) }) else { break }
                let name = String(next.0.prefix { $0 != "|" })
                seen.insert(next.0)
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: next.1.x, dy: next.1.y)).tap()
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
