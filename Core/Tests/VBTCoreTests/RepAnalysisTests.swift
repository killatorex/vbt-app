import XCTest
@testable import VBTCore

final class RepAnalysisTests: XCTestCase {
    /// Tratti a velocità costante: (durata in s, velocità in m/s).
    private func track(_ parts: [(Double, Double)], hidden: ClosedRange<Double>? = nil) -> HeightTrack {
        var track = HeightTrack()
        var height = 0.0, time = 0.0
        for (duration, speed) in parts {
            for _ in 0..<Int((duration * 60).rounded()) {
                track.add(time: 500 + time, heightMM: hidden?.contains(time) == true ? nil : height)
                time += 1.0 / 60
                height += speed * 1000 / 60
            }
        }
        return track
    }

    func testDeadlift() {
        let reps = track([(2, 0), (1, 0.5), (0.5, 0), (0.5, -1), (1, 0), (1.25, 0.4), (0.5, 0), (0.5, -1), (1, 0)]).reps(.deadlift)
        XCTAssertEqual(reps.count, 2)
        XCTAssertEqual(reps[0].mcv, 0.5, accuracy: 0.05)
        XCTAssertEqual(reps[1].mcv, 0.4, accuracy: 0.04)
        XCTAssertEqual(reps[0].romMetres, 0.5, accuracy: 0.01)
        XCTAssertEqual(velocityLoss(reps)!, 20, accuracy: 3)
        XCTAssertTrue(reps.allSatisfy(\.reliable))
    }

    /// Un rallentamento a metà salita non deve accorciare la ripetizione.
    func testDeadliftWithStallMidway() {
        for stall in [0.0, -0.1] {
            let reps = track([(2, 0), (0.6, 0.5), (0.3, stall), (0.6, 0.5), (0.5, 0), (0.6, -1), (1, 0)]).reps(.deadlift)
            XCTAssertEqual(reps.count, 1)
            XCTAssertEqual(reps[0].romMetres, 0.6 + 0.3 * stall, accuracy: 0.015)
            XCTAssertEqual(reps[0].mcv, reps[0].romMetres / 1.5, accuracy: 0.03)
        }
    }

    /// Il punto d'appoggio può cambiare di qualche centimetro tra una ripetizione e l'altra.
    func testDeadliftWithMovingFloor() {
        let reps = track([(2, 0), (1, 0.5), (0.5, 0), (0.45, -1), (1, 0), (1, 0.5), (0.5, 0), (0.45, -1), (1, 0), (1, 0.5), (1, 0)]).reps(.deadlift)
        XCTAssertEqual(reps.count, 3)
        for rep in reps { XCTAssertEqual(rep.romMetres, 0.5, accuracy: 0.01) }
    }

    func testBenchExcludesPauseOnChest() {
        let reps = track([(2, 0), (1, -0.3), (1, 0), (1, 0.3), (1, 0), (1, -0.3), (0.2, 0), (1.5, 0.2), (1, 0)]).reps(.bench)
        XCTAssertEqual(reps.count, 2)
        XCTAssertEqual(reps[0].mcv, 0.3, accuracy: 0.03)
        XCTAssertEqual(reps[1].mcv, 0.2, accuracy: 0.02)
        XCTAssertEqual(reps[0].romMetres, 0.3, accuracy: 0.01)
    }

    func testSquatIgnoresWalkoutAndPauseInTheHole() {
        // Stacco dal rack di 6 cm, passi indietro, due ripetizioni con sosta, rientro nel rack.
        let reps = track([(2, 0), (0.3, 0.2), (3, 0), (1.5, -0.4), (0.8, 0), (1.5, 0.4), (1.5, 0),
                          (1.5, -0.4), (0.1, 0), (2, 0.3), (2, 0), (0.3, -0.2), (1, 0)]).reps(.squat)
        XCTAssertEqual(reps.count, 2)
        XCTAssertEqual(reps[0].mcv, 0.4, accuracy: 0.03)
        XCTAssertEqual(reps[1].mcv, 0.3, accuracy: 0.03)
        XCTAssertEqual(reps[0].romMetres, 0.6, accuracy: 0.01)
    }

