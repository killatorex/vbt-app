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

/// Piano verticale in cui si muove il disco, di fronte al telefono.
/// Dà l'altezza vera anche con il telefono inclinato: la distanza del disco cambia mentre sale.
public struct VerticalPlane {
    private let up: Vector
    private let normal: Vector
    private let offset: Double

    /// - Parameters:
    ///   - up: direzione dell'alto, di lunghezza 1.
    ///   - distanceMM: distanza LiDAR lungo l'asse ottico, misurata con il disco nel pixel (x, y).
    /// - Returns: nil se il telefono non è circa in verticale (oltre 45°).
    public init?(up: Vector, distanceMM: Double, x: Double, y: Double, optics: Optics) {
        guard up.x < -0.7 else { return nil }
        let ahead = Vector(0, 0, -1)
        normal = ahead - up * ahead.dot(up)
        self.up = up
        offset = normal.dot(optics.ray(x: x, y: y) * distanceMM)
        guard offset > 0 else { return nil }
    }

    /// Altezza in mm rispetto alla fotocamera, positiva verso l'alto.
    public func height(x: Double, y: Double, optics: Optics) -> Double? {
        let ray = optics.ray(x: x, y: y), slope = normal.dot(ray)
        guard slope > 0.1 else { return nil }
        return up.dot(ray) * offset / slope
    }
}
