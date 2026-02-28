import SwiftUI
import Charts

// MARK: - InsightsView

struct InsightsView: View {
    @StateObject private var dataService = InsightsDataService()
    @StateObject private var analyser = InsightsAnalyserService()

    @State private var selectedRange: TimeRange = .month
    @State private var isAnalyserExpanded = false

    enum TimeRange: String, CaseIterable {
        case week = "7D"
        case month = "30D"
        case quarter = "3M"

        var days: Int {
            switch self {
            case .week: return 7
            case .month: return 30
            case .quarter: return 90
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            MistGradientBackground()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: EHTokens.spacingLG) {
                    header

                    if dataService.isLoading {
                        loadingState
                    } else if !dataService.snapshot.hasAnyData {
                        beginnerEmptyState
                    } else {
                        dataContent
                    }
                }
                .padding(.horizontal, EHTokens.screenPadding)
                .padding(.top, 16)
                .padding(.bottom, isAnalyserExpanded ? 420 : 120)
            }

            // AI Analyser panel — persistent floating panel at bottom
            analyserPanel
        }
        .onAppear { dataService.load(days: selectedRange.days) }
    }

    // MARK: - Computed chart visibility

    /// True when at least one real data chart (not a nudge) will be shown.
    private func hasActiveCharts(snap: InsightSnapshot) -> Bool {
        !snap.moodPoints.isEmpty ||
        snap.sleepPoints.filter({ $0.hours != nil }).count >= 2 ||
        !snap.weightPoints.isEmpty ||
        !snap.bpPoints.isEmpty ||
        !snap.bsPoints.isEmpty ||
        (snap.hasMacroData && !snap.macrosByDay.isEmpty) ||
        !snap.fluidByDay.isEmpty ||
        snap.activityByDay.count >= 2
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Insights")
                .font(EHFonts.headingXL())
                .foregroundColor(.deepSlate)

            Text("Your health, analysed")
                .font(EHFonts.caption())
                .foregroundColor(.overcast)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Time Range Selector

    private var timeRangeSelector: some View {
        HStack(spacing: 0) {
            ForEach(TimeRange.allCases, id: \.self) { range in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        selectedRange = range
                    }
                    dataService.load(days: range.days)
                } label: {
                    Text(range.rawValue)
                        .font(EHFonts.button())
                        .tracking(0.5)
                        .foregroundColor(selectedRange == range ? .white : .overcast)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            selectedRange == range
                                ? AnyView(
                                    Capsule()
                                        .fill(LinearGradient(
                                            colors: [.oceanGlass, .oceanGlassDeep],
                                            startPoint: .leading, endPoint: .trailing
                                        ))
                                        .shadow(color: .oceanGlass.opacity(0.3), radius: 8, x: 0, y: 4)
                                )
                                : AnyView(Capsule().fill(Color.clear))
                        )
                }
            }
        }
        .padding(4)
        .background(Color.clinicalWhite)
        .cornerRadius(EHTokens.radiusPill)
        .shadow(color: Color.oceanGlass.opacity(0.06), radius: 8, x: 0, y: 4)
    }

    // MARK: - Loading State

    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(.oceanGlass)
            Text("Loading your data…")
                .font(EHFonts.caption())
                .foregroundColor(.overcast)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: - Beginner Empty State

    private var beginnerEmptyState: some View {
        VStack(spacing: 28) {
            ZStack {
                Circle()
                    .fill(Color.oceanGlass.opacity(0.08))
                    .frame(width: 120, height: 120)
                Circle()
                    .fill(Color.oceanGlass.opacity(0.05))
                    .frame(width: 90, height: 90)
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.oceanGlass, .auroraGlow],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }

            VStack(spacing: 10) {
                Text("Your Insights are waiting")
                    .font(EHFonts.headingL())
                    .foregroundColor(.deepSlate)
                    .multilineTextAlignment(.center)

                Text("Start recording your first diary entry to see personalised health charts and AI analysis here.")
                    .font(EHFonts.body())
                    .foregroundColor(.overcast)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            HStack(spacing: 8) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.oceanGlass)
                Text("Use the Pulse tab to log your health")
                    .font(EHFonts.dataMono())
                    .foregroundColor(.oceanGlass)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color.oceanGlass.opacity(0.08))
            .cornerRadius(EHTokens.radiusPill)

            // Still allow the analyser even with no data (user can ask what to log)
            VStack(spacing: 8) {
                Divider().opacity(0.3)
                Text("Or ask the health AI anything")
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
            }
        }
        .padding(.vertical, 40)
        .padding(.horizontal, 16)
    }

    // MARK: - Data Content

    private var dataContent: some View {
        let snap = dataService.snapshot
        let chartsActive = hasActiveCharts(snap: snap)
        let usableSleepPoints = snap.sleepPoints.filter { $0.hours != nil }

        return VStack(spacing: EHTokens.spacingLG) {
            // Time range selector — only meaningful when there's real chart data
            if chartsActive {
                timeRangeSelector
            }

            // Category badges strip (only logged categories)
            if !snap.availableCategories.isEmpty {
                categoryStrip
            }

            // ── Real charts or nudge cards ────────────────────────────────
            if !snap.moodPoints.isEmpty {
                MoodFlowCard(points: snap.moodPoints)
            }

            // Sleep: needs ≥2 records with actual duration
            if usableSleepPoints.count >= 2 {
                SleepQualityCard(points: usableSleepPoints)
            } else if !snap.sleep.isEmpty {
                NudgeCard(
                    icon: "moon.fill", color: .sleep,
                    title: "Sleep Quality chart unlocking…",
                    detail: "You've logged sleep \(snap.sleep.count) time\(snap.sleep.count == 1 ? "" : "s"). Log sleep with a start and end time on \(max(0, 2 - usableSleepPoints.count)) more night\(2 - usableSleepPoints.count == 1 ? "" : "s") to unlock this chart.",
                    hint: "Try: \"I slept from 11pm to 7am\""
                )
            } else {
                NudgeCard(
                    icon: "moon.fill", color: .sleep,
                    title: "Unlock Sleep Quality",
                    detail: "Log your bedtime and wake time to see how your sleep duration and restedness trends over time.",
                    hint: "Try: \"I slept from 11pm to 7am, felt rested 8/10\""
                )
            }

            if !snap.weightPoints.isEmpty {
                WeightTrendCard(points: snap.weightPoints)
            }

            if !snap.bpPoints.isEmpty {
                BloodPressureCard(points: snap.bpPoints)
            } else {
                NudgeCard(
                    icon: "heart.text.square.fill", color: .bloodPressure,
                    title: "Unlock Blood Pressure Tracking",
                    detail: "Log a blood pressure reading to start tracking systolic and diastolic trends against WHO guidelines.",
                    hint: "Try: \"My blood pressure was 120/80\""
                )
            }

            if !snap.bsPoints.isEmpty {
                BloodSugarCard(points: snap.bsPoints)
            }

            if snap.hasMacroData && !snap.macrosByDay.isEmpty {
                NutritionCard(days: snap.macrosByDay)
            } else if !snap.meals.isEmpty {
                NudgeCard(
                    icon: "fork.knife", color: .meal,
                    title: "Nutrition chart unlocking…",
                    detail: "You've logged \(snap.meals.count) meal\(snap.meals.count == 1 ? "" : "s") but without calorie or macro details. Ask the AI to estimate nutrition, or mention calories when logging.",
                    hint: "Try: \"I had pasta with chicken, about 600 calories\""
                )
            }

            if !snap.fluidByDay.isEmpty {
                HydrationCard(days: snap.fluidByDay)
            } else {
                NudgeCard(
                    icon: "drop.fill", color: .fluid,
                    title: "Unlock Hydration Tracking",
                    detail: "Log what you drink to see your daily hydration versus the 2L daily target.",
                    hint: "Try: \"I drank 500ml of water\""
                )
            }

            if snap.activityByDay.count >= 2 {
                ActivityCard(days: snap.activityByDay)
            } else if !snap.activities.isEmpty {
                NudgeCard(
                    icon: "figure.run", color: .activity,
                    title: "Activity chart unlocking…",
                    detail: "Log activity on \(max(0, 2 - snap.activityByDay.count)) more day\(2 - snap.activityByDay.count == 1 ? "" : "s") to see your exercise trend chart.",
                    hint: "Try: \"I ran 30 minutes this morning\""
                )
            }
        }
    }

    // MARK: - Category Strip

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(dataService.snapshot.availableCategories, id: \.rawValue) { cat in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(cat.color)
                            .frame(width: 6, height: 6)
                        Text(cat.rawValue)
                            .font(EHFonts.dataMono())
                            .foregroundColor(cat.color)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(cat.color.opacity(0.1))
                    .cornerRadius(EHTokens.radiusPill)
                }
            }
        }
    }
}

