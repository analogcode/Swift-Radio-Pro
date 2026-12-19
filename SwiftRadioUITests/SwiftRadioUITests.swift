//
//  SwiftRadioUITests.swift
//  SwiftRadioUITests
//
//  Created by Jonah Stiennon on 12/3/15.
//  Copyright © 2015 matthewfecher.com. All rights reserved.
//

import XCTest

/// Exercises the real SwiftUI shell and the streaming adapter on the iOS 27 simulator.
@MainActor final class SwiftRadioUITests: XCTestCase {

    // Read the rendered list after the catalog loads.
    // The usable space can be smaller than the window because of safe-area insets.
    private func usesTwoPanes(_ app: XCUIApplication) -> Bool {
        app.collectionViews["wideStationList"].firstMatch.exists
    }

    #if DUO_FOLD_TEST
    // Run on an open Duo with OTHER_SWIFT_FLAGS="$(inherited) -DDUO_FOLD_TEST".
    // Close in Device Hub at fold-now, then open again at unfold-now.
    func testDuoFoldDuringPlayback() throws {
        continueAfterFailure = false
        let app = fixtureApp()
        try XCTSkipUnless(usesTwoPanes(app), "Start on the unfolded Duo")
        let options = app.buttons["playerOptions"].firstMatch
        let route = app.buttons["AirPlay"].firstMatch
        XCTAssertFalse(options.exists)
        XCTAssertFalse(route.exists)
        func checkLowerActions() {
            let bounds = app.windows.firstMatch.frame
            XCTAssertTrue(options.isHittable)
            XCTAssertTrue(bounds.contains(options.frame))
            XCTAssertTrue(route.exists)
            XCTAssertTrue(route.isHittable)
            XCTAssertTrue(bounds.contains(route.frame))
            XCTAssertEqual(route.frame.midX, options.frame.midX, accuracy: 2)
            XCTAssertLessThan(route.frame.maxY, options.frame.minY)
            XCTAssertGreaterThan(options.frame.midY, bounds.maxY - bounds.height * 0.25)
            // Run this scenario in Device Hub’s default orientation (camera on the right).
            XCTAssertGreaterThan(options.frame.midX, bounds.maxX - 80)
        }
        app.collectionViews.firstMatch.staticTexts["Absolute Country Hits"].firstMatch.tap()
        let transport = app.buttons["playerTransport"].firstMatch
        assertLabel("Stop", on: transport)
        checkLowerActions()
        capture("fold-now", app: app)
        let bar = app.otherElements["popupBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 110))
        assertLabel("Stop", on: app.buttons["playbackToggle"].firstMatch)
        capture("fold-mini", app: app)
        openPopup(app)
        assertLabel("Stop", on: transport)
        XCTAssertTrue(transport.isHittable)
        checkLowerActions()
        let player = app.descendants(matching: .any)["nowPlayingContent"].firstMatch
        let station = player.staticTexts["Absolute Country Hits"].firstMatch
        XCTAssertTrue(station.waitForExistence(timeout: 5))
        capture("fold-expanded", app: app)
        transport.tap()
        assertLabel("Play", on: transport)
        transport.tap()
        assertLabel("Stop", on: transport)
        capture("unfold-now", app: app)
        XCTAssertTrue(app.collectionViews["wideStationList"].firstMatch.waitForExistence(timeout: 110))
        assertLabel("Stop", on: transport)
        XCTAssertTrue(transport.isHittable)
        XCTAssertFalse(bar.exists)
        XCTAssertTrue(station.waitForExistence(timeout: 5))
        checkLowerActions()
        capture("fold-back", app: app)
    }
    #endif

    func testWidePlaybackBesideList() throws {
        continueAfterFailure = false
        let app = fixtureApp()
        // Full-size windows with ample clearance must actually show the second pane.
        // Borderline windows use the rendered layout to account for safe areas.
        let window = app.windows.firstMatch.frame
        if window.width >= 740 && window.height >= 660 {
            XCTAssertTrue(usesTwoPanes(app), "A full-size wide window must show the player pane")
        }
        try XCTSkipUnless(usesTwoPanes(app), "Requires a wide window")
        XCTAssertTrue(app.staticTexts["Choose a station"].waitForExistence(timeout: 10))
        capture("wide-ready", app: app)
        let station = app.collectionViews.firstMatch.staticTexts["Absolute Country Hits"].firstMatch
        station.tap()
        let transport = app.buttons["playerTransport"].firstMatch
        assertLabel("Stop", on: transport)
        XCTAssertTrue(station.isHittable)
        XCTAssertTrue(transport.isHittable)
        XCTAssertFalse(app.collectionViews.firstMatch.frame.intersects(transport.frame))
        station.tap()
        XCTAssertTrue(transport.isHittable)
        XCTAssertFalse(app.buttons["playbackToggle"].exists)
        XCTAssertFalse(app.buttons["showNowPlaying"].exists)
        capture("wide-playing", app: app)
        transport.tap()
        assertLabel("Play", on: transport)
        station.tap()
        assertLabel("Stop", on: transport)
        app.buttons["Previous station"].tap()
        assertLabel("Pause", on: transport)
        let slider = app.sliders["playbackSeek"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10))
        slider.adjust(toNormalizedSliderPosition: 0.5)
        transport.tap()
        assertLabel("Play", on: transport)
        capture("wide-paused", app: app)
        app.staticTexts["AZ Rock Radio"].firstMatch.tap()
        assertLabel("Stop", on: transport)
        XCTAssertFalse(slider.exists)
        XCTAssertTrue(app.buttons["playerOptions"].isHittable)
    }

