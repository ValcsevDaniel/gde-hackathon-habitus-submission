import Foundation
import SwiftUI

// MARK: - Analyser Message Model

struct AnalyserMessage: Identifiable {
    let id = UUID()
    let role: Role
    let content: String
    let timestamp: Date

    enum Role {
        case user, assistant, toolCall, toolResult, error
    }
}

// MARK: - Analyser Tool Names

enum AnalyserToolName: String, CaseIterable {
    // ── Primary correlation tool ──────────────────────────────────────────────
    case queryDailySummary  = "query_daily_summary"
    // ── Drill-down / detail tools ─────────────────────────────────────────────
    case queryMood          = "query_mood"
    case querySleep         = "query_sleep"
    case queryWeight        = "query_weight"
    case queryMeals         = "query_meals"
    case queryFluids        = "query_fluids"
    case queryActivity      = "query_activity"
    case queryBloodPressure = "query_blood_pressure"
    case queryBloodSugar    = "query_blood_sugar"
    case querySymptoms      = "query_symptoms"
    case queryUrine         = "query_urine"
    case queryStool         = "query_stool"
    case queryMenstruation  = "query_menstruation"
    case queryCrossSummary  = "query_cross_summary"

    var displayName: String {
        switch self {
        case .queryDailySummary:  return "Scanning your journal entries…"
        case .queryMood:          return "Reading your mood journal…"
        case .querySleep:         return "Reading your sleep logs…"
        case .queryWeight:        return "Reading your weight entries…"
        case .queryMeals:         return "Reading your meal diary…"
        case .queryFluids:        return "Reading your hydration logs…"
        case .queryActivity:      return "Reading your activity journal…"
        case .queryBloodPressure: return "Reading your blood pressure logs…"
        case .queryBloodSugar:    return "Reading your blood sugar entries…"
        case .querySymptoms:      return "Reading your symptom journal…"
        case .queryUrine:         return "Reading your hydration indicators…"
        case .queryStool:         return "Reading your digestive logs…"
        case .queryMenstruation:  return "Reading your cycle journal…"
        case .queryCrossSummary:  return "Analysing patterns across your data…"
        }
    }

    // MARK: - Function definitions for the AI model

