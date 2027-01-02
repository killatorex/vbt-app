import ARKit
import UIKit
import VBTCore

struct LiveReading {
    var disc: DiscReading?
    /// Letture ancora insufficienti dopo il tocco.
    var isMeasuring = false
    var scale: Double?
    var fps = 0.0
    /// Disco indicato, in punti dello schermo.
    var ringCentre: CGPoint?
    var ringRadius: Double?
}

struct SetSummary: Identifiable {
    var id: UUID { saved.id }
    let saved: SavedSet
    let written: Int
    let missedByCamera: Int
    let skippedByWriter: Int
    let effectiveFPS: Double
    let longestGapMS: Double
    let nominalFPS: Int
    let resolution: String
    let disc: DiscReading?
    let scale: Double?
    /// Distanza minima e massima durante la serie, in mm.
    let distances: ClosedRange<Double>?
}

/// Riceve i fotogrammi da ARKit, misura il disco e registra la serie.
final class CaptureController: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var live = LiveReading()
    @Published private(set) var isRecording = false
    @Published private(set) var isSaving = false
    @Published private(set) var hasTarget = false
    /// Falso se l'utente ha toccato il disco: la ricerca automatica non deve cambiarlo.
    @Published private(set) var isAutomatic = true
    @Published var summary: SetSummary?
    @Published var message: String?

    let history = HistoryStore()
    let session = ARSession()
    private let queue = DispatchQueue(label: "vbt.capture", qos: .userInitiated)

    /// Una ricerca del disco dura più di un fotogramma.
    private let searchQueue = DispatchQueue(label: "vbt.search", qos: .utility)

    // Stato usato solo da `queue`.
    private var target: CGPoint?
    private var automatic = true
    private var selector = DiscSelector()
    private var isSearching = false
    private var lastSearch = 0.0
    /// Cambia a ogni tocco: il risultato di una ricerca precedente va scartato.
    private var searchRound = 0
    private var viewSize = CGSize.zero
    private var recorder: SetRecorder?
    /// Video in chiusura, e che cosa fare quando sono tutti chiusi.
    private var closing = 0
    private var whenClosed: [() -> Void] = []
    private var recordingClock = FrameClock(nominalFPS: 60)
    private var liveClock = FrameClock(nominalFPS: 60)
    private var distances = DistanceWindow()
    private var latestScale: Double?
    /// Misura con il bilanciere fermo, presa alla pressione di Registra: poi il disco lascia il punto toccato.
    private var startDisc: DiscReading?
    private var startScale: Double?
    private var lift = Lift.bench
    private var startDepth: DepthGrid?
    private var tracker: EdgeTracker?
    private var motion: MotionTrack?
    private var trackRows: [(fix: DiscFix, lidarMM: Double?)] = []
    /// Punto toccato a mano in una serie precedente: resta valido finché la ricerca non trova di meglio.
    private var tapped = false
    private var nominalFPS = 60
    private var resolution = CGSize.zero

    override init() {
        super.init()
        session.delegate = self
        session.delegateQueue = queue
        #if targetEnvironment(simulator)
        showSample(UserDefaults.standard.string(forKey: "schermata") ?? "")
        #endif
    }

    func start() {
        guard ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
            #if !targetEnvironment(simulator)
            message = "Questo dispositivo non ha il LiDAR."
            #endif
            return
        }
        let configuration = ARWorldTrackingConfiguration()
        configuration.frameSemantics = .sceneDepth
        let format = configuration.videoFormat
        queue.async {
            // Il telefono può essere stato spostato: il disco trovato da solo va cercato di nuovo.
            // Durante una serie (per esempio dopo il Centro di Controllo) non cambia nulla.
            if self.recorder == nil {
                if self.automatic { self.restartSearch() } else { self.distances = DistanceWindow() }
            }
            self.nominalFPS = format.framesPerSecond
            self.resolution = format.imageResolution
            self.liveClock = FrameClock(nominalFPS: Double(format.framesPerSecond))
        }
        session.run(configuration)
    }

    /// L'app va in secondo piano: iOS le lascia il tempo di salvare la serie in corso.
    func pause() {
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        task = UIApplication.shared.beginBackgroundTask(withName: "Salva la serie", expirationHandler: end)
        stopRecording(completion: end)
        session.pause()
    }

    func setViewSize(_ size: CGSize) {
        queue.async { self.viewSize = size }
    }

    /// Torna alla ricerca automatica dopo un tocco.
    func searchAgain() {
        guard !isRecording else { return }
        hasTarget = false
        isAutomatic = true
        live = LiveReading(fps: live.fps)
        queue.async {
            guard self.recorder == nil else { return }
            self.automatic = true
            self.restartSearch()
        }
    }

    /// Solo da `queue`.
    private func restartSearch() {
        selector = DiscSelector()
        searchRound += 1
        tapped = false
        setTarget(nil)
    }

    /// Solo da `queue`.
    private func setTarget(_ point: CGPoint?) {
        target = point
        distances = DistanceWindow()
    }

    /// Correzione a mano. Il punto resta fisso nell'immagine: il telefono deve stare sul treppiede.
    func selectDisc(at point: CGPoint, in size: CGSize) {
        guard !isRecording, size.width > 0, size.height > 0, let frame = session.currentFrame else { return }
        let toView = frame.displayTransform(for: .portrait, viewportSize: size)
        let normalized = CGPoint(x: point.x / size.width, y: point.y / size.height).applying(toView.inverted())
        hasTarget = true
        isAutomatic = false
        // Fino alla prossima lettura mostra il punto toccato, non il cerchio di prima.
        live = LiveReading(isMeasuring: true, fps: live.fps, ringCentre: point)
        queue.async {
            guard self.recorder == nil else { return }
            self.automatic = false
            self.tapped = false
            self.searchRound += 1
            self.setTarget(normalized)
            self.viewSize = size
        }
    }

    func startRecording(lift: Lift) {
        guard !isRecording, !isSaving else { return }
        isRecording = true
        queue.async {
            // Lo schermo si aggiorna 4 volte al secondo: la misura può essere peggiorata nel frattempo.
            guard let disc = self.distances.reading, disc.isPlausible else {
                DispatchQueue.main.async {
                    self.isRecording = false
                    self.message = "Misura non affidabile: tocca di nuovo il disco."
                }
                return
            }
            do {
                self.startDisc = disc
                self.startScale = self.latestScale
                self.recorder = try SetRecorder(size: self.resolution)
                self.recordingClock = FrameClock(nominalFPS: Double(self.nominalFPS))
                self.lift = lift
                self.startDepth = nil
                self.tracker = nil
                self.motion = nil
                self.trackRows = []
            } catch {
                self.fail(error)
            }
        }
    }

    /// - Parameter completion: sul thread principale, quando risultati e video sono salvati, subito se non c'è nulla da salvare.
    func stopRecording(completion: @escaping () -> Void = {}) {
        queue.async {
            self.whenClosed.append(completion)
            guard let recorder = self.recorder else { return self.checkClosed() }
            self.recorder = nil
            self.distances = DistanceWindow()
            let summary = self.summarize(recorder)
            // Il tocco vale per una serie: per la prossima riparte la ricerca automatica.
            if !self.automatic {
                self.automatic = true
                self.selector = DiscSelector()
                self.searchRound += 1
                self.tapped = true
            }
            DispatchQueue.main.async {
                self.isRecording = false
                self.isSaving = true
                self.isAutomatic = true
                // Prima del video: i risultati restano anche se il video non si salva.
                self.keep(summary.saved)
            }
            self.close(recorder) { error in
                DispatchQueue.main.async {
                    self.isSaving = false
                    if let error {
                        self.message = "Video non salvato: \(error.localizedDescription)\n\(errorCodes(error))" + self.outcome(of: summary.saved)
                    } else {
                        self.summary = summary
                    }
                }
            }
        }
    }

    /// Solo da `queue`.
    private func close(_ recorder: SetRecorder, _ completion: @escaping (Error?) -> Void = { _ in }) {
        closing += 1
        recorder.finish { error in
            completion(error)
            self.queue.async {
                self.closing -= 1
                self.checkClosed()
            }
        }
    }

    /// Solo da `queue`.
    private func checkClosed() {
        guard closing == 0 else { return }
        let actions = whenClosed
        whenClosed = []
        DispatchQueue.main.async { actions.forEach { $0() } }
    }

    /// Calcola i risultati e scrive i CSV. Solo da `queue`.
    private func summarize(_ recorder: SetRecorder) -> SetSummary {
        let clock = recordingClock
        let points = tracker.flatMap { tracker in
            startDisc.flatMap { motion?.points(distanceMM: $0.distanceMM, radiusPerFx: tracker.referencePerFx) }
        } ?? []
        recorder.writeTrack(zip(trackRows, points).map { trackRow($0, $1) })
        if let depth = startDepth { recorder.writeDepth(depth) }
        var heights = HeightTrack()
        for point in points { heights.add(time: point.time, heightMM: point.heightMM) }
        let seen = points.filter { $0.heightMM != nil }.map(\.distanceMM)
        var saved = SavedSet(date: Date(), lift: lift, reps: heights.reps(lift))
        saved.visible = points.isEmpty ? 0 : Double(seen.count) / Double(points.count)
        saved.radiusRatio = tracker?.radiusRatio
        saved.folder = recorder.folder.lastPathComponent
        saved.build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return SetSummary(
            saved: saved,
            written: recorder.written,
            missedByCamera: clock.missedFrames,
            skippedByWriter: recorder.skipped,
            effectiveFPS: clock.frames > 0 ? clock.effectiveFPS * Double(recorder.written) / Double(clock.frames) : 0,
            longestGapMS: clock.longestGapMS,
            nominalFPS: nominalFPS,
            resolution: "\(Int(resolution.width)) × \(Int(resolution.height))",
            disc: startDisc,
            scale: startScale,
            distances: seen.min().flatMap { low in seen.max().map { low...$0 } })
    }

    /// Solo dal thread principale.
    private func keep(_ saved: SavedSet) {
        if !saved.reps.isEmpty { history.add(saved) }
    }

    /// Che fine hanno fatto i risultati, quando il video non si salva. Solo dal thread principale.
    private func outcome(of saved: SavedSet) -> String {
        if saved.reps.isEmpty { return "\nNessuna ripetizione riconosciuta." }
        return history.problem == nil ? "\nI risultati sono nello storico."
            : "\nAnche lo storico non si salva: apri Storico e premi Riprova prima di chiudere l'app."
    }

    private func fail(_ error: Error) {
        let failed = recorder
        let clock = recordingClock
        recorder = nil
        distances = DistanceWindow()
        // Le ripetizioni fatte prima dell'errore valgono comunque.
        let saved = failed.map { summarize($0).saved }
        if let failed { close(failed) }
        // Dati per risalire alla causa da una schermata.
        let details = [
            error.localizedDescription,
            errorCodes(error),
            String(format: "Durata %.2f s, intervallo massimo %.1f ms", clock.duration, clock.longestGapMS),
            "Salvati \(failed?.written ?? 0), persi \(clock.missedFrames) + \(failed?.skipped ?? 0)",
            "Stato termico \(ProcessInfo.processInfo.thermalState.rawValue) su 3",
        ].joined(separator: "\n")
        DispatchQueue.main.async {
            self.isRecording = false
            if let saved { self.keep(saved) }
            self.message = "Registrazione interrotta: \(details)" + (saved.map { self.outcome(of: $0) } ?? "")
        }
    }

    // MARK: ARSessionDelegate, sempre su `queue`

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        liveClock.add(frame.timestamp)
        let grid = frame.sceneDepth.flatMap { DepthGrid($0) }
        let now = grid.flatMap { grid in target.flatMap { measure(frame, grid, at: $0) } }
        let fx = Double(frame.camera.intrinsics[0][0])
        // Durante la serie il disco lascia il punto toccato: resta la misura iniziale.
        if recorder == nil && target != nil { distances.add(now) }
        if recorder == nil, automatic, let grid { search(frame, grid) }
        let disc = recorder == nil ? distances.reading : startDisc
        latestScale = disc.map { millimetresPerPixel(distanceMM: $0.distanceMM, fx: fx) }

        if let recorder, recordingClock.add(frame.timestamp) {
            do {
                let up = worldUp(frame)
                try recorder.append(frame, up: up, disc: now)
                if startDepth == nil { startDepth = grid }
                follow(frame, grid, up: up)
            } catch {
                fail(error)
            }
        }

        // Schermo aggiornato circa 4 volte al secondo.
        guard liveClock.frames >= max(2, nominalFPS / 4) else { return }
        let hasTarget = target != nil
        // Durante la serie il cerchio segue il disco e sparisce se non si vede.
        let fix = recorder == nil ? nil : trackRows.last?.fix
        let point = recorder == nil ? target : fix.flatMap { $0.found ? CGPoint(x: $0.x / resolution.width, y: $0.y / resolution.height) : nil }
        let ringDistance = fix.flatMap { $0.radius > 0 ? 225 / $0.radius * fx : nil } ?? disc.flatMap { $0.isPlausible ? $0.distanceMM : nil }
        let reading = LiveReading(disc: disc, isMeasuring: distances.isFilling, scale: latestScale, fps: liveClock.effectiveFPS,
                                  ringCentre: point.flatMap { onScreen($0, frame) },
                                  ringRadius: ringDistance.map { ringRadius($0, fx: fx) })
        liveClock = FrameClock(nominalFPS: Double(nominalFPS))
        liveClock.add(frame.timestamp)
        DispatchQueue.main.async {
            self.live = reading
            if self.isAutomatic { self.hasTarget = hasTarget }
        }
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        let denied = (error as? ARError)?.code == .cameraUnauthorized
        stopRecording()
        DispatchQueue.main.async {
            self.message = denied
                ? "Consenti l'accesso alla fotocamera in Impostazioni › App › VBT."
                : "Fotocamera non disponibile: \(error.localizedDescription)"
        }
    }

    func sessionWasInterrupted(_ session: ARSession) {
        stopRecording()
    }

    /// Cerca il disco ogni 0,7 s, oppure ogni 2 s se è già confermato, senza fermare la fotocamera.
    private func search(_ frame: ARFrame, _ grid: DepthGrid) {
        // Con il disco già confermato basta un controllo più raro: la ricerca consuma batteria.
        guard !isSearching, frame.timestamp - lastSearch >= (selector.isSettled ? 2 : 0.7), let image = smallImage(frame) else { return }
        isSearching = true
        lastSearch = frame.timestamp
        let fx = Double(frame.camera.intrinsics[0][0]), size = resolution, round = searchRound
        searchQueue.async {
            let found = findDiscs(in: image, depth: grid, fx: fx)
            self.queue.async {
                self.isSearching = false
                guard self.recorder == nil, self.automatic, round == self.searchRound else { return }
                let before = self.selector.disc
                self.selector.add(found)
                guard self.selector.disc != before || self.tapped else { return }
                if self.tapped {
                    // Non sostituire un disco scelto a mano con un altro, se la sua misura è ancora valida.
                    guard let disc = self.selector.disc, let target = self.target else { return }
                    let shift = hypot(disc.x - target.x * size.width, disc.y - target.y * size.height)
                    guard shift <= 0.5 * disc.radius || self.distances.reading?.isPlausible != true else { return }
                    self.tapped = false
                }
                self.setTarget(self.selector.disc.map { CGPoint(x: $0.x / size.width, y: $0.y / size.height) })
            }
        }
    }

    /// Il primo piano dell'immagine contiene la luminosità.
    private func withLuma<T>(_ frame: ARFrame, _ body: (Luma) -> T) -> T? {
        let buffer = frame.capturedImage
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        return body(Luma(base: base.assumingMemoryBound(to: UInt8.self),
                         width: CVPixelBufferGetWidthOfPlane(buffer, 0), height: CVPixelBufferGetHeightOfPlane(buffer, 0),
                         bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)))
    }

    private func smallImage(_ frame: ARFrame) -> SmallImage? {
        withLuma(frame) { SmallImage($0, factor: 3) }
    }

    /// - Parameter point: posizione nell'immagine, da 0 a 1.
    private func onScreen(_ point: CGPoint, _ frame: ARFrame) -> CGPoint? {
        guard viewSize.width > 0, viewSize.height > 0 else { return nil }
        let point = point.applying(frame.displayTransform(for: .portrait, viewportSize: viewSize))
        return CGPoint(x: point.x * viewSize.width, y: point.y * viewSize.height)
    }

    private func ringRadius(_ distanceMM: Double, fx: Double) -> Double {
        // Il sensore è orizzontale: larghezza e altezza si scambiano in verticale.
        discRadiusOnScreen(distanceMM: distanceMM, fx: fx,
                           imageWidth: resolution.height, imageHeight: resolution.width,
                           viewWidth: viewSize.width, viewHeight: viewSize.height)
    }

    /// Posizione del disco nel fotogramma. Il sensore è orizzontale: il basso della scena è verso destra.
    private func follow(_ frame: ARFrame, _ grid: DepthGrid?, up: Vector) {
        guard let target, let startDisc else { return }
        let k = frame.camera.intrinsics
        let fx = Double(k[0][0])
        let optics = Optics(fx: fx, fy: Double(k[1][1]), cx: Double(k[2][0]), cy: Double(k[2][1]))
        if tracker == nil {
            tracker = EdgeTracker(x: target.x * resolution.width, y: target.y * resolution.height,
                                  radius: 225 / startDisc.distanceMM * fx, fx: fx)
        }
        guard let fix = withLuma(frame, { tracker?.add($0, fx: fx) }).flatMap({ $0 }) else { return }
        // Il telefono sta sul treppiede: basta l'inclinazione del primo fotogramma.
        if motion == nil { motion = MotionTrack(up: up) }
        motion?.add(time: frame.timestamp, fix: fix, optics: optics)
        let here = grid.flatMap { measure(frame, $0, at: CGPoint(x: fix.x / resolution.width, y: fix.y / resolution.height)) }
        trackRows.append((fix, here?.distanceMM))
    }

    /// Direzione dell'alto nelle coordinate della fotocamera.
    private func worldUp(_ frame: ARFrame) -> Vector {
        let m = frame.camera.transform
        return Vector(Double(m.columns.0.y), Double(m.columns.1.y), Double(m.columns.2.y))
    }

    /// - Parameter point: posizione del disco nell'immagine, da 0 a 1.
    private func measure(_ frame: ARFrame, _ grid: DepthGrid, at point: CGPoint) -> DiscReading? {
        let fx = Double(frame.camera.intrinsics[0][0]) * Double(grid.width) / frame.camera.imageResolution.width
        return readDisc(in: grid, atX: point.x * Double(grid.width), y: point.y * Double(grid.height), depthFx: fx)
    }
}

