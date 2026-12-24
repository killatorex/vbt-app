import XCTest
@testable import VBTCore

final class FrameLogTests: XCTestCase {
    func testRowMatchesHeader() {
        let r = FrameLog.row(frame: 7, timestamp: 461630.974688, fx: 1326.9, fy: 1326.9, cx: 960.2, cy: 723.5,
                             disc: DiscReading(distanceMM: 3140.25, spreadMM: 4, pixels: 250))
        XCTAssertEqual(FrameLog.header, "frame,timestamp_s,fx,fy,cx,cy,disc_mm,disc_spread_mm,disc_px")
        XCTAssertEqual(r, "7,461630.974688,1326.9000,1326.9000,960.2000,723.5000,3140.2,4.0,250")
    }

    func testMissingDiscLeavesEmptyFields() {
        let r = FrameLog.row(frame: 0, timestamp: 1, fx: 1, fy: 1, cx: 1, cy: 1, disc: nil)
        XCTAssertEqual(r, "0,1.000000,1.0000,1.0000,1.0000,1.0000,,,")
        XCTAssertEqual(r.split(separator: ",", omittingEmptySubsequences: false).count,
                       FrameLog.header.split(separator: ",").count)
    }
}
