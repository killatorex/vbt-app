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

extension DepthGrid {
    /// Una riga per riga della mappa: prima le distanze in mm, poi le confidenze. Zero se manca la distanza.
    public var csv: String {
        func rows(_ text: (Int) -> String) -> [String] {
            (0..<height).map { row in (0..<width).map { text(row * width + $0) }.joined(separator: ",") }
        }
        let distances = rows { metres[$0].isFinite ? String(Int(metres[$0] * 1000)) : "0" }
        let confidences = confidence.map { values in rows { String(values[$0]) } } ?? []
        return (distances + confidences).joined(separator: "\n") + "\n"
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

/// Distanza della faccia del disco: mediana sulla corona tra il 40% e l'85% del raggio.
/// Il centro è escluso perché il manicotto sporge verso la camera, l'orlo perché il LiDAR lo mescola allo sfondo.
/// - Parameter depthFx: lunghezza focale riferita alla larghezza della mappa di profondità, in px.
public func readDisc(in grid: DepthGrid, atX x: Double, y: Double, depthFx: Double,
                     discDiameterMM: Double = 450) -> DiscReading? {
    guard x >= 0, y >= 0, x < Double(grid.width), y < Double(grid.height), depthFx > 0 else { return nil }
    let minimumPixels = 20
    // Prima stima dal punto toccato, anche se è il manicotto: serve solo per il raggio della corona.
    let centre = validDepths(in: grid, x: x, y: y, from: 0, to: 6)
    guard centre.count >= minimumPixels else { return nil }
    var distance = percentile(centre, 0.5) * 1000
    var reading: DiscReading?
    for _ in 0..<4 {
        let radius = max(4, discDiameterMM / 2 / distance * depthFx)
        let ring = validDepths(in: grid, x: x, y: y, from: 0.4 * radius, to: 0.85 * radius)
        guard ring.count >= minimumPixels else { return nil }
        // Attraverso i fori del disco si vede lo sfondo, sempre più lontano: il 25° percentile resta sul disco.
        let near = percentile(ring, 0.25)
        let face = ring.filter { abs($0 - near) <= 0.1 }
        // Se la faccia è meno di metà della corona, la dispersione di tutta la corona segnala l'errore.
        let sample = 2 * face.count >= ring.count ? face : ring
        distance = percentile(sample, 0.5) * 1000
        reading = DiscReading(distanceMM: distance,
                              spreadMM: (percentile(sample, 0.75) - percentile(sample, 0.25)) * 500,
                              pixels: sample.count)
    }
    return reading
}

/// Letture dell'ultimo secondo. Una lettura singola può cadere sul manicotto: conta la mediana.
public struct DistanceWindow {
    private static let length = 60
    private static let minimum = 15
    private var readings: [DiscReading?] = []

    public init() {}

    /// Vero subito dopo il tocco, quando le letture sono ancora poche.
    public var isFilling: Bool { readings.count < Self.minimum }

    public mutating func add(_ reading: DiscReading?) {
        readings.append(reading)
        if readings.count > Self.length { readings.removeFirst() }
    }

    /// Nil se le letture sono poche. La dispersione comprende l'oscillazione della distanza nel tempo.
    public var reading: DiscReading? {
        let valid = readings.compactMap { $0 }
        guard valid.count >= Self.minimum, 2 * valid.count >= readings.count else { return nil }
        let distances = valid.map(\.distanceMM).sorted(), spreads = valid.map(\.spreadMM).sorted()
        let wobble = (percentile(distances, 0.9) - percentile(distances, 0.1)) / 2
        return DiscReading(distanceMM: percentile(distances, 0.5), spreadMM: max(percentile(spreads, 0.5), wobble),
                           pixels: valid.map(\.pixels).sorted()[valid.count / 2])
    }
}

public func millimetresPerPixel(distanceMM: Double, fx: Double) -> Double {
    distanceMM / fx
}

private func validDepths(in grid: DepthGrid, x: Double, y: Double, from inner: Double, to radius: Double) -> [Double] {
    let columns = max(0, Int(x - radius))...min(grid.width - 1, Int(x + radius) + 1)
    let rows = max(0, Int(y - radius))...min(grid.height - 1, Int(y + radius) + 1)
    var result: [Double] = []
    for row in rows {
        for column in columns {
            let dx = Double(column) - x, dy = Double(row) - y
            let square = dx * dx + dy * dy
            guard square <= radius * radius, square >= inner * inner else { continue }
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
