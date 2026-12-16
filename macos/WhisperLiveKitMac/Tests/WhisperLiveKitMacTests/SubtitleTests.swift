import CoreText
import XCTest
@testable import WhisperLiveKitMac

final class SubtitleTests: XCTestCase {
    func testClearFrameAndPosition() throws {
        var style = SubtitleStyle()
        let blank = try XCTUnwrap(SubtitleFrame(text: "", style: style))
        XCTAssertEqual(blank.bgra, Data(count: 1920 * 1080 * 4))
        let caption = try XCTUnwrap(SubtitleFrame(text: "Æ Ø Å", style: style))
        let middle = 1920 * 540 * 4
        XCTAssertFalse(caption.bgra.prefix(middle).contains { $0 != 0 })
        XCTAssertTrue(caption.bgra.suffix(middle).contains { $0 != 0 })
        style.position = .top
        let upper = try XCTUnwrap(SubtitleFrame(text: "日本語", style: style))
        XCTAssertTrue(upper.bgra.prefix(middle).contains { $0 != 0 })
        XCTAssertFalse(upper.bgra.suffix(middle).contains { $0 != 0 })
    }

    func testWrapPreservesNewestWords() throws {
        let string = NSAttributedString(string: "one two three four five six seven eight nine ten")
        let lines = SubtitleFrame.wrappedLines(string, limit: 2, width: 50)
        XCTAssertEqual(lines.count, 2)
        let range = CTLineGetStringRange(try XCTUnwrap(lines.last))
        XCTAssertEqual(range.location + range.length, string.length)
    }
}
