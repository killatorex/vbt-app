import SwiftUI
import VBTCore

/// Fine serie: risultati, carico e RPE, e in fondo i dati di controllo.
struct SummaryView: View {
    let summary: SetSummary
    @ObservedObject var history: HistoryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Group {
                    HistoryProblem(history: history)
                    if let saved = history[summary.id] {
                        ResultsSections(saved: saved, history: history)
                    } else {
                        ResultsSections(saved: summary.saved)
                        Section { Text("Serie non aggiunta allo storico: nessuna ripetizione riconosciuta.").font(.subheadline) }
                    }
                    lidar
                    video
                    file
                }
                .listRowBackground(Theme.card)
                .listRowSeparatorTint(Theme.raised)
            }
            .appList()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Serie salvata")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }.fontWeight(.semibold).tint(Theme.accent)
                }
            }
        }
    }

    // MARK: Dati di controllo

    private var lidar: some View {
        Section {
            row("Distanza del disco", summary.disc.map { "\(($0.distanceMM / 1000).text(3)) m" } ?? "nessuna misura")
            row("Scala", summary.scale.map { "\($0.text(3)) mm/px" } ?? "nessuna misura")
            row("Diametro misurato", summary.saved.radiusRatio.map { "\((450 * $0).text(0)) mm su 450" } ?? "nessuna misura")
            if let range = summary.distances {
                row("Distanza nella serie", "\((range.lowerBound / 1000).text(2))–\((range.upperBound / 1000).text(2)) m")
            }
        } header: {
            sectionTitle("LiDAR")
        }
    }

    private var video: some View {
        Section {
            row("Formato", "\(summary.resolution), \(summary.nominalFPS) fps")
            row("Fps effettivi", summary.effectiveFPS.text(1))
            row("Fotogrammi salvati", "\(summary.written)")
            row("Persi dalla fotocamera", "\(summary.missedByCamera)")
            row("Persi nel salvataggio", "\(summary.skippedByWriter)")
            row("Intervallo massimo", "\(summary.longestGapMS.text(1)) ms")
        } header: {
            sectionTitle("Video")
        }
    }

    private var file: some View {
        Section {
            row("Cartella", summary.saved.folder ?? "")
            row("Versione", "build-\(summary.saved.build ?? "?")")
        } header: {
            sectionTitle("File")
        } footer: {
            Text("In File › Sul mio iPhone › VBT.").foregroundStyle(Theme.mutedText)
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).foregroundStyle(Theme.text).monospacedDigit()
        } label: {
            Text(title).foregroundStyle(Theme.mutedText)
        }
        .font(.subheadline)
    }
}
