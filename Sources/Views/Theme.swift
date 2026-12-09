import SwiftUI

enum AppTheme {
    static let bgPrimary = Color(hex: "090B10")
    static let bgSecondary = Color(hex: "121622")
    static let bgCard = Color(hex: "181D2D")
    static let neonCyan = Color(hex: "00E5FF")
    static let neonViolet = Color(hex: "7C4DFF")
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: "9CA3AF")

    static let primaryGradient = LinearGradient(
        colors: [neonCyan, neonViolet],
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

struct EqualizerBarsView: View {
    let isAnimating: Bool
    @State private var heights: [CGFloat] = [0.3, 0.7, 0.5, 0.9, 0.4]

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
                heights = [0.85, 0.4, 0.95, 0.55, 0.8]
            }
        }
    }
}


struct AppBackgroundView: View {
    var body: some View {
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
                        Color.black.opacity(0.48),
                        Color(hex: "090B10").opacity(0.66),
                        Color(hex: "090B10").opacity(0.84)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipped()
            .ignoresSafeArea(.all)
    }
}
