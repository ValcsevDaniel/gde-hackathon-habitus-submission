import SwiftUI

struct SOAPCard: View {
    let icon: String
    let title: String
    let accentColor: Color
    var index: Int = 0
    @ViewBuilder var content: () -> AnyView

    @State private var appeared = false
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: EHTokens.spacingMD) {
            // Header
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.12))
                        .frame(width: 40, height: 40)

                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(accentColor)
                }

                Text(title)
                    .font(EHFonts.headingL())
                    .foregroundColor(.deepSlate)

                Spacer()

                Image(systemName: "pencil.line")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.overcast)
                    .opacity(0.6)
            }

            Divider()
                .background(Color.overcast.opacity(0.2))

            // Content
            content()
        }
        .padding(EHTokens.cardPadding)
        .softCard()
        .offset(y: appeared ? 0 : 30)
        .opacity(appeared ? 1.0 : 0.0)
        .onAppear {
            withAnimation(
                .spring(response: 0.6, dampingFraction: 0.8)
                .delay(Double(index) * 0.12)
            ) {
                appeared = true
            }
        }
    }
}

// MARK: - Convenience Initializers for SOAP Sections

struct SubjectiveCard: View {
    let text: String

    var body: some View {
        SOAPCard(
            icon: "quote.bubble.fill",
            title: "Patient Report",
            accentColor: .oceanGlass,
            index: 0
        ) {
            AnyView(
                Text(text)
                    .font(EHFonts.body())
                    .foregroundColor(.deepSlate)
                    .lineSpacing(4)
            )
        }
    }
}

struct ObjectiveCard: View {
    let metrics: [ObjectiveMetric]

    var body: some View {
        SOAPCard(
            icon: "chart.bar.fill",
            title: "Vitals & Data",
            accentColor: .sageLeaf,
            index: 1
        ) {
            AnyView(
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ], spacing: 12) {
                    ForEach(metrics) { metric in
                        MetricMiniCard(metric: metric)
                    }
                }
            )
        }
    }
}

struct AssessmentCard: View {
    let text: String

    var body: some View {
        SOAPCard(
            icon: "stethoscope",
            title: "AI Analysis",
            accentColor: .oceanGlassDeep,
            index: 2
        ) {
            AnyView(
                Text(text)
                    .font(EHFonts.body())
                    .foregroundColor(.deepSlate)
                    .lineSpacing(4)
                    .padding(14)
                    .background(Color.chipBg.opacity(0.6))
                    .cornerRadius(16)
            )
        }
    }
}

struct PlanCard: View {
    let steps: [String]

    var body: some View {
        SOAPCard(
            icon: "list.bullet.clipboard.fill",
            title: "Next Steps",
            accentColor: Color(hex: "D4A86C"),
            index: 3
        ) {
            AnyView(
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.oceanGlass.opacity(0.15))
                                    .frame(width: 24, height: 24)

                                Text("\(idx + 1)")
                                    .font(EHFonts.dataMono())
                                    .foregroundColor(.oceanGlass)
                            }

                            Text(step)
                                .font(EHFonts.body())
                                .foregroundColor(.deepSlate)
                                .lineSpacing(2)
                        }
                    }
                }
            )
        }
    }
}

// MARK: - Metric Mini Card

struct MetricMiniCard: View {
    let metric: ObjectiveMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: metric.icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.oceanGlass)

            Text(metric.label)
                .font(EHFonts.caption())
                .foregroundColor(.overcast)

            Text(metric.value)
                .font(EHFonts.headingL())
                .foregroundColor(.deepSlate)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.morningMist)
        .cornerRadius(16)
    }
}