// MARK: - Nudge Card

struct NudgeCard: View {
    let icon: String
    let color: ToolChip.ChipCategory
    let title: String
    let detail: String
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header row
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(color.color.opacity(0.5))
                Text(title)
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate.opacity(0.7))
                Spacer()
                // Lock badge
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10))
                    Text("Locked")
                        .font(EHFonts.dataMono())
                }
                .foregroundColor(color.color.opacity(0.6))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(color.color.opacity(0.08))
                .cornerRadius(EHTokens.radiusPill)
            }

            // Placeholder chart area
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        color.color.opacity(0.2),
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(color.color.opacity(0.03))
                    )
                VStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 26, weight: .light))
                        .foregroundColor(color.color.opacity(0.25))
                    Text(detail)
                        .font(EHFonts.caption())
                        .foregroundColor(.overcast)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.horizontal, 8)
                }
                .padding(20)
            }
            .frame(minHeight: 110)

            // Hint phrase
            HStack(spacing: 7) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.oceanGlass.opacity(0.7))
                Text(hint)
                    .font(EHFonts.dataMono())
                    .foregroundColor(.oceanGlass)
                    .lineLimit(2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.oceanGlass.opacity(0.06))
            .cornerRadius(10)
        }
        .padding(20)
        .background(Color.clinicalWhite)
        .cornerRadius(EHTokens.radiusCard)
        .shadow(color: Color.oceanGlass.opacity(0.05), radius: 12, x: 0, y: 4)
    }
}

