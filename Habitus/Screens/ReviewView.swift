import SwiftUI
import PhotosUI

// MARK: - ReviewView

struct ReviewView: View {
    @Environment(\.dismiss) private var dismiss

    // When navigated to from HomeView after a fresh session
    var sessionResult: SessionResult?

    @StateObject private var viewModel = SOAPViewModel()
    @State private var showNewEntry = false
    @State private var saved = false
    @State private var appearAnimated = false
    @State private var showDeleteConfirm = false
    @State private var sessionToDelete: String? = nil
    @State private var editingLog: StructuredLog? = nil

    private var displayResult: SessionResult? {
        sessionResult ?? viewModel.selectedResult
    }

    private var soap: SOAPNote? {
        displayResult?.soapNote
    }

    private var toolChips: [ToolChip] {
        displayResult?.toolChips ?? []
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            MistGradientBackground()

            if viewModel.isLoading && displayResult == nil {
                loadingView
            } else if displayResult == nil && viewModel.sessions.isEmpty && !viewModel.isLoading {
                emptyStateView
            } else {
                mainContent
            }

            // Floating action area
            floatingActions
        }
        .navigationBarBackButtonHidden(sessionResult != nil)
        .toolbar {
            if sessionResult != nil {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Back")
                                .font(EHFonts.caption())
                        }
                        .foregroundColor(.oceanGlass)
                    }
                }
            }

            ToolbarItem(placement: .navigationBarTrailing) {
                newEntryToolbarButton
            }
        }
        .onAppear {
            // If we arrive from HomeView with a real result, just show it
            // but also refresh the picker list
            viewModel.loadSessions(preselectedId: sessionResult?.sessionId)
            withAnimation(.easeOut(duration: 0.4)) { appearAnimated = true }
        }
        .sheet(isPresented: $showNewEntry) {
            NewEntrySheet()
                .onDisappear {
                    // Refresh session list after a new entry may have been submitted
                    viewModel.refresh()
                }
        }
        .sheet(item: $editingLog) { log in
            StructuredLogEditSheet(log: log) { saved in
                viewModel.saveLog(saved)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .confirmationDialog(
            "Delete this session?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let id = sessionToDelete {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        viewModel.deleteSession(id: id)
                        if sessionToDelete == sessionResult?.sessionId {
                            dismiss()
                        }
                    }
                }
                sessionToDelete = nil
            }
            Button("Cancel", role: .cancel) { sessionToDelete = nil }
        } message: {
            Text("This will permanently remove the session and all its health entries. This cannot be undone.")
        }
    }

    // MARK: - Main Content

    private var mainContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: EHTokens.spacingLG) {

                // Header
                header

                // Session picker (only show when there's more than one session
                // or no fixed result was passed in)
                if sessionResult == nil && !viewModel.sessions.isEmpty {
                    sessionPicker
                }

                // Loading shimmer between session switches
                if viewModel.isLoading {
                    shimmerCard
                } else if let result = displayResult {
                    sessionContent(result: result)
                }

                Spacer().frame(height: 100)
            }
            .padding(.horizontal, EHTokens.screenPadding)
            .padding(.top, 16)
        }
        .opacity(appearAnimated ? 1 : 0)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Session Summary")
                .font(EHFonts.headingXL())
                .foregroundColor(.deepSlate)

            if let result = displayResult,
               let summary = viewModel.sessions.first(where: { $0.id == result.sessionId }) {
                Text(summary.date.formatted(date: .long, time: .shortened))
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
            } else if sessionResult != nil {
                Text(Date().formatted(date: .long, time: .shortened))
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Session Picker

    private var sessionPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.overcast)
                Text("Past Sessions")
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
                Spacer()
                Text("\(viewModel.sessions.count) recorded")
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast.opacity(0.6))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(viewModel.sessions) { summary in
                        sessionChip(summary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func sessionChip(_ summary: SessionSummary) -> some View {
        let isSelected = viewModel.selectedId == summary.id
        return Button(action: {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                viewModel.select(id: summary.id)
                saved = false
            }
        }) {
            VStack(alignment: .leading, spacing: 4) {
                Text(summary.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular,
                                  design: .rounded))
                    .foregroundColor(isSelected ? .white : .deepSlate)

                Text(summary.date.formatted(.dateTime.hour().minute()))
                    .font(EHFonts.dataMono())
                    .foregroundColor(isSelected ? .white.opacity(0.75) : .overcast)

                if summary.entityCount > 0 {
                    Text("\(summary.entityCount) items")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(isSelected ? .white.opacity(0.65) : .oceanGlass)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(
                        isSelected
                            ? AnyShapeStyle(LinearGradient(
                                colors: [Color.oceanGlass, Color.oceanGlassDeep],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing))
                            : AnyShapeStyle(Color.clinicalWhite.opacity(0.6))
                    )
                    .shadow(color: isSelected
                            ? Color.oceanGlass.opacity(0.35)
                            : Color.black.opacity(0.04),
                            radius: isSelected ? 10 : 4,
                            x: 0, y: isSelected ? 4 : 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        isSelected
                            ? Color.white.opacity(0.3)
                            : Color.white.opacity(0.5),
                        lineWidth: 0.5
                    )
            )
            .scaleEffect(isSelected ? 1.03 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
        }
        .buttonStyle(.plain)
        // Long-press → confirm delete
        .contextMenu {
            Button(role: .destructive) {
                sessionToDelete = summary.id
                showDeleteConfirm = true
            } label: {
                Label("Delete Session", systemImage: "trash")
            }
        }
    }

    // MARK: - Session Content

    private func sessionContent(result: SessionResult) -> some View {
        VStack(spacing: EHTokens.spacingLG) {
            // Meta badges
            sessionMeta(result: result)

            // Structured logs with inline editing
            if !result.structuredLogs.isEmpty {
                structuredLogsSection(logs: result.structuredLogs)
            } else if !toolChips.isEmpty {
                // Fallback: old chip cloud for sessions without typed log hydration
                VStack(alignment: .leading, spacing: 10) {
                    Text("Extracted Data")
                        .font(EHFonts.bodyMedium())
                        .foregroundColor(.deepSlate)
                    ChipFlowLayout(chips: toolChips)
                }
                .padding(20)
                .softCard()
            }

            // SOAP Cards
            if let soap = soap {
                SubjectiveCard(text: soap.subjective)
                ObjectiveCard(metrics: soap.objective)
                AssessmentCard(text: soap.assessment)
                PlanCard(steps: soap.plan)
            } else {
                // SOAP not yet generated
                noSOAPCard
            }

            // Agent log
            if !result.steps.isEmpty {
                agentLogSection(steps: result.steps)
            }
        }
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .move(edge: .trailing)),
            removal: .opacity.combined(with: .move(edge: .leading))
        ))
        .id(result.sessionId)  // forces transition to run on session switch
    }

    // MARK: - Structured Logs Section

    private func structuredLogsSection(logs: [StructuredLog]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Logged Data")
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)
                Spacer()
                Text("Tap to edit")
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast.opacity(0.6))
            }

            VStack(spacing: 0) {
                ForEach(Array(logs.enumerated()), id: \.element.id) { idx, log in
                    if idx > 0 {
                        Divider().padding(.leading, 50)
                    }
                    structuredLogRow(log)
                }
            }
            .background(Color.clinicalWhite.opacity(0.6))
            .cornerRadius(EHTokens.radiusCard)
        }
        .padding(20)
        .softCard()
    }

    private func structuredLogRow(_ log: StructuredLog) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                editingLog = log
            }
        } label: {
            HStack(spacing: 14) {
                // Category colour dot + icon
                ZStack {
                    Circle()
                        .fill(log.category.bgColor)
                        .frame(width: 34, height: 34)
                    Image(systemName: logIcon(for: log))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(log.category.color)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(log.category.rawValue)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(.deepSlate)
                    Text(log.summary)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.overcast)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "pencil")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.overcast.opacity(0.5))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func logIcon(for log: StructuredLog) -> String {
        switch log {
        case .sleep:         return "moon.fill"
        case .mood:          return "face.smiling"
        case .weight:        return "scalemass"
        case .meal:          return "fork.knife"
        case .fluid:         return "drop.circle.fill"
        case .medication:    return "pills.fill"
        case .activity:      return "figure.run"
        case .bloodPressure: return "heart.text.square"
        case .bloodSugar:    return "waveform.path.ecg"
        case .urine:         return "drop.triangle"
        case .stool:         return "circle.hexagongrid"
        case .menstruation:  return "drop.fill"
        }
    }

    // MARK: - SOAP cards absent

    private var noSOAPCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(.overcast.opacity(0.5))

            Text("Summary not available")
                .font(EHFonts.bodyMedium())
                .foregroundColor(.deepSlate)

            Text("This session was logged but a SOAP note was not generated.")
                .font(EHFonts.caption())
                .foregroundColor(.overcast)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .softCard()
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Color.oceanGlass.opacity(0.08))
                    .frame(width: 100, height: 100)

                Image(systemName: "waveform.and.person.filled")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(
                        LinearGradient(colors: [.oceanGlass, .oceanGlassDeep],
                                       startPoint: .top, endPoint: .bottom)
                    )
            }

            VStack(spacing: 8) {
                Text("No sessions yet")
                    .font(EHFonts.headingXL())
                    .foregroundColor(.deepSlate)

                Text("Use the Pulse tab to log your first health entry.\nYour SOAP summaries will appear here.")
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            Button(action: { showNewEntry = true }) {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .medium))
                    Text("Log First Entry")
                        .font(EHFonts.button())
                }
                .foregroundColor(.white)
                .padding(.horizontal, 32)
                .padding(.vertical, 14)
                .background(
                    LinearGradient(
                        colors: [Color.oceanGlass, Color.oceanGlassDeep],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(EHTokens.radiusButton)
                .shadow(color: Color.oceanGlass.opacity(0.3), radius: 14, x: 0, y: 6)
            }

            Spacer()
        }
        .padding(.horizontal, EHTokens.screenPadding)
        .opacity(appearAnimated ? 1 : 0)
    }

    // MARK: - Loading

    private var loadingView: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .scaleEffect(1.4)
                .tint(.oceanGlass)
            Text("Loading session…")
                .font(EHFonts.caption())
                .foregroundColor(.overcast)
            Spacer()
        }
    }

    private var shimmerCard: some View {
        VStack(spacing: EHTokens.spacingLG) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .fill(Color.clinicalWhite.opacity(0.5))
                    .frame(height: 90)
                    .shimmer()
            }
        }
    }

    // MARK: - Session Meta

    private func sessionMeta(result: SessionResult) -> some View {
        HStack(spacing: 16) {
            metaBadge(icon: "waveform", text: "\(toolChips.count) entities", color: .oceanGlass)
            metaBadge(icon: "brain.head.profile", text: "AI parsed", color: .sageLeaf)
            if result.sessionId != "mock" {
                metaBadge(icon: "checkmark.shield", text: "Recorded", color: .oceanGlassDeep)
            }
            Spacer()
        }
    }

    private func metaBadge(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(color)
            Text(text)
                .font(EHFonts.dataMono())
                .foregroundColor(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.1))
        .cornerRadius(EHTokens.radiusPill)
    }

    // MARK: - Agent Log

    private func agentLogSection(steps: [AgentStep]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "list.bullet.rectangle.portrait")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.overcast)
                Text("Agent Log")
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)
                Spacer()
                Text("\(steps.count) steps")
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast)
            }

            ForEach(steps) { step in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: step.type.icon)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.overcast)
                        .frame(width: 16)
                    Text(step.content)
                        .font(EHFonts.dataMono())
                        .foregroundColor(.deepSlate.opacity(0.7))
                        .lineLimit(2)
                }
            }
        }
        .padding(EHTokens.cardPadding)
        .softCard()
    }

    // MARK: - Floating Actions

    private var floatingActions: some View {
        VStack {
            Spacer()

            HStack(spacing: 12) {
                // New Entry shortcut
                Button(action: { showNewEntry = true }) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 16, weight: .medium))
                        Text("New Entry")
                            .font(EHFonts.button())
                    }
                    .foregroundColor(.oceanGlass)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(.ultraThinMaterial)
                    .cornerRadius(EHTokens.radiusButton)
                    .overlay(
                        RoundedRectangle(cornerRadius: EHTokens.radiusButton)
                            .stroke(Color.oceanGlass.opacity(0.3), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.06), radius: 12, x: 0, y: 6)
                }

                // Save / already saved
                if displayResult != nil {
                    Button(action: confirmAndSave) {
                        HStack(spacing: 8) {
                            Image(systemName: saved ? "checkmark.circle.fill" : "square.and.arrow.down.fill")
                                .font(.system(size: 16, weight: .medium))
                            Text(saved ? "Saved" : "Confirm & Save")
                                .font(EHFonts.button())
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(
                            LinearGradient(
                                colors: saved
                                    ? [Color.sageLeaf, Color.sageLeaf]
                                    : [Color.oceanGlass, Color.oceanGlassDeep],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(EHTokens.radiusButton)
                        .shadow(
                            color: (saved ? Color.sageLeaf : Color.oceanGlass).opacity(0.3),
                            radius: 14, x: 0, y: 6
                        )
                    }
                    .disabled(saved)
                }
            }
            .padding(.horizontal, EHTokens.screenPadding)
            .padding(.bottom, EHTokens.spacingLG)
        }
    }

    private var newEntryToolbarButton: some View {
        Button(action: { showNewEntry = true }) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.oceanGlass)
        }
    }

    // MARK: - Actions

    private func confirmAndSave() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        if let result = displayResult {
            DatabaseManager.shared.completeSession(sessionId: result.sessionId)
        }

        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            saved = true
        }

        // If came from HomeView push, pop back after a moment
        if sessionResult != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                dismiss()
            }
        }
    }
}

// MARK: - Shimmer Modifier

private extension View {
    func shimmer() -> some View {
        self.overlay(
            GeometryReader { geo in
                ShimmerEffect()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: EHTokens.radiusCard))
    }
}

private struct ShimmerEffect: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        LinearGradient(
            gradient: Gradient(stops: [
                .init(color: .clear, location: phase - 0.3),
                .init(color: Color.white.opacity(0.4), location: phase),
                .init(color: .clear, location: phase + 0.3),
            ]),
            startPoint: .leading,
            endPoint: .trailing
        )
        .onAppear {
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                phase = 1.5
            }
        }
    }
}
