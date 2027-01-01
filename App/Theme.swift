import SwiftUI
import VBTCore

/// Colori e forme dell'app. Palette "Fitness/Gym" di UI UX Pro Max su fondo quasi nero, per leggere in palestra.
enum Theme {
    static let background = Color(hex: 0x0B0E14)
    static let card = Color(hex: 0x161B24)
    static let track = Color(hex: 0x2A3240)
    static let text = Color(hex: 0xF8FAFC)
    static let mutedText = Color(hex: 0xCBD5E1)
    static let primary = Color(hex: 0xF97316)
    static let onPrimary = Color(hex: 0x0F172A)
    /// Arancione più scuro per le barre, dove il colore copre superfici sottili.
    static let bar = Color(hex: 0xF06A12)
    static let good = Color(hex: 0x22C55E)
    static let warning = Color(hex: 0xFBBF24)
    static let bad = Color(hex: 0xF87171)
    static let stop = Color(hex: 0xDC2626)
    /// Sopra l'immagine della fotocamera: abbastanza scuro da leggere anche con una parete bianca dietro.
    static let panel = Color(hex: 0x0B0E14, opacity: 0.86)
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
