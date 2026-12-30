import SwiftUI
import VBTCore

struct ContentView: View {
    @StateObject private var controller = CaptureController()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("alzata") private var lift = Lift.bench

    var body: some View {
        ZStack {
            CameraView(controller: controller, ringCentre: controller.live.ringCentre, ringRadius: controller.live.ringRadius)
                .ignoresSafeArea()
            VStack {
                readings
                Spacer()
                liftPicker
                recordButton
            }
            .padding()
        }
        .statusBarHidden()
        .onChange(of: scenePhase, initial: true) { _, phase in
            UIApplication.shared.isIdleTimerDisabled = phase == .active
            switch phase {
            case .active: controller.start()
            case .background: controller.pause()
            default: break
            }
        }
        .sheet(item: $controller.summary) { SummaryView(summary: $0) }
        .alert("Attenzione", isPresented: Binding(get: { controller.message != nil },
                                                  set: { if !$0 { controller.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(controller.message ?? "")
        }
    }

    private var readings: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let disc = controller.live.disc, !disc.isPlausible {
                Text("Misura non affidabile").font(.title2.bold()).foregroundStyle(.red)
                Text("Tocca di nuovo il disco. Dispersione ±\(disc.spreadMM, specifier: "%.0f") mm")
            } else if let disc = controller.live.disc, let scale = controller.live.scale {
                Text("\(disc.distanceMM / 1000, specifier: "%.3f") m").font(.largeTitle.bold())
                Text("Scala \(scale, specifier: "%.3f") mm/px · dispersione ±\(disc.spreadMM, specifier: "%.0f") mm")
            } else if controller.hasTarget && controller.live.isMeasuring {
                Text("Misura in corso…").font(.title2.bold())
            } else if controller.hasTarget {
                Text("Nessuna misura").font(.title2.bold())
                Text("Tocca di nuovo il disco.")
            } else {
                Text("Cerco il disco…").font(.title2.bold())
                Text("Se non lo trova, tocca il centro del disco.")
            }
            if controller.hasTarget && !controller.isRecording {
                if controller.isAutomatic && controller.live.ringRadius != nil {
                    Text("Il cerchio giallo è sul tuo disco? Se no, toccalo.")
                } else if !controller.isAutomatic {
                    Button("Cerca da solo") { controller.searchAgain() }.buttonStyle(.bordered)
                }
            }
            Text("\(controller.live.fps, specifier: "%.1f") fps").foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var liftPicker: some View {
        Picker("Alzata", selection: $lift) {
            Text("Panca").tag(Lift.bench)
            Text("Stacco").tag(Lift.deadlift)
            Text("Squat").tag(Lift.squat)
        }
        .pickerStyle(.segmented)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .disabled(controller.isRecording || controller.isSaving)
    }

    private var recordButton: some View {
        Button {
            controller.isRecording ? controller.stopRecording() : controller.startRecording(lift: lift)
        } label: {
            Text(controller.isSaving ? "Salvataggio…" : controller.isRecording ? "Stop" : "Registra")
                .font(.title2.bold())
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(controller.isRecording ? .red : .blue)
        .disabled(controller.isSaving || (!controller.isRecording && controller.live.disc?.isPlausible != true))
    }
}

struct SummaryView: View {
    let summary: SetSummary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                results
                Section {
                    LabeledContent("Distanza del disco", value: summary.disc.map { String(format: "%.3f m", $0.distanceMM / 1000) } ?? "nessuna misura")
                    LabeledContent("Scala", value: summary.scale.map { String(format: "%.3f mm/px", $0) } ?? "nessuna misura")
                    LabeledContent("Diametro misurato", value: summary.radiusRatio.map { String(format: "%.0f mm su 450", 450 * $0) } ?? "nessuna misura")
                } header: {
                    Text("LiDAR")
                } footer: {
                    if let ratio = summary.radiusRatio {
                        if abs(ratio - 1) > 0.05 {
                            Text("Scala incerta: l'errore sulla velocità può superare il 5%.").foregroundStyle(.red)
                        }
                    } else {
                        Text("Bordo del disco non misurato all'inizio: scala non verificata.").foregroundStyle(.red)
                    }
                }
                Section("Video") {
                    LabeledContent("Formato", value: "\(summary.resolution), \(summary.nominalFPS) fps")
                    LabeledContent("Fps effettivi", value: String(format: "%.1f", summary.effectiveFPS))
                    LabeledContent("Fotogrammi salvati", value: "\(summary.written)")
                    LabeledContent("Persi dalla fotocamera", value: "\(summary.missedByCamera)")
                    LabeledContent("Persi nel salvataggio", value: "\(summary.skippedByWriter)")
                    LabeledContent("Intervallo massimo", value: String(format: "%.1f ms", summary.longestGapMS))
                }
                Section {
                    LabeledContent("Cartella", value: summary.folder)
                    LabeledContent("Versione", value: "build-\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")")
                } footer: {
                    Text("In File › Sul mio iPhone › VBT.")
                }
            }
            .navigationTitle("Serie salvata")
            .toolbar { Button("Fine") { dismiss() } }
        }
    }

    private var results: some View {
        Section {
            ForEach(Array(summary.reps.enumerated()), id: \.offset) { index, rep in
                LabeledContent {
                    VStack(alignment: .trailing) {
                        if rep.reliable {
                            Text(String(format: "%.2f m/s", rep.mcv)).font(.title2.bold()).foregroundStyle(.primary)
                            Text(String(format: "ROM %.2f m", rep.romMetres))
                        } else {
                            Text("Non valida: disco coperto").foregroundStyle(.red)
                        }
                    }
                    .monospacedDigit()
                } label: {
                    Text("Rep \(index + 1)").font(.title3)
                }
            }
            if let loss = velocityLoss(summary.reps), summary.reps.allSatisfy(\.reliable) {
                LabeledContent("Perdita di velocità", value: String(format: "%.0f%%", loss)).font(.headline)
            }
        } header: {
            Text("Velocità media concentrica")
        } footer: {
            if summary.reps.isEmpty {
                Text(verbatim: "Nessuna ripetizione riconosciuta. Disco visibile nel \(Int(summary.visible * 100))% dei fotogrammi.")
            } else {
                Text(verbatim: "Disco visibile nel \(Int(summary.visible * 100))% dei fotogrammi. Dati in prova.")
            }
        }
    }
}