    func testMarksRepWithHiddenDisc() {
        let parts = [(2.0, 0.0), (1, 0.5), (0.5, 0), (0.5, -1), (1, 0), (1, 0.5), (1, 0)]
        XCTAssertEqual(track(parts, hidden: 2.4...2.7).reps(.deadlift).map(\.reliable), [false, true])
    }

    /// Il 2/1 il disco è sparito a metà salita ed è ricomparso in discesa: la ripetizione sembrava corta ma valida.
    func testMarksRepCutByHiddenTop() {
        let parts = [(2.0, 0.0), (1, 0.5), (0.5, 0), (0.5, -1), (1, 0), (1, 0.5), (1, 0)]
        XCTAssertEqual(track(parts, hidden: 2.7...3.7).reps(.deadlift).map(\.reliable), [false, true])
        // Disco coperto a terra, lontano dalla salita: la ripetizione resta valida.
        XCTAssertEqual(track(parts, hidden: 0.8...1.3).reps(.deadlift).map(\.reliable), [true, true])
    }

    /// Se la registrazione si interrompe a metà salita, l'ultima ripetizione sembra corta: non va presa per buona.
    func testMarksRepCutByEndOfRecording() {
        XCTAssertEqual(track([(2, 0), (1, 0.5), (0.5, 0), (0.5, -1), (1, 0), (0.7, 0.5)]).reps(.deadlift).map(\.reliable), [true, false])
        XCTAssertEqual(track([(2, 0), (1, -0.4), (1, 0.4), (1, 0), (1, -0.4), (0.6, 0.4)]).reps(.squat).map(\.reliable), [true, false])
        // Stop premuto appena finita la salita: la ripetizione è intera e resta valida.
        for tail in [0.1, 0.2, 0.3] {
            XCTAssertEqual(track([(2, 0), (1, 0.5), (0.5, 0), (0.5, -1), (1, 0), (1, 0.5), (tail, 0)]).reps(.deadlift).map(\.reliable), [true, true], "\(tail)")
        }
    }

    func testNoReps() {
        XCTAssertTrue(track([(5, 0)]).reps(.bench).isEmpty)
        XCTAssertTrue(track([(5, 0)]).reps(.deadlift).isEmpty)
        XCTAssertTrue(track([(0.5, 0.5)]).reps(.deadlift).isEmpty)
        XCTAssertTrue(HeightTrack().reps(.bench).isEmpty)
        XCTAssertNil(velocityLoss([]))
    }

    func testVelocityLossStartsFromFastestRep() {
        func reps(_ speeds: [Double]) -> [Rep] {
            speeds.map { Rep(start: 0, end: 1, romMetres: $0, mcv: $0, reliable: true) }
        }
        XCTAssertEqual(velocityLoss(reps([0.40, 0.50, 0.45, 0.35]))!, 30, accuracy: 0.001)
        XCTAssertEqual(velocityLoss(reps([0.50, 0.40]))!, 20, accuracy: 0.001)
        XCTAssertEqual(velocityLoss(reps([0.40, 0.45, 0.50]))!, 0, accuracy: 0.001)
        XCTAssertNil(velocityLoss(reps([0.40])))
    }

    func testFiltersMatchScipy() {
        // Valori da scipy 1.18.1: savgol_filter(x, 5, 2), median_filter(x, 3), find_peaks(x, distance=2, prominence=2).
        let x: [Double] = [1, 4, 2, 8, 5, 7, 1, 0, 6]
        for (a, b) in zip(quadraticSmooth(x, window: 5), [1.02857143, 3.08571429, 4.57142857, 5.34285714, 7.31428571, 4.77142857, 1.94285714, 2.37142857, 4.65714286]) { XCTAssertEqual(a, b, accuracy: 1e-6) }
        XCTAssertEqual(medianFilter(x, window: 3), [1.0, 2.0, 4.0, 5.0, 7.0, 5.0, 1.0, 1.0, 6.0])
        XCTAssertEqual(peaks(x, distance: 2, prominence: 2), [1, 3, 5])
    }
}
