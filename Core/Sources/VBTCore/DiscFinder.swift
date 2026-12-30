import Foundation

/// Immagine ridotta, copiata: la ricerca dura più di un fotogramma e non deve trattenere quello originale.
public struct SmallImage {
    let width: Int
    let height: Int
    let pixels: [Float]
    /// Pixel originali per ogni pixel ridotto.
    let factor: Int

    public init(_ image: Luma, factor: Int) {
        self.factor = factor
        let width = image.width / factor, height = image.height / factor
        self.width = width
        self.height = height
        var result = [Float](repeating: 0, count: width * height)
        let share = 1 / Float(factor * factor)
        result.withUnsafeMutableBufferPointer { out in
            for row in 0..<height {
                for column in 0..<width {
                    var sum = 0
                    for j in 0..<factor {
                        let line = image.base + (row * factor + j) * image.bytesPerRow + column * factor
                        for i in 0..<factor { sum += Int(line[i]) }
                    }
                    out[row * width + column] = Float(sum) * share
                }
            }
        }
        pixels = result
    }
}

/// Disco trovato senza tocco, in pixel dell'immagine originale.
public struct FoundDisc: Equatable {
    public let x: Double
    public let y: Double
    public let radius: Double
    public let arc: Double

    public init(x: Double, y: Double, radius: Double, arc: Double) {
        self.x = x
        self.y = y
        self.radius = radius
        self.arc = arc
    }
}

/// Cerca un disco da 450 mm: un cerchio il cui raggio concorda con la distanza LiDAR.
/// I 450 mm servono solo a riconoscerlo: la scala resta quella del LiDAR.
/// - Parameters:
///   - fx: lunghezza focale in pixel dell'immagine originale.
///   - down: direzione del basso nell'immagine, in radianti, come in `EdgeTracker`.
/// - Returns: tutti i dischi trovati. Per primo il più vicino, se il suo bordo si vede quasi quanto il migliore.
public func findDiscs(in image: SmallImage, depth: DepthGrid, fx: Double, down: Double = 0) -> [FoundDisc] {
    let minimumArc = 0.5, tolerance = 0.1
    let search = CircleSearch(image, down: down)
    let factor = Double(image.factor), fullWidth = Double(image.width) * factor
    let depthFx = fx * Double(depth.width) / fullWidth
    let toDepth = Double(depth.width) / Double(image.width)
    var found: [Circle] = []
    for start in search.starts(depth: depth, toDepth: toDepth, radiusTimesMetres: 0.225 * fx / factor) {
        let circle = search.refine(start)
        guard circle.arc >= minimumArc,
              let reading = readDisc(in: depth, atX: circle.x * toDepth, y: circle.y * toDepth, depthFx: depthFx),
              reading.isPlausible,
              abs(circle.radius * factor / (225 / reading.distanceMM * fx) - 1) <= tolerance else { continue }
        // Dello stesso disco può uscire un secondo cerchio, con il disco dietro: vale quello con più bordo visibile.
        if let same = found.firstIndex(where: { hypot($0.x - circle.x, $0.y - circle.y) < 0.4 * $0.radius }) {
            if circle.arc > found[same].arc { found[same] = circle }
        } else {
            found.append(circle)
        }
    }
    let clearest = found.map(\.arc).max() ?? 0
    func isClear(_ circle: Circle) -> Bool { circle.arc >= clearest - 0.15 }
    found.sort { isClear($0) == isClear($1) ? $0.radius > $1.radius : isClear($0) }
    // Il centro del pixel ridotto k è il centro del suo gruppo di pixel originali.
    let shift = (factor - 1) / 2
    return found.map {
        FoundDisc(x: $0.x * factor + shift, y: $0.y * factor + shift, radius: $0.radius * factor, arc: $0.arc)
    }
}

/// Decide quando accettare o abbandonare un disco: una ricerca singola può sbagliare.
public struct DiscSelector {
    /// Ricerche senza il disco scelto prima di abbandonarlo: qualcuno può passarci davanti.
    private static let missesToDrop = 3
    public private(set) var disc: FoundDisc?
    private var candidate: FoundDisc?
    private var misses = 0

    public init() {}

    /// Vero se l'ultima ricerca ha confermato il disco scelto.
    public var isSettled: Bool { disc != nil && misses == 0 }

