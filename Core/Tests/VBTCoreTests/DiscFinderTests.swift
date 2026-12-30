import XCTest
@testable import VBTCore

final class DiscFinderTests: XCTestCase {
    private let width = 1920, height = 1440, fx = 1329.0

    /// Scena con dischi scuri: posizione nell'immagine, distanza in metri e diametro in mm. Lo sfondo è a 5 m.
    private func scene(_ discs: [(x: Double, y: Double, metres: Double, diameter: Double)]) -> (SmallImage, DepthGrid) {
        var pixels = [UInt8](repeating: 0, count: width * height)
        for row in 0..<height {
            for column in 0..<width { pixels[row * width + column] = UInt8(125 + (column / 97 + row / 83) % 3 * 12) }
        }
        var metres = [Float](repeating: 5, count: 256 * 192)
        for disc in discs.sorted(by: { $0.metres > $1.metres }) {
            let radius = disc.diameter / 2000 / disc.metres * fx
            for row in max(0, Int(disc.y - radius))..<min(height, Int(disc.y + radius) + 1) {
                for column in max(0, Int(disc.x - radius))..<min(width, Int(disc.x + radius) + 1)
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
        let small = pixels.withUnsafeBufferPointer {
            SmallImage(Luma(base: $0.baseAddress!, width: width, height: height, bytesPerRow: width), factor: 3)
        }
        return (small, DepthGrid(width: 256, height: 192, metres: metres, confidence: nil))
    }

    private func find(_ discs: [(x: Double, y: Double, metres: Double, diameter: Double)]) -> FoundDisc? {
        let (image, depth) = scene(discs)
        return findDisc(in: image, depth: depth, fx: fx)
    }

    func testFindsDiscAtEveryUsefulDistance() throws {
        for metres in [1.2, 1.75, 2.65, 3.6] {
            let disc = try XCTUnwrap(find([(1050, 800, metres, 450)]), "distanza \(metres)")
            XCTAssertEqual(disc.x, 1050, accuracy: 3, "distanza \(metres)")
            XCTAssertEqual(disc.y, 800, accuracy: 3, "distanza \(metres)")
            XCTAssertEqual(disc.radius, 225 / (metres * 1000) * fx, accuracy: 3, "distanza \(metres)")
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
        XCTAssertNil(findDisc(in: blank, depth: DepthGrid(width: 256, height: 192, metres: [Float](repeating: .nan, count: 256 * 192), confidence: nil), fx: fx))
    }

    private let here = FoundDisc(x: 1000, y: 700, radius: 170, arc: 0.8)
    private let nearby = FoundDisc(x: 1008, y: 703, radius: 171, arc: 0.8)
    private let elsewhere = FoundDisc(x: 400, y: 700, radius: 170, arc: 0.8)

    private func selected(_ sequence: [FoundDisc?]) -> FoundDisc? {
        var selector = DiscSelector()
        for disc in sequence { selector.add(disc) }
        return selector.disc
    }

    func testSelectorNeedsTwoAgreeingSearches() {
        XCTAssertNil(selected([here]))
        XCTAssertNil(selected([here, elsewhere]))
        XCTAssertNil(selected([here, nil, here]))
        XCTAssertEqual(selected([here, here]), here)
    }

    func testSelectorKeepsStillDiscAndIgnoresOneWrongSearch() {
        XCTAssertEqual(selected([here, here, nearby, nearby]), here)
        XCTAssertEqual(selected([here, here, elsewhere, here]), here)
        XCTAssertEqual(selected([here, here, elsewhere, elsewhere]), elsewhere)
    }

    func testSelectorForgetsMissingDisc() {
        XCTAssertEqual(selected([here, here, nil, nil]), here)
        XCTAssertNil(selected([here, here, nil, nil, nil]))
        XCTAssertEqual(selected([here, here, nil, nil, here, nil, nil]), here)
    }
}
