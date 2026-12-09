import XCTest

final class DashboardScrollPerformanceUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-startDemo", "-section", "home"]
        app.launch()
    }

    func testRepeatedHomeAndTransactionsScrollingAndTabReturn() {
        let homeScrollView = app.scrollViews.firstMatch
        let homeNavigationButton = app.buttons["Home"]
        let transactionsNavigationButton = app.buttons["Activity"]
        let safeToSpendTitle = app.staticTexts["SAFE-TO-SPEND TODAY"]

        XCTAssertTrue(homeScrollView.waitForExistence(timeout: 30), "Home scroll container did not appear.\n\(app.debugDescription)")
        XCTAssertTrue(homeNavigationButton.waitForExistence(timeout: 10), "Home navigation item did not appear.")
        XCTAssertTrue(safeToSpendTitle.waitForExistence(timeout: 10), "Safe-to-Spend card did not appear.")

        performRepeatedSwipes(on: homeScrollView, navigationButton: homeNavigationButton)

        XCTAssertTrue(transactionsNavigationButton.exists, "Transactions navigation item disappeared from Home.")
        transactionsNavigationButton.tap()

        let transactionsScrollView = app.scrollViews.firstMatch
        let transactionsTitle = app.staticTexts.matching(NSPredicate(format: "label == 'Transactions'")).firstMatch
        XCTAssertTrue(transactionsScrollView.waitForExistence(timeout: 15), "Transactions scroll container did not appear.")
        XCTAssertTrue(transactionsTitle.waitForExistence(timeout: 15), "Transactions list did not appear.")

        performRepeatedSwipes(on: transactionsScrollView, navigationButton: transactionsNavigationButton)

        XCTAssertTrue(homeNavigationButton.exists, "Home navigation item disappeared from Transactions.")
        homeNavigationButton.tap()

        XCTAssertTrue(homeScrollView.waitForExistence(timeout: 15), "Home did not return after switching tabs.")
        XCTAssertTrue(safeToSpendTitle.waitForExistence(timeout: 15), "Safe-to-Spend card did not return after switching tabs.")
    }

    func testRepeatedAppearanceChangesAndSameAppearanceSelection() {
        app.terminate()
        app.launchArguments = ["-startDemo", "-section", "settings"]
        app.launch()

        let settingsScrollView = app.scrollViews.firstMatch
        let appearanceMenu = app.buttons["Appearance"]
        XCTAssertTrue(settingsScrollView.waitForExistence(timeout: 30), "Settings scroll container did not appear.")
        XCTAssertTrue(appearanceMenu.waitForExistence(timeout: 15), "Appearance selector did not appear.")

        for _ in 0..<8 {
            if appearanceMenu.isHittable { break }
            settingsScrollView.swipeUp()
        }
        XCTAssertTrue(appearanceMenu.isHittable, "Appearance selector could not be brought into view.\n\(app.debugDescription)")

        for preference in ["Dark", "Light", "System"] {
            appearanceMenu.tap()
            let preferenceOption = app.buttons[preference]
            XCTAssertTrue(preferenceOption.waitForExistence(timeout: 10), "\(preference) appearance option did not appear.")
            preferenceOption.tap()
            XCTAssertEqual(appearanceMenu.value as? String, preference)

            appearanceMenu.tap()
            let alreadySelectedOption = app.buttons[preference]
            XCTAssertTrue(alreadySelectedOption.waitForExistence(timeout: 10))
            alreadySelectedOption.tap()
            XCTAssertEqual(appearanceMenu.value as? String, preference)
        }
    }

    private func performRepeatedSwipes(on scrollView: XCUIElement, navigationButton: XCUIElement) {
        for index in 0..<10 {
            let velocity: XCUIGestureVelocity = index.isMultiple(of: 2) ? .fast : .slow
            scrollView.swipeUp(velocity: velocity)
            XCTAssertTrue(scrollView.exists, "Scroll container disappeared after upward swipe \(index + 1).")
            XCTAssertTrue(navigationButton.exists, "Navigation changed unexpectedly during upward swipe \(index + 1).")

            scrollView.swipeDown(velocity: velocity)
            XCTAssertTrue(scrollView.exists, "Scroll container disappeared after downward swipe \(index + 1).")
            XCTAssertTrue(navigationButton.exists, "Navigation changed unexpectedly during downward swipe \(index + 1).")
        }
    }
}