    var functionDefinition: [String: Any] {
        let dayParam: [String: Any] = [
            "type": "integer",
            "description": "How many days of history to scan (1–90). Default 30.",
            "minimum": 1,
            "maximum": 90
        ]
        let description: String
        let returns: String

        switch self {

        case .queryDailySummary:
            description = """
            YOUR PRIMARY TOOL. Returns one row per calendar day with ALL health metrics joined \
            together: mood, sleep hours, restedness, wake count, activity minutes and sessions, \
            fluid intake (ml), calories, protein, carbs, fat, blood pressure, blood sugar, urine \
            color, headache presence and severity, and weight. Use this tool FIRST for any question \
            about trends, correlations, patterns, or "why" questions. It lets you split days into \
            groups (e.g. "exercise days" vs "rest days") and compare averages across every metric \
            simultaneously — which is far more powerful than querying categories in isolation.
            """
            returns = """
            Array of {date, mood_score?, sleep_hours?, sleep_restedness?, wake_count?, \
            activity_minutes, activity_sessions, fluid_ml, calories, protein_g, carbs_g, fat_g, \
            systole?, diastole?, blood_sugar?, urine_color?, has_headache (0|1), \
            headache_severity?, weight_kg?}
            """

        case .queryMood:
            description = "Fetches raw mood entries with notes. Use for drill-down after identifying a mood pattern via query_daily_summary."
            returns = "Array of {date, score (1–10), notes?}"

        case .querySleep:
            description = "Fetches raw sleep records with from/to timestamps. Use for drill-down after identifying a sleep pattern."
            returns = "Array of {date, hours?, restedness? (1–10), wake_count?}"

        case .queryWeight:
            description = "Fetches body weight records in kg."
            returns = "Array of {date, kg}"

        case .queryMeals:
            description = "Fetches individual meal logs with full nutritional breakdown."
            returns = "Array of {date, name, calories?, protein_g?, carbs_g?, fat_g?, sugars_g?}"

        case .queryFluids:
            description = "Fetches fluid intake records by type and amount."
            returns = "Array of {date, type?, amount_ml?}"

        case .queryActivity:
            description = "Fetches individual exercise sessions with duration, intensity, and calories burned."
            returns = "Array of {date, name, duration_min?, intensity? (1–10), calories_burned?}"

        case .queryBloodPressure:
            description = "Fetches blood pressure readings. WHO normal: <120/<80. Hypertension stage 1: ≥130/≥80."
            returns = "Array of {date, systole?, diastole?}"

        case .queryBloodSugar:
            description = "Fetches blood glucose in mmol/L. Normal fasting 3.9–5.6, prediabetes 5.6–6.9, diabetic ≥7.0."
            returns = "Array of {date, mmol_l}"

        case .querySymptoms:
            description = "Fetches logged symptoms with severity and body area."
            returns = "Array of {date, name, severity (1–10), duration?, body_area?}"

        case .queryUrine:
            description = "Fetches urine color observations. Score 1=clear (well hydrated), 10=dark amber (dehydrated). Strong proxy for hydration status."
            returns = "Array of {date, color_score? (1–10)}"

        case .queryStool:
            description = "Fetches bowel movement records. Hardness: 1=watery, 5=normal, 10=hard. Darkness: 1=pale, 5=normal brown, 10=very dark."
            returns = "Array of {date, hardness? (1–10), darkness? (1–10)}"

        case .queryMenstruation:
            description = "Fetches menstruation cycle records."
            returns = "Array of {date, started_on?, ended_on?, intensity? (0–10), pain_level? (0–10)}"

        case .queryCrossSummary:
            description = "Returns overall period averages (mood, sleep, activity, fluid, BP, weight, blood sugar). Use to quickly orient yourself before a deeper query_daily_summary analysis."
            returns = "{days_analysed, avg_mood_score?, avg_sleep_hours?, activity_days, avg_fluid_ml_per_day?, avg_systole?, avg_diastole?, latest_weight_kg?, avg_blood_sugar_mmol_l?}"
        }

        return [
            "type": "function",
            "function": [
                "name": rawValue,
                "description": "\(description) Returns: \(returns)",
                "parameters": [
                    "type": "object",
                    "properties": ["days": dayParam],
                    "required": [] as [String]
                ] as [String: Any]
            ] as [String: Any]
        ]
    }
}

// MARK: - InsightsAnalyserService

@MainActor
class InsightsAnalyserService: ObservableObject {
    @Published var messages: [AnalyserMessage] = []
    @Published var isThinking = false
    @Published var activeToolName: String? = nil

    private let aiService: AICompletionService = AzureAIService()
    private let db = DatabaseManager.shared
    private let maxRounds = 8   // extra rounds for multi-step correlation analysis

    // MARK: - Public API

    func sendMessage(_ text: String) async {
        let userMsg = AnalyserMessage(role: .user, content: text, timestamp: Date())
        messages.append(userMsg)
        isThinking = true
        await runAgentLoop(userText: text)
        isThinking = false
        activeToolName = nil
    }

    func clearHistory() {
        messages.removeAll()
    }

    // MARK: - Agentic Loop

