import SwiftUI

struct ToolChipView: View {
    let chip: ToolChip
    var index: Int = 0
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(chip.category.color)
                .frame(width: 6, height: 6)

            Text(chip.label)
                .font(EHFonts.dataMono())
                .foregroundColor(chip.category.color)

            if let value = chip.value {
                Text("· \(value)")
                    .font(EHFonts.dataMono())
                    .foregroundColor(chip.category.color.opacity(0.7))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(chip.category.bgColor)
        .cornerRadius(EHTokens.radiusPill)
        .scaleEffect(appeared ? 1.0 : 0.3)
        .opacity(appeared ? 1.0 : 0.0)
        .onAppear {
            withAnimation(
                .spring(response: 0.5, dampingFraction: 0.6)
                .delay(Double(index) * 0.15)
            ) {
                appeared = true
            }
        }
    }
}

// MARK: - Chip Flow Layout

struct ChipFlowLayout: View {
    let chips: [ToolChip]

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(Array(chips.enumerated()), id: \.element.id) { index, chip in
                ToolChipView(chip: chip, index: index)
            }
        }
    }
}

// MARK: - Simple Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = layoutSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layoutSubviews(proposal: proposal, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            if index < result.positions.count {
                subview.place(
                    at: CGPoint(
                        x: bounds.minX + result.positions[index].x,
                        y: bounds.minY + result.positions[index].y
                    ),
                    proposal: .unspecified
                )
            }
        }
    }

    private func layoutSubviews(proposal: ProposedViewSize, subviews: Subviews) -> LayoutResult {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)

            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }

            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }

        return LayoutResult(
            size: CGSize(width: maxWidth, height: currentY + lineHeight),
            positions: positions
        )
    }

    struct LayoutResult {
        var size: CGSize
        var positions: [CGPoint]
    }
}
