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
            VStack(spacing: 8) {
                StatusPanel(controller: controller)
                Spacer()
                LiftPicker(lift: $lift)
                    .disabled(controller.isRecording || controller.isSaving)
                RecordButton(controller: controller, lift: lift)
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
        .sheet(item: $controller.summary) { SummaryView(summary: $0) }
        .alert("Attenzione", isPresented: Binding(get: { controller.message != nil },
                                                  set: { if !$0 { controller.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(controller.message ?? "")
        }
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
            return Status(title: "Misura non affidabile", icon: "exclamationmark.triangle.fill", colour: Theme.bad,
                          hint: "Tocca di nuovo il disco. Dispersione ±\(disc.spreadMM.text(0)) mm")
        }
        if disc != nil, controller.live.scale != nil {
            if controller.isRecording {
                return Status(title: "In registrazione", icon: "record.circle.fill", colour: Theme.bad)
            }
            return Status(title: "Disco misurato", icon: "checkmark.circle.fill", colour: Theme.good,
                          hint: controller.isAutomatic && controller.live.ringRadius != nil
                              ? "Il cerchio giallo è sul tuo disco? Se no, toccalo." : nil)
        }
        if controller.hasTarget && controller.live.isMeasuring {
            return Status(title: "Misura in corso…", icon: "ruler.fill", colour: Theme.warning)
        }
        if controller.hasTarget {
            return Status(title: "Nessuna misura", icon: "exclamationmark.triangle.fill", colour: Theme.bad,
                          hint: "Tocca di nuovo il disco.")
        }
        return Status(title: "Cerco il disco…", icon: "viewfinder", colour: Theme.warning,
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
                    .font(.system(.largeTitle).weight(.bold).width(.condensed))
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
                        .background(Theme.track, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(PressStyle())
                .padding(.top, 4)
            }
        }
        .monospacedDigit()
        .foregroundStyle(Theme.mutedText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Selettore più alto di quello di sistema: si tocca bene anche con le mani sudate.
private struct LiftPicker: View {
    @Binding var lift: Lift
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Lift.allCases, id: \.self) { option in
                let selected = option == lift
                Button { lift = option } label: {
                    Text(option.name)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(selected ? Theme.background : Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? Theme.text : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .opacity(isEnabled ? 1 : 0.5)
        .padding(4)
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
            .font(.title2.bold())
            .foregroundStyle(!isEnabled ? Theme.mutedText : controller.isRecording ? .white : Theme.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(!isEnabled ? Theme.track : controller.isRecording ? Theme.stop : Theme.primary,
                        in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(PressStyle())
        .disabled(!isEnabled)
    }
}
