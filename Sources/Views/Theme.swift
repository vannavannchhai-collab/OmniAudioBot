import SwiftUI

enum AppTheme {
    static let bgPrimary = Color(hex: "07090F")
    static let bgSecondary = Color(hex: "101522")
    static let bgCard = Color(hex: "161C2E")
    static let neonCyan = Color(hex: "00E5FF")
    static let neonViolet = Color(hex: "7C4DFF")
    static let neonPink = Color(hex: "FF3B8B")
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: "A8B3C7")

    static let primaryGradient = LinearGradient(
        colors: [neonCyan, neonViolet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let borderGradient = LinearGradient(
        colors: [Color.white.opacity(0.24), Color.white.opacity(0.05)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        switch hex.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (255, 255, 255)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18
    var isHighlighted: Bool = false

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial)
            .background(isHighlighted ? AppTheme.bgCard.opacity(0.65) : AppTheme.bgSecondary.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        isHighlighted
                        ? AnyShapeStyle(AppTheme.primaryGradient)
                        : AnyShapeStyle(AppTheme.borderGradient),
                        lineWidth: isHighlighted ? 1.2 : 0.8
                    )
            )
            .shadow(color: isHighlighted ? AppTheme.neonCyan.opacity(0.18) : Color.black.opacity(0.25), radius: 12, y: 6)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 18, isHighlighted: Bool = false) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, isHighlighted: isHighlighted))
    }
}

struct EqualizerBarsView: View {
    let isAnimating: Bool
    @State private var heights: [CGFloat] = [0.35, 0.75, 0.5, 0.9, 0.4]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { index in
                Capsule()
                    .fill(AppTheme.primaryGradient)
                    .frame(width: 3, height: isAnimating ? heights[index] * 18 : 5)
                    .animation(
                        isAnimating
                        ? .easeInOut(duration: 0.35 + Double(index) * 0.08).repeatForever(autoreverses: true)
                        : .default,
                        value: isAnimating
                    )
            }
        }
        .frame(height: 20)
        .onAppear {
            if isAnimating {
                heights = [0.9, 0.42, 0.96, 0.55, 0.82]
            }
        }
    }
}

struct AppBackgroundView: View {
    var body: some View {
        ZStack {
            Image("AppBackground")
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(
                    minWidth: 0,
                    maxWidth: .infinity,
                    minHeight: 0,
                    maxHeight: .infinity,
                    alignment: .leading
                )
                .overlay(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.45),
                            Color(hex: "07090F").opacity(0.65),
                            Color(hex: "07090F").opacity(0.88)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipped()

            RadialGradient(
                colors: [AppTheme.neonCyan.opacity(0.14), Color.clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 340
            )

            RadialGradient(
                colors: [AppTheme.neonViolet.opacity(0.16), Color.clear],
                center: .bottomLeading,
                startRadius: 20,
                endRadius: 380
            )
        }
        .ignoresSafeArea(.all)
    }
}