// MARK: - InsightsView Analyser Panel extension

extension InsightsView {

    var analyserPanel: some View {
        VStack(spacing: 0) {
            if isAnalyserExpanded {
                AnalyserChatView(analyser: analyser,
                                 onClose: { withAnimation(.spring(response: 0.4)) { isAnalyserExpanded = false } })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                analyserCollapsed
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 80)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isAnalyserExpanded)
    }

    private var analyserCollapsed: some View {
        Button {
            withAnimation(.spring(response: 0.4)) { isAnalyserExpanded = true }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [.auroraGlow, .oceanGlass],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 36, height: 36)
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text("Ask your health AI…")
                    .font(EHFonts.body())
                    .foregroundColor(.overcast)

                Spacer()

                Image(systemName: "chevron.up")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.overcast)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial)
            .cornerRadius(20)
            .shadow(color: Color.auroraGlow.opacity(0.15), radius: 16, x: 0, y: -4)
        }
    }
}

// MARK: - Analyser Chat View

struct AnalyserChatView: View {
    @ObservedObject var analyser: InsightsAnalyserService
    var onClose: () -> Void

    @State private var inputText = ""
    @FocusState private var inputFocused: Bool
    @State private var showClearConfirm = false

    private let suggestions = [
        "Why do I keep getting headaches?",
        "What's the biggest thing affecting my mood?",
        "Do I feel better on days I exercise?",
        "Is there a pattern to my worst days?",
        "What should I change first to feel better?"
    ]

