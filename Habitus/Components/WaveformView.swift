import SwiftUI

// MARK: - Audio Waveform View
/// Premium multi-layered sinusoidal waveform driven by real microphone audio levels.
/// Uses Canvas + TimelineView for smooth 60fps rendering.

struct AudioWaveformView: View {
    let audioLevel: CGFloat
    let isActive: Bool

    @State private var displayLevel: CGFloat = 0.0

    private let waveCount = 3
    private let height: CGFloat = 80

    var body: some View {
        waveCanvas
            .onChange(of: audioLevel) { _, newValue in
                withAnimation(.interpolatingSpring(stiffness: 80, damping: 12)) {
                    displayLevel = isActive ? newValue : 0
                }
            }
            .onChange(of: isActive) { _, active in
                if !active {
                    withAnimation(.easeOut(duration: 0.6)) {
                        displayLevel = 0
                    }
                }
            }
            .onAppear {
                displayLevel = isActive ? audioLevel : 0
            }
    }

    private var waveCanvas: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, size in
                drawWaves(context: context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
            }
            .frame(height: height)
        }
    }

    private func drawWaves(context: GraphicsContext, size: CGSize, time: TimeInterval) {
        let midY = size.height / 2

        for i in 0..<waveCount {
            let waveIndex = CGFloat(i)
            let path = buildWavePath(
                waveIndex: waveIndex,
                size: size,
                midY: midY,
                time: time
            )

            let colors = waveColors(for: i)
            let gradient = Gradient(colors: colors)
            let shading = GraphicsContext.Shading.linearGradient(
                gradient,
                startPoint: CGPoint(x: 0, y: midY - height * 0.4),
                endPoint: CGPoint(x: size.width, y: midY + height * 0.4)
            )

            let baseOpacity = 0.6 - Double(waveIndex) * 0.15
            var layerContext = context
            layerContext.opacity = baseOpacity + Double(displayLevel) * 0.3
            layerContext.stroke(
                path,
                with: shading,
                style: StrokeStyle(lineWidth: 2.5 - waveIndex * 0.5, lineCap: .round)
            )
        }

        // Center highlight dot
        if displayLevel > 0.05 {
            drawCenterDot(context: context, size: size, midY: midY)
        }
    }

    private func buildWavePath(waveIndex: CGFloat, size: CGSize, midY: CGFloat, time: TimeInterval) -> Path {
        let frequency = 1.2 + waveIndex * 0.5
        let phaseShift = waveIndex * 0.8
        let amplitude = displayLevel * (0.9 - waveIndex * 0.15) * (height * 0.4)

        var path = Path()
        for x in stride(from: 0.0, through: size.width, by: 1.5) {
            let normalizedX = x / size.width
            let envelope = sin(normalizedX * .pi)
            let yOffset = sin(
                normalizedX * frequency * .pi * 2
                + time * (2.0 + Double(waveIndex) * 0.4)
                + Double(phaseShift)
            ) * Double(amplitude * envelope)

            let y = midY + CGFloat(yOffset)

            if x == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }

    private func waveColors(for index: Int) -> [Color] {
        switch index {
        case 0: return [.oceanGlass, .oceanGlassDeep]
        case 1: return [.twilightViolet.opacity(0.7), .oceanGlass.opacity(0.5)]
        default: return [.auroraGlow.opacity(0.5), .twilightViolet.opacity(0.3)]
        }
    }

    private func drawCenterDot(context: GraphicsContext, size: CGSize, midY: CGFloat) {
        let dotSize = 4 + displayLevel * 6
        let dotRect = CGRect(
            x: size.width / 2 - dotSize / 2,
            y: midY - dotSize / 2,
            width: dotSize,
            height: dotSize
        )
        context.fill(
            Path(ellipseIn: dotRect),
            with: .color(.oceanGlass.opacity(0.6))
        )
    }
}

// MARK: - Compact Waveform (for input bar)
/// Smaller waveform variant for inline use.

struct CompactWaveformView: View {
    let audioLevel: CGFloat
    let barCount: Int = 24

    @State private var levels: [CGFloat] = []

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<barCount, id: \.self) { index in
                waveBar(for: index)
            }
        }
        .frame(height: 28)
        .onAppear {
            levels = (0..<barCount).map { _ in CGFloat.random(in: 0.1...0.3) }
        }
        .onChange(of: audioLevel) { _, newValue in
            withAnimation(.easeInOut(duration: 0.1)) {
                var newLevels: [CGFloat] = []
                for i in 0..<barCount {
                    let phase = CGFloat(i) / CGFloat(barCount) * .pi * 2
                    let wave = sin(phase + newValue * 3) * 0.3 + 0.3
                    let randomJitter = CGFloat.random(in: -0.05...0.05)
                    newLevels.append(max(0.08, min(1.0, newValue * wave + randomJitter)))
                }
                levels = newLevels
            }
        }
    }

    private func waveBar(for index: Int) -> some View {
        RoundedRectangle(cornerRadius: 1.5)
            .fill(
                LinearGradient(
                    colors: [Color.oceanGlass, Color.twilightViolet.opacity(0.6)],
                    startPoint: .bottom,
                    endPoint: .top
                )
            )
            .frame(width: 2.5, height: barHeight(for: index))
    }

    private func barHeight(for index: Int) -> CGFloat {
        guard index < levels.count else { return 3 }
        return max(3, levels[index] * 28)
    }
}
