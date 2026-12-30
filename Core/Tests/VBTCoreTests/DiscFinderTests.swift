import XCTest
@testable import VBTCore

final class DiscFinderTests: XCTestCase {
    private let width = 1920, height = 1440, fx = 1329.0

    private typealias Plate = (x: Double, y: Double, metres: Double, diameter: Double)

    /// Scena con dischi scuri: posizione nell'immagine, distanza in metri e diametro in mm. Lo sfondo è a 5 m.
    /// - Parameters:
    ///   - cover: rettangolo chiaro davanti ai dischi.
    ///   - depth: corregge la distanza letta, dati la posizione nell'immagine e il valore.
    private func search(_ discs: [Plate], cover: CGRect? = nil, depth: (Double, Double, Float) -> Float = { $2 }) -> [FoundDisc] {
        var pixels = [UInt8](repeating: 0, count: width * height)
        for row in 0..<height {
            for column in 0..<width { pixels[row * width + column] = UInt8(125 + (column / 97 + row / 83) % 3 * 12) }
        }
        let background = pixels
        var metres = [Float](repeating: 5, count: 256 * 192)
        for disc in discs.sorted(by: { $0.metres > $1.metres }) {
            let radius = disc.diameter / 2000 / disc.metres * fx
            for row in max(0, Int(disc.y - radius))..<min(height, Int(disc.y + radius) + 2) {
                for column in max(0, Int(disc.x - radius))..<min(width, Int(disc.x + radius) + 2)
                where hypot(Double(column) - disc.x, Double(row) - disc.y) <= radius {
                    pixels[row * width + column] = 35
                }
            }
            for row in 0..<192 {
                for column in 0..<256 where hypot(Double(column) * 7.5 - disc.x, Double(row) * 7.5 - disc.y) <= radius {
                    metres[row * 256 + column] = Float(disc.metres)
                }
            }
        }
        if let cover {
            for row in Int(cover.minY)..<Int(cover.maxY) {
                for column in Int(cover.minX)..<Int(cover.maxX) { pixels[row * width + column] = background[row * width + column] }
            }
        }
        for row in 0..<192 {
            for column in 0..<256 { metres[row * 256 + column] = depth(Double(column) * 7.5, Double(row) * 7.5, metres[row * 256 + column]) }
        }
        let small = pixels.withUnsafeBufferPointer {
            SmallImage(Luma(base: $0.baseAddress!, width: width, height: height, bytesPerRow: width), factor: 3)
        }
        return findDiscs(in: small, depth: DepthGrid(width: 256, height: 192, metres: metres, confidence: nil), fx: fx)
    }

    private func find(_ discs: [Plate]) -> FoundDisc? { search(discs).first }

    func testFindsDiscAtEveryUsefulDistance() throws {
        for metres in [1.2, 1.75, 2.65, 3.6] {
            let disc = try XCTUnwrap(find([(1050, 800, metres, 450)]), "distanza \(metres)")
            XCTAssertEqual(disc.x, 1050, accuracy: 0.8, "distanza \(metres)")
            XCTAssertEqual(disc.y, 800, accuracy: 0.8, "distanza \(metres)")
            XCTAssertEqual(disc.radius, 225 / (metres * 1000) * fx, accuracy: 0.8, "distanza \(metres)")
        }
    }

    func testIgnoresSmallerPlates() throws {
        XCTAssertNil(find([(900, 700, 1.8, 350)]))
        let disc = try XCTUnwrap(find([(1450, 700, 1.8, 350), (900, 700, 1.9, 450)]))
        XCTAssertEqual(disc.x, 900, accuracy: 3)
    }

    func testPrefersNearestDisc() throws {
        let disc = try XCTUnwrap(find([(1000, 400, 1.8, 450), (900, 950, 3, 450)]))
        XCTAssertEqual(disc.y, 400, accuracy: 3)
    }

    func testFindsNothingInEmptyScene() {
        XCTAssertNil(find([]))
        let blank = [UInt8](repeating: 90, count: 1920 * 1440).withUnsafeBufferPointer {
            SmallImage(Luma(base: $0.baseAddress!, width: 1920, height: 1440, bytesPerRow: 1920), factor: 3)
        }
        XCTAssertTrue(findDiscs(in: blank, depth: DepthGrid(width: 256, height: 192, metres: [Float](repeating: .nan, count: 256 * 192), confidence: nil), fx: fx).isEmpty)
    }