    private var hasMessages: Bool { !analyser.messages.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            // ── Header ──────────────────────────────────────────────────────
            HStack(spacing: 10) {
                // Avatar
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [.auroraGlow, .oceanGlass],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 32, height: 32)
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Health AI")
                        .font(EHFonts.bodyMedium())
                        .foregroundColor(.deepSlate)
                    if hasMessages {
                        Text("\(analyser.messages.filter { $0.role == .user || $0.role == .assistant }.count) messages")
                            .font(EHFonts.dataMono())
                            .foregroundColor(.overcast)
                    } else {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color.sageLeaf)
                                .frame(width: 5, height: 5)
                            Text("Ready")
                                .font(EHFonts.dataMono())
                                .foregroundColor(.sageLeaf)
                        }
                    }
                }

                Spacer()

                if hasMessages && !analyser.isThinking {
                    // New conversation button
                    Button {
                        showClearConfirm = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus.bubble")
                                .font(.system(size: 12, weight: .semibold))
                            Text("New")
                                .font(EHFonts.dataMono())
                        }
                        .foregroundColor(.auroraGlow)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.auroraGlow.opacity(0.1))
                        .cornerRadius(EHTokens.radiusPill)
                    }
                    .confirmationDialog("Start a new conversation?",
                                       isPresented: $showClearConfirm,
                                       titleVisibility: .visible) {
                        Button("Clear and start new", role: .destructive) {
                            withAnimation(.spring(response: 0.35)) {
                                analyser.clearHistory()
                            }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This will clear your current conversation with the Health AI.")
                    }
                }

                // Collapse button
                Button { onClose() } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.overcast)
                        .frame(width: 28, height: 28)
                        .background(Color.overcast.opacity(0.08))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            Divider().opacity(0.25)

            // ── Messages / Suggestions ───────────────────────────────────────
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 12) {
                        if analyser.messages.isEmpty {
                            suggestionChips
                        } else {
                            ForEach(analyser.messages) { msg in
                                AnalyserMessageBubble(message: msg)
                                    .id(msg.id)
                                    .transition(.asymmetric(
                                        insertion: .move(edge: .bottom).combined(with: .opacity),
                                        removal: .opacity
                                    ))
                            }

                            if analyser.isThinking {
                                thinkingIndicator
                                    .id("thinking")
                            }
                        }
                    }
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: analyser.messages.count)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .frame(maxHeight: 480)
                .onChange(of: analyser.messages.count) { _ in
                    withAnimation {
                        if let last = analyser.messages.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            Divider().opacity(0.25)

            // ── Input bar ────────────────────────────────────────────────────
            HStack(spacing: 10) {
                TextField("Ask anything about your health…", text: $inputText, axis: .vertical)
                    .font(EHFonts.body())
                    .foregroundColor(.deepSlate)
                    .focused($inputFocused)
                    .lineLimit(1...3)

                Button { send() } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(
                            LinearGradient(
                                colors: (inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || analyser.isThinking)
                                    ? [Color.overcast.opacity(0.3), Color.overcast.opacity(0.3)]
                                    : [.auroraGlow, .oceanGlass],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || analyser.isThinking)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(.ultraThinMaterial)
        .cornerRadius(24)
        .shadow(color: Color.auroraGlow.opacity(0.12), radius: 24, x: 0, y: -8)
    }

    // ── Suggestion chips ─────────────────────────────────────────────────────

    private var suggestionChips: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ask your Health AI")
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)
                Text("It will query your actual data to answer")
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast)
            }

            ForEach(suggestions, id: \.self) { suggestion in
                Button {
                    inputText = suggestion
                    send()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkle")
                            .font(.system(size: 11))
                            .foregroundColor(.auroraGlow)
                        Text(suggestion)
                            .font(EHFonts.caption())
                            .foregroundColor(.deepSlate)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.overcast.opacity(0.5))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.auroraGlow.opacity(0.05))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.auroraGlow.opacity(0.15), lineWidth: 1)
                    )
                }
            }
        }
    }

    // ── Thinking indicator ───────────────────────────────────────────────────

    private var thinkingIndicator: some View {
        HStack(spacing: 8) {
            if let tool = analyser.activeToolName {
                HStack(spacing: 6) {
                    ProgressView()
                        .scaleEffect(0.7)
                        .tint(.auroraGlow)
                    Text(tool)
                        .font(EHFonts.dataMono())
                        .foregroundColor(.auroraGlow)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.auroraGlow.opacity(0.08))
                .cornerRadius(EHTokens.radiusPill)
            } else {
                HStack(spacing: 5) {
                    ForEach(0..<3) { _ in
                        Circle()
                            .fill(Color.overcast.opacity(0.4))
                            .frame(width: 6, height: 6)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.overcast.opacity(0.05))
                .cornerRadius(16)
            }
            Spacer()
        }
    }

    private func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !analyser.isThinking else { return }
        inputText = ""
        inputFocused = false
        Task { await analyser.sendMessage(text) }
    }
}

// MARK: - Message Bubble

