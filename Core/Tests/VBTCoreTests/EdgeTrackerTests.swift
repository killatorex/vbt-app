import XCTest
@testable import VBTCore

final class EdgeTrackerTests: XCTestCase {
    private let width = 400, height = 300

    /// Disco scuro su fondo chiaro, con un secondo disco che spunta dal lato alto (sinistra: il basso è a destra).
    private func image(x: Double, y: Double, radius: Double, hidden: Bool = false) -> [UInt8] {
        var pixels = [UInt8](repeating: 120, count: width * height)
        if hidden { return pixels }
        for row in 0..<height {
            for column in 0..<width {
                func cover(_ cx: Double) -> Double {
                    min(max(radius + 0.5 - hypot(Double(column) - cx, Double(row) - y), 0), 1)
                }
                pixels[row * width + column] = UInt8(120 - 90 * max(cover(x), cover(x - 8)))
            }
        }
        return pixels
    }

    private func add(_ pixels: [UInt8], to tracker: inout EdgeTracker, fx: Double = 1000) -> DiscFix {
        pixels.withUnsafeBufferPointer {
            tracker.add(Luma(base: $0.baseAddress!, width: width, height: height, bytesPerRow: width), fx: fx)
        }
    }

    func testFollowsDiscFromImpreciseTapAndMeasuresRadius() {
        // Raggio atteso sbagliato del 2% e tocco a circa 14 px dal centro.
        var tracker = EdgeTracker(x: 210, y: 140, radius: 61.2, fx: 1000)
        for k in 0..<80 {
            let x = 200 - Double(max(0, k - 30)) * 1.7
            let fix = add(image(x: x, y: 150, radius: 60), to: &tracker)
            XCTAssertTrue(fix.found)
            XCTAssertEqual(fix.x, x, accuracy: 0.6)
            XCTAssertEqual(fix.y, 150, accuracy: 0.6)
        }
        XCTAssertEqual(tracker.radius(fx: 1000), 60, accuracy: 0.6)
    }

    func testRadiusFollowsFocalLength() {
        var tracker = EdgeTracker(x: 200, y: 150, radius: 60, fx: 1000)
        for _ in 0..<25 { _ = add(image(x: 200, y: 150, radius: 60), to: &tracker) }
        let fix = add(image(x: 200, y: 150, radius: 61.5), to: &tracker, fx: 1025)
        XCTAssertEqual(fix.x, 200, accuracy: 0.6)
    }

    func testReportsHiddenDiscAndFindsItAgain() {
        var tracker = EdgeTracker(x: 200, y: 150, radius: 60, fx: 1000)
        for _ in 0..<25 { _ = add(image(x: 200, y: 150, radius: 60), to: &tracker) }
        for _ in 0..<15 { XCTAssertFalse(add(image(x: 0, y: 0, radius: 60, hidden: true), to: &tracker).found) }
        let fix = add(image(x: 185, y: 150, radius: 60), to: &tracker)
        XCTAssertTrue(fix.found)
        XCTAssertEqual(fix.x, 185, accuracy: 0.6)
    }

    func testTapOutsideImageDoesNotCrash() {
        var tracker = EdgeTracker(x: -900, y: 5000, radius: 60, fx: 1000)
        XCTAssertFalse(add(image(x: 200, y: 150, radius: 60), to: &tracker).found)
    }

    /// La distanza LiDAR può essere sbagliata: il 30/12 il bordo era più piccolo del 3,3% rispetto all'atteso.
    func testFindsRadiusWhenDistanceIsWrong() {
        for error in [0.92, 0.95, 1.05, 1.08] {
            var tracker = EdgeTracker(x: 205, y: 145, radius: 110 * error, fx: 1000)
            var fix = DiscFix(x: 0, y: 0, arc: 0)
            for _ in 0..<25 { fix = add(image(x: 200, y: 150, radius: 110), to: &tracker) }
            XCTAssertEqual(tracker.radius(fx: 1000), 110, accuracy: 0.7, "errore \(error)")
            XCTAssertEqual(fix.x, 200, accuracy: 0.6, "errore \(error)")
            XCTAssertEqual(try XCTUnwrap(tracker.radiusRatio), 1 / error, accuracy: 0.01)
        }
    }

    func testFindsRadiusWhenFirstFramesAreCovered() {
        var tracker = EdgeTracker(x: 205, y: 145, radius: 116, fx: 1000)
        for _ in 0..<5 { _ = add(image(x: 0, y: 0, radius: 110, hidden: true), to: &tracker) }
        XCTAssertNil(tracker.radiusRatio)
        for _ in 0..<25 { _ = add(image(x: 200, y: 150, radius: 110), to: &tracker) }
        XCTAssertEqual(tracker.radius(fx: 1000), 110, accuracy: 0.7)
    }
}
