import SwiftUI

struct BreathingMicButton: View {
    @Binding var recordingState: RecordingState
    var audioLevel: CGFloat = 0.0
    var onTap: () -> Void

    enum RecordingState {
        case idle, recording, processing
    }

    @State private var breatheScale: CGFloat = 1.0
    @State private var rotation: Double = 0
    @State private var innerGlow: Double = 0
    @State private var elapsedTime: TimeInterval = 0
    @State private var recordingTimer: Timer?

    private let size: CGFloat = 120

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                // Outer aurora rings (recording state)
                if recordingState == .recording {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        ringColor(for: i).opacity(0.2 - Double(i) * 0.04),
                                        ringColor(for: i).opacity(0.02)
                                    ],
                                    center: .center,
                                    startRadius: size * 0.4,
                                    endRadius: size * 0.5 + CGFloat(i + 1) * 25
                                )
                            )
                            .frame(
                                width: size + CGFloat(i + 1) * 50 + audioLevel * 20,
                                height: size + CGFloat(i + 1) * 50 + audioLevel * 20
                            )
                            .scaleEffect(1.0 + audioLevel * 0.08)
                            .opacity(0.6 + Double(audioLevel) * 0.4)
                            .animation(
                                .easeInOut(duration: 0.3),
                                value: audioLevel
                            )
                    }
                }

                // Processing orbital dots
                if recordingState == .processing {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [.oceanGlass, .twilightViolet.opacity(0.6)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 10, height: 10)
                            .offset(x: size * 0.55)
                            .rotationEffect(.degrees(rotation + Double(i) * 120))
                            .opacity(0.7)
                    }
                }

                // Ambient glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                glowColor.opacity(recordingState == .recording ? 0.3 + Double(audioLevel) * 0.2 : 0.12),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: size * 0.25,
                            endRadius: size * 0.85
                        )
                    )
                    .frame(width: size * 1.8, height: size * 1.8)
                    .scaleEffect(breatheScale)

                // Main button
                ZStack {
                    // Gradient fill
                    Circle()
                        .fill(buttonGradient)
                        .frame(width: size, height: size)
                        .shadow(
                            color: glowColor.opacity(recordingState == .recording ? 0.4 + Double(audioLevel) * 0.2 : 0.25),
                            radius: recordingState == .recording ? 25 + audioLevel * 10 : 20,
                            x: 0,
                            y: recordingState == .recording ? 6 : 10
                        )
                        .scaleEffect(breatheScale + (recordingState == .recording ? audioLevel * 0.06 : 0))

                    // Inner liquid shimmer during recording
                    if recordingState == .recording {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.white.opacity(0.35),
                                        Color.twilightViolet.opacity(0.3),
                                        Color.clear
                                    ],
                                    center: .init(x: 0.3 + innerGlow * 0.4, y: 0.3),
                                    startRadius: 5,
                                    endRadius: size * 0.45
                                )
                            )
                            .frame(width: size - 6, height: size - 6)
                            .clipShape(Circle())
                            .scaleEffect(breatheScale)
                    }

                    // Progress ring during processing
                    if recordingState == .processing {
                        Circle()
                            .trim(from: 0, to: 0.65)
                            .stroke(
                                AngularGradient(
                                    colors: [.oceanGlass.opacity(0.1), .oceanGlass, .twilightViolet, .oceanGlass.opacity(0.1)],
                                    center: .center
                                ),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round)
                            )
                            .frame(width: size - 14, height: size - 14)
                            .rotationEffect(.degrees(rotation))
                    }

                    // Icon
                    Image(systemName: micIcon)
                        .font(.system(size: 34, weight: .medium))
                        .foregroundColor(.white)
                        .opacity(recordingState == .processing ? 0.5 : 1.0)
                        .scaleEffect(breatheScale)
                        .symbolEffect(.pulse, options: .repeating, isActive: recordingState == .recording)
                }
            }

            // Elapsed time during recording
            if recordingState == .recording {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.paleRose)
                        .frame(width: 6, height: 6)
                        .opacity(elapsedTime.truncatingRemainder(dividingBy: 1.0) < 0.5 ? 1.0 : 0.4)

                    Text(formatElapsed(elapsedTime))
                        .font(EHFonts.timerMono())
                        .foregroundColor(.overcast)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: recordingState == .recording)
        .onAppear {
            startAnimations()
        }
        .onChange(of: recordingState) { _, newState in
            startAnimations()
            if newState == .recording {
                startRecordingTimer()
            } else {
                stopRecordingTimer()
            }
        }
        .onTapGesture {
            let impactFeedback = UIImpactFeedbackGenerator(style: .heavy)
            impactFeedback.impactOccurred()
            onTap()
        }
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Computed

    private var micIcon: String {
        switch recordingState {
        case .idle: return "mic.fill"
        case .recording: return "stop.fill"
        case .processing: return "ellipsis"
        }
    }

    private var glowColor: Color {
        switch recordingState {
        case .idle: return .oceanGlass
        case .recording: return .auroraGlow
        case .processing: return .oceanGlass
        }
    }

    private var buttonGradient: LinearGradient {
        switch recordingState {
        case .idle:
            return EHGradients.micIdle
        case .recording:
            return EHGradients.auroraRecording
        case .processing:
            return EHGradients.micIdle
        }
    }

    private func ringColor(for index: Int) -> Color {
        let colors: [Color] = [.auroraGlow, .oceanGlass, .twilightViolet, .oceanGlassDeep]
        return colors[index % colors.count]
    }

    private var accessibilityText: String {
        switch recordingState {
        case .idle: return "Start recording"
        case .recording: return "Stop recording"
        case .processing: return "Processing your recording"
        }
    }

    // MARK: - Animations

    private func startAnimations() {
        switch recordingState {
        case .idle:
            withAnimation(
                .easeInOut(duration: 2.0)
                .repeatForever(autoreverses: true)
            ) {
                breatheScale = 1.04
            }
            rotation = 0

        case .recording:
            withAnimation(
                .easeInOut(duration: 1.0)
                .repeatForever(autoreverses: true)
            ) {
                breatheScale = 1.06
                innerGlow = 1.0
            }

        case .processing:
            withAnimation(.easeInOut(duration: 0.3)) {
                breatheScale = 1.0
            }
            withAnimation(
                .linear(duration: 1.5)
                .repeatForever(autoreverses: false)
            ) {
                rotation = 360
            }
        }
    }

    // MARK: - Timer

    private func startRecordingTimer() {
        elapsedTime = 0
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            DispatchQueue.main.async {
                elapsedTime += 0.1
            }
        }
    }

    private func stopRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
    }

    private func formatElapsed(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