struct AnalyserMessageBubble: View {
    let message: AnalyserMessage

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 50)
                Text(message.content)
                    .font(EHFonts.body())
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        LinearGradient(colors: [.oceanGlass, .oceanGlassDeep],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .cornerRadius(18)
            }

        case .assistant:
            HStack(alignment: .top, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [.auroraGlow, .oceanGlass],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 24, height: 24)
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(.top, 4)

                MarkdownTextView(text: message.content)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.clinicalWhite)
                    .cornerRadius(18)
                    .shadow(color: Color.oceanGlass.opacity(0.06), radius: 8, x: 0, y: 2)

                Spacer(minLength: 30)
            }

        case .toolCall:
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundColor(.auroraGlow)
                Text(message.content)
                    .font(EHFonts.dataMono())
                    .foregroundColor(.auroraGlow)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.auroraGlow.opacity(0.07))
            .cornerRadius(EHTokens.radiusPill)

        case .error:
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.paleRose)
                Text(message.content)
                    .font(EHFonts.dataMono())
                    .foregroundColor(.paleRose)
            }

        case .toolResult:
            EmptyView()
        }
    }
}

// MARK: - Markdown Text View

struct MarkdownTextView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(parseBlocks().enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let level, let content):
                    inlineMarkdown(content)
                        .font(level <= 2 ? EHFonts.bodyMedium() : EHFonts.bodyMedium())
                        .foregroundColor(.deepSlate)
                        .padding(.top, 4)

                case .bullet(let content):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•")
                            .font(EHFonts.body())
                            .foregroundColor(.oceanGlass)
                        inlineMarkdown(content)
                            .font(EHFonts.body())
                            .foregroundColor(.deepSlate)
                    }

                case .paragraph(let content):
                    inlineMarkdown(content)
                        .font(EHFonts.body())
                        .foregroundColor(.deepSlate)
                        .lineSpacing(4)
                }
            }
        }
    }

    // MARK: - Inline markdown (bold, italic, code)

    private func inlineMarkdown(_ string: String) -> Text {
        if let attr = try? AttributedString(
            markdown: string,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attr)
        }
        return Text(string)
    }

    // MARK: - Block-level parser

    private enum Block {
        case heading(level: Int, content: String)
        case bullet(content: String)
        case paragraph(content: String)
    }

    private func parseBlocks() -> [Block] {
        let lines = text.components(separatedBy: "\n")
        var blocks: [Block] = []
        var paragraphBuffer = ""

        func flushParagraph() {
            let trimmed = paragraphBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                blocks.append(.paragraph(content: trimmed))
            }
            paragraphBuffer = ""
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Heading: ### / ## / #
            if trimmed.hasPrefix("#") {
                flushParagraph()
                var level = 0
                var idx = trimmed.startIndex
                while idx < trimmed.endIndex && trimmed[idx] == "#" {
                    level += 1
                    idx = trimmed.index(after: idx)
                }
                let content = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
                blocks.append(.heading(level: level, content: content))
                continue
            }

            // Bullet: - or *
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flushParagraph()
                let content = String(trimmed.dropFirst(2))
                blocks.append(.bullet(content: content))
                continue
            }

            // Blank line → flush paragraph
            if trimmed.isEmpty {
                flushParagraph()
                continue
            }

            // Regular text — accumulate into paragraph
            if paragraphBuffer.isEmpty {
                paragraphBuffer = trimmed
            } else {
                paragraphBuffer += " " + trimmed
            }
        }

        flushParagraph()
        return blocks
    }
}

// MARK: - Chart Cards

// ── Mood Flow ─────────────────────────────────────────────────────────────────

struct MoodFlowCard: View {
    let points: [InsightSnapshot.MoodPoint]

    var body: some View {
        chartCard(title: "Mood Flow", icon: "face.smiling.fill", color: .mood) {
            Chart {
                ForEach(points) { p in
                    AreaMark(x: .value("Date", p.date), y: .value("Mood", p.score))
                        .foregroundStyle(
                            LinearGradient(colors: [ToolChip.ChipCategory.mood.color.opacity(0.25),
                                                    ToolChip.ChipCategory.mood.color.opacity(0.02)],
                                           startPoint: .top, endPoint: .bottom)
                        )
                        .interpolationMethod(.catmullRom)
                    LineMark(x: .value("Date", p.date), y: .value("Mood", p.score))
                        .foregroundStyle(ToolChip.ChipCategory.mood.color)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("Date", p.date), y: .value("Mood", p.score))
                        .foregroundStyle(ToolChip.ChipCategory.mood.color)
                        .symbolSize(25)
                }
            }
            .chartYScale(domain: 0...10)
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartYAxis { AxisMarks(position: .leading, values: [2,4,6,8,10]) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .frame(height: 180)
        } stat: {
            let avg = points.map(\.score).reduce(0,+) / max(1, Double(points.count))
            statPill(value: String(format: "%.1f avg", avg), color: .mood)
        }
    }
}

