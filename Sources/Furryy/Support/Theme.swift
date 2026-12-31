import SwiftUI

/// Design tokens. System colours and materials do most of the work; these add the
/// warm, hand-painted accent on top.
enum Theme {
    /// Persimmon. The single accent colour.
    static let accent = Color(hex: "E07A4F")
    /// Soft brown used for outlines instead of black, like ink on paper.
    static let ink = Color(hex: "5B4636")
    static let inkDark = Color(hex: "3A2E26")
    static let blush = Color(hex: "F6A5B0")
    static let heart = Color(hex: "F28CA0")
    static let sky = Color(hex: "CFE6F5")
    static let meadow = Color(hex: "DDEBC8")
    static let paper = Color(hex: "FBF6EC")

    static let cornerRadius: CGFloat = 16
    static let spacing: CGFloat = 16

    /// The backdrop behind a pet on a card: a small patch of sky and meadow.
    static func backdrop(_ scheme: ColorScheme) -> LinearGradient {
        let opacity = scheme == .dark ? 0.22 : 1.0
        return LinearGradient(
            colors: [sky.opacity(opacity), paper.opacity(opacity), meadow.opacity(opacity)],
            startPoint: .top, endPoint: .bottom)
    }
}

extension Color {
    /// Six-digit hex such as "E07A4F". Falls back to grey for anything else.
    init(hex: String) {
        var value: UInt64 = 0
        let clean = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard clean.count == 6, Scanner(string: clean).scanHexInt64(&value) else {
            self = .gray
            return
        }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255)
    }
}

/// A rounded card surface used across the home window.
struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
    }
}

extension View {
    func card() -> some View { modifier(Card()) }
}
