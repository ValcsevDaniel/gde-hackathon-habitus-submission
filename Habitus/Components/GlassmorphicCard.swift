import SwiftUI

struct GlassmorphicCard: View {
    let icon: String
    let title: String
    let content: String
    var index: Int = 0

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.oceanGlass.opacity(0.15))
                        .frame(width: 36, height: 36)

                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.oceanGlass)
                }

                Text(title)
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)

                Spacer()
            }

            Text(content)
                .font(EHFonts.caption())
                .foregroundColor(.deepSlate.opacity(0.8))
                .lineSpacing(3)
        }
        .padding(20)
        .background(
            ZStack {
                // Glass layer
                RoundedRectangle(cornerRadius: 20)
                    .fill(.ultraThinMaterial)

                // Gradient border
                RoundedRectangle(cornerRadius: 20)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.6),
                                Color.oceanGlass.opacity(0.2),
                                Color.white.opacity(0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
        )
        .shadow(color: Color.oceanGlass.opacity(0.06), radius: 12, x: 0, y: 6)
        .offset(y: appeared ? 0 : 20)
        .opacity(appeared ? 1.0 : 0.0)
        .onAppear {
            withAnimation(
                .spring(response: 0.6, dampingFraction: 0.8)
                .delay(Double(index) * 0.1 + 0.3)
            ) {
                appeared = true
            }
        }
    }
}

// MARK: - Insight Card (Specialized Glassmorphic)

struct InsightCard: View {
    let insight: String
    let correlation: String
    var index: Int = 0

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.oceanGlass.opacity(0.15))
                        .frame(width: 36, height: 36)

                    Image(systemName: "link")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.oceanGlass)
                }

                Text("Smart Insight")
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)

                Spacer()

                Text(correlation)
                    .font(EHFonts.dataMono())
                    .foregroundColor(.sageLeaf)
            }

            Text(insight)
                .font(EHFonts.caption())
                .foregroundColor(.deepSlate.opacity(0.85))
                .lineSpacing(3)
        }
        .padding(20)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(.ultraThinMaterial)

                RoundedRectangle(cornerRadius: 20)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.6),
                                Color.sageLeaf.opacity(0.2),
                                Color.white.opacity(0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
        )
        .shadow(color: Color.sageLeaf.opacity(0.06), radius: 12, x: 0, y: 6)
        .offset(y: appeared ? 0 : 20)
        .opacity(appeared ? 1.0 : 0.0)
        .onAppear {
            withAnimation(
                .spring(response: 0.6, dampingFraction: 0.8)
                .delay(Double(index) * 0.12 + 0.4)
            ) {
                appeared = true
            }
        }
    }
}
