import SwiftUI
import PhotosUI

// MARK: - Input Bar View
// Used by NewEntrySheet (bottom of a modal). Clean, iMessage-style.
// Three mic states: idle, recording (red border), transcribing (disabled + spinner label).

struct InputBarView: View {
    @Binding var text: String
    @Binding var selectedImage: PhotosPickerItem?
    var isRecording: Bool
    var isTranscribing: Bool
    var isProcessing: Bool
    var onSend: () -> Void
    var onMicTap: () -> Void
    var onPhotoSelected: (PhotosPickerItem) -> Void

    @FocusState private var isTextFocused: Bool
    @State private var selectedImageData: Data?
    @State private var placeholderIndex = 0
    @State private var recordingBlink = false

    private let placeholders = [
        "Tell me about your day…",
        "How are you feeling?",
        "What did you eat today?",
        "Log a symptom or mood…"
    ]

    private var isLocked: Bool { isProcessing || isRecording || isTranscribing }
    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isLocked
    }

    // The placeholder changes contextually to give live feedback
    private var activePlaceholder: String {
        if isRecording { return "Listening…" }
        if isTranscribing { return "Transcribing…" }
        return placeholders[placeholderIndex]
    }

    var body: some View {
        VStack(spacing: 0) {

            // Image preview strip
            if let imageData = selectedImageData,
               let uiImage = UIImage(data: imageData) {
                HStack(spacing: 10) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 52, height: 52)
                        .cornerRadius(10)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Photo attached")
                            .font(EHFonts.caption())
                            .foregroundColor(.deepSlate)
                        Text("Will be included with your entry")
                            .font(EHFonts.dataMono())
                            .foregroundColor(.overcast)
                    }
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.3)) {
                            selectedImage = nil
                            selectedImageData = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.overcast.opacity(0.5))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Main input row
            HStack(spacing: 10) {

                // Photo picker
                PhotosPicker(selection: $selectedImage, matching: .images) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(isLocked ? .overcast.opacity(0.35) : .overcast)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(.ultraThinMaterial))
                        .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 0.5))
                }
                .disabled(isLocked)

                // Text field
                HStack(spacing: 8) {
                    ZStack(alignment: .leading) {
                        // Contextual placeholder (SwiftUI TextField placeholder is always shown when text is empty)
                        // We use a custom one to show "Listening…" / "Transcribing…"
                        if text.isEmpty {
                            Text(activePlaceholder)
                                .font(EHFonts.body())
                                .foregroundColor(
                                    isRecording ? Color(hex: "FF5F6D").opacity(0.7)
                                    : isTranscribing ? .oceanGlass.opacity(0.7)
                                    : .overcast.opacity(0.6)
                                )
                                .allowsHitTesting(false)
                        }

                        TextField("", text: $text, axis: .vertical)
                            .font(EHFonts.body())
                            .foregroundColor(.deepSlate)
                            .lineLimit(1...4)
                            .focused($isTextFocused)
                            .disabled(isLocked)
                    }

                    // Inline send button (appears when text is ready)
                    if canSend {
                        Button(action: onSend) {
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

                    // Transcribing spinner (inline, after text area)
                    if isTranscribing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .oceanGlass))
                            .scaleEffect(0.75)
                            .transition(.opacity)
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
                    // Subtle border feedback per state
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(
                            isRecording ? Color(hex: "FF5F6D").opacity(0.5)
                            : isTranscribing ? Color.oceanGlass.opacity(0.4)
                            : Color.clear,
                            lineWidth: 1
                        )
                )

                // Mic button
                Button(action: onMicTap) {
                    ZStack {
                        Circle()
                            .fill(micGradient)
                            .frame(width: 42, height: 42)
                            .shadow(
                                color: micShadowColor.opacity(0.35),
                                radius: isRecording ? 12 : 6,
                                x: 0, y: 3
                            )

                        if isTranscribing {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.7)
                        } else {
                            Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                    .scaleEffect(isRecording ? 1.08 : 1.0)
                    .animation(
                        isRecording
                            ? .easeInOut(duration: 0.7).repeatForever(autoreverses: true)
                            : .spring(response: 0.3),
                        value: isRecording
                    )
                }
                .disabled(isProcessing || isTranscribing)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.4), Color.white.opacity(0.1)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
            }
            .ignoresSafeArea(.all, edges: .bottom)
        )
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isRecording)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isTranscribing)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: canSend)
        .onChange(of: selectedImage) { _, newItem in
            if let newItem = newItem {
                onPhotoSelected(newItem)
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        withAnimation(.spring(response: 0.3)) { selectedImageData = data }
                    }
                }
            } else {
                withAnimation { selectedImageData = nil }
            }
        }
        .onAppear { startPlaceholderRotation() }
    }

    // MARK: - Mic Styling

    private var micGradient: LinearGradient {
        if isRecording {
            return LinearGradient(
                colors: [Color(hex: "FF5F6D"), Color(hex: "FFC371").opacity(0.9)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [.oceanGlass, .oceanGlassDeep],
            startPoint: .top, endPoint: .bottom
        )
    }

    private var micShadowColor: Color {
        isRecording ? Color(hex: "FF5F6D") : Color.oceanGlass
    }

    // MARK: - Placeholder Rotation

    private func startPlaceholderRotation() {
        Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { _ in
            guard !isLocked && text.isEmpty else { return }
            withAnimation { placeholderIndex = (placeholderIndex + 1) % placeholders.count }
        }
    }
}
