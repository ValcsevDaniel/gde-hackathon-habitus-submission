import SwiftUI

// MARK: - Agent Activity View (Editable)

/// Shows the agent's activity log with editable step entries.
/// Users can swipe-to-delete or tap-to-edit logged actions.
struct AgentActivityView: View {
    @Binding var steps: [AgentStep]
    let isProcessing: Bool
    var onDelete: ((UUID) -> Void)?
    var onEdit: ((UUID, String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                if isProcessing {
                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .fill(Color.oceanGlass)
                                .frame(width: 5, height: 5)
                                .scaleEffect(isProcessing ? 1.0 : 0.5)
                                .animation(
                                    .easeInOut(duration: 0.6)
                                    .repeatForever(autoreverses: true)
                                    .delay(Double(i) * 0.2),
                                    value: isProcessing
                                )
                        }
                    }
                } else {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.sageLeaf)
                }

                Text(isProcessing ? "Agent Working…" : "Logged Actions")
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)

                Spacer()

                let loggedCount = steps.filter { $0.type == .toolResult }.count
                if loggedCount > 0 {
                    Text("\(loggedCount) items logged")
                        .font(EHFonts.dataMono())
                        .foregroundColor(.overcast)
                }
            }

            // Timeline
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        HStack(alignment: .top, spacing: 0) {
                            // Timeline connector
                            VStack(spacing: 0) {
                                if index > 0 {
                                    Rectangle()
                                        .fill(timelineColor(for: step))
                                        .frame(width: 1.5, height: 8)
                                }

                                ZStack {
                                    Circle()
                                        .fill(iconBackgroundColor(for: step))
                                        .frame(width: 26, height: 26)

                                    Image(systemName: step.type.icon)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(iconColor(for: step))
                                }

                                if index < steps.count - 1 {
                                    Rectangle()
                                        .fill(timelineColor(for: step))
                                        .frame(width: 1.5, height: 8)
                                }
                            }
                            .frame(width: 32)

                            // Content
                            EditableStepRow(
                                step: binding(for: step),
                                onDelete: step.type == .toolResult ? { onDelete?(step.id) } : nil,
                                onEdit: step.type == .toolResult ? { newContent in onEdit?(step.id, newContent) } : nil
                            )
                            .padding(.leading, 8)
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .frame(maxHeight: 280)
        }
        .padding(EHTokens.cardPadding)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .fill(.ultraThinMaterial)

                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.5),
                                Color.oceanGlass.opacity(0.15),
                                Color.white.opacity(0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.5
                    )
            }
        )
        .shadow(color: Color.oceanGlass.opacity(0.06), radius: 12, x: 0, y: 4)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: steps.count)
    }

    // MARK: - Helpers

    private func binding(for step: AgentStep) -> Binding<AgentStep> {
        guard let index = steps.firstIndex(where: { $0.id == step.id }) else {
            return .constant(step)
        }
        return $steps[index]
    }

    private func iconColor(for step: AgentStep) -> Color {
        switch step.type {
        case .thinking: return .overcast
        case .toolCall: return .oceanGlass
        case .toolResult: return .sageLeaf
        case .response: return .oceanGlassDeep
        case .error: return .paleRose
        }
    }

    private func iconBackgroundColor(for step: AgentStep) -> Color {
        iconColor(for: step).opacity(0.12)
    }

    private func timelineColor(for step: AgentStep) -> Color {
        iconColor(for: step).opacity(0.2)
    }
}

// MARK: - Editable Step Row

struct EditableStepRow: View {
    @Binding var step: AgentStep
    let onDelete: (() -> Void)?
    let onEdit: ((String) -> Void)?

    @State private var appeared = false
    @State private var isEditing = false
    @State private var editText: String = ""
    @State private var showDeleteConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // Tool name badge
            if let toolName = step.toolName {
                HStack(spacing: 4) {
                    Text(toolName)
                        .font(EHFonts.dataMono())
                        .foregroundColor(step.type == .toolResult ? .sageLeaf : .oceanGlass)

                    if step.isEdited {
                        Text("edited")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(.softAmber)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.softAmber.opacity(0.15))
                            .cornerRadius(4)
                    }
                }
            }

            // Content - editable or static
            if isEditing {
                HStack(spacing: 8) {
                    TextField("Edit entry…", text: $editText)
                        .font(EHFonts.caption())
                        .foregroundColor(.deepSlate)
                        .textFieldStyle(.plain)
                        .padding(8)
                        .background(Color.morningMist)
                        .cornerRadius(8)

                    Button(action: {
                        onEdit?(editText)
                        isEditing = false
                    }) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.sageLeaf)
                    }

                    Button(action: {
                        isEditing = false
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.overcast)
                    }
                }
            } else {
                Text(step.content)
                    .font(EHFonts.caption())
                    .foregroundColor(.deepSlate.opacity(0.85))
                    .lineLimit(3)
            }

            // Timestamp
            Text(step.timestamp.formatted(.dateTime.hour().minute().second()))
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(.overcast.opacity(0.4))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(step.type == .toolResult ? Color.sageLeaf.opacity(0.04) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if onEdit != nil && !isEditing {
                editText = step.content
                withAnimation(.spring(response: 0.3)) {
                    isEditing = true
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if let onDelete = onDelete {
                Button(role: .destructive) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        onDelete()
                    }
                } label: {
                    Label("Delete", systemImage: "trash.fill")
                }
            }
        }
        .opacity(appeared ? 1.0 : 0.0)
        .offset(y: appeared ? 0 : 10)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                appeared = true
            }
        }
    }
}
