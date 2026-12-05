import Foundation
import Testing
@testable import VerbaCore

struct NoteWriterTests {
    let temp = TemporaryDirectory()
    let utc = TimeZone(identifier: "UTC")!
    let date = Date(timeIntervalSince1970: 1_796_474_760) // 2026-12-05 12:46 UTC

    @Test func fileNameFormat() {
        #expect(NoteWriter.fileName(for: date, timeZone: utc) == "Verba 2026-12-05 12.46.txt")
        #expect(NoteWriter.fileName(for: date, timeZone: utc, suffix: 2) == "Verba 2026-12-05 12.46 (2).txt")
    }

    @Test func writesPlainTextFile() throws {
        let writer = NoteWriter(directory: temp.url.appending(path: "Notes"))
        let url = try writer.write("Einkaufsliste:\n- Milch\n- Brot", date: date, timeZone: utc)
        #expect(url.lastPathComponent == "Verba 2026-12-05 12.46.txt")
        #expect(try String(contentsOf: url, encoding: .utf8) == "Einkaufsliste:\n- Milch\n- Brot\n")
    }

    @Test func neverOverwritesExistingNotes() throws {
        let writer = NoteWriter(directory: temp.url)
        let first = try writer.write("eins", date: date, timeZone: utc)
        let second = try writer.write("zwei", date: date, timeZone: utc)
        let third = try writer.write("drei", date: date, timeZone: utc)
        #expect(second.lastPathComponent == "Verba 2026-12-05 12.46 (2).txt")
        #expect(third.lastPathComponent == "Verba 2026-12-05 12.46 (3).txt")
        #expect(try String(contentsOf: first, encoding: .utf8) == "eins\n")
    }
}
