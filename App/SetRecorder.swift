import ARKit
import AVFoundation
import VBTCore

/// Scrive il video con i tempi reali dei fotogrammi e un CSV con un rigo per fotogramma salvato.
/// Va usato sempre dalla stessa coda.
final class SetRecorder {
    let folder: URL
    private(set) var written = 0
    private(set) var skipped = 0

    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let csv: FileHandle
    private var started = false

    init(size: CGSize) throws {
        let name = DateFormatter()
        name.locale = Locale(identifier: "en_US_POSIX")
        name.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        folder = documents.appendingPathComponent("Serie_" + name.string(from: Date()), isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        writer = try AVAssetWriter(outputURL: folder.appendingPathComponent("video.mov"), fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 20_000_000],
        ])
        input.expectsMediaDataInRealTime = true
        input.mediaTimeScale = 1_000_000
        input.transform = CGAffineTransform(rotationAngle: .pi / 2)
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        guard writer.canAdd(input) else { throw CocoaError(.fileWriteUnknown) }
        writer.add(input)

        let csvURL = folder.appendingPathComponent("fotogrammi.csv")
        try Data((FrameLog.header + "\n").utf8).write(to: csvURL)
        csv = try FileHandle(forWritingTo: csvURL)
        try csv.seekToEnd()

        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    func append(_ frame: ARFrame, up: Vector, disc: DiscReading?) throws {
        let time = CMTime(seconds: frame.timestamp, preferredTimescale: 1_000_000)
        if !started {
            writer.startSession(atSourceTime: time)
            started = true
        }
        guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        guard input.isReadyForMoreMediaData else {
            skipped += 1
            return
        }
        guard adaptor.append(frame.capturedImage, withPresentationTime: time) else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        let k = frame.camera.intrinsics
        let row = FrameLog.row(frame: written, timestamp: frame.timestamp,
                               fx: Double(k[0][0]), fy: Double(k[1][1]), cx: Double(k[2][0]), cy: Double(k[2][1]),
                               up: up, disc: disc)
        try csv.write(contentsOf: Data((row + "\n").utf8))
        written += 1
    }

    /// Traccia del disco, per verificare i calcoli sugli stessi fotogrammi.
    func writeTrack(_ rows: [String]) {
        let text = (["timestamp_s,x_px,y_px,arc,height_mm,radius_px,disc_mm,distance_mm"] + rows).joined(separator: "\n") + "\n"
        try? Data(text.utf8).write(to: folder.appendingPathComponent("traccia.csv"))
    }

    /// Mappa LiDAR a bilanciere fermo, per verificare la scala.
    func writeDepth(_ grid: DepthGrid) {
        try? Data(grid.csv.utf8).write(to: folder.appendingPathComponent("lidar.csv"))
    }

    func finish(_ completion: @escaping (Error?) -> Void) {
        try? csv.close()
        guard started, writer.status == .writing else {
            let error = writer.error
            writer.cancelWriting()
            completion(error ?? CocoaError(.fileWriteUnknown))
            return
        }
        input.markAsFinished()
        writer.finishWriting { [writer] in
            completion(writer.status == .completed ? nil : writer.error ?? CocoaError(.fileWriteUnknown))
        }
    }
}
