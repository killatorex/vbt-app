import XCTest
@testable import VBTCore

final class VerticalPlaneTests: XCTestCase {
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

    private func measuredRise(pitch: Double, roll: Double, from low: Double, to high: Double, side: Double = 0) -> (plane: Double, flat: Double) {
        let c = camera(pitch: pitch, roll: roll)
        let a = c.project(0, low, -2000), b = c.project(side, high, -2000)
        let plane = VerticalPlane(up: c.up, distanceMM: a.depth, x: a.x, y: a.y, optics: optics)!
        return (plane.height(x: b.x, y: b.y, optics: optics)! - plane.height(x: a.x, y: a.y, optics: optics)!,
                -(b.x - a.x) * a.depth / optics.fx)
    }

    func testLevelPhoneMatchesSimpleFormula() {
        let rise = measuredRise(pitch: 0, roll: 0, from: -400, to: 100)
        XCTAssertEqual(rise.plane, 500, accuracy: 0.01)
        XCTAssertEqual(rise.flat, 500, accuracy: 0.01)
    }

    func testTiltedPhoneStillMeasuresTrueHeight() {
        for (pitch, roll) in [(10.0, 0.0), (-10, 0), (15, 5), (-20, -8), (0, 10)] {
            let rise = measuredRise(pitch: pitch, roll: roll, from: -400, to: 100, side: 80)
            XCTAssertEqual(rise.plane, 500, accuracy: 0.01, "inclinazione \(pitch), rotazione \(roll)")
        }
        // Squat con il telefono in alto, inclinato di 10°: la formula semplice sbaglia di oltre il 3%.
        XCTAssertGreaterThan(abs(measuredRise(pitch: 10, roll: 0, from: 0, to: -600).flat + 600), 18)
    }

    func testRejectsPhoneNotUpright() {
        // Orientamento non ancora noto ad ARKit: matrice identità.
        XCTAssertNil(VerticalPlane(up: Vector(0, 1, 0), distanceMM: 2000, x: 962, y: 722, optics: optics))
        // Telefono verso il pavimento.
        XCTAssertNil(VerticalPlane(up: camera(pitch: -70, roll: 0).up, distanceMM: 2000, x: 962, y: 722, optics: optics))
    }
}
