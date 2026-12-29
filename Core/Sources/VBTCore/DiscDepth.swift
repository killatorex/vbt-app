import Foundation

/// Mappa di profondità del LiDAR: metri lungo l'asse ottico, per righe.
public struct DepthGrid {
    public let width: Int
    public let height: Int
    public let metres: [Float]
    /// 0 = bassa, 1 = media, 2 = alta.
    public let confidence: [UInt8]?

    public init(width: Int, height: Int, metres: [Float], confidence: [UInt8]?) {
        self.width = width
        self.height = height
        self.metres = metres
        self.confidence = confidence
    }
}

public struct DiscReading: Equatable {
    public let distanceMM: Double
    /// Semiampiezza tra 25° e 75° percentile.
    public let spreadMM: Double
    public let pixels: Int

    /// Oltre 50 mm il punto toccato non è la faccia di un disco. Soglia stimata: misure valide tra 18 e 23 mm.
    public var isPlausible: Bool { spreadMM <= 50 }

    public init(distanceMM: Double, spreadMM: Double, pixels: Int) {
        self.distanceMM = distanceMM
        self.spreadMM = spreadMM
        self.pixels = pixels
    }
}

/// Distanza della faccia del disco: mediana sul 70% interno del raggio, come `depth_scale.py`.
/// La mediana esclude il manicotto, che sporge verso la camera nel punto toccato.
/// - Parameter depthFx: lunghezza focale riferita alla larghezza della mappa di profondità, in px.
public func readDisc(in grid: DepthGrid, atX x: Double, y: Double, depthFx: Double,
                     discDiameterMM: Double = 450) -> DiscReading? {
    guard x >= 0, y >= 0, x < Double(grid.width), y < Double(grid.height), depthFx > 0 else { return nil }
    let minimumPixels = 20
    var radius = 6.0
    var reading: DiscReading?
    for _ in 0..<4 {
        let z = validDepths(in: grid, x: x, y: y, radius: radius)
        guard z.count >= minimumPixels else { return nil }
        let median = percentile(z, 0.5)
        reading = DiscReading(distanceMM: median * 1000,
                              spreadMM: (percentile(z, 0.75) - percentile(z, 0.25)) * 500,
                              pixels: z.count)
        radius = max(3, 0.7 * discDiameterMM / 2 / (median * 1000) * depthFx)
    }
    return reading
}

public func millimetresPerPixel(distanceMM: Double, fx: Double) -> Double {
    distanceMM / fx
}

private func validDepths(in grid: DepthGrid, x: Double, y: Double, radius: Double) -> [Double] {
    let columns = max(0, Int(x - radius))...min(grid.width - 1, Int(x + radius) + 1)
    let rows = max(0, Int(y - radius))...min(grid.height - 1, Int(y + radius) + 1)
    var result: [Double] = []
    for row in rows {
        for column in columns {
            let dx = Double(column) - x, dy = Double(row) - y
            guard dx * dx + dy * dy <= radius * radius else { continue }
            let index = row * grid.width + column
            if let confidence = grid.confidence, confidence[index] < 1 { continue }
            let z = Double(grid.metres[index])
            if z.isFinite, z > 0 { result.append(z) }
        }
    }
    return result.sorted()
}

private func percentile(_ sorted: [Double], _ p: Double) -> Double {
    let position = p * Double(sorted.count - 1)
    let low = Int(position), high = min(low + 1, sorted.count - 1)
    return sorted[low] + (sorted[high] - sorted[low]) * (position - Double(low))
}
