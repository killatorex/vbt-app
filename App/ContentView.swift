import SwiftUI
import VBTCore

struct ContentView: View {
    @StateObject private var controller = CaptureController()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("alzata") private var lift = Lift.bench
    @State private var showsHistory = HistoryStore.opensAtLaunch

    var body: some View {
        ZStack {
            CameraView(controller: controller, ringCentre: controller.live.ringCentre, ringRadius: controller.live.ringRadius)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                StatusPanel(controller: controller)
                Spacer()
                SegmentBar(options: Lift.allCases.map { ($0, $0.name) }, selection: $lift)
                    .disabled(controller.isRecording || controller.isSaving)
                HStack(spacing: 8) {
                    RecordButton(controller: controller, lift: lift)
                    if !controller.isRecording { historyButton }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            // Oltre questa misura il testo coprirebbe il disco.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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
        .sheet(item: $controller.summary) { SummaryView(summary: $0, history: controller.history) }
        .sheet(isPresented: $showsHistory) { HistoryView(history: controller.history) }
        .alert("Attenzione", isPresented: Binding(get: { controller.message != nil },
                                                  set: { if !$0 { controller.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(controller.message ?? "")
        }
    }

    private var historyButton: some View {
        Button { showsHistory = true } label: {
            VStack(spacing: 4) {
                Image(systemName: "list.bullet").font(.title3).accessibilityHidden(true)
                Text("Storico").font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 4)
            .frame(width: 72)
            .frame(minHeight: 64)
            .opacity(controller.isSaving ? 0.5 : 1)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PressStyle())
        .disabled(controller.isSaving)
    }
}

/// Stato della misura: che cosa vede l'app e che cosa deve fare l'utente.
private struct StatusPanel: View {
    @ObservedObject var controller: CaptureController

    private struct Status {
        let title: String
        let icon: String
        let colour: Color
        var hint: String?
    }

    private var disc: DiscReading? { controller.live.disc }

    private var status: Status {
        if let disc, !disc.isPlausible {
            return Status(title: "Misura non affidabile", icon: "exclamationmark.triangle", colour: Theme.bad,
                          hint: "Tocca di nuovo il disco. Dispersione ±\(disc.spreadMM.text(0)) mm")
        }
        if disc != nil, controller.live.scale != nil {
            if controller.isRecording {
                return Status(title: "In registrazione", icon: "record.circle", colour: Theme.bad)
            }
            return Status(title: "Disco misurato", icon: "checkmark.circle", colour: Theme.good,
                          hint: controller.isAutomatic && controller.live.ringRadius != nil
                              ? "Disco sbagliato? Tocca quello giusto." : nil)
        }
        if controller.hasTarget && controller.live.isMeasuring {
            return Status(title: "Misura in corso…", icon: "ruler", colour: Theme.mutedText)
        }
        if controller.hasTarget {
            return Status(title: "Nessuna misura", icon: "exclamationmark.triangle", colour: Theme.bad,
                          hint: "Tocca di nuovo il disco.")
        }
        return Status(title: "Cerco il disco…", icon: "viewfinder", colour: Theme.mutedText,
                      hint: "Se non lo trova, tocca il centro del disco.")
    }

    var body: some View {
        let status = self.status
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text(status.title).foregroundStyle(Theme.text)
                } icon: {
                    Image(systemName: status.icon).foregroundStyle(status.colour).accessibilityHidden(true)
                }
                .font(.headline)
                Spacer()
                Text("\(controller.live.fps.text(1)) fps").font(.footnote)
            }
            if let disc, disc.isPlausible, let scale = controller.live.scale {
                Text("\((disc.distanceMM / 1000).text(3)) m")
                    .font(.system(.largeTitle).weight(.semibold).width(.condensed))
                    .foregroundStyle(Theme.text)
                    .accessibilityLabel("Distanza del disco \((disc.distanceMM / 1000).text(3)) metri")
                Text("Scala \(scale.text(3)) mm/px · dispersione ±\(disc.spreadMM.text(0)) mm").font(.footnote)
            }
            if let hint = status.hint {
                Text(hint).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            if controller.hasTarget && !controller.isRecording && !controller.isAutomatic {
                Button { controller.searchAgain() } label: {
                    Label("Cerca da solo", systemImage: "viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(PressStyle())
                .padding(.top, 4)
            }
        }
        .monospacedDigit()
        .foregroundStyle(Theme.mutedText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct RecordButton: View {
    @ObservedObject var controller: CaptureController
    let lift: Lift

    private var isEnabled: Bool {
        !controller.isSaving && (controller.isRecording || controller.live.disc?.isPlausible == true)
    }

    var body: some View {
        Button {
            controller.isRecording ? controller.stopRecording() : controller.startRecording(lift: lift)
        } label: {
            HStack(spacing: 8) {
                if controller.isSaving {
                    ProgressView().tint(Theme.mutedText)
                    Text("Salvataggio…")
                } else {
                    Image(systemName: controller.isRecording ? "stop.fill" : "record.circle").accessibilityHidden(true)
                    Text(controller.isRecording ? "Stop" : "Registra")
                }
            }
            .font(.title2.weight(.semibold))
            .foregroundStyle(!isEnabled ? Theme.mutedText : controller.isRecording ? .white : Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(!isEnabled ? Theme.raised : controller.isRecording ? Theme.stop : Theme.accent,
                        in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PressStyle())
        .disabled(!isEnabled)
    }
}