// ── Sleep Quality ─────────────────────────────────────────────────────────────

struct SleepQualityCard: View {
    let points: [InsightSnapshot.SleepPoint]

    var body: some View {
        chartCard(title: "Sleep Quality", icon: "moon.fill", color: .sleep) {
            Chart {
                RuleMark(y: .value("Recommended", 7))
                    .foregroundStyle(Color.sageLeaf.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))
                    .annotation(position: .trailing) {
                        Text("7h").font(EHFonts.dataMono()).foregroundColor(.sageLeaf).opacity(0.7)
                    }
                ForEach(points) { p in
                    if let h = p.hours {
                        BarMark(x: .value("Date", p.date, unit: .day),
                                y: .value("Hours", h))
                            .foregroundStyle(h >= 7
                                ? ToolChip.ChipCategory.sleep.color
                                : Color.paleRose.opacity(0.8))
                            .cornerRadius(4)
                    }
                }
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartYAxis { AxisMarks(position: .leading, values: [0,2,4,6,8,10]) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .frame(height: 180)
        } stat: {
            let withHours = points.compactMap(\.hours)
            let avg = withHours.reduce(0,+) / max(1, Double(withHours.count))
            statPill(value: String(format: "%.1fh avg", avg), color: .sleep)
        }
    }
}

// ── Weight Trend ──────────────────────────────────────────────────────────────

struct WeightTrendCard: View {
    let points: [InsightSnapshot.WeightPoint]

