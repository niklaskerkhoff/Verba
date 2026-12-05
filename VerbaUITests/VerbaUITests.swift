import AppKit
import CoreGraphics
import XCTest

/// End-to-end tests: Verba inserts text into the VerbaTestHost app.
///
/// Verba runs in UI test mode (`-VerbaUITestTranscript`): it plays a fixture
/// file instead of using the microphone and returns a fixed transcript. The
/// tests need:
/// - an unlocked screen and UI automation enabled for Xcode,
/// - Accessibility permission for the Verba build under test.
/// They skip otherwise. The general pasteboard is saved and restored.
@MainActor
final class VerbaUITests: XCTestCase {
    static let transcript = "Hallo aus dem UI-Test."
    var verba: XCUIApplication!
    var host: XCUIApplication!
    private var savedPasteboard: [[NSPasteboard.PasteboardType: Data]] = []

    static var fixtureAudio: String {
        URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "VerbaCore/Tests/Fixtures/de_short.m4a")
            .path
    }

    /// History and notes of the app under test go to the project's
    /// throwaway folder, never to the Desktop.
    static var dataDirectory: String {
        URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "TestOutput/UITests")
            .path
    }

    static var testHostURL: URL {
        // .../Debug/VerbaUITests-Runner.app/Contents/PlugIns/VerbaUITests.xctest
        Bundle(for: VerbaUITests.self).bundleURL
            .deletingLastPathComponent() // PlugIns
            .deletingLastPathComponent() // Contents
            .deletingLastPathComponent() // VerbaUITests-Runner.app
            .deletingLastPathComponent() // Debug
            .appending(path: "VerbaTestHost.app")
    }

    static var isScreenLocked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
        return (session["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }

    /// Launches Verba (UI test mode) and the test host. Called by every test.
    private func start() throws {
        continueAfterFailure = false
        try XCTSkipIf(Self.isScreenLocked, "The screen is locked; UI tests cannot run.")
        savePasteboard()
        addTeardownBlock { @MainActor [weak self] in
            self?.verba?.terminate()
            self?.host?.terminate()
            self?.restorePasteboard()
        }

        verba = XCUIApplication()
        verba.launchArguments = [
            "-VerbaDataDirectory", Self.dataDirectory,
            "-VerbaUITestTranscript", Self.transcript,
            "-VerbaUITestAudio", Self.fixtureAudio,
        ]
        verba.launch()

        host = XCUIApplication(url: Self.testHostURL)
        host.launch()
        XCTAssertTrue(host.windows.firstMatch.waitForExistence(timeout: 10))
    }

    // MARK: - Tests

    func testInsertsIntoNativeTextField() throws {
        try start()
        let field = host.textFields["nativeField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()

        try dictateAndInsert()

        XCTAssertTrue(host.staticTexts["nativeValue"].waitForValue(Self.transcript, timeout: 5)
            || (field.value as? String) == Self.transcript,
            "native field contains \(String(describing: field.value))")
    }

    func testInsertsIntoWebTextArea() throws {
        try start()
        let area = host.webViews.textViews.firstMatch
        XCTAssertTrue(area.waitForExistence(timeout: 10))
        area.click()

        try dictateAndInsert()

        let mirrored = host.staticTexts["webValue"]
        XCTAssertTrue(mirrored.waitForValue(Self.transcript, timeout: 5), "web textarea: \(mirrored.label)")
    }

    func testReadOnlyAreaShowsHintAndSavesNote() throws {
        try start()
        let readOnly = host.textViews["readOnlyTextView"]
        XCTAssertTrue(readOnly.waitForExistence(timeout: 5))
        readOnly.click()

        openBar()
        verba.typeKey(.return, modifierFlags: [])
        let hint = verba.staticTexts["NoTextFieldHint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 10), "expected the no-text-field hint")
        XCTAssertTrue(verba.buttons["InsertAnyway"].exists || !isAccessibilityTrusted)

        // Second Enter saves a note (into TestOutput/UITests/Notes) and closes the bar.
        verba.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
    }

    func testEscapeCancels() throws {
        try start()
        host.textFields["nativeField"].click()
        openBar()
        let placeholder = verba.descendants(matching: .any)["BarPlaceholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5))
        verba.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(placeholder.waitForNonExistence(timeout: 5))
        XCTAssertEqual(host.textFields["nativeField"].value as? String ?? "", "")
    }

    // MARK: - Helpers

    private var isAccessibilityTrusted: Bool {
        !verba.staticTexts["NoTextFieldHint"].label.contains("Accessibility")
    }

    /// Presses the global hotkey (Control-Option-Space) while the test host is frontmost.
    private func openBar() {
        host.typeKey(" ", modifierFlags: [.control, .option])
        let bar = verba.windows.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the dictation bar did not open")
    }

    private func dictateAndInsert() throws {
        openBar()
        verba.typeKey(.return, modifierFlags: []) // stop + process
        let result = verba.descendants(matching: .any)["BarResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 10), "no result shown")

        let hint = verba.staticTexts["NoTextFieldHint"]
        if hint.exists, hint.label.contains("Accessibility") {
            verba.typeKey(.escape, modifierFlags: [])
            throw XCTSkip("Verba (Debug build) has no Accessibility permission.")
        }
        verba.typeKey(.return, modifierFlags: []) // insert
        XCTAssertTrue(result.waitForNonExistence(timeout: 5), "bar did not close")
    }

    private func savePasteboard() {
        savedPasteboard = (NSPasteboard.general.pasteboardItems ?? []).map { item in
            var data: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                data[type] = item.data(forType: type)
            }
            return data
        }
    }

    private func restorePasteboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let items = savedPasteboard.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        }
        if !items.isEmpty { pasteboard.writeObjects(items) }
    }
}

@MainActor
extension XCUIElement {
    func waitForValue(_ expected: String, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "label == %@ OR value == %@", expected, expected)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
