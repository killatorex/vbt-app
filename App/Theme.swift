import SwiftUI
import VBTCore

/// Colori dell'app: grigi da gomma e acciaio, un solo accento. L'arancione viene dalla palette "Fitness/Gym" di UI UX Pro Max
/// e segna il disco, il pulsante Registra e la ripetizione più veloce.
enum Theme {
    static let background = Color(hex: 0x0F0F10)
    static let card = Color(hex: 0x19191B)
    static let raised = Color(hex: 0x2C2C2F)
    static let text = Color(hex: 0xEDEDED)
    static let mutedText = Color(hex: 0xB4B4BA)
    static let accent = Color(hex: 0xF97316)
    static let onAccent = Color(hex: 0x171717)
    /// Ripetizioni diverse dalla più veloce.
    static let bar = Color(hex: 0x85858B)
    static let good = Color(hex: 0x4CC38A)
    static let bad = Color(hex: 0xF2777B)
    static let stop = Color(hex: 0xDC2626)
    /// Sopra l'immagine della fotocamera: abbastanza scuro da leggere anche con una parete bianca dietro.
    static let panel = Color(hex: 0x0F0F10, opacity: 0.86)
    /// Cerchio disegnato sul disco.
    static let ring = UIColor(accent)
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Risposta visiva al tocco. Nessuna vibrazione: farebbe oscillare il telefono sul treppiede.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension Double {
    /// Numero con la virgola e un numero fisso di decimali.
    func text(_ decimals: Int) -> String {
        formatted(.number.precision(.fractionLength(decimals)).grouping(.never).locale(Locale(identifier: "it_IT")))
    }
}

extension Lift {
    var name: String {
        switch self {
        case .bench: "Panca"
        case .deadlift: "Stacco"
        case .squat: "Squat"
        }
    }
}
