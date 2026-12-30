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

    /// Gomma scura letta con confidenza bassa: resta valido solo il manicotto. Meglio nessuna misura che una sbagliata.
    func testNeverReadsOnlyTheSleeve() {
        let w = 256, h = 192, fx = 177.0
        var z = [Float](repeating: 5, count: w * h), confidence = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let d = hypot(Double(x - 128), Double(y - 96))
                if d <= 225 / 1600 * fx { z[y * w + x] = 1.6 }
                if d <= 5 { z[y * w + x] = 1.4; confidence[y * w + x] = 2 }
            }
        }
        XCTAssertNil(readDisc(in: DepthGrid(width: w, height: h, metres: z, confidence: confidence), atX: 128, y: 96, depthFx: fx))
    }

    /// Dischi con tre fori: attraverso i fori il LiDAR vede il fondo.
    func testIgnoresBackgroundThroughHoles() throws {
        let w = 256, h = 192, fx = 177.0, r = 225 / 1600 * fx
        var z = [Float](repeating: 6, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let dx = Double(x - 128), dy = Double(y - 96), d = hypot(dx, dy) / r
                let sector = (atan2(dy, dx) * 180 / .pi + 360).truncatingRemainder(dividingBy: 120)
                if d <= 1, !(d > 0.45 && d < 0.8 && sector < 60) { z[y * w + x] = 1.6 }
            }
        }
        let reading = try XCTUnwrap(readDisc(in: DepthGrid(width: w, height: h, metres: z, confidence: nil), atX: 128, y: 96, depthFx: fx))
        XCTAssertEqual(reading.distanceMM, 1600, accuracy: 0.5)
        XCTAssertTrue(reading.isPlausible)
    }

    private func window(_ distances: [Double?]) -> DiscReading? {
        var window = DistanceWindow()
        for d in distances { window.add(d.map { DiscReading(distanceMM: $0, spreadMM: 20, pixels: 500) }) }
        return window.reading
    }

    func testWindowUsesMedianAndForgetsOldReadings() throws {
        XCTAssertEqual(window(Array(repeating: 2000, count: 80) + Array(repeating: 1757, count: 60))?.distanceMM, 1757)
        // Pochi scatti sul manicotto non cambiano la misura.
        let r = try XCTUnwrap(window((0..<60).map { $0 % 15 == 0 ? 1500 : 1757 }))
        XCTAssertEqual(r.distanceMM, 1757)
        XCTAssertEqual(r.spreadMM, 20)
    }

    func testWindowRejectsOscillatingDistance() throws {
        XCTAssertFalse(try XCTUnwrap(window((0..<60).map { $0 % 3 == 0 ? 1600 : 1757 })).isPlausible)
    }

    func testWindowNeedsEnoughReadings() {
        XCTAssertNil(window([]))
        XCTAssertNil(window(Array(repeating: 1757, count: 14)))
        XCTAssertNil(window((0..<60).map { $0 % 3 == 0 ? 1757 : nil }))
    }

    func testDepthMapAsText() {
        let grid = DepthGrid(width: 2, height: 2, metres: [1.5, .nan, 2, 3.25], confidence: [2, 0, 1, 2])
        XCTAssertEqual(grid.csv, "1500,0\n2000,3250\n2,0\n1,2\n")
    }

    /// Meno di metà della corona è alla stessa distanza: il punto toccato non è un disco.
    func testRejectsWhenMostOfTheRingIsElsewhere() throws {
        let z = (0..<256 * 192).map { Float($0 % 10 < 3 ? 1.6 : 3 + Double($0 % 7)) }
        let grid = DepthGrid(width: 256, height: 192, metres: z, confidence: nil)
        XCTAssertFalse(try XCTUnwrap(readDisc(in: grid, atX: 128, y: 96, depthFx: 177)).isPlausible)
    }
}
