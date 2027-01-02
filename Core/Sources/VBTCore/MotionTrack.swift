import Foundation

/// Vettore nelle coordinate della fotocamera ARKit: x lungo il lato lungo del sensore, z verso l'utente.
public struct Vector: Equatable {
    public let x: Double
    public let y: Double
    public let z: Double

    public init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    func dot(_ b: Vector) -> Double { x * b.x + y * b.y + z * b.z }
    static func + (a: Vector, b: Vector) -> Vector { Vector(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vector, b: Vector) -> Vector { Vector(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vector, k: Double) -> Vector { Vector(a.x * k, a.y * k, a.z * k) }
}

/// Parametri ottici di un fotogramma, in pixel dell'immagine.
public struct Optics {
    public let fx: Double
    public let fy: Double
    public let cx: Double
    public let cy: Double

    public init(fx: Double, fy: Double, cx: Double, cy: Double) {
        self.fx = fx
        self.fy = fy
        self.cx = cx
        self.cy = cy
    }

    /// Direzione del pixel, con profondità 1 lungo l'asse ottico.
    func ray(x: Double, y: Double) -> Vector { Vector((x - cx) / fx, -(y - cy) / fy, -1) }
}

/// Movimento del disco nello spazio, calcolato a fine serie.
/// La distanza di partenza è quella del LiDAR. Poi il bilanciere può avvicinarsi o allontanarsi: la distanza cambia
/// in proporzione inversa al raggio del disco nell'immagine, rispetto al raggio misurato a bilanciere fermo.
/// Dà l'altezza vera anche con il telefono inclinato.
public struct MotionTrack {
    public struct Point: Equatable {
        public let time: Double
        /// Altezza in mm rispetto alla fotocamera, positiva verso l'alto; nil se il disco non si vede.
        public let heightMM: Double?
        /// Distanza orizzontale dal telefono, in mm.
        public let distanceMM: Double
    }

    private struct Sample {
        let time: Double
        let fix: DiscFix
        let optics: Optics
    }

    private let up: Vector
    private let ahead: Vector
    private var samples: [Sample] = []

    /// - Parameter up: direzione dell'alto, di lunghezza 1. Oltre 45° di inclinazione il telefono è considerato dritto.
    public init(up: Vector) {
        let up = up.x < -0.7 ? up : Vector(-1, 0, 0)
        self.up = up
        // Direzione orizzontale verso il disco, di lunghezza 1.
        let axis = Vector(0, 0, -1), level = axis - up * axis.dot(up)
        ahead = level * (1 / level.dot(level).squareRoot())
    }

    public mutating func add(time: Double, fix: DiscFix, optics: Optics) {
        samples.append(Sample(time: time, fix: fix, optics: optics))
    }

    /// - Parameters:
    ///   - distanceMM: distanza LiDAR lungo l'asse ottico, a bilanciere fermo.
    ///   - radiusPerFx: raggio del disco a bilanciere fermo, diviso per la lunghezza focale.
    public func points(distanceMM: Double, radiusPerFx: Double) -> [Point] {
        let size = distanceMM * radiusPerFx
        let measured = zip(samples, speeds()).compactMap { s, speed -> (time: Double, distance: Double)? in
            guard s.fix.found, s.fix.hasRadius, s.fix.radius > 0, speed < Self.slow else { return nil }
            let depth = size / (s.fix.radius / s.optics.fx)
            return (s.time, depth * ahead.dot(s.optics.ray(x: s.fix.x, y: s.fix.y)))
        }
        let start = samples.first { $0.fix.found }.map { distanceMM * ahead.dot($0.optics.ray(x: $0.fix.x, y: $0.fix.y)) } ?? distanceMM
        var smooth = smoothDistances(measured, at: samples.map(\.time), start: start)
        // Se lo spostamento è più piccolo dell'incertezza sul bordo, il bilanciere conta come fermo: vale il LiDAR.
        let changes = smooth.map { abs($0 / start - 1) }.sorted()
        let radius = radiusPerFx * (samples.first?.optics.fx ?? 1)
        if let largest = changes.isEmpty ? nil : changes[changes.count * 95 / 100], largest * radius <= Self.edgeError * max(1, radius / 125) {
            smooth = smooth.map { _ in start }
        }
        return zip(samples, smooth).map { s, distance in
            guard s.fix.found else { return Point(time: s.time, heightMM: nil, distanceMM: distance) }
            // Il centro va riportato al raggio che corrisponde alla distanza senza rumore.
            let slope = ahead.dot(s.optics.ray(x: s.fix.x, y: s.fix.y))
            guard slope > 0.1 else { return Point(time: s.time, heightMM: nil, distanceMM: distance) }
            let change = size * s.optics.fx * slope / distance - s.fix.radius
            let ray = s.optics.ray(x: s.fix.x + s.fix.slopeX * change, y: s.fix.y + s.fix.slopeY * change)
            return Point(time: s.time, heightMM: up.dot(ray) * distance / ahead.dot(ray), distanceMM: distance)
        }
    }

    /// Incertezza sul raggio, in pixel, quando lo sfondo dietro il bordo cambia. Stimata sui due video di riferimento.
    private static let edgeError = 2.2

    /// In m/s. Più veloce di così l'immagine mossa fa sembrare il disco più piccolo, anche del 2%. Soglia stimata.
    private static let slow = 0.2

    /// Velocità del disco nell'immagine su circa 0,1 s, in m/s. Infinita se il disco non si vede.
    private func speeds() -> [Double] {
        samples.indices.map { i in
            let a = samples[max(i - 3, 0)], b = samples[min(i + 3, samples.count - 1)]
            guard a.fix.found, b.fix.found, b.time > a.time, samples[i].fix.radius > 0 else { return .infinity }
            return hypot(b.fix.x - a.fix.x, b.fix.y - a.fix.y) * 0.225 / samples[i].fix.radius / (b.time - a.time)
        }
    }

    /// Mediana e poi media su 0,5 s, centrate: il calcolo avviene a fine serie, quindi senza ritardo.
    /// Dove il raggio manca, la distanza va in linea retta tra le misure vicine.
    private func smoothDistances(_ measured: [(time: Double, distance: Double)], at times: [Double], start: Double) -> [Double] {
        let half = 0.25, minimum = 5
        func windows(_ values: [(time: Double, distance: Double)], _ reduce: ([Double]) -> Double) -> [(time: Double, distance: Double)] {
            var low = 0, high = 0
            return values.compactMap { centre in
                while values[low].time < centre.time - half { low += 1 }
                while high < values.count && values[high].time <= centre.time + half { high += 1 }
                return high - low >= minimum ? (centre.time, reduce(values[low..<high].map(\.distance))) : nil
            }
        }
        let steady = windows(windows(measured) { $0.sorted()[$0.count / 2] }) { $0.reduce(0, +) / Double($0.count) }
        guard let first = steady.first, let last = steady.last else { return times.map { _ in start } }
        var k = 0
        return times.map { time in
            if time <= first.time { return first.distance }
            if time >= last.time { return last.distance }
            while steady[k + 1].time < time { k += 1 }
            let a = steady[k], b = steady[k + 1]
            return a.distance + (b.distance - a.distance) * (time - a.time) / (b.time - a.time)
        }
    }
}