    /// - Parameter found: dischi dell'ultima ricerca, il preferito per primo.
    public mutating func add(_ found: [FoundDisc]) {
        // Finché il disco scelto si vede resta quello, e il punto non cambia: la misura della distanza non riparte.
        if let disc, found.contains(where: { Self.same(disc, $0) }) {
            misses = 0
            candidate = nil
            return
        }
        misses += 1
        let confirmed = candidate.flatMap { old in found.first { Self.same(old, $0) } }
        if disc != nil && misses < Self.missesToDrop {
            candidate = confirmed ?? found.first
            return
        }
        disc = confirmed
        candidate = confirmed == nil ? found.first : nil
        misses = 0
    }

    private static func same(_ a: FoundDisc, _ b: FoundDisc) -> Bool {
        hypot(a.x - b.x, a.y - b.y) <= 0.1 * a.radius && abs(b.radius / a.radius - 1) <= 0.1
    }
}

private struct Circle {
    var x: Double
    var y: Double
    var radius: Double
    var arc = 0.0
}

private struct CircleSearch {
    private static let smallest = 25.0
    private static let largest = 95.0
    private static let step = 2
    private static let starts = 16
    private static let strongest: Float = 5

    private let width: Int
    private let height: Int
    private let smooth: [Float]
    private let gradientX: [Float]
    private let gradientY: [Float]
    private let down: Double

    init(_ image: SmallImage, down: Double) {
        let w = image.width, h = image.height
        width = w
        height = h
        self.down = down
        // Gaussiana con sigma 1 px, poi differenze centrali.
        let kernel: [Float] = [0.00443, 0.05401, 0.24204, 0.39905, 0.24204, 0.05401, 0.00443]
        var rows = [Float](repeating: 0, count: w * h), blurred = rows, gx = rows, gy = rows
        image.pixels.withUnsafeBufferPointer { p in
            rows.withUnsafeMutableBufferPointer { out in
                for y in 0..<h {
                    for x in 0..<w {
                        var sum: Float = 0
                        for k in 0..<7 { sum += kernel[k] * p[y * w + min(max(x + k - 3, 0), w - 1)] }
                        out[y * w + x] = sum
                    }
                }
            }
        }
        rows.withUnsafeBufferPointer { p in
            blurred.withUnsafeMutableBufferPointer { out in
                for y in 0..<h {
                    for x in 0..<w {
                        var sum: Float = 0
                        for k in 0..<7 { sum += kernel[k] * p[min(max(y + k - 3, 0), h - 1) * w + x] }
                        out[y * w + x] = sum
                    }
                }
            }
        }
        for y in 1..<max(1, h - 1) {
            for x in 1..<max(1, w - 1) {
                gx[y * w + x] = (blurred[y * w + x + 1] - blurred[y * w + x - 1]) / 2
                gy[y * w + x] = (blurred[(y + 1) * w + x] - blurred[(y - 1) * w + x]) / 2
            }
        }
        smooth = blurred
        gradientX = gx
        gradientY = gy
    }