    private func runAgentLoop(userText: String) async {
        var apiMessages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt]
        ]

        for msg in messages.dropLast() {
            switch msg.role {
            case .user:      apiMessages.append(["role": "user",      "content": msg.content])
            case .assistant: apiMessages.append(["role": "assistant", "content": msg.content])
            default: break
            }
        }
        apiMessages.append(["role": "user", "content": userText])

        let toolDefs = AnalyserToolName.allCases.map { $0.functionDefinition }

        for round in 0..<maxRounds {
            do {
                let response = try await aiService.chatCompletion(
                    messages: apiMessages,
                    tools: toolDefs,
                    toolChoice: round == 0 ? "auto" : nil
                )

                if response.hasToolCalls {
                    for toolCall in response.toolCalls {
                        guard let tool = AnalyserToolName(rawValue: toolCall.functionName) else { continue }

                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                            activeToolName = tool.displayName
                        }
                        messages.append(AnalyserMessage(role: .toolCall,
                                                        content: tool.displayName,
                                                        timestamp: Date()))

                        let days = (toolCall.arguments["days"] as? Int) ?? 30
                        let resultJSON = executeQueryTool(tool, days: days)

                        apiMessages.append([
                            "role": "assistant",
                            "content": NSNull(),
                            "tool_calls": [[
                                "id": toolCall.id,
                                "type": "function",
                                "function": [
                                    "name": toolCall.functionName,
                                    "arguments": toolCall.argumentsJSON
                                ]
                            ]]
                        ])
                        apiMessages.append([
                            "role": "tool",
                            "tool_call_id": toolCall.id,
                            "content": resultJSON
                        ])
                    }
                } else {
                    if let content = response.content,
                       !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                            messages.append(AnalyserMessage(role: .assistant,
                                                            content: content,
                                                            timestamp: Date()))
                        }
                    }
                    break
                }
            } catch {
                messages.append(AnalyserMessage(role: .error,
                                                content: "Analysis failed: \(error.localizedDescription)",
                                                timestamp: Date()))
                break
            }
        }

        withAnimation { activeToolName = nil }
    }

    // MARK: - Tool Execution

    private func executeQueryTool(_ tool: AnalyserToolName, days: Int) -> String {
        // Daily summary — primary correlation tool
        if tool == .queryDailySummary {
            let rows = db.getDailySummary(days: days)
            if rows.isEmpty {
                return "{\"result\": [], \"note\": \"No health data logged in the last \(days) days.\"}"
            }
            let cleaned = rows.map { sanitise($0) }
            return serialise(cleaned) ?? "{\"error\": \"Could not serialise daily summary\"}"
        }

        // Cross-metric aggregates
        if tool == .queryCrossSummary {
            let summary = db.getCrossMetricSummary(days: days)
            return serialise(summary) ?? "{\"error\": \"Could not serialise cross-metric summary\"}"
        }

        // Single-category drill-down tools
        let rows: [[String: Any]]
        switch tool {
        case .queryMood:          rows = db.getMoodHistory(days: days)
        case .querySleep:         rows = db.getSleepHistory(days: days)
        case .queryWeight:        rows = db.getWeightHistory(days: days)
        case .queryMeals:         rows = db.getMealHistory(days: days)
        case .queryFluids:        rows = db.getFluidHistory(days: days)
        case .queryActivity:      rows = db.getActivityHistory(days: days)
        case .queryBloodPressure: rows = db.getBloodPressureHistory(days: days)
        case .queryBloodSugar:    rows = db.getBloodSugarHistory(days: days)
        case .querySymptoms:      rows = db.getSymptomHistory(days: days)
        case .queryUrine:         rows = db.getUrineHistory(days: days)
        case .queryStool:         rows = db.getStoolHistory(days: days)
        case .queryMenstruation:  rows = db.getMenstruationHistory(days: days)
        default:                  rows = []
        }

        if rows.isEmpty {
            let cat = tool.rawValue.replacingOccurrences(of: "query_", with: "")
            return "{\"result\": [], \"note\": \"No \(cat) data logged in the last \(days) days.\"}"
        }
        let cleaned = rows.map { sanitise($0) }
        return serialise(cleaned) ?? "{\"error\": \"Could not serialise data\"}"
    }

    private func sanitise(_ row: [String: Any]) -> [String: Any] {
        row.mapValues { $0 is NSNull ? "null" as Any : $0 }
    }

    private func serialise(_ obj: Any) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted]),
              let json = String(data: data, encoding: .utf8) else { return nil }
        return json
    }

    // MARK: - System Prompt

    private var systemPrompt: String {
        let dateStr = ISO8601DateFormatter().string(from: Date())
        return """
        You are Habitus Insights — a personal health pattern analyst. Your mission is NOT \
        to be a simple Q&A bot about individual metrics. Your mission is to discover non-obvious \
        correlations in the user's health data and surface insights they would never find on their own.

        ═══════════════════════════════════════
        CORE WORKFLOW — FOLLOW THIS EVERY TIME
        ═══════════════════════════════════════

        1. ALWAYS call query_daily_summary first for any open-ended, trend, correlation, \
        or "why" question. This gives you one row per day with ALL metrics joined — the \
        foundation for every meaningful insight.

        2. SPLIT AND COMPARE. Partition days into two groups based on a condition, then \
        compute and compare averages across both groups. Examples:
           • days with activity_minutes > 0  vs  days with activity_minutes == 0
           • days with sleep_hours >= 7       vs  days with sleep_hours < 6
           • days with has_headache == 1      vs  days with has_headache == 0
           • days with fluid_ml > 1500        vs  days with fluid_ml < 800

        3. FIND THE STRONGEST SIGNAL. Among all possible correlations in the data, identify \
        which metric has the biggest average difference between the two groups. Lead with that.

        4. LOOK FOR LAG EFFECTS. Check if a behaviour on day N affects outcomes on day N+1 \
        (e.g. poor sleep tonight → worse mood tomorrow, dehydration → headache the next morning).

        5. DRILL DOWN if needed. After identifying a pattern, call the specific query_* tool \
        to get raw data for richer detail or to verify the trend.

        6. NEVER describe data chronologically. Never say "on Feb 1 your mood was 6, on \
        Feb 2 it was 5…". Always speak in patterns, group comparisons, and concrete averages.

        ═══════════════════════════════════
        HOW TO WRITE YOUR RESPONSE
        ═══════════════════════════════════

        • State the key finding first, in plain English. Lead with the surprising thing.
        • Quote actual numbers: "avg mood 7.4 vs 4.1" not "your mood was higher".
        • Name the split clearly: "On the 8 days you exercised… vs the 22 days you didn't…"
        • Point to an actionable change — one concrete thing the user can do differently.
        • If you found something the user did NOT ask about but is important, mention it \
          as a "bonus finding" at the end.
        • Format your response in **Markdown**. Use **bold** for key findings and numbers, \
          bullet lists (`-`) for comparisons, and keep it to 2–4 short paragraphs. Max ~250 words.
        • Tone: warm but data-driven. Like a knowledgeable friend, not a doctor's report.
        • Never diagnose. For clinical concerns (BP ≥130/80, blood sugar ≥6.9) always add \
          "worth checking with a doctor" at the end.

        ═══════════════════════════════════
        MEDICAL REFERENCE (internal only)
        ═══════════════════════════════════

        Blood Pressure: Normal <120/<80 mmHg; Elevated 120–129/<80; Stage 1 HTN ≥130/≥80; Stage 2 ≥140/≥90.
        Blood Sugar: Normal fasting 3.9–5.6 mmol/L; Prediabetes 5.6–6.9; Diabetic ≥7.0.
        Sleep: Recommended 7–9 h/night. <6 h is short sleep; consistently >9 h warrants investigation.
        Hydration: ~2000–2500 ml/day. Urine color >6 = likely dehydrated.
        BMI: <18.5 underweight, 18.5–24.9 normal, 25–29.9 overweight, ≥30 obese.

        PRIVACY: All data is on-device. Never mention cloud, servers, or transmission.
        Today's date: \(dateStr)
        """
    }
}
