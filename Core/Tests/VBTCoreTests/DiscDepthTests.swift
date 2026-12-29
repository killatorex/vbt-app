import XCTest
@testable import VBTCore

/// Scena sintetica con la geometria della panca: disco da 450 mm davanti a uno sfondo lontano.
private func scene(disc: Float = 3.14, wall: Float = 5, sleeve: Float? = nil,
                   cx: Int = 128, cy: Int = 96, fx: Double = 177, lowConfidence: Bool = false) -> DepthGrid {
    let w = 256, h = 192
    var z = [Float](repeating: wall, count: w * h)
    let r = 225 / 3140 * fx, rs = 40 / 3140 * fx
    for y in 0..<h {
        for x in 0..<w {
            let d = hypot(Double(x - cx), Double(y - cy))
            if d <= r { z[y * w + x] = disc }
            if let sleeve, d <= rs { z[y * w + x] = sleeve }
        }
    }
    return DepthGrid(width: w, height: h, metres: z,
                     confidence: [UInt8](repeating: lowConfidence ? 0 : 2, count: w * h))
}

final class DiscDepthTests: XCTestCase {
    func testRejectsScatteredReading() {
        XCTAssertTrue(DiscReading(distanceMM: 3140, spreadMM: 23, pixels: 248).isPlausible)
        XCTAssertTrue(DiscReading(distanceMM: 3140, spreadMM: 50, pixels: 248).isPlausible)
        XCTAssertFalse(DiscReading(distanceMM: 3140, spreadMM: 50.1, pixels: 248).isPlausible)
        XCTAssertFalse(DiscReading(distanceMM: 250, spreadMM: 1152, pixels: 248).isPlausible)
    }

    func testReadsDiscFaceNotWall() throws {
        let r = try XCTUnwrap(readDisc(in: scene(), atX: 128, y: 96, depthFx: 177))
        XCTAssertEqual(r.distanceMM, 3140, accuracy: 0.5)
        XCTAssertGreaterThan(r.pixels, 200)
    }

    /// Il manicotto sporge verso la camera proprio dove l'utente tocca.
    func testIgnoresSleeveUnderTheTap() throws {
        let r = try XCTUnwrap(readDisc(in: scene(sleeve: 2.8), atX: 128, y: 96, depthFx: 177))
        XCTAssertEqual(r.distanceMM, 3140, accuracy: 0.5)
    }

    func testToleratesTapOffCentre() throws {
        let r = try XCTUnwrap(readDisc(in: scene(), atX: 132, y: 93, depthFx: 177))
        XCTAssertEqual(r.distanceMM, 3140, accuracy: 0.5)
    }

    func testReadsDiscNearImageEdge() throws {
        let r = try XCTUnwrap(readDisc(in: scene(cx: 3, cy: 3), atX: 3, y: 3, depthFx: 177))
        XCTAssertEqual(r.distanceMM, 3140, accuracy: 0.5)
    }

    func testRejectsLowConfidence() {
        XCTAssertNil(readDisc(in: scene(lowConfidence: true), atX: 128, y: 96, depthFx: 177))
    }

    func testRejectsInvalidDepth() {
        let z = [Float](repeating: .nan, count: 256 * 192)
        XCTAssertNil(readDisc(in: DepthGrid(width: 256, height: 192, metres: z, confidence: nil), atX: 128, y: 96, depthFx: 177))
    }

    func testRejectsTapOutsideImage() {
        XCTAssertNil(readDisc(in: scene(), atX: -5, y: 96, depthFx: 177))
        XCTAssertNil(readDisc(in: scene(), atX: 128, y: 400, depthFx: 177))
    }

    /// Meta' delle letture a 3,10 m e meta' a 3,18 m: la dispersione deve segnalarlo.
    func testReportsSpread() throws {
        let z = (0..<256 * 192).map { Float($0 % 2 == 0 ? 3.10 : 3.18) }
        let r = try XCTUnwrap(readDisc(in: DepthGrid(width: 256, height: 192, metres: z, confidence: nil), atX: 128, y: 96, depthFx: 177))
        XCTAssertEqual(r.spreadMM, 40, accuracy: 0.5)
    }

    /// Calcolo dell'handover: 3140 mm / 884,6 px = 3,550 mm/px.
    func testScaleMatchesHandover() {
        XCTAssertEqual(millimetresPerPixel(distanceMM: 3140, fx: 884.6), 3.550, accuracy: 0.001)
    }
}
