import XCTest
@testable import VBTCore

final class MotionTrackTests: XCTestCase {
    private let optics = Optics(fx: 1329, fy: 1329, cx: 962, cy: 722)

    /// Telefono in verticale: il basso della scena è verso destra nell'immagine.
    /// - Parameters:
    ///   - pitch: gradi, positivo se la fotocamera guarda in su.
    ///   - roll: rotazione del telefono attorno all'asse ottico, in gradi.
    private func camera(pitch: Double, roll: Double) -> (up: Vector, project: (Double, Double, Double) -> (x: Double, y: Double, depth: Double)) {
        let p = pitch * .pi / 180, r = roll * .pi / 180
        // Assi della fotocamera ARKit nel mondo (y in alto, la scena verso -z).
        let ahead = Vector(0, sin(p), -cos(p)), right = Vector(1, 0, 0), top = Vector(0, cos(p), sin(p))
        let x = right * sin(r) - top * cos(r), y = right * cos(r) + top * sin(r)
        return (Vector(x.y, y.y, -ahead.y), { [optics] a, b, c in
            let point = Vector(a, b, c), depth = point.dot(ahead)
            return (optics.cx + optics.fx * point.dot(x) / depth, optics.cy - optics.fy * point.dot(y) / depth, depth)
        })
    }

    /// Disco nella posizione (lato, altezza, distanza) in mm, visto dal telefono.
    /// - Parameter noise: errore casuale del raggio, in pixel.
    private func track(pitch: Double, roll: Double, noise: Double = 0, hidden: ClosedRange<Double>? = nil, seconds: Double,
                       fixedRadius: Bool = false, _ position: (Double) -> (Double, Double, Double)) -> [MotionTrack.Point] {
        let c = camera(pitch: pitch, roll: roll)
        var track = MotionTrack(up: c.up), random = UInt64(1)
        let first = position(0), start = c.project(first.0, first.1, -first.2)
        for k in 0..<Int(seconds * 60) {
            let time = Double(k) / 60, p = position(time), seen = c.project(p.0, p.1, -p.2)
            random = random &* 6364136223846793005 &+ 1442695040888963407
            let error = noise * (Double(random >> 33) / Double(1 << 30) - 1)
            let radius = optics.fx * 225 / (fixedRadius ? start.depth : seen.depth) + error
            let found = hidden?.contains(time) != true
            // Con la sola metà inferiore visibile, un raggio troppo grande sposta il centro verso l'alto.
            track.add(time: time, fix: DiscFix(x: seen.x - 0.7 * error, y: seen.y, arc: found ? 0.7 : 0, radius: radius, hasRadius: found,
                                               slopeX: -0.7, slopeY: 0), optics: optics)
        }
        return track.points(distanceMM: start.depth, radiusPerFx: 225 / start.depth)
    }

    func testTiltedPhoneStillMeasuresTrueHeight() {
        for (pitch, roll) in [(0.0, 0.0), (10, 0), (-10, 0), (15, 5), (-20, -8), (0, 10)] {
            let points = track(pitch: pitch, roll: roll, seconds: 4) { t in (40 * sin(t), -400 + 125 * min(t, 4), 2000) }
            for p in points { XCTAssertEqual(p.heightMM!, -400 + 125 * p.time, accuracy: 0.5, "inclinazione \(pitch), rotazione \(roll)") }
        }
    }

    /// Passo indietro dal rack, in diagonale rispetto al telefono: l'altezza del disco non deve cambiare.
    func testStepBackFromRackKeepsHeight() {
        for (pitch, toward) in [(0.0, 400.0), (0, -400), (12, 400), (-12, -400)] {
            let points = track(pitch: pitch, roll: 2, noise: 0.5, seconds: 6) { t in
                let step = min(max((t - 2) / 1.5, 0), 1), smooth = step * step * (3 - 2 * step)
                return (-500 * smooth, 300, 1800 + toward * smooth)
            }
            for p in points { XCTAssertEqual(p.heightMM!, 300, accuracy: 5, "inclinazione \(pitch), verso \(toward)") }
            XCTAssertEqual(points.last!.distanceMM, 1800 + toward, accuracy: 6)
        }
    }

    func testSquatAfterStepBackHasTrueDepth() {
        let points = track(pitch: -8, roll: 0, noise: 0.5, hidden: 2.5...3, seconds: 9) { t in
            let step = min(max((t - 2) / 1.5, 0), 1)
            return (-400 * step, 200 - (t > 5 && t < 8 ? 300 * (1 - cos(2 * .pi * (t - 5) / 3)) : 0), 1800 + 400 * step)
        }
        var heights = HeightTrack()
        for p in points { heights.add(time: p.time, heightMM: p.heightMM) }
        let reps = heights.reps(.squat)
        XCTAssertEqual(reps.count, 1)
        XCTAssertEqual(reps[0].romMetres, 0.6, accuracy: 0.008)
        XCTAssertTrue(reps[0].reliable)
    }

    func testPhoneNotUprightIsTreatedAsLevel() {
        // Orientamento non ancora noto ad ARKit: matrice identità.
        var track = MotionTrack(up: Vector(0, 1, 0))
        for k in 0..<60 { track.add(time: Double(k) / 60, fix: DiscFix(x: 962 - Double(k), y: 722, arc: 0.7, radius: 150, hasRadius: true), optics: optics) }
        let points = track.points(distanceMM: 2000, radiusPerFx: 150 / optics.fx)
        XCTAssertEqual(points[59].heightMM! - points[0].heightMM!, 59 * 2000 / optics.fx, accuracy: 0.01)
    }

    func testWithoutRadiusKeepsStartDistance() {
        var track = MotionTrack(up: Vector(-1, 0, 0))
        track.add(time: 0, fix: DiscFix(x: 962, y: 722, arc: 0.3, radius: 150), optics: optics)
        XCTAssertEqual(track.points(distanceMM: 2000, radiusPerFx: 0.1)[0].distanceMM, 2000, accuracy: 0.01)
        XCTAssertTrue(MotionTrack(up: Vector(-1, 0, 0)).points(distanceMM: 2000, radiusPerFx: 0.1).isEmpty)
    }
}