    var body: some View {
        chartCard(title: "Weight Trend", icon: "scalemass.fill", color: .weight) {
            Chart {
                ForEach(points) { p in
                    LineMark(x: .value("Date", p.date), y: .value("kg", p.kg))
                        .foregroundStyle(ToolChip.ChipCategory.weight.color)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    PointMark(x: .value("Date", p.date), y: .value("kg", p.kg))
                        .foregroundStyle(ToolChip.ChipCategory.weight.color)
                        .symbolSize(30)
                }
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartYAxis { AxisMarks(position: .leading) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .frame(height: 180)
        } stat: {
            if let last = points.last {
                statPill(value: String(format: "%.1f kg", last.kg), color: .weight)
            }
        }
    }
}

// ── Blood Pressure ────────────────────────────────────────────────────────────

struct BloodPressureCard: View {
    let points: [InsightSnapshot.BPPoint]

    var body: some View {
        chartCard(title: "Blood Pressure", icon: "heart.text.square.fill", color: .bloodPressure) {
            Chart {
                // WHO Normal band (<120/<80)
                RectangleMark(yStart: .value("L", 60), yEnd: .value("H", 80))
                    .foregroundStyle(Color.sageLeaf.opacity(0.06))
                RuleMark(y: .value("Normal", 80))
                    .foregroundStyle(Color.sageLeaf.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .annotation(position: .trailing) {
                        Text("80").font(EHFonts.dataMono()).foregroundColor(.sageLeaf).opacity(0.7)
                    }
                RuleMark(y: .value("Hypertension", 130))
                    .foregroundStyle(Color.paleRose.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .annotation(position: .trailing) {
                        Text("130").font(EHFonts.dataMono()).foregroundColor(.paleRose).opacity(0.7)
                    }

                ForEach(points) { p in
                    if let sys = p.systole {
                        LineMark(x: .value("Date", p.date), y: .value("mmHg", sys), series: .value("Type", "Systolic"))
                            .foregroundStyle(ToolChip.ChipCategory.bloodPressure.color)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                        PointMark(x: .value("Date", p.date), y: .value("mmHg", sys))
                            .foregroundStyle(ToolChip.ChipCategory.bloodPressure.color)
                            .symbolSize(25)
                    }
                    if let dia = p.diastole {
                        LineMark(x: .value("Date", p.date), y: .value("mmHg", dia), series: .value("Type", "Diastolic"))
                            .foregroundStyle(ToolChip.ChipCategory.bloodPressure.color.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [4]))
                        PointMark(x: .value("Date", p.date), y: .value("mmHg", dia))
                            .foregroundStyle(ToolChip.ChipCategory.bloodPressure.color.opacity(0.5))
                            .symbolSize(20)
                    }
                }
            }
            .chartYScale(domain: 50...200)
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartYAxis { AxisMarks(position: .leading) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .frame(height: 200)

            // Legend
            HStack(spacing: 16) {
                legendItem(color: ToolChip.ChipCategory.bloodPressure.color, label: "Systolic", dashed: false)
                legendItem(color: ToolChip.ChipCategory.bloodPressure.color.opacity(0.5), label: "Diastolic", dashed: true)
                legendItem(color: .sageLeaf, label: "Normal threshold", dashed: true)
                legendItem(color: .paleRose, label: "Hypertension threshold", dashed: true)
            }
        } stat: {
            if let last = points.last, let s = last.systole, let d = last.diastole {
                statPill(value: "\(s)/\(d) mmHg", color: s >= 130 ? .paleRose : .sageLeaf)
            }
        }
    }

    private func legendItem(color: Color, label: String, dashed: Bool) -> some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(color)
                .frame(width: 14, height: 2)
            Text(label)
                .font(EHFonts.dataMono())
                .foregroundColor(.overcast)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

// ── Blood Sugar ───────────────────────────────────────────────────────────────

struct BloodSugarCard: View {
    let points: [InsightSnapshot.BSPoint]

    var body: some View {
        chartCard(title: "Blood Sugar", icon: "waveform.path.ecg", color: .bloodSugar) {
            Chart {
                // ADA normal range band
                RectangleMark(yStart: .value("L", 3.9), yEnd: .value("H", 5.6))
                    .foregroundStyle(Color.sageLeaf.opacity(0.08))
                RuleMark(y: .value("Normal High", 5.6))
                    .foregroundStyle(Color.sageLeaf.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .annotation(position: .trailing) {
                        Text("5.6").font(EHFonts.dataMono()).foregroundColor(.sageLeaf).opacity(0.7)
                    }
                RuleMark(y: .value("Prediabetes", 7.0))
                    .foregroundStyle(Color.paleRose.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .annotation(position: .trailing) {
                        Text("7.0").font(EHFonts.dataMono()).foregroundColor(.paleRose).opacity(0.7)
                    }

                ForEach(points) { p in
                    PointMark(x: .value("Date", p.date), y: .value("mmol/L", p.mmolL))
                        .foregroundStyle(
                            p.mmolL >= 7.0 ? Color.paleRose :
                            p.mmolL >= 5.6 ? Color.softAmber :
                            ToolChip.ChipCategory.bloodSugar.color
                        )
                        .symbolSize(35)
                    LineMark(x: .value("Date", p.date), y: .value("mmol/L", p.mmolL))
                        .foregroundStyle(ToolChip.ChipCategory.bloodSugar.color.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.catmullRom)
                }
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartYAxis { AxisMarks(position: .leading) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .frame(height: 200)
        } stat: {
            if let last = points.last {
                statPill(value: String(format: "%.1f mmol/L", last.mmolL),
                         color: last.mmolL >= 7.0 ? .paleRose : last.mmolL >= 5.6 ? .softAmber : .sageLeaf)
            }
        }
    }
}

// ── Nutrition (Macros) ────────────────────────────────────────────────────────

struct NutritionMacroPoint: Identifiable {
    let id = UUID()
    let date: Date
    let macro: String
    let grams: Double
}

struct NutritionCard: View {
    let days: [InsightSnapshot.MacroDay]

    private var macroPoints: [NutritionMacroPoint] {
        var pts: [NutritionMacroPoint] = []
        for d in days {
            if d.protein > 0 { pts.append(.init(date: d.date, macro: "Protein", grams: d.protein)) }
            if d.carbs   > 0 { pts.append(.init(date: d.date, macro: "Carbs",   grams: d.carbs))   }
            if d.fat     > 0 { pts.append(.init(date: d.date, macro: "Fat",     grams: d.fat))     }
        }
        return pts
    }

    var body: some View {
        chartCard(title: "Nutrition", icon: "fork.knife", color: .meal) {
            Chart(macroPoints) { pt in
                BarMark(
                    x: .value("Date", pt.date, unit: .day),
                    y: .value("g", pt.grams)
                )
                .foregroundStyle(by: .value("Macro", pt.macro))
                .cornerRadius(3)
            }
            .chartForegroundStyleScale([
                "Protein": Color(hex: "5BA4A4"),
                "Carbs":   ToolChip.ChipCategory.meal.color,
                "Fat":     Color.auroraGlow.opacity(0.8)
            ])
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartYAxis { AxisMarks(position: .leading) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartLegend(position: .bottom, alignment: .leading, spacing: 8)
            .frame(height: 200)
        } stat: {
            let avgCal = days.map(\.calories).reduce(0,+) / max(1, Double(days.count))
            statPill(value: String(format: "%.0f kcal avg", avgCal), color: .meal)
        }
    }
}

// ── Hydration ─────────────────────────────────────────────────────────────────

struct HydrationCard: View {
    let days: [InsightSnapshot.FluidDay]

    var body: some View {
        chartCard(title: "Hydration", icon: "drop.fill", color: .fluid) {
            Chart {
                RuleMark(y: .value("Target", 2000))
                    .foregroundStyle(Color.sageLeaf.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))
                    .annotation(position: .trailing) {
                        Text("2L").font(EHFonts.dataMono()).foregroundColor(.sageLeaf).opacity(0.7)
                    }
                ForEach(days) { d in
                    BarMark(x: .value("Date", d.date, unit: .day), y: .value("ml", d.totalMl))
                        .foregroundStyle(d.totalMl >= 2000
                            ? ToolChip.ChipCategory.fluid.color
                            : ToolChip.ChipCategory.fluid.color.opacity(0.5))
                        .cornerRadius(4)
                }
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .chartYAxis { AxisMarks(position: .leading) {
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
            .frame(height: 160)
        } stat: {
            let avg = days.map(\.totalMl).reduce(0,+) / max(1, Double(days.count))
            statPill(value: String(format: "%.0f ml avg", avg), color: .fluid)
        }
    }
}

// ── Activity ──────────────────────────────────────────────────────────────────

struct ActivityCard: View {
    let days: [InsightSnapshot.ActivityDayTotal]

    var body: some View {
        chartCard(title: "Activity", icon: "figure.run", color: .activity) {
            let hasDuration = days.contains { $0.totalMinutes > 0 }

            if hasDuration {
                Chart(days) { d in
                    BarMark(
                        x: .value("Date", d.date, unit: .day),
                        y: .value("min", d.totalMinutes)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [ToolChip.ChipCategory.activity.color,
                                     ToolChip.ChipCategory.activity.color.opacity(0.7)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .cornerRadius(6)
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day, count: max(1, days.count / 5))) {
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
                .chartYAxis { AxisMarks(position: .leading) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                    AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
                .frame(height: 160)
            } else {
                Chart(days) { d in
                    BarMark(
                        x: .value("Date", d.date, unit: .day),
                        y: .value("Sessions", d.sessions)
                    )
                    .foregroundStyle(ToolChip.ChipCategory.activity.color.opacity(0.7))
                    .cornerRadius(6)
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        .font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
                .chartYAxis { AxisMarks(position: .leading) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4])).foregroundStyle(Color.overcast.opacity(0.2))
                    AxisValueLabel().font(EHFonts.dataMono()).foregroundStyle(Color.overcast) } }
                .frame(height: 160)
            }
        } stat: {
            let total = days.map(\.totalMinutes).reduce(0, +)
            if total > 0 {
                statPill(value: "\(total) min total", color: .activity)
            } else {
                statPill(value: "\(days.map(\.sessions).reduce(0,+)) sessions", color: .activity)
            }
        }
    }
}

// MARK: - Card builder utility functions (file-level, not in a type)

private func chartCard<C: View, S: View>(
    title: String, icon: String, color: ToolChip.ChipCategory,
    @ViewBuilder chart: () -> C,
    @ViewBuilder stat: () -> S
) -> some View {
    VStack(alignment: .leading, spacing: 16) {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(color.color)
                Text(title)
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)
            }
            Spacer()
            stat()
        }
        chart()
    }
    .padding(20)
    .softCard()
}

private func statPill(value: String, color: ToolChip.ChipCategory) -> some View {
    Text(value)
        .font(EHFonts.dataMono())
        .foregroundColor(color.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.color.opacity(0.1))
        .cornerRadius(EHTokens.radiusPill)
}

private func statPill(value: String, color: Color) -> some View {
    Text(value)
        .font(EHFonts.dataMono())
        .foregroundColor(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.1))
        .cornerRadius(EHTokens.radiusPill)
}
