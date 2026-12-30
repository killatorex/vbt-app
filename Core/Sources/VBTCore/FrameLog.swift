import Foundation

/// Righe CSV con tempo reale, parametri ottici e distanza del disco per ogni fotogramma salvato.
public enum FrameLog {
    public static let header = "frame,timestamp_s,fx,fy,cx,cy,disc_mm,disc_spread_mm,disc_px,up_x,up_y,up_z"

    public static func row(frame: Int, timestamp: Double, fx: Double, fy: Double, cx: Double, cy: Double,
                           up: Vector, disc: DiscReading?) -> String {
        let optics = [fx, fy, cx, cy].map { fixed($0, 4) }
        let reading = disc.map { [fixed($0.distanceMM, 1), fixed($0.spreadMM, 1), String($0.pixels)] } ?? ["", "", ""]
        return ([String(frame), fixed(timestamp, 6)] + optics + reading + [up.x, up.y, up.z].map { fixed($0, 5) }).joined(separator: ",")
    }

    /// `String(format:)` senza locale usa sempre il punto decimale.
    private static func fixed(_ value: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", value)
    }
}
