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

    /// Il bilanciere si avvicina o si allontana dal telefono mentre si sposta di lato.
    func testRadiusFollowsDiscMovingInDepth() {
        for target in [45.0, 80] {
            var tracker = EdgeTracker(x: 200, y: 150, radius: 60, fx: 1000)
            for k in 0..<150 {
                let step = min(max(Double(k - 30) / 90, 0), 1), radius = 60 + (target - 60) * step
                let fix = add(image(x: 200, y: 150 + 30 * step, radius: radius), to: &tracker)
                XCTAssertEqual(fix.x, 200, accuracy: 1, "fotogramma \(k)")
                if k > 25 { XCTAssertEqual(fix.radius, radius, accuracy: 1, "fotogramma \(k)") }
            }
            XCTAssertEqual(tracker.referencePerFx * 1000, 60, accuracy: 0.6)
        }
    }

    /// Una persona copre il disco durante il passo indietro: quando ricompare è più piccolo.
    func testFindsDiscAgainAtOtherDistance() {
        var tracker = EdgeTracker(x: 200, y: 150, radius: 60, fx: 1000)
        for _ in 0..<30 { _ = add(image(x: 200, y: 150, radius: 60), to: &tracker) }
        for _ in 0..<30 { _ = add(image(x: 0, y: 0, radius: 60, hidden: true), to: &tracker) }
        var fix = DiscFix(x: 0, y: 0, arc: 0)
        for _ in 0..<12 { fix = add(image(x: 205, y: 160, radius: 54), to: &tracker) }
        XCTAssertEqual(fix.x, 205, accuracy: 0.8)
        XCTAssertEqual(fix.radius, 54, accuracy: 0.8)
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

    /// Disco grande come a 1,7 m di distanza: lo scarto supera la finestra di ricerca del bordo.
    func testSearchesRadiusBeyondEdgeWindow() {
        let side = 520, radius = 175.0
        var pixels = [UInt8](repeating: 120, count: side * side)
        for row in 0..<side {
            for column in 0..<side {
                let distance = hypot(Double(column) - 260, Double(row) - 260)
                // Orlo scuro, interno con una corona chiara come i fori del disco.
                if distance <= radius { pixels[row * side + column] = distance > 0.45 * radius && distance < 0.8 * radius ? 90 : 30 }
            }
        }
        for error in [0.92, 1.08] {
            var tracker = EdgeTracker(x: 268, y: 252, radius: radius * error, fx: 1000)
            var fix = DiscFix(x: 0, y: 0, arc: 0)
            for _ in 0..<25 {
                fix = pixels.withUnsafeBufferPointer {
                    tracker.add(Luma(base: $0.baseAddress!, width: side, height: side, bytesPerRow: side), fx: 1000)
                }
            }
            XCTAssertEqual(tracker.radius(fx: 1000), radius, accuracy: 0.7, "errore \(error)")
            XCTAssertEqual(fix.x, 260, accuracy: 0.6, "errore \(error)")
        }
    }

    /// Da vicino, con il telefono un po' inclinato, il disco è grande e leggermente ovale: il bordo va riconosciuto lo stesso.
    func testLargeSlightlyOvalDiscShowsMostOfItsEdge() {
        let side = 560
        var pixels = [UInt8](repeating: 120, count: side * side)
        for row in 0..<side {
            for column in 0..<side {
                let distance = hypot((Double(column) - 280) / 0.975, Double(row) - 280)
                pixels[row * side + column] = UInt8(120 - 90 * min(max(200.5 - distance, 0), 1))
            }
        }
        var tracker = EdgeTracker(x: 285, y: 275, radius: 204, fx: 1000)
        var fix = DiscFix(x: 0, y: 0, arc: 0)
        for _ in 0..<40 {
            fix = pixels.withUnsafeBufferPointer {
                tracker.add(Luma(base: $0.baseAddress!, width: side, height: side, bytesPerRow: side), fx: 1000)
            }
        }
        XCTAssertGreaterThan(fix.arc, 0.9)
        XCTAssertEqual(fix.y, 280, accuracy: 0.5)
    }

    /// Un braccio o una persona copre il disco all'inizio: il cerchio trovato per caso non deve restare agganciato.
    func testCoveredStartDoesNotLockWrongCircle() {
        var wrong = 0
        for seed in 0..<40 {
            var random = UInt64(seed + 1)
            func next(_ n: Int) -> Int {
                random = random &* 6364136223846793005 &+ 1442695040888963407
                return Int((random >> 33) % UInt64(n))
            }
            // Fondo di rettangoli e dischi casuali, come attrezzi e persone.
            var clutter = [UInt8](repeating: 120, count: width * height)
            for k in 0..<30 {
                let a = next(width), b = next(height), size = 15 + next(70), shade = UInt8(20 + next(200))
                for row in max(0, b - size)..<min(height, b + size) {
                    for column in max(0, a - size)..<min(width, a + size)
                    where k % 2 == 0 || hypot(Double(column - a), Double(row - b)) < Double(size) {
                        clutter[row * width + column] = shade
                    }
                }
            }
            var tracker = EdgeTracker(x: 205, y: 145, radius: 82, fx: 1000)
            for _ in 0..<3 { _ = add(clutter, to: &tracker) }
            // Poi il disco ricompare davanti allo stesso fondo.
            let disc = image(x: 200, y: 150, radius: 80)
            let scene = zip(disc, clutter).map { $0 < 118 ? $0 : $1 }
            var fix = DiscFix(x: 0, y: 0, arc: 0)
            for _ in 0..<30 { fix = add(scene, to: &tracker) }
            // Attrezzi scuri accanto al disco nero spostano il bordo di 1-2 px anche a disco scoperto.
            if hypot(fix.x - 200, fix.y - 150) > 2 || abs(tracker.radius(fx: 1000) - 80) > 1 { wrong += 1 }
        }
        XCTAssertEqual(wrong, 0, "cerchi sbagliati su 40")
    }

    /// Disco coperto per tutto il primo secondo: va comunque trovato dopo.
    func testFollowsDiscCoveredForTheFirstSecond() {
        var tracker = EdgeTracker(x: 200, y: 150, radius: 60, fx: 1000)
        for _ in 0..<70 { _ = add(image(x: 0, y: 0, radius: 60, hidden: true), to: &tracker) }
        for k in 0..<60 {
            let x = 200 - Double(k) * 1.5
            XCTAssertEqual(add(image(x: x, y: 150, radius: 60), to: &tracker).x, x, accuracy: 0.6)
        }
    }
}
