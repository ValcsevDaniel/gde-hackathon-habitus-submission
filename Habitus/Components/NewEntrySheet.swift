import SwiftUI
import PhotosUI

// MARK: - NewEntrySheet

/// A self-contained sheet that runs a full agent session.
/// Voice flow: record → stop → transcribe → text field → user edits → send.
/// Text flow: type → send. Photo flow: pick → send.

struct NewEntrySheet: View {
    @Environment(\.dismiss) private var dismiss

    @StateObject private var agentService = AgentService()
    @StateObject private var audioRecorder = AudioRecorder()

    @State private var textInput: String = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showSuccess = false
    @State private var isTranscribing = false
    @State private var transcribeError: String? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                MistGradientBackground()
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    // Content scroll area
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: EHTokens.spacingLG) {
                            sheetHeader

                            if agentService.isProcessing || !agentService.agentSteps.isEmpty {
                                AgentActivityView(
                                    steps: $agentService.agentSteps,
                                    isProcessing: agentService.isProcessing,
                                    onDelete: { id in agentService.deleteStep(id: id) },
                                    onEdit: { id, content in
                                        agentService.updateStepContent(id: id, newContent: content)
                                    }
                                )
                                .padding(.horizontal, EHTokens.screenPadding)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }

                            if !agentService.currentToolChips.isEmpty {
                                ChipFlowLayout(chips: agentService.currentToolChips)
                                    .padding(.horizontal, EHTokens.screenPadding)
                                    .transition(.opacity)
                            }

                            if showSuccess {
                                successCard
                                    .padding(.horizontal, EHTokens.screenPadding)
                                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                            }

                            // Transcribe error banner
                            if let error = transcribeError {
                                transcribeErrorBanner(error)
                                    .padding(.horizontal, EHTokens.screenPadding)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }

                            Spacer().frame(height: 80)
                        }
                        .padding(.top, 8)
                    }
                    .animation(.spring(response: 0.5, dampingFraction: 0.8),
                               value: agentService.isProcessing)
                    .animation(.spring(response: 0.4, dampingFraction: 0.8),
                               value: audioRecorder.isRecording)

                    // Input bar — always visible until success
                    if !showSuccess {
                        InputBarView(
                            text: $textInput,
                            selectedImage: $selectedPhotoItem,
                            isRecording: audioRecorder.isRecording,
                            isTranscribing: isTranscribing,
                            isProcessing: agentService.isProcessing,
                            onSend: handleTextSend,
                            onMicTap: handleMicTap,
                            onPhotoSelected: handlePhotoSelected
                        )
                        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isTranscribing)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.overcast)
                    }
                }

                ToolbarItem(placement: .principal) {
                    Text("New Entry")
                        .font(EHFonts.bodyMedium())
                        .foregroundColor(.deepSlate)
                }
            }
            .onChange(of: agentService.latestResult) { _, newResult in
                if let result = newResult, result.success {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                        showSuccess = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
                        dismiss()
                    }
                }
            }
        }
    }

    // MARK: - Header

    private var sheetHeader: some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.overcast.opacity(0.3))
                .frame(width: 36, height: 4)
                .padding(.top, 4)

            VStack(spacing: 6) {
                Text("How are you feeling?")
                    .font(EHFonts.headingXL())
                    .foregroundColor(.deepSlate)

                Text("Tap the mic to record · edit the transcript · then send.\nOr just type, or attach a photo.")
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .padding(.horizontal, EHTokens.screenPadding)
        }
    }


    private func transcribeErrorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.auroraGlow)

            VStack(alignment: .leading, spacing: 2) {
                Text("Transcription failed")
                    .font(EHFonts.caption().weight(.semibold))
                    .foregroundColor(.deepSlate)
                Text(message)
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast)
                    .lineLimit(2)
            }

            Spacer()

            Button(action: { withAnimation { transcribeError = nil } }) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.overcast)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.auroraGlow.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.auroraGlow.opacity(0.3), lineWidth: 1)
                )
        )
    }

    // MARK: - Success Card

    private var successCard: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.sageLeaf.opacity(0.12))
                    .frame(width: 72, height: 72)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.sageLeaf, Color(hex: "3D8B60")],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            }

            VStack(spacing: 6) {
                Text("Entry recorded!")
                    .font(EHFonts.headingXL())
                    .foregroundColor(.deepSlate)

                Text("Your SOAP summary has been generated.\nSwitch to the SOAP tab to view it.")
                    .font(EHFonts.caption())
                    .foregroundColor(.overcast)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                    .stroke(Color.sageLeaf.opacity(0.3), lineWidth: 1)
            }
        )
        .shadow(color: Color.sageLeaf.opacity(0.12), radius: 20, x: 0, y: 8)
    }

    // MARK: - Handlers

    /// Mic tap: start/stop recording.
    /// On stop → transcribe → populate text field (user can then edit & send).
    private func handleMicTap() {
        transcribeError = nil

        if audioRecorder.isRecording {
            // Stop recording
            let audioData = audioRecorder.stopRecording()

            // Transcribe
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
                        // Fallback: use mock transcript so the user can still send something
                        textInput = MockTranscripts.random()
                        // Show error only if it's a real API error (not a mock fallback)
                        if AzureConfig.isSpeechConfigured {
                            withAnimation {
                                transcribeError = error.localizedDescription
                            }
                        }
                    }
                }
            }
        } else {
            // Start recording
            do {
                try audioRecorder.startRecording()
            } catch {
                // If mic unavailable, fall back to mock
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
}