    /// Cheap smoke test for CI: the bundled catalog renders under a large title and nothing plays yet.
    func testStationsListRenders() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        let station = app.staticTexts["Absolute Country Hits"].firstMatch
        XCTAssertTrue(station.waitForExistence(timeout: 30))
        XCTAssertEqual(app.collectionViews.firstMatch.cells.count, 6)

        let navigationBar = app.navigationBars["Swift Radio"]
        XCTAssertTrue(navigationBar.exists)
        // A large title is laid out below the bar buttons, so it is taller than a compact one.
        let title = navigationBar.staticTexts["Swift Radio"].firstMatch
        XCTAssertTrue(title.exists)
        XCTAssertGreaterThan(title.frame.height, 30)

        XCTAssertFalse(app.otherElements["popupBar"].exists, "The bar appears only after a selection")
        capture("stations-list", app: app)
    }

    /// Full shell flow: select a station, open the popup, close it, then pull to refresh.
    func testPopupNavigationAndRefresh() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        let station = app.staticTexts["Absolute Country Hits"].firstMatch
        XCTAssertTrue(station.waitForExistence(timeout: 30))
        try XCTSkipIf(usesTwoPanes(app), "Compact popup contract")
        XCTAssertEqual(app.collectionViews.firstMatch.cells.count, 6)
        XCTAssertTrue(app.navigationBars["Swift Radio"].exists)
        XCTAssertFalse(app.buttons["playbackToggle"].exists)
        capture("list", app: app)

        // Selecting a station raises the popup bar and starts the live stream.
        station.tap()
        let toggle = app.buttons["playbackToggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 30))
        let playingLive = NSPredicate(format: "label == %@", "Stop")
        expectation(for: playingLive, evaluatedWith: toggle)
        waitForExpectations(timeout: 60)
        capture("popup-bar", app: app)

        // Open the popup from the bar's leading half, clear of the transport button.
        let bar = app.otherElements["popupBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        // The adaptive player exposes a ScrollView; don't couple the contract to XCUI's
        // element classification of the container (the old fixed ZStack was an Other).
        let content = app.descendants(matching: .any)["nowPlayingContent"].firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["playerTransport"].isHittable)
        capture("popup-open", app: app)

        // Drag the artwork down past the dismissal threshold to close the popup.
        content.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.1,
                   thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(app.navigationBars["Swift Radio"].waitForExistence(timeout: 10))
        XCTAssertTrue(station.waitForExistence(timeout: 10))
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "Closing the popup restores the bar")
        capture("popup-closed", app: app)

        // Pull to refresh reloads the catalog without tearing down the popup bar.
        app.collectionViews.firstMatch.swipeDown(velocity: .slow)
        XCTAssertTrue(station.waitForExistence(timeout: 15))
        XCTAssertEqual(app.collectionViews.firstMatch.cells.count, 6)
        XCTAssertTrue(toggle.exists, "Refresh must keep the popup/navigation shell mounted")
        capture("after-refresh", app: app)
    }

    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Real UI + deterministic engine: transitions are independent of stream availability.
    func testStopResumeMarqueeAndReopen() throws {
        executionTimeAllowance = 180
        continueAfterFailure = false
        let app = fixtureApp()
        try XCTSkipIf(usesTwoPanes(app), "Compact popup contract")
        app.staticTexts["Absolute Country Hits"].firstMatch.tap()
        let toggle = app.buttons["playbackToggle"].firstMatch
        assertLabel("Stop", on: toggle)
        let indicator = app.buttons["showNowPlaying"].firstMatch
        XCTAssertTrue(indicator.waitForExistence(timeout: 10))
        assertMoves(indicator, "The toolbar equalizer animates while playing")
        capture("live-playing-indicators", app: app)
        toggle.tap()
        assertLabel("Play", on: toggle)
        assertGone(indicator, "The equalizer leaves the toolbar when playback stops")
        capture("live-stopped-indicators", app: app)
        toggle.tap()
        assertLabel("Stop", on: toggle)
        openPopup(app)
        let title = app.staticTexts["nowPlayingTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        // The fixture title is longer than the screen, so a working marquee must move.
        XCTAssertTrue(title.label.contains("deliberately long"))
        assertMoves(title, "The long title scrolls")
        app.buttons["playerTransport"].tap()
        assertLabel("Play", on: app.buttons["playerTransport"])
        closePopup(app)
        assertGone(indicator, "No equalizer while stopped")
        openPopup(app)
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        assertMoves(title, "The marquee restarts when the popup reopens")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        assertMoves(title, "The marquee restarts after returning to the foreground")
        capture("marquee-foreground", app: app)
    }

    func testFilePauseSeekAndShareReturnToPlayer() throws {
        continueAfterFailure = false
        executionTimeAllowance = 180
        let app = fixtureApp()
        let station = app.staticTexts["MP3 file sample"].firstMatch
        if !station.isHittable { app.collectionViews.firstMatch.swipeUp() }
        let wide = usesTwoPanes(app)
        station.tap()
        let toggle = app.buttons[wide ? "playerTransport" : "playbackToggle"].firstMatch
        // A cold CI simulator can spend over 25 seconds compiling its first graphics pipeline
        // on the main thread. Allow that one-time setup before exercising transport transitions.
        assertLabel("Pause", on: toggle, timeout: 60)
        toggle.tap()
        assertLabel("Play", on: toggle)
        assertGone(app.buttons["showNowPlaying"].firstMatch, "The equalizer leaves the toolbar when paused")
        capture("file-paused-indicators", app: app)
        if !wide { openPopup(app) }
        let slider = app.sliders["playbackSeek"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10))
        // The paused fixture starts at zero with a 10-point thumb. XCUI's
        // normalized adjustment can release before a busy simulator tracks the drag.
        XCTAssertTrue(slider.isHittable)
        let start = slider.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: 5, dy: 0))
        let middle = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.5, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.5)
        assertLabel("Pause", on: app.buttons["playerTransport"])
        let elapsed = app.staticTexts["playbackElapsed"].label.split(separator: ":").compactMap { Int($0) }
        XCTAssertEqual(elapsed.count, 2)
        let seconds = elapsed.count == 2 ? elapsed[0] * 60 + elapsed[1] : -1
        // XCUI's normalized drag is approximate; exact engine seek values are core-tested.
        XCTAssertGreaterThanOrEqual(seconds, 75)
        XCTAssertLessThanOrEqual(seconds, 105)
        capture("file-seek-completed", app: app)
        // Repeat cancellation: the second presentation must not reuse stale sheet state.
        for iteration in 1...2 {
            app.buttons["playerOptions"].tap()
            let share = app.buttons["Share Now Playing"].firstMatch
            XCTAssertTrue(share.waitForExistence(timeout: 10))
            share.tap()
            let activity = app.otherElements["ActivityListView"].firstMatch
            XCTAssertTrue(activity.waitForExistence(timeout: 10))
            capture("share-presented-\(iteration)", app: app)
            try shareSheetCloseButton(app).tap()
            assertGone(activity, "Cancelling Share dismisses the activity sheet")
            // The share sheet's dismissal animation keeps the player covered for a moment after the
            // button already exists; wait for it to become hittable rather than asserting at once.
            let options = app.buttons["playerOptions"].firstMatch
            let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: options)
            XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: 10), .completed, "Options button is back after cancel")
            XCTAssertFalse(app.buttons["Share Now Playing"].exists, "Cancel returns to player, not Options")
            capture("share-returned-\(iteration)", app: app)
        }
    }

    func testLibraryLinkFeedbackAndReturn() throws {
        executionTimeAllowance = 180
        continueAfterFailure = false
        let app = fixtureApp()
        app.buttons["About Swift Radio"].firstMatch.tap()
        let list = app.collectionViews["aboutList"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let libraries = list.buttons["Open Source Libraries"].firstMatch
        for _ in 0..<3 {
            if libraries.isHittable { break }
            list.swipeUp()
        }
        XCTAssertTrue(libraries.isHittable)
        libraries.tap()
        // GitHub metadata is optional. The same repository row uses owner/name while
        // metadata loads or falls back, and the fetched name after a successful request.
        let library = app.buttons.containing(NSPredicate(
            format: "label IN %@", ["FRadioPlayer", "fethica/FRadioPlayer"])).firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 15))
        capture("library-disclosures", app: app)
        library.tap()
        let done = app.buttons.matching(NSPredicate(format: "label IN %@ OR identifier == %@", ["Done", "Close"], "CancelBarItemButton")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        capture("library-safari", app: app)
        done.tap()
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        XCTAssertTrue(library.isHittable)
    }

    private func fixtureApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-playback"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Absolute Country Hits"].firstMatch.waitForExistence(timeout: 30))
        return app
    }

    func testReselectionPreviousAndNext() throws {
        continueAfterFailure = false
        let app = fixtureApp()
        try XCTSkipIf(usesTwoPanes(app), "Compact popup contract")
        let station = app.staticTexts["Absolute Country Hits"].firstMatch
        // A held row dragged into scrolling must cancel, not start a station.
        station.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.3,
                      thenDragTo: app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
        // The fixture starts playback about 0.7 s after a selection, so wait past that.
        assertStaysAbsent(app.buttons["playbackToggle"].firstMatch, for: 1.5)
        app.collectionViews.firstMatch.swipeDown()
        XCTAssertTrue(station.isHittable)
        station.tap()
        let toggle = app.buttons["playbackToggle"].firstMatch
        assertLabel("Stop", on: toggle)
        toggle.tap()
        assertLabel("Play", on: toggle)
        station.tap() // Selecting the stopped current row resumes, without opening the popup.
        assertLabel("Stop", on: toggle)
        XCTAssertFalse(app.buttons["playerTransport"].exists)
        station.tap() // Selecting the playing current row opens the popup.
        let transport = app.buttons["playerTransport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 10))
        app.buttons["Previous station"].tap() // First wraps to the file sample.
        assertLabel("Pause", on: transport)
        XCTAssertTrue(app.sliders["playbackSeek"].waitForExistence(timeout: 5))
        capture("previous-wraps-to-file", app: app)
        app.buttons["Next station"].tap()
        assertLabel("Stop", on: transport)
        assertGone(app.sliders["playbackSeek"].firstMatch, "Live streams have no scrubber")
        capture("next-wraps-to-live", app: app)
    }

    // Safari's remote view startup and accessibility queries can consume much of CI's
    // per-test allowance. Keep its handoff/return contract independent of transport coverage.
    func testWebsiteHandoffReturnsToStationList() throws {
        continueAfterFailure = false
        let app = fixtureApp()
        let station = app.staticTexts["Absolute Country Hits"].firstMatch
        let wide = usesTwoPanes(app)
        station.tap()
        let toggle = app.buttons[wide ? "playerTransport" : "playbackToggle"].firstMatch
        assertLabel("Stop", on: toggle)
        if !wide { station.tap() }
        let transport = app.buttons["playerTransport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 10))
        XCTAssertTrue(transport.isHittable)
        // The transport enters the viewport before the last row of the expanding player.
        // Wait for the entire Options target before asking XCTest to hit-test that row.
        let options = app.buttons["playerOptions"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 10))
        let bounds = app.windows.firstMatch.frame
        let inside = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let element = object as? XCUIElement else { return false }
            let frame = element.frame
            return !frame.isEmpty && bounds.contains(frame)
        }, object: options)
        XCTAssertEqual(XCTWaiter.wait(for: [inside], timeout: 10), .completed)
        XCTAssertTrue(options.isHittable)
        if !wide {
            XCTAssertEqual(XCTWaiter.wait(for: collapsedPlayerExpectations(app), timeout: 1), .timedOut,
                           "An open player must fail the collapsed-state check")
        }
        options.tap()
        let website = app.buttons["Station Website"].firstMatch
        XCTAssertTrue(website.waitForExistence(timeout: 10))
        website.tap()
        let close = app.buttons.matching(NSPredicate(format: "label IN %@ OR identifier == %@", ["Done", "Close"], "CancelBarItemButton")).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        capture("options-website-handoff", app: app)
        close.tap()
        XCTAssertTrue(app.navigationBars["Swift Radio"].waitForExistence(timeout: 10))
        XCTAssertTrue(toggle.isHittable)
        if wide {
            XCTAssertTrue(app.collectionViews.firstMatch.cells.firstMatch.isHittable)
            XCTAssertTrue(options.isHittable)
        } else {
            // LNPopupUI may retain closed content in the accessibility tree. Check the
            // interactive presentation, rather than requiring its views to be destroyed.
            XCTAssertEqual(XCTWaiter.wait(for: collapsedPlayerExpectations(app), timeout: 10), .completed,
                           "Closing the website returns to an interactive list and collapsed player")
        }
        capture("website-returned-to-list", app: app)
    }

    private func collapsedPlayerExpectations(_ app: XCUIApplication) -> [XCTNSPredicateExpectation] {
        let controls: [(XCUIElement, Bool)] = [
            (app.staticTexts["Absolute Country Hits"].firstMatch, true),
            (app.buttons["playbackToggle"].firstMatch, true),
            (app.buttons["playerTransport"].firstMatch, false),
            (app.buttons["playerOptions"].firstMatch, false)
        ]
        return controls.map { element, hittable in
            XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == %@", NSNumber(value: hittable)),
                                      object: element)
        }
    }

    /// Motion is asserted by comparing element screenshots over time. Polling instead of one fixed
    /// delay keeps the test fast when the animation is running and bounded when it is not.
    private func assertMoves(_ element: XCUIElement, _ message: String, within timeout: TimeInterval = 5,
                             file: StaticString = #filePath, line: UInt = #line) {
        // Let presentation transitions and artwork crossfades finish so they are not read as motion.
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        let first = element.screenshot().pngRepresentation
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            if element.screenshot().pngRepresentation != first { return }
        }
        XCTFail(message, file: file, line: line)
    }

    private func assertHittable(_ element: XCUIElement, _ name: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        let deadline = ProcessInfo.processInfo.systemUptime + 15
        while !element.isHittable {
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                XCTFail("\(name) must be tappable", file: file, line: line)
                return
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        }
    }

    /// Waits for removal instead of checking right after a state change, which races the toolbar
    /// and popup transitions.
    private func assertGone(_ element: XCUIElement, _ message: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        // A single accessibility query can outlast the wait on a busy simulator.
        // Check the element itself even if the query took longer than the deadline.
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        while element.exists {
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                XCTFail(message, file: file, line: line)
                return
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        }
    }

    private func assertStaysAbsent(_ element: XCUIElement, for duration: TimeInterval,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let appears = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [appears], timeout: duration), .timedOut, file: file, line: line)
    }

    /// The activity container can exist before its remote content finishes rendering on CI.
    /// Never mistake the popup's covered Close button for a ready share-sheet control.
    private func shareSheetCloseButton(_ app: XCUIApplication,
                                       file: StaticString = #filePath, line: UInt = #line) throws -> XCUIElement {
        // The share controls live in a remote process. Binding a mixed app/remote query by index
        // can count both Close buttons, then resolve index 1 against just the remote match.
        let close = app.buttons["header.closeButton"].firstMatch
        // The remote sheet can report a hittable button while still sliding down
        // from the top edge. Wait for two matching frames before targeting it.
        let deadline = ProcessInfo.processInfo.systemUptime + 60
        var previous: CGRect?
        while ProcessInfo.processInfo.systemUptime < deadline {
            if close.exists && close.isHittable {
                let frame = close.frame
                if !frame.isEmpty, frame == previous, app.windows.firstMatch.frame.contains(frame) { return close }
                previous = frame
            } else {
                previous = nil
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        }
        capture("share-close-unavailable", app: app)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "share-close-unavailable-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        return try XCTUnwrap(nil as XCUIElement?, "Share must render a hittable close control before cancellation",
                             file: file, line: line)
    }

    private func assertLabel(_ label: String, on element: XCUIElement, timeout: TimeInterval = 15,
                             file: StaticString = #filePath, line: UInt = #line) {
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: timeout), .completed, file: file, line: line)
    }

    private func openPopup(_ app: XCUIApplication) {
        let bar = app.otherElements["popupBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["playerTransport"].waitForExistence(timeout: 10))
    }

    private func closePopup(_ app: XCUIApplication) {
        let content = app.descendants(matching: .any)["nowPlayingContent"].firstMatch
        content.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.1,
                   thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(app.navigationBars["Swift Radio"].waitForExistence(timeout: 10))
    }

    /// Layout/navigation do not need a remote stream to become ready. Keep this regression
    /// separate from the live-playback integration test so a station outage cannot mask it.
    func testPlayerControlsFitAndOptionsNavigate() throws {
        executionTimeAllowance = 180
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let station = app.staticTexts["MP3 file sample"].firstMatch
        XCTAssertTrue(station.waitForExistence(timeout: 30))
        if !station.isHittable { app.collectionViews.firstMatch.swipeUp() }
        let wide = usesTwoPanes(app)
        station.tap()
        if !wide {
            let indicator = app.buttons["showNowPlaying"]
            XCTAssertTrue(indicator.waitForExistence(timeout: 10))
            XCTAssertTrue(app.otherElements["popupBar"].firstMatch.waitForExistence(timeout: 10))
            capture("popup-bar-collapsed", app: app)
            indicator.tap()
        }
        let transport = app.buttons["playerTransport"]
        let options = app.buttons["playerOptions"]
        XCTAssertTrue(transport.waitForExistence(timeout: 10))
        XCTAssertTrue(transport.isHittable)
        XCTAssertTrue(options.isHittable, "Options must not overflow the popup's screen bounds")
        // On the unfolded Duo app.frame can report portrait coordinates for a landscape window.
        let bounds = app.windows.firstMatch.frame
        XCTAssertTrue(bounds.contains(transport.frame))
        XCTAssertTrue(bounds.contains(options.frame), "Options \(options.frame) within \(bounds)")
        capture("player-controls-visible", app: app)
        options.tap()
        let info = app.buttons["About Station"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        // The sheet's height is measured from its content; the capture shows whether it clips or gaps.
        let share = app.buttons["Share Now Playing"].firstMatch
        // Concurrent hit tests can block each other on the iOS 18 simulator.
        assertHittable(info, "About Station")
        assertHittable(share, "Share Now Playing")
        XCTAssertTrue(bounds.contains(share.frame), "The last option \(share.frame) must fit within \(bounds)")
        capture("options-sheet", app: app)
        info.tap()
        XCTAssertTrue(app.navigationBars["About Station"].waitForExistence(timeout: 10),
                      "The station push must run after options and popup have dismissed")
        let website = app.buttons["stationWebsite"].firstMatch
        XCTAssertTrue(website.waitForExistence(timeout: 10))
        assertHittable(website, "Station Website")
        capture("station-info-from-options", app: app)

        if wide {
            // The player stays visible beside the detail screen. Requesting the same
            // station twice must still leave the list only one Back tap away.
            options.tap()
            XCTAssertTrue(info.waitForExistence(timeout: 5))
            info.tap()
            assertGone(share, "Options should close after the second request")
            let back = app.buttons["BackButton"].firstMatch
            if back.isHittable { back.tap() } else { app.navigationBars["About Station"].buttons.firstMatch.tap() }
            XCTAssertTrue(app.collectionViews["wideStationList"].firstMatch.waitForExistence(timeout: 5))
            assertGone(website, "One Back tap should leave station details")
        }
    }

    func testAboutFeaturesNavigationAndDismissal() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let about = app.buttons["About Swift Radio"].firstMatch
        XCTAssertTrue(about.waitForExistence(timeout: 30))
        about.tap()
        let introduction = app.staticTexts["aboutIntroduction"]
        XCTAssertTrue(introduction.waitForExistence(timeout: 10))
        XCTAssertTrue(app.windows.firstMatch.frame.contains(introduction.frame))
        capture("about-introduction", app: app)
        app.buttons["Features"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Features"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Swift Codebase"].exists)
        capture("about-features", app: app)
        // On the Duo outer display, Back lives in the side rail outside the navigation bar.
        let back = app.buttons["BackButton"].firstMatch
        if back.isHittable { back.tap() } else { app.navigationBars["Features"].buttons.firstMatch.tap() }
        // On iPad the station catalog remains in the accessibility tree behind this sheet.
        let list = app.collectionViews["aboutList"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let logo = list.images["aboutFooterLogo"].firstMatch
        for _ in 0..<4 {
            if logo.isHittable { break }
            list.swipeUp()
        }
        XCTAssertTrue(logo.isHittable)
        let versionRow = list.cells.containing(.staticText, identifier: "App Version").firstMatch
        XCTAssertTrue(versionRow.exists)
        let footerGap = logo.frame.minY - versionRow.frame.maxY
        XCTAssertGreaterThanOrEqual(footerGap, 16)
        XCTAssertLessThanOrEqual(footerGap, 56, "Do not double up grouped-section and footer padding")
        capture("about-footer-spacing", app: app)
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(app.navigationBars["Swift Radio"].waitForExistence(timeout: 10))
    }
}