#if targetEnvironment(simulator)
/// Il simulatore non ha fotocamera né LiDAR: mostra schermate con dati inventati, per controllare la grafica.
/// Non fa parte dell'app per iPhone.
private extension CaptureController {
    func showSample(_ screen: String) {
        let disc = DiscReading(distanceMM: 2000, spreadMM: 20, pixels: 500)
        live.fps = 60
        switch screen {
        case "pronto", "registra", "risultati", "non-valida":
            hasTarget = true
            isRecording = screen == "registra"
            live = LiveReading(disc: disc, scale: 1.5, fps: 60, ringCentre: CGPoint(x: 200, y: 460), ringRadius: 120)
        case "errore":
            hasTarget = true
            isAutomatic = false
            live = LiveReading(disc: DiscReading(distanceMM: 2000, spreadMM: 90, pixels: 500), scale: 1.5, fps: 60,
                               ringCentre: CGPoint(x: 200, y: 460))
        default: break
        }
        guard screen == "risultati" || screen == "non-valida" else { return }
        var track = HeightTrack()
        var time = 0.0
        func move(from a: Double, to b: Double, seconds: Double, hidden: Bool = false) {
            for i in 0..<Int(seconds * 60) {
                let height = a + (b - a) * (1 - cos(.pi * Double(i) / (seconds * 60))) / 2
                track.add(time: time, heightMM: hidden && i % 3 == 0 ? nil : height)
                time += 1 / 60
            }
        }
        for (i, seconds) in [1.05, 1.0, 1.1, 1.2, 1.35].enumerated() {
            move(from: 400, to: 400, seconds: 1)
            move(from: 400, to: 0, seconds: 1.5)
            move(from: 0, to: 400, seconds: seconds, hidden: screen == "non-valida" && i == 2)
        }
        move(from: 400, to: 400, seconds: 1)
        var set = SavedSet(date: Date(), lift: .deadlift, reps: track.reps(.bench))
        set.visible = 1
        set.radiusRatio = screen == "risultati" ? 1 : 0.9
        set.folder = "Serie_2000-01-01_00-00-00"
        set.build = "0"
        history.add(set)
        summary = SetSummary(saved: set, written: 1000, missedByCamera: 0, skippedByWriter: 0, effectiveFPS: 60, longestGapMS: 16.7,
                             nominalFPS: 60, resolution: "1920 × 1440", disc: disc, scale: 1.5, distances: 1980...2150)
    }
}
#endif

