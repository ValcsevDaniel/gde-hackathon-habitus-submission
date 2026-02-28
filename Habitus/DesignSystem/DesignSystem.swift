import SwiftUI

// MARK: - Color Palette

extension Color {
    // Primary
    static let oceanGlass = Color(hex: "5A9BB3")
    static let oceanGlassDeep = Color(hex: "4A90E2")

    // Backgrounds
    static let morningMist = Color(hex: "F5F8F9")
    static let mistFade = Color(hex: "EEF2F5")
    static let clinicalWhite = Color(hex: "FFFFFF")

    // Text
    static let deepSlate = Color(hex: "2C3E50")
    static let overcast = Color(hex: "8DA3B5")

    // Accents
    static let sageLeaf = Color(hex: "88C9A1")
    static let paleRose = Color(hex: "E6A5A5")

    // Premium accents
    static let auroraGlow = Color(hex: "9B72CF")
    static let softAmber = Color(hex: "E8B86D")
    static let twilightViolet = Color(hex: "7B68EE")

    // Chip
    static let chipBg = Color(hex: "E3F2FD")
}

// MARK: - Hex Color Initializer

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 6:
            (a, r, g, b) = (255, (int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = ((int >> 24) & 0xFF, (int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Typography

struct EHFonts {
    // Using system fonts with appropriate weights as fallback
    // Replace with custom fonts once .ttf/.otf files are added to the bundle
    static func headingXL() -> Font {
        .custom("Outfit-Bold", size: 32, relativeTo: .largeTitle)
    }

    static func headingL() -> Font {
        .custom("Outfit-SemiBold", size: 24, relativeTo: .title)
    }

    static func body() -> Font {
        .custom("Satoshi-Regular", size: 16, relativeTo: .body)
    }

    static func bodyMedium() -> Font {
        .custom("Satoshi-Medium", size: 16, relativeTo: .body)
    }

    static func dataMono() -> Font {
        .custom("JetBrainsMono-Medium", size: 12, relativeTo: .caption)
    }

    static func button() -> Font {
        .custom("Outfit-SemiBold", size: 16, relativeTo: .body)
    }

    static func caption() -> Font {
        .custom("Satoshi-Regular", size: 14, relativeTo: .caption)
    }

    static func timerMono() -> Font {
        .custom("JetBrainsMono-Medium", size: 14, relativeTo: .caption)
    }

    static func transcript() -> Font {
        .custom("Satoshi-Regular", size: 18, relativeTo: .body)
    }
}

// MARK: - Design Tokens

struct EHTokens {
    static let radiusPill: CGFloat = 999
    static let radiusCard: CGFloat = 24
    static let radiusButton: CGFloat = 32

    static let shadowSoft = SoftShadow()

    struct SoftShadow {
        let color = Color.oceanGlass.opacity(0.08)
        let radius: CGFloat = 15
        let x: CGFloat = 0
        let y: CGFloat = 8
    }

    static let cardPadding: CGFloat = 24
    static let screenPadding: CGFloat = 24
    static let spacingXS: CGFloat = 4
    static let spacingSM: CGFloat = 8
    static let spacingMD: CGFloat = 16
    static let spacingLG: CGFloat = 24
    static let spacingXL: CGFloat = 32
    static let spacingXXL: CGFloat = 48
}

// MARK: - View Modifiers

struct SoftCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.clinicalWhite)
            .cornerRadius(EHTokens.radiusCard)
            .shadow(
                color: EHTokens.shadowSoft.color,
                radius: EHTokens.shadowSoft.radius,
                x: EHTokens.shadowSoft.x,
                y: EHTokens.shadowSoft.y
            )
    }
}

struct PillShapeModifier: ViewModifier {
    var bgColor: Color = .chipBg
    var textColor: Color = .oceanGlass

    func body(content: Content) -> some View {
        content
            .font(EHFonts.dataMono())
            .foregroundColor(textColor)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(bgColor)
            .cornerRadius(EHTokens.radiusPill)
    }
}

extension View {
    func softCard() -> some View {
        modifier(SoftCardModifier())
    }

    func pillChip(bg: Color = .chipBg, text: Color = .oceanGlass) -> some View {
        modifier(PillShapeModifier(bgColor: bg, textColor: text))
    }
}

// MARK: - Gradients

struct EHGradients {
    static let auroraRecording = LinearGradient(
        colors: [Color.auroraGlow, Color.oceanGlass, Color.twilightViolet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let micIdle = LinearGradient(
        colors: [Color.oceanGlass, Color.oceanGlassDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let processingOrbit = LinearGradient(
        colors: [Color.oceanGlass, Color.twilightViolet.opacity(0.6)],
        startPoint: .leading,
        endPoint: .trailing
    )
}

// MARK: - Background Gradient

struct MistGradientBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color.morningMist, Color.mistFade],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
