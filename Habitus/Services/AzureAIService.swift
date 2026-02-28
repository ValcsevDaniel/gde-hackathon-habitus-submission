import Foundation

// MARK: - AI Completion Protocol

/// Protocol for AI completion services with function calling.
/// Prototype: AzureAIService calls Azure OpenAI directly.
/// Production: Replace with BackendProxyAIService.
protocol AICompletionService {
    func chatCompletion(
        messages: [[String: Any]],
        tools: [[String: Any]],
        toolChoice: String?
    ) async throws -> AICompletionResponse
}

// MARK: - AI Completion Response

struct AICompletionResponse {
    let content: String?
    let toolCalls: [AIToolCall]
    let finishReason: String

    var hasToolCalls: Bool { !toolCalls.isEmpty }
}

struct AIToolCall: Identifiable {
    let id: String
    let functionName: String
    let arguments: [String: Any]

    var argumentsJSON: String {
        guard let data = try? JSONSerialization.data(withJSONObject: arguments),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }
}

// MARK: - Azure OpenAI Service (Prototype Direct Call)

class AzureAIService: AICompletionService {
    func chatCompletion(
        messages: [[String: Any]],
        tools: [[String: Any]],
        toolChoice: String? = nil
    ) async throws -> AICompletionResponse {
        guard AzureConfig.isOpenAIConfigured else {
            print("⚠️ Azure OpenAI not configured, using mock response")
            return try await mockCompletion(messages: messages, tools: tools)
        }

        let endpoint = "\(AzureConfig.openAIEndpoint)/openai/deployments/\(AzureConfig.openAIDeployment)/chat/completions?api-version=\(AzureConfig.openAIAPIVersion)"

        guard let url = URL(string: endpoint) else {
            throw AIServiceError.invalidEndpoint
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AzureConfig.openAIKey, forHTTPHeaderField: "api-key")
        request.timeoutInterval = 60

        var body: [String: Any] = [
            "messages": messages,
            "tools": tools,
            "temperature": 0.3,
            "max_tokens": 2000
        ]

        if let toolChoice = toolChoice {
            body["tool_choice"] = toolChoice
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIServiceError.apiError(statusCode: httpResponse.statusCode, message: errorBody)
        }

        return try parseResponse(data: data)
    }

    private func parseResponse(data: Data) throws -> AICompletionResponse {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let choice = choices.first,
              let message = choice["message"] as? [String: Any] else {
            throw AIServiceError.parseError
        }

        let content = message["content"] as? String
        let finishReason = choice["finish_reason"] as? String ?? "stop"

        var toolCalls: [AIToolCall] = []
        if let rawToolCalls = message["tool_calls"] as? [[String: Any]] {
            for tc in rawToolCalls {
                guard let tcId = tc["id"] as? String,
                      let function = tc["function"] as? [String: Any],
                      let name = function["name"] as? String,
                      let argsString = function["arguments"] as? String,
                      let argsData = argsString.data(using: .utf8),
                      let args = try? JSONSerialization.jsonObject(with: argsData) as? [String: Any] else {
                    continue
                }
                toolCalls.append(AIToolCall(id: tcId, functionName: name, arguments: args))
            }
        }

        return AICompletionResponse(
            content: content,
            toolCalls: toolCalls,
            finishReason: finishReason
        )
    }

    // MARK: - Mock Completion (Demo Mode)

