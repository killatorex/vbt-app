import XCTest
@testable import VBTCore

final class FrameClockTests: XCTestCase {
    private func clock(_ ticks: [Int]) -> FrameClock {
        var c = FrameClock(nominalFPS: 60)
        for t in ticks { c.add(1000 + Double(t) / 60) }
        return c
    }

    func testRegularFrames() {
        let c = clock(Array(0...60))
        XCTAssertEqual(c.frames, 61)
        XCTAssertEqual(c.duration, 1, accuracy: 0.001)
        XCTAssertEqual(c.effectiveFPS, 60, accuracy: 0.001)
        XCTAssertEqual(c.missedFrames, 0)
        XCTAssertEqual(c.longestGapMS, 16.667, accuracy: 0.01)
    }

    func testCountsMissedFrames() {
        let c = clock([0, 1, 3, 4, 8])
        XCTAssertEqual(c.missedFrames, 4)
        XCTAssertEqual(c.longestGapMS, 66.667, accuracy: 0.01)
        XCTAssertEqual(c.effectiveFPS, 30, accuracy: 0.001)
    }

    /// Caso reale del 28/12/2026: ARKit consegna un fotogramma dopo quello successivo.
    func testRejectsLateFrame() {
        var c = FrameClock(nominalFPS: 60)
        let accepted = [3173.347230, 3173.380577, 3173.363903, 3173.397250].map { c.add($0) }
        XCTAssertEqual(accepted, [true, true, false, true])
        XCTAssertEqual(c.frames, 3)
        XCTAssertEqual(c.missedFrames, 1)
        XCTAssertEqual(c.longestGapMS, 33.347, accuracy: 0.01)
    }

    func testRejectsRepeatedFrame() {
        var c = FrameClock(nominalFPS: 60)
        XCTAssertTrue(c.add(1))
        XCTAssertFalse(c.add(1))
        XCTAssertEqual(c.frames, 1)
    }

    func testNoFramesAndOneFrame() {
        XCTAssertEqual(clock([]).effectiveFPS, 0)
        XCTAssertEqual(clock([5]).effectiveFPS, 0)
        XCTAssertEqual(clock([5]).frames, 1)
    }
}