    /// Il manicotto sporge verso la camera: al centro il LiDAR legge fino a 40 cm in meno.
    func testFindsDiscBehindLongSleeve() throws {
        for sleeve in [0.2, 0.3, 0.4] {
            let disc = try XCTUnwrap(search([(1050, 800, 1.573, 450)], depth: { x, y, metres in
                hypot(x - 1050, y - 800) <= 72 ? Float(1.573 - sleeve) : metres
            }).first, "manicotto \(sleeve)")
            XCTAssertEqual(disc.x, 1050, accuracy: 1)
        }
    }

    func testRejectsPlateSlightlySmaller() {
        XCTAssertNil(find([(1050, 800, 1.8, 395)]))
    }

    /// Bilanciere con due dischi: quello dietro spunta in alto, verso sinistra nel sensore.
    func testIgnoresRearPlateStickingOutAbove() throws {
        let disc = try XCTUnwrap(find([(1050, 800, 1.8, 450), (1036, 800, 1.83, 450)]))
        XCTAssertEqual(disc.x, 1050, accuracy: 1)
        XCTAssertGreaterThan(disc.arc, 0.95)
    }

    /// Il più vicino vince anche se è un po' coperto, ma non se è coperto per un terzo.
    func testPrefersClearDisc() throws {
        let discs: [Plate] = [(1000, 400, 1.8, 450), (1000, 1000, 2.6, 450)]
        let slightly = search(discs, cover: CGRect(x: 1130, y: 330, width: 60, height: 60))
        XCTAssertEqual(slightly.count, 2)
        XCTAssertLessThan(slightly[0].arc, slightly[1].arc)
        XCTAssertEqual(slightly[0].y, 400, accuracy: 1)
        let heavily = search(discs, cover: CGRect(x: 1080, y: 230, width: 110, height: 190))
        XCTAssertEqual(try XCTUnwrap(heavily.first).y, 1000, accuracy: 1)
    }

    /// Un cerchio disegnato su oggetti a distanze diverse non è un disco.
    func testRejectsCircleWithScatteredDepth() {
        XCTAssertTrue(search([(1050, 800, 1.8, 450)], depth: { x, y, metres in
            metres > 4 || hypot(x - 1050, y - 800) < 30 ? metres : [1.4, 1.6, 1.8, 2.0, 2.2][(Int(x / 7.5) + 2 * Int(y / 7.5)) % 5]
        }).isEmpty)
    }

    private let here = FoundDisc(x: 1000, y: 700, radius: 170, arc: 0.8)
    private let nearby = FoundDisc(x: 1008, y: 703, radius: 171, arc: 0.8)
    private let elsewhere = FoundDisc(x: 400, y: 700, radius: 170, arc: 0.8)

    private func selected(_ sequence: [[FoundDisc]]) -> FoundDisc? {
        var selector = DiscSelector()
        for found in sequence { selector.add(found) }
        return selector.disc
    }

    func testSelectorNeedsTwoAgreeingSearches() {
        XCTAssertNil(selected([[here]]))
        XCTAssertNil(selected([[here], [elsewhere]]))
        XCTAssertNil(selected([[here], [], [here]]))
        XCTAssertEqual(selected([[here], [here]]), here)
        // Due dischi alla stessa distanza che si scambiano il primo posto.
        XCTAssertEqual(selected([[here, elsewhere], [elsewhere, here]]), here)
    }

    func testSelectorKeepsDiscWhileVisible() {
        XCTAssertEqual(selected([[here], [here], [nearby], [nearby]]), here)
        let second = [[here], [here]] + Array(repeating: [elsewhere, nearby], count: 10)
        XCTAssertEqual(selected(second), here)
    }

    func testSelectorSurvivesSomeonePassingBy() {
        XCTAssertEqual(selected([[here], [here], [elsewhere], [elsewhere], [here], [elsewhere], [elsewhere]]), here)
        XCTAssertEqual(selected([[here], [here], [], [], [here], [], []]), here)
    }

    func testSelectorMovesOrForgets() {
        XCTAssertEqual(selected([[here], [here], [elsewhere], [elsewhere], [elsewhere]]), elsewhere)
        XCTAssertNil(selected([[here], [here], [], [], []]))
        XCTAssertEqual(selected([[here], [here], [], [], [], [elsewhere], [elsewhere]]), elsewhere)
    }

    func testSelectorIsSettledOnlyWhenConfirmed() {
        var selector = DiscSelector()
        selector.add([here])
        XCTAssertFalse(selector.isSettled)
        selector.add([here])
        XCTAssertTrue(selector.isSettled)
        selector.add([])
        XCTAssertFalse(selector.isSettled)
    }
}
