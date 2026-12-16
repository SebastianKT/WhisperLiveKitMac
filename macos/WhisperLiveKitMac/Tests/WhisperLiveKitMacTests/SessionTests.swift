import XCTest
@testable import WhisperLiveKitMac

final class SessionTests: XCTestCase {
    func testBufferDrainsBeforeEOF() {
        let session = EmbeddedSession()
        var buffer = [UInt8](repeating: 0, count: 2)
        XCTAssertEqual(session.read(&buffer, capacity: 2), 0)
        session.append(Data([1, 2, 3, 4]))
        session.finish()
        XCTAssertEqual(session.read(&buffer, capacity: 2), 2)
        XCTAssertEqual(buffer, [1, 2])
        XCTAssertEqual(session.read(&buffer, capacity: 2), 2)
        XCTAssertEqual(buffer, [3, 4])
        XCTAssertEqual(session.read(&buffer, capacity: 2), -1)
    }

    func testOverloadIsExplicit() {
        let session = EmbeddedSession()
        session.append(Data(count: 320_001))
        var byte: UInt8 = 0
        XCTAssertEqual(session.read(&byte, capacity: 1), -2)
    }
}
