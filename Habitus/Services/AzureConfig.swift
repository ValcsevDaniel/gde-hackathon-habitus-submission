import Foundation

// MARK: - Azure Configuration
// NOTE: Keys are hardcoded here for the GDE Hackathon prototype only.
// In production, these would come from a backend proxy — never ship keys in a client app.
struct AzureConfig {

    private static let secretsDict: [String: Any] = {
        guard let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path) as? [String: Any] else {
            print("⚠️ WARNING: Missing Secrets.plist in main bundle.")
            return [:]
        }
        return dict
    }()

    private static func secret(named key: String) -> String {
        guard let value = secretsDict[key] as? String else {
            print("⚠️ WARNING: Missing key '\(key)' in Secrets.plist")
            return ""
        }
        return value
    }

    // MARK: - Whisper (Speech-to-Text) — Sweden Central resource
    static var whisperKey: String       { secret(named: "whisperKey") }
    static var whisperEndpoint: String  { secret(named: "whisperEndpoint") }

    // MARK: - GPT-4o — East US resource
    static var openAIKey: String        { secret(named: "openAIKey") }
    static var openAIEndpoint: String   { secret(named: "openAIEndpoint") }
    static let openAIDeployment = "gpt-4o"
    static let openAIAPIVersion = "2024-12-01-preview"

    // MARK: - Text Analytics for Health (not yet provisioned — kept for later)
    static var textAnalyticsKey: String      { secret(named: "textAnalyticsKey") }
    static var textAnalyticsEndpoint: String { secret(named: "textAnalyticsEndpoint") }

    // MARK: - Configuration Checks

    static var isSpeechConfigured: Bool      { !whisperKey.isEmpty }
    static var isOpenAIConfigured: Bool      { !openAIKey.isEmpty && !openAIEndpoint.isEmpty }
    static var isTextAnalyticsConfigured: Bool { !textAnalyticsKey.isEmpty && !textAnalyticsEndpoint.isEmpty }

    static var isFullyConfigured: Bool {
        isSpeechConfigured && isOpenAIConfigured
    }
}