private func trackRow(_ row: (fix: DiscFix, lidarMM: Double?), _ point: MotionTrack.Point) -> String {
    String(format: "%.6f,%.3f,%.3f,%.3f,", point.time, row.fix.x, row.fix.y, row.fix.arc)
        + (point.heightMM.map { String(format: "%.2f", $0) } ?? "")
        + String(format: ",%.2f,", row.fix.radius)
        + (row.lidarMM.map { String(format: "%.1f", $0) } ?? "")
        + String(format: ",%.1f", point.distanceMM)
}

private extension DepthGrid {
    init?(_ depth: ARDepthData) {
        guard let metres: [Float] = copyPixels(depth.depthMap) else { return nil }
        let confidence: [UInt8]? = depth.confidenceMap.flatMap { copyPixels($0) }
        self.init(width: CVPixelBufferGetWidth(depth.depthMap), height: CVPixelBufferGetHeight(depth.depthMap),
                  metres: metres, confidence: confidence?.count == metres.count ? confidence : nil)
    }
}

/// Copia un buffer a un canale, senza i byte di riempimento a fine riga.
private func copyPixels<T>(_ buffer: CVPixelBuffer) -> [T]? {
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let width = CVPixelBufferGetWidth(buffer)
    let stride = CVPixelBufferGetBytesPerRow(buffer)
    var pixels: [T] = []
    pixels.reserveCapacity(width * CVPixelBufferGetHeight(buffer))
    for row in 0..<CVPixelBufferGetHeight(buffer) {
        let line = (base + row * stride).assumingMemoryBound(to: T.self)
        pixels.append(contentsOf: UnsafeBufferPointer(start: line, count: width))
    }
    return pixels
}
