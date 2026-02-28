import Foundation
import AVFoundation

// MARK: - Speech Transcription Protocol

/// Protocol for speech-to-text services.
/// Prototype: AzureSpeechService calls Azure directly.
/// Production: Replace with BackendProxySpeechService.
protocol SpeechTranscriber {
    func transcribe(audioData: Data) async throws -> String
}

// MARK: - Azure Whisper Speech-to-Text

class AzureSpeechService: SpeechTranscriber {
    func transcribe(audioData: Data) async throws -> String {
        guard AzureConfig.isSpeechConfigured else {
            print("⚠️ Whisper not configured, using mock transcript")
            return MockTranscripts.random()
        }

        guard let url = URL(string: AzureConfig.whisperEndpoint) else {
            throw SpeechError.apiError(statusCode: 0)
        }

        // Whisper uses multipart/form-data
        let boundary = "Habitus-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(AzureConfig.whisperKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        var body = Data()
        // -- file field
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n".data(using: .utf8)!)
        // -- response_format field
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"response_format\"\r\n\r\n".data(using: .utf8)!)
        body.append("json\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpeechError.apiError(statusCode: 0)
        }
        guard httpResponse.statusCode == 200 else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown"
            print("⚠️ Whisper API error \(httpResponse.statusCode): \(errorBody)")
            throw SpeechError.apiError(statusCode: httpResponse.statusCode)
        }

        // Whisper returns { "text": "..." }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = json["text"] as? String {
            return text
        }
        throw SpeechError.parseError
    }
}

// MARK: - Audio Recorder

class AudioRecorder: ObservableObject {
    @Published var isRecording = false
    @Published var audioData: Data?
    @Published var audioLevel: CGFloat = 0.0

    private var audioEngine: AVAudioEngine?
    private var audioBuffer = Data()
    private var smoothedLevel: CGFloat = 0.0
    private var nativeSampleRate: Double = 44100

    func startRecording() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        audioEngine = AVAudioEngine()
        guard let audioEngine = audioEngine else { return }

        let inputNode = audioEngine.inputNode
        // Use the hardware's native format to avoid format mismatch crash
        let nativeFormat = inputNode.outputFormat(forBus: 0)
        nativeSampleRate = nativeFormat.sampleRate

        audioBuffer = Data()

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: nativeFormat) { [weak self] buffer, _ in
            guard let self = self else { return }
            guard let channelData = buffer.floatChannelData else { return }

            let frameLength = Int(buffer.frameLength)

            // Compute RMS audio level from Float32 samples
            var sumOfSquares: Float = 0
            let samples = channelData[0]
            for i in 0..<frameLength {
                let sample = samples[i]
                sumOfSquares += sample * sample
            }
            let rms = sqrt(sumOfSquares / max(Float(frameLength), 1.0))
            let normalizedLevel = min(CGFloat(rms * 3.0), 1.0)

            // Convert Float32 to Int16 PCM and accumulate
            var int16Data = Data(capacity: frameLength * 2)
            for i in 0..<frameLength {
                let clamped = max(-1.0, min(1.0, samples[i]))
                var int16Sample = Int16(clamped * Float(Int16.max))
                int16Data.append(Data(bytes: &int16Sample, count: 2))
            }

            DispatchQueue.main.async {
                self.audioBuffer.append(int16Data)
                self.smoothedLevel = self.smoothedLevel * 0.3 + normalizedLevel * 0.7
                self.audioLevel = self.smoothedLevel
            }
        }

        audioEngine.prepare()
        try audioEngine.start()

        DispatchQueue.main.async {
            self.isRecording = true
            self.audioLevel = 0.0
        }
    }

    func stopRecording() -> Data {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil

        DispatchQueue.main.async {
            self.isRecording = false
            self.audioLevel = 0.0
            self.smoothedLevel = 0.0
        }

        // Wrap PCM data in a WAV container (data is Int16 at native sample rate)
        let wavData = createWAVData(from: audioBuffer, sampleRate: Int(nativeSampleRate), channels: 1, bitsPerSample: 16)
        audioData = wavData
        return wavData
    }

    private func createWAVData(from pcmData: Data, sampleRate: Int, channels: Int, bitsPerSample: Int) -> Data {
        var header = Data()
        let dataSize = UInt32(pcmData.count)
        let fileSize = dataSize + 36

        // RIFF header
        header.append(contentsOf: "RIFF".utf8)
        header.append(contentsOf: withUnsafeBytes(of: fileSize.littleEndian) { Array($0) })
        header.append(contentsOf: "WAVE".utf8)

        // fmt chunk
        header.append(contentsOf: "fmt ".utf8)
        header.append(contentsOf: withUnsafeBytes(of: UInt32(16).littleEndian) { Array($0) }) // chunk size
        header.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) })  // PCM format
        header.append(contentsOf: withUnsafeBytes(of: UInt16(channels).littleEndian) { Array($0) })
        header.append(contentsOf: withUnsafeBytes(of: UInt32(sampleRate).littleEndian) { Array($0) })
        let byteRate = UInt32(sampleRate * channels * bitsPerSample / 8)
        header.append(contentsOf: withUnsafeBytes(of: byteRate.littleEndian) { Array($0) })
        let blockAlign = UInt16(channels * bitsPerSample / 8)
        header.append(contentsOf: withUnsafeBytes(of: blockAlign.littleEndian) { Array($0) })
        header.append(contentsOf: withUnsafeBytes(of: UInt16(bitsPerSample).littleEndian) { Array($0) })

        // data chunk
        header.append(contentsOf: "data".utf8)
        header.append(contentsOf: withUnsafeBytes(of: dataSize.littleEndian) { Array($0) })
        header.append(pcmData)

        return header
    }
}

// MARK: - Errors

enum SpeechError: Error, LocalizedError {
    case apiError(statusCode: Int)
    case noAudioData
    case parseError

    var errorDescription: String? {
        switch self {
        case .apiError(let code): return "Speech API error (status \(code))"
        case .noAudioData: return "No audio data to transcribe"
        case .parseError: return "Failed to parse Whisper response"
        }
    }
}

// MARK: - Mock Transcripts

struct MockTranscripts {
    static func random() -> String {
        samples.randomElement()!
    }

    static let samples = [
        "I've had a throbbing headache since lunch, about a 7 out of 10. I feel a little nauseous too but no vision problems or anything like that.",
        "Had breakfast at around 8 AM, scrambled eggs and toast with butter. I'd estimate about 400 calories. Feeling pretty good today, I'd say my mood is about an 8 out of 10. Slept about 7 hours last night.",
        "I went for a 30 minute run this morning, felt great. My heart rate got up to about 165. After that I had a protein shake, maybe 200 calories. My knee is feeling a bit sore though, maybe a 3 out of 10.",
        "Didn't sleep well last night, maybe 5 hours. Feeling tired and a bit anxious today. Mood is around a 4. Had just coffee for breakfast. I have a slight tension in my shoulders.",
        "Had a great day overall. Lunch was a big salad with grilled chicken, about 550 calories. Went for a walk in the park for about 45 minutes. Mood is definitely a 9 today. No symptoms to report.",
    ]
}
