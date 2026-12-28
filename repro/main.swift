// Prova temporanea: stesse impostazioni di SetRecorder, tempi simili a quelli di ARKit.
import AVFoundation
import Foundation

func run(_ name: String, base: Double, seconds: Double, jitterUS: Double, duplicateAt: Int? = nil, swapAt: Int? = nil) {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
    let writer = try! AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: 1920, AVVideoHeightKey: 1440,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 20_000_000],
    ])
    input.expectsMediaDataInRealTime = true
    input.mediaTimeScale = 1_000_000
    input.transform = CGAffineTransform(rotationAngle: .pi / 2)
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
    writer.add(input)
    guard writer.startWriting() else { print(name, "startWriting", writer.error as Any); return }
    var buffers: [CVPixelBuffer] = []
    for i in 0..<4 {
        var b: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1920, 1440, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b)
        CVPixelBufferLockBaseAddress(b!, [])
        for p in 0..<2 { memset(CVPixelBufferGetBaseAddressOfPlane(b!, p), Int32(60 + 30 * i), CVPixelBufferGetBytesPerRowOfPlane(b!, p) * CVPixelBufferGetHeightOfPlane(b!, p)) }
        CVPixelBufferUnlockBaseAddress(b!, [])
        buffers.append(b!)
    }
    let start = Date()
    var n = 0
    while Double(n) / 60 < seconds, Date().timeIntervalSince(start) < 90 {
        guard writer.status == .writing else { break }
        guard input.isReadyForMoreMediaData else { usleep(1000); continue }
        let k = n == duplicateAt ? n - 1 : n == swapAt ? n + 1 : n - 1 == swapAt ? n - 1 : n
        let t = base + Double(k) / 60 + (duplicateAt == nil && swapAt == nil ? Double.random(in: -jitterUS...jitterUS) / 1e6 : 0)
        let time = CMTime(seconds: t, preferredTimescale: 1_000_000)
        if n == 0 { writer.startSession(atSourceTime: time) }
        if !adaptor.append(buffers[n % 4], withPresentationTime: time) { break }
        n += 1
    }
    let done = DispatchSemaphore(value: 0)
    if writer.status == .writing { input.markAsFinished(); writer.finishWriting { done.signal() }; done.wait() }
    print("ESITO", name, "fotogrammi", n, "stato", writer.status.rawValue, "errore", writer.error.map { $0 as NSError } as Any)
    if let e = writer.error { print("TESTO", e.localizedDescription) }
    try? FileManager.default.removeItem(at: url)
}
run("tempi regolari 35 s", base: 200_000, seconds: 35, jitterUS: 0)
run("jitter 100 us", base: 200_000, seconds: 35, jitterUS: 100)
run("tempo duplicato", base: 200_000, seconds: 5, jitterUS: 0, duplicateAt: 120)
run("due fotogrammi scambiati", base: 3150, seconds: 5, jitterUS: 0, swapAt: 120)
