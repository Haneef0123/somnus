import XCTest

/// Smoke tests for the three states. Launch arguments pick the state: `-hasConnected`
/// is read by UserDefaults (skips onboarding), `-mockEmpty` empties the mock data.
final class SomnusUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    @MainActor
    func testFirstLaunchShowsOnboarding() {
        let app = launch(["-hasConnected", "NO"])
        XCTAssertTrue(app.buttons["Connect Health"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testConnectedShowsScoreAndTrends() {
        let app = launch(["-hasConnected", "YES"])
        XCTAssertTrue(app.staticTexts["Total sleep"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Recovery score"].exists)
        app.tabBars.buttons["Trends"].tap()
        XCTAssertTrue(app.staticTexts["Sleep duration"].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "trends-7-days")
        app.buttons["30 days"].tap()
        attachScreenshot(of: app, named: "trends-30-days")
        app.tabBars.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts["Active energy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Strain"].exists)
        attachScreenshot(of: app, named: "activity")
    }

    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testNoDataShowsOpenSettings() {
        let app = launch(["-hasConnected", "YES", "-mockEmpty"])
        XCTAssertTrue(app.buttons["Open Settings"].waitForExistence(timeout: 5))
    }
}