    private func mockCompletion(messages: [[String: Any]], tools: [[String: Any]]) async throws -> AICompletionResponse {
        // Simulate network delay
        try await Task.sleep(nanoseconds: 800_000_000)

        // Find the user's last message to decide what to mock
        let lastUserMessage = messages.last(where: { ($0["role"] as? String) == "user" })?["content"] as? String ?? ""
        let lowered = lastUserMessage.lowercased()

        // Check if this is a follow-up after tool calls (model should respond with summary)
        let hasToolResults = messages.contains { ($0["role"] as? String) == "tool" }
        if hasToolResults {
            return AICompletionResponse(
                content: "I've recorded your diary entry. Here's what I logged based on what you told me.",
                toolCalls: [],
                finishReason: "stop"
            )
        }

        // Generate mock tool calls based on content
        var mockToolCalls: [AIToolCall] = []

        if lowered.contains("breakfast") || lowered.contains("lunch") || lowered.contains("dinner") ||
           lowered.contains("ate") || lowered.contains("calories") || lowered.contains("meal") ||
           lowered.contains("eggs") || lowered.contains("salad") || lowered.contains("food") {
            mockToolCalls.append(AIToolCall(
                id: "call_meal_\(UUID().uuidString.prefix(8))",
                functionName: "log_meal",
                arguments: [
                    "description": extractMealDescription(from: lastUserMessage),
                    "calories": extractNumber(from: lowered, near: "calor") ?? 400,
                    "meal_type": detectMealType(from: lowered)
                ]
            ))
        }

        if lowered.contains("mood") || lowered.contains("feeling") || lowered.contains("feel") ||
           lowered.contains("happy") || lowered.contains("sad") || lowered.contains("anxious") ||
           lowered.contains("great") || lowered.contains("tired") {
            mockToolCalls.append(AIToolCall(
                id: "call_mood_\(UUID().uuidString.prefix(8))",
                functionName: "log_mood",
                arguments: [
                    "score": detectMoodScore(from: lowered),
                    "description": "Extracted from diary entry"
                ]
            ))
        }

        if lowered.contains("slept") || lowered.contains("sleep") || lowered.contains("hours") && lowered.contains("night") {
            mockToolCalls.append(AIToolCall(
                id: "call_sleep_\(UUID().uuidString.prefix(8))",
                functionName: "log_sleep",
                arguments: [
                    "hours": extractNumber(from: lowered, near: "hour") ?? 7.0,
                    "quality": detectSleepQuality(from: lowered)
                ]
            ))
        }

        if lowered.contains("headache") || lowered.contains("pain") || lowered.contains("sore") ||
           lowered.contains("nauseous") || lowered.contains("ache") || lowered.contains("symptom") {
            mockToolCalls.append(AIToolCall(
                id: "call_symptom_\(UUID().uuidString.prefix(8))",
                functionName: "log_symptom",
                arguments: [
                    "name": detectSymptomName(from: lowered),
                    "severity": extractNumber(from: lowered, near: "out of") ?? 5
                ]
            ))
        }

        if lowered.contains("run") || lowered.contains("walk") || lowered.contains("exercise") ||
           lowered.contains("gym") || lowered.contains("workout") {
            mockToolCalls.append(AIToolCall(
                id: "call_event_\(UUID().uuidString.prefix(8))",
                functionName: "log_event",
                arguments: [
                    "type": "exercise",
                    "title": "Physical Activity",
                    "description": "Extracted from diary entry"
                ]
            ))
        }

        if lowered.contains("heart rate") || lowered.contains("blood pressure") || lowered.contains("temperature") || lowered.contains("weight") {
            mockToolCalls.append(AIToolCall(
                id: "call_vital_\(UUID().uuidString.prefix(8))",
                functionName: "log_vital",
                arguments: [
                    "type": "heart_rate",
                    "value": extractNumber(from: lowered, near: "rate") ?? 72,
                    "unit": "bpm"
                ]
            ))
        }

        // If nothing matched, log a general event
        if mockToolCalls.isEmpty {
            mockToolCalls.append(AIToolCall(
                id: "call_event_\(UUID().uuidString.prefix(8))",
                functionName: "log_event",
                arguments: [
                    "type": "other",
                    "title": "Diary Entry",
                    "description": String(lastUserMessage.prefix(200))
                ]
            ))
        }

        return AICompletionResponse(
            content: nil,
            toolCalls: mockToolCalls,
            finishReason: "tool_calls"
        )
    }

    // MARK: - Mock Helpers

    private func extractMealDescription(from text: String) -> String {
        // Simple extraction: take first 100 chars related to food
        return String(text.prefix(100))
    }

    private func detectMealType(from text: String) -> String {
        if text.contains("breakfast") { return "breakfast" }
        if text.contains("lunch") { return "lunch" }
        if text.contains("dinner") { return "dinner" }
        if text.contains("snack") { return "snack" }
        return "other"
    }

    private func detectMoodScore(from text: String) -> Int {
        if text.contains("great") || text.contains("excellent") || text.contains("amazing") { return 9 }
        if text.contains("good") || text.contains("happy") { return 8 }
        if text.contains("okay") || text.contains("fine") { return 6 }
        if text.contains("tired") || text.contains("meh") { return 4 }
        if text.contains("bad") || text.contains("sad") || text.contains("anxious") { return 3 }
        // Try extracting a number
        if let num = extractNumber(from: text, near: "mood") ?? extractNumber(from: text, near: "out of") {
            return min(10, max(1, Int(num)))
        }
        return 5
    }

    private func detectSleepQuality(from text: String) -> Int {
        if text.contains("great") || text.contains("well") { return 8 }
        if text.contains("okay") || text.contains("fine") { return 6 }
        if text.contains("bad") || text.contains("poorly") || text.contains("didn't sleep") { return 3 }
        return 6
    }

    private func detectSymptomName(from text: String) -> String {
        if text.contains("headache") { return "Headache" }
        if text.contains("back pain") { return "Back Pain" }
        if text.contains("knee") { return "Knee Pain" }
        if text.contains("stomach") { return "Stomach Ache" }
        if text.contains("nauseous") || text.contains("nausea") { return "Nausea" }
        if text.contains("sore") { return "Soreness" }
        return "General Pain"
    }

    private func extractNumber(from text: String, near keyword: String) -> Double? {
        // Find keyword and look for nearby numbers
        guard let range = text.range(of: keyword) else {
            // Just try to find any number pattern like "7 out of 10" or "400 calories"
            let pattern = #"(\d+\.?\d*)"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let numRange = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return Double(text[numRange])
        }

        // Look for numbers within 30 chars of the keyword
        let startIdx = text.index(range.lowerBound, offsetBy: -30, limitedBy: text.startIndex) ?? text.startIndex
        let endIdx = text.index(range.upperBound, offsetBy: 30, limitedBy: text.endIndex) ?? text.endIndex
        let neighborhood = String(text[startIdx..<endIdx])

        let pattern = #"(\d+\.?\d*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: neighborhood, range: NSRange(neighborhood.startIndex..., in: neighborhood)),
              let numRange = Range(match.range(at: 1), in: neighborhood) else {
            return nil
        }
        return Double(neighborhood[numRange])
    }
}

// MARK: - Errors

enum AIServiceError: Error, LocalizedError {
    case invalidEndpoint
    case invalidResponse
    case apiError(statusCode: Int, message: String)
    case parseError

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint: return "Invalid Azure OpenAI endpoint"
        case .invalidResponse: return "Invalid response from Azure"
        case .apiError(let code, let msg): return "API error \(code): \(msg)"
        case .parseError: return "Failed to parse API response"
        }
    }
}
