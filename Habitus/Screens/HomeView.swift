import SwiftUI
import PhotosUI

struct HomeView: View {
    @StateObject private var agentService = AgentService()
    @StateObject private var audioRecorder = AudioRecorder()

    @State private var textInput: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var navigateToReview = false
    @State private var latestSessionResult: SessionResult?
    @State private var showRecentActivity = true
    @State private var recentSessions: [[String: Any]] = []
    @State private var isTranscribing = false

    var body: some View {
        NavigationStack {
            ZStack {
                MistGradientBackground()
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, EHTokens.screenPadding)
                        .padding(.top, 8)
                        .padding(.bottom, 4)

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: EHTokens.spacingLG) {

                            // ── Compose area ─────────────────────────────────
                            composeArea
                                .padding(.horizontal, EHTokens.screenPadding)

                            // ── Agent activity (animates in while processing) ─
                            if agentService.isProcessing || !agentService.agentSteps.isEmpty {
                                AgentActivityView(
                                    steps: $agentService.agentSteps,
                                    isProcessing: agentService.isProcessing,
                                    onDelete: { id in agentService.deleteStep(id: id) },
                                    onEdit: { id, newContent in
                                        agentService.updateStepContent(id: id, newContent: newContent)
                                    }
                                )
                                .padding(.horizontal, EHTokens.screenPadding)
                                .transition(.move(edge: .top).combined(with: .opacity))
                            }

                            if !agentService.currentToolChips.isEmpty {
                                ChipFlowLayout(chips: agentService.currentToolChips)
                                    .padding(.horizontal, EHTokens.screenPadding)
                                    .transition(.opacity)
                            }

                            // ── Recent activity ───────────────────────────────
                            if !agentService.isProcessing {
                                recentActivitySection
                                    .padding(.horizontal, EHTokens.screenPadding)
                            }

                            // Bottom clearance for the floating tab bar (~100 pt)
                            Spacer().frame(height: 104)
                        }
                        .padding(.top, 12)
                    }
                    .animation(.spring(response: 0.5, dampingFraction: 0.8),
                               value: agentService.isProcessing)
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(isPresented: $navigateToReview) {
                ReviewView(sessionResult: latestSessionResult)
            }
            .onAppear { loadRecentSessions() }
            .onChange(of: agentService.latestResult) { _, newResult in
                if let result = newResult, result.success {
                    latestSessionResult = result
                    navigateToReview = true
                    loadRecentSessions()
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
                Text("Alex")
                    .font(EHFonts.headingXL())
                    .foregroundColor(.deepSlate)
            }

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(AzureConfig.isFullyConfigured ? Color.sageLeaf : Color.paleRose.opacity(0.6))
                    .frame(width: 8, height: 8)
                Text(AzureConfig.isFullyConfigured ? "Live" : "Demo")
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(.ultraThinMaterial))
            .overlay(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 0.5))

            Button(action: {}) {
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 44, height: 44)
                        .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 0.5))
                        .shadow(color: Color.oceanGlass.opacity(0.06), radius: 8, x: 0, y: 4)
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(.overcast)
                }
            }
        }
    }

    // MARK: - Compose Area

    /// The primary input widget — sits at the top of the scroll content,
    /// above recent activity. Pattern: Day One / Bear / ChatGPT compose box.
    private var composeArea: some View {
        VStack(spacing: 16) {

            // Waveform strip — visible only while recording
            if audioRecorder.isRecording {
                AudioWaveformView(
                    audioLevel: audioRecorder.audioLevel,
                    isActive: audioRecorder.isRecording
                )
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.spring(response: 0.4, dampingFraction: 0.8),
                           value: audioRecorder.isRecording)
            }

            // Central mic button (hidden while processing or when user started typing)
            if !agentService.isProcessing && textInput.isEmpty {
                BreathingMicButton(
                    recordingState: Binding(
                        get: {
                            if audioRecorder.isRecording { return .recording }
                            if isTranscribing                { return .processing }
                            return .idle
                        },
                        set: { _ in }
                    ),
                    audioLevel: audioRecorder.audioLevel,
                    onTap: handleMicTap
                )
                .transition(.scale(scale: 0.85).combined(with: .opacity))
                .animation(.spring(response: 0.5, dampingFraction: 0.75),
                           value: agentService.isProcessing)
            }

            // Status hint under mic
            if !agentService.isProcessing {
                statusText
                    .animation(.easeInOut(duration: 0.25), value: audioRecorder.isRecording)
                    .animation(.easeInOut(duration: 0.25), value: isTranscribing)
            }

            // Text + photo input row (always visible)
            if !agentService.isProcessing {
                textPhotoRow
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 6)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.6), Color.oceanGlass.opacity(0.08)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.5
                    )
            }
        )
        .shadow(color: Color.oceanGlass.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    // MARK: - Status Hint

    private var statusText: some View {
        Group {
            if audioRecorder.isRecording {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(hex: "FF5F6D"))
                        .frame(width: 7, height: 7)
                        .opacity(0.9)
                    Text("Recording — tap to stop")
                        .font(EHFonts.caption())
                        .foregroundColor(.overcast)
                }
            } else if isTranscribing {
                HStack(spacing: 6) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .oceanGlass))
                        .scaleEffect(0.7)
                    Text("Transcribing…")
                        .font(EHFonts.caption())
                        .foregroundColor(.oceanGlass)
                }
            } else if textInput.isEmpty {
                Text("Tap mic to speak  ·  or type below")
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
            }
        }
    }

    // MARK: - Text + Photo Row

    private var textPhotoRow: some View {
        HStack(spacing: 10) {
            // Photo picker
            PhotosPicker(
                selection: $selectedPhotoItem,
                matching: .images,
                photoLibrary: .shared()
            ) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(isTranscribing || audioRecorder.isRecording ? .overcast.opacity(0.35) : .overcast)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(.ultraThinMaterial))
                    .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 0.5))
            }
            .disabled(isTranscribing || audioRecorder.isRecording)

            // Text field
            HStack(spacing: 8) {
                ZStack(alignment: .leading) {
                    if textInput.isEmpty {
                        Text(
                            isTranscribing ? "Transcribing…"
                            : audioRecorder.isRecording ? "Listening…"
                            : "Or type here…"
                        )
                        .font(EHFonts.body())
                        .foregroundColor(
                            isTranscribing ? .oceanGlass.opacity(0.7)
                            : audioRecorder.isRecording ? Color(hex: "FF5F6D").opacity(0.6)
                            : .overcast.opacity(0.55)
                        )
                        .allowsHitTesting(false)
                    }

                    TextField("", text: $textInput, axis: .vertical)
                        .font(EHFonts.body())
                        .foregroundColor(.deepSlate)
                        .lineLimit(1...4)
                        .disabled(isTranscribing || audioRecorder.isRecording)
                }

                // Send button (appears when text is ready)
                if !textInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                   && !isTranscribing {
                    Button(action: handleTextSend) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.oceanGlass, .oceanGlassDeep],
                                    startPoint: .top, endPoint: .bottom
                                )
                            )
                    }
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color.clinicalWhite)
                    .shadow(color: Color.oceanGlass.opacity(0.06), radius: 6, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(
                        audioRecorder.isRecording ? Color(hex: "FF5F6D").opacity(0.4)
                        : isTranscribing ? Color.oceanGlass.opacity(0.3)
                        : Color.clear,
                        lineWidth: 1
                    )
            )
        }
        .padding(.horizontal, 10)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isTranscribing)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: audioRecorder.isRecording)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: textInput.isEmpty)
    }

    // MARK: - Recent Activity

    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: { withAnimation { showRecentActivity.toggle() } }) {
                HStack {
                    Text("Recent Activity")
                        .font(EHFonts.bodyMedium())
                        .foregroundColor(.deepSlate)
                    Spacer()
                    Text("\(recentSessions.count) entries")
                        .font(EHFonts.dataMono())
                        .foregroundColor(.overcast)
                    Image(systemName: showRecentActivity ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.overcast)
                }
            }

            if showRecentActivity {
                if recentSessions.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "waveform.badge.plus")
                            .font(.system(size: 28, weight: .light))
                            .foregroundColor(.overcast.opacity(0.4))
                        Text("No entries yet. Start by recording or typing above!")
                            .font(EHFonts.caption())
                            .foregroundColor(.overcast)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(recentSessions.prefix(5).enumerated()), id: \.offset) { _, session in
                            recentSessionRow(session)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(20)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.5), Color.oceanGlass.opacity(0.1)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.5
                    )
            }
        )
        .shadow(color: Color.oceanGlass.opacity(0.05), radius: 10, x: 0, y: 4)
    }

    private func recentSessionRow(_ session: [String: Any]) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.oceanGlass.opacity(0.1))
                    .frame(width: 38, height: 38)
                Image(systemName: iconForInputType(session["input_type"] as? String))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.oceanGlass)
            }

            VStack(alignment: .leading, spacing: 3) {
                let transcript = session["transcript"] as? String ?? "Entry"
                Text(transcript.prefix(50) + (transcript.count > 50 ? "…" : ""))
                    .font(EHFonts.caption())
                    .foregroundColor(.deepSlate)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text(session["timestamp"] as? String ?? "")
                        .font(EHFonts.dataMono())
                        .foregroundColor(.overcast)

                    if let count = session["entity_count"] as? Int64, count > 0 {
                        Text("· \(count) items")
                            .font(EHFonts.dataMono())
                            .foregroundColor(.oceanGlass)
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.overcast.opacity(0.4))
        }
        .padding(.vertical, 4)
    }

    // MARK: - Logic

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good Morning,"
        case 12..<17: return "Good Afternoon,"
        case 17..<21: return "Good Evening,"
        default: return "Good Night,"
        }
    }

    private func iconForInputType(_ type: String?) -> String {
        switch type {
        case "voice": return "waveform"
        case "text":  return "text.bubble"
        case "photo": return "camera"
        default:      return "waveform"
        }
    }

    private func handleMicTap() {
        if audioRecorder.isRecording {
            let audioData = audioRecorder.stopRecording()
            isTranscribing = true
            Task {
                do {
                    let transcript = try await agentService.speechService.transcribe(audioData: audioData)
                    await MainActor.run {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            textInput = transcript
                            isTranscribing = false
                        }
                    }
                } catch {
                    await MainActor.run {
                        isTranscribing = false
                        textInput = MockTranscripts.random()
                    }
                }
            }
        } else {
            do {
                try audioRecorder.startRecording()
            } catch {
                textInput = MockTranscripts.random()
            }
        }
    }

    private func handleTextSend() {
        guard !textInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let input = textInput
        textInput = ""
        Task { await agentService.processEntry(input: .text(input)) }
    }

    private func handlePhotoSelected(_ item: PhotosPickerItem) {
        Task {
            if let data = try? await item.loadTransferable(type: Data.self) {
                await agentService.processEntry(input: .photo(imageData: data, caption: "Photo diary entry"))
            }
        }
    }

    private func loadRecentSessions() {
        Task(priority: .userInitiated) {
            let sessions = await Task.detached(priority: .background) {
                DatabaseManager.shared.getRecentSessions(limit: 10)
            }.value
            await MainActor.run { recentSessions = sessions }
        }
    }
}