    /// Centri con il bordo più netto, da scuro dentro a chiaro fuori, solo nella metà inferiore.
    /// - Parameter radiusTimesMetres: raggio atteso in pixel ridotti, moltiplicato per la distanza in metri.
    func starts(depth: DepthGrid, toDepth: Double, radiusTimesMetres: Double) -> [Circle] {
        let angles = stride(from: -105.0, through: 105, by: 6).map { down + $0 * .pi / 180 }
        let cosines = angles.map { Float(cos($0)) }, sines = angles.map { Float(sin($0)) }
        let ratio = 1.058
        let radii = (0...).lazy.map { Self.smallest * pow(ratio, Double($0)) }.prefix { $0 <= Self.largest }
        let sizes = Array(radii)
        var scored: [(score: Float, circle: Circle)] = []
        gradientX.withUnsafeBufferPointer { gx in
            gradientY.withUnsafeBufferPointer { gy in
                for y in stride(from: 0, to: height, by: Self.step) {
                    for x in stride(from: 0, to: width, by: Self.step) {
                        let column = min(Int(Double(x) * toDepth), depth.width - 1)
                        let row = min(Int(Double(y) * toDepth), depth.height - 1)
                        let metres = Double(depth.metres[row * depth.width + column])
                        guard metres.isFinite, metres > 0.3 else { continue }
                        // Al centro il manicotto può essere più vicino della faccia, anche di 40 cm: il raggio vero è minore.
                        let expected = radiusTimesMetres / metres
                        var best: Float = 0, bestRadius = 0.0
                        for radius in sizes where radius >= 0.6 * expected && radius <= 1.15 * expected {
                            var sum: Float = 0
                            for a in cosines.indices {
                                let u = Int(Float(x) + Float(radius) * cosines[a] + 0.5)
                                let v = Int(Float(y) + Float(radius) * sines[a] + 0.5)
                                guard u >= 0, v >= 0, u < width, v < height else { continue }
                                let i = v * width + u
                                sum += min(max(gx[i] * cosines[a] + gy[i] * sines[a], -1), Self.strongest)
                            }
                            if sum > best { best = sum; bestRadius = radius }
                        }
                        if best > 0 { scored.append((best, Circle(x: Double(x), y: Double(y), radius: bestRadius))) }
                    }
                }
            }
        }
        scored.sort { $0.score > $1.score }
        var chosen: [Circle] = []
        for (_, circle) in scored {
            guard chosen.allSatisfy({ hypot($0.x - circle.x, $0.y - circle.y) > 0.25 * $0.radius || abs(circle.radius / $0.radius - 1) > 0.08 }) else { continue }
            chosen.append(circle)
            if chosen.count == Self.starts { break }
        }
        return chosen
    }

    /// Cerchio ai minimi quadrati pesati, come in `EdgeTracker`, con raggio libero.
    func refine(_ start: Circle) -> Circle {
        var circle = start
        let angles = stride(from: -105.0, through: 105, by: 2).map { down + $0 * .pi / 180 }
        let cosines = angles.map { cos($0) }, sines = angles.map { sin($0) }
        let window = 4.0, spacing = 0.25, count = 33
        var profile = [Double](repeating: 0, count: count)
        for _ in 0..<25 {
            var normal = [Double](repeating: 0, count: 9), right = [0.0, 0.0, 0.0]
            var edges: [(angle: Int, error: Double)] = []
            for a in angles.indices {
                for k in 0..<count {
                    let distance = circle.radius - window + Double(k) * spacing
                    profile[k] = value(circle.x + distance * cosines[a], circle.y + distance * sines[a])
                }
                var top = 0, steepest = -Double.infinity
                for k in 1..<(count - 1) {
                    let slope = (profile[k + 1] - profile[k - 1]) / (2 * spacing)
                    if slope > steepest { top = k; steepest = slope }
                }
                guard steepest > 2.5, top > 1, top < count - 2 else { continue }
                let error = -window + Double(top) * spacing
                edges.append((a, error))
                let weight = 1 / (1 + (error / 0.8) * (error / 0.8)), square = weight * weight
                let row = [cosines[a], sines[a], 1.0]
                for m in 0..<3 {
                    right[m] += square * row[m] * error
                    for n in 0..<3 { normal[3 * m + n] += square * row[m] * row[n] }
                }
            }
            guard edges.count >= 20, let move = solve3(normal, right) else {
                circle.arc = 0
                return circle
            }
            let close = edges.filter { abs($0.error - move[0] * cosines[$0.angle] - move[1] * sines[$0.angle] - move[2]) < 0.8 }
            circle.arc = Double(close.count) / Double(angles.count)
            circle.x += min(max(move[0], -2), 2)
            circle.y += min(max(move[1], -2), 2)
            circle.radius += min(max(move[2], -1), 1)
            if move.allSatisfy({ abs($0) < 0.01 }) { break }
        }
        return circle
    }

    private func value(_ x: Double, _ y: Double) -> Double {
        let u = min(max(x, 0), Double(width) - 1.001), v = min(max(y, 0), Double(height) - 1.001)
        let i = Int(u), j = Int(v), k = j * width + i
        let fu = Float(u - Double(i)), fv = Float(v - Double(j))
        let upper = smooth[k] + (smooth[k + 1] - smooth[k]) * fu
        let lower = smooth[k + width] + (smooth[k + width + 1] - smooth[k + width]) * fu
        return Double(upper + (lower - upper) * fv)
    }
}
