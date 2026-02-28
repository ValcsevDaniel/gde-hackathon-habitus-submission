import Foundation

// MARK: - Health Entity Extraction Protocol

/// Protocol for medical entity extraction.
/// Prototype: AzureHealthTextAnalytics calls Azure directly.
/// Production: Replace with BackendProxyHealthAnalytics.
protocol HealthEntityExtractor {
    func extractEntities(from text: String) async throws -> [ExtractedHealthEntity]
}

// MARK: - Extracted Entity

struct ExtractedHealthEntity: Identifiable {
    let id = UUID()
    let text: String
    let category: String      // e.g., "Symptom", "Medication", "Diagnosis", "BodyStructure"
    let confidence: Double
    let linkedCode: String?   // UMLS/SNOMED code if available
    let subcategory: String?  // e.g., "SignOrSymptom"

    var chipCategory: ToolChip.ChipCategory {
        switch category.lowercased() {
        case "symptomorsign", "symptom": return .symptom
        case "medicationname", "medication": return .vital
        case "dosage": return .severity
        case "time", "frequency": return .duration
        case "bodystructure": return .trigger
        default: return .symptom
        }
    }
}

// MARK: - Azure Text Analytics for Health

class AzureHealthTextAnalytics: HealthEntityExtractor {
    func extractEntities(from text: String) async throws -> [ExtractedHealthEntity] {
        guard AzureConfig.isTextAnalyticsConfigured else {
            print("⚠️ Azure Text Analytics not configured, using mock entities")
            return mockExtract(from: text)
        }

        let endpoint = "\(AzureConfig.textAnalyticsEndpoint)/language/analyze-text/jobs?api-version=2023-04-01"
        guard let url = URL(string: endpoint) else {
            throw HealthAnalyticsError.invalidEndpoint
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AzureConfig.textAnalyticsKey, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")

        let body: [String: Any] = [
            "analysisInput": [
                "documents": [
                    ["id": "1", "language": "en", "text": text]
                ]
            ],
            "tasks": [
                [
                    "kind": "Healthcare",
                    "parameters": [
                        "modelVersion": "latest"
                    ]
                ]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw HealthAnalyticsError.invalidResponse
        }

        // For async jobs, we get a 202 with an operation-location header
        if httpResponse.statusCode == 202 {
            guard let operationURL = httpResponse.value(forHTTPHeaderField: "operation-location") else {
                throw HealthAnalyticsError.noOperationLocation
            }
            return try await pollForResults(operationURL: operationURL)
        }

        // For synchronous responses
        guard httpResponse.statusCode == 200 else {
            throw HealthAnalyticsError.apiError(statusCode: httpResponse.statusCode)
        }

        return try parseEntities(from: data)
    }

    private func pollForResults(operationURL: String, maxAttempts: Int = 10) async throws -> [ExtractedHealthEntity] {
        guard let url = URL(string: operationURL) else { throw HealthAnalyticsError.invalidEndpoint }

        var request = URLRequest(url: url)
        request.setValue(AzureConfig.textAnalyticsKey, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")

        for attempt in 0..<maxAttempts {
            try await Task.sleep(nanoseconds: UInt64(1_000_000_000 * (attempt + 1)))

            let (data, _) = try await URLSession.shared.data(for: request)

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let status = json["status"] as? String else {
                continue
            }

            if status == "succeeded" {
                return try parseEntities(from: data)
            } else if status == "failed" {
                throw HealthAnalyticsError.jobFailed
            }
        }

        throw HealthAnalyticsError.timeout
    }

    private func parseEntities(from data: Data) throws -> [ExtractedHealthEntity] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HealthAnalyticsError.parseError
        }

        var entities: [ExtractedHealthEntity] = []

        // Navigate the response structure
        if let tasks = json["tasks"] as? [String: Any],
           let items = tasks["items"] as? [[String: Any]] {
            for item in items {
                if let results = item["results"] as? [String: Any],
                   let documents = results["documents"] as? [[String: Any]] {
                    for doc in documents {
                        if let docEntities = doc["entities"] as? [[String: Any]] {
                            for entity in docEntities {
                                let text = entity["text"] as? String ?? ""
                                let category = entity["category"] as? String ?? "Unknown"
                                let confidence = entity["confidenceScore"] as? Double ?? 0.0
                                let subcategory = entity["subcategory"] as? String

                                // Extract UMLS links if available
                                var linkedCode: String?
                                if let links = entity["links"] as? [[String: Any]],
                                   let firstLink = links.first {
                                    linkedCode = firstLink["id"] as? String
                                }

                                entities.append(ExtractedHealthEntity(
                                    text: text,
                                    category: category,
                                    confidence: confidence,
                                    linkedCode: linkedCode,
                                    subcategory: subcategory
                                ))
                            }
                        }
                    }
                }
            }
        }

        return entities
    }

    // MARK: - Mock Extraction

    private func mockExtract(from text: String) -> [ExtractedHealthEntity] {
        var entities: [ExtractedHealthEntity] = []
        let lowered = text.lowercased()

        let symptomKeywords = [
            ("headache", "SymptomOrSign"), ("nausea", "SymptomOrSign"), ("nauseous", "SymptomOrSign"),
            ("pain", "SymptomOrSign"), ("sore", "SymptomOrSign"), ("fatigue", "SymptomOrSign"),
            ("tired", "SymptomOrSign"), ("anxious", "SymptomOrSign"), ("dizziness", "SymptomOrSign"),
        ]

        let bodyParts = [
            ("head", "BodyStructure"), ("back", "BodyStructure"), ("knee", "BodyStructure"),
            ("stomach", "BodyStructure"), ("shoulders", "BodyStructure"), ("chest", "BodyStructure"),
        ]

        let measurements = [
            ("heart rate", "Measurement"), ("blood pressure", "Measurement"),
            ("temperature", "Measurement"), ("weight", "Measurement"),
        ]

        for (keyword, category) in symptomKeywords + bodyParts + measurements {
            if lowered.contains(keyword) {
                entities.append(ExtractedHealthEntity(
                    text: keyword.capitalized,
                    category: category,
                    confidence: Double.random(in: 0.85...0.99),
                    linkedCode: "C\(Int.random(in: 100000...999999))",
                    subcategory: nil
                ))
            }
        }

        return entities
    }
}

// MARK: - Errors

enum HealthAnalyticsError: Error, LocalizedError {
    case invalidEndpoint
    case invalidResponse
    case apiError(statusCode: Int)
    case noOperationLocation
    case jobFailed
    case timeout
    case parseError

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint: return "Invalid Text Analytics endpoint"
        case .invalidResponse: return "Invalid response"
        case .apiError(let code): return "API error (status \(code))"
        case .noOperationLocation: return "No operation location in response"
        case .jobFailed: return "Analysis job failed"
        case .timeout: return "Analysis timed out"
        case .parseError: return "Failed to parse entities"
        }
    }
}
