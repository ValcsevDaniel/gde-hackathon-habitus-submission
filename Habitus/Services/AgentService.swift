import Foundation
import SwiftUI

// MARK: - Agent Service

/// The core agentic loop — accepts unstructured input, runs an AI agent with
/// tool-calling to extract structured data, and persists everything to SQLite.
@MainActor
class AgentService: ObservableObject {
    @Published var isProcessing = false
    @Published var agentSteps: [AgentStep] = []
    @Published var currentToolChips: [ToolChip] = []
    @Published var latestResult: SessionResult?

    let speechService: SpeechTranscriber
    private let aiService: AICompletionService
    private let entityExtractor: HealthEntityExtractor
    private let db: DatabaseManager

    private let maxToolCallRounds = 6

    init(
        speechService: SpeechTranscriber = AzureSpeechService(),
        aiService: AICompletionService = AzureAIService(),
        entityExtractor: HealthEntityExtractor = AzureHealthTextAnalytics(),
        db: DatabaseManager = .shared
    ) {
        self.speechService = speechService
        self.aiService = aiService
        self.entityExtractor = entityExtractor
        self.db = db
    }

    // MARK: - Process Entry

    func processEntry(input: EntryInput) async -> SessionResult {
        isProcessing = true
        agentSteps = []
        currentToolChips = []

        let sessionId = UUID().uuidString

        addStep(.thinking, content: "Processing your input…")

        let transcript: String
        switch input {
        case .voice(let audioData):
            addStep(.thinking, content: "Transcribing voice recording…")
            do {
                transcript = try await speechService.transcribe(audioData: audioData)
            } catch {
                return errorResult(sessionId: sessionId,
                                   error: "Transcription failed: \(error.localizedDescription)")
            }
        case .text(let text):
            transcript = text
        case .photo(_, let caption):
            transcript = caption ?? "Photo submitted for diary entry"
        case .mixed(let inputs):
            var parts: [String] = []
            for subInput in inputs {
                switch subInput {
                case .text(let t): parts.append(t)
                case .voice(let audioData):
                    if let t = try? await speechService.transcribe(audioData: audioData) {
                        parts.append(t)
                    }
                case .photo(_, let caption):
                    if let c = caption { parts.append(c) }
                default: break
                }
            }
            transcript = parts.joined(separator: " ")
        }

        db.createSession(id: sessionId, transcript: transcript, inputType: input.inputType)
        addStep(.thinking, content: "Analyzing: \"\(String(transcript.prefix(80)))…\"")

        let (_, toolChips) = await runAgentLoop(sessionId: sessionId, transcript: transcript)

        addStep(.thinking, content: "Generating structured summary…")
        let soapNote = await generateSOAPNote(sessionId: sessionId, transcript: transcript)

        db.completeSession(sessionId: sessionId)

        let result = SessionResult(
            sessionId: sessionId,
            transcript: transcript,
            steps: agentSteps,
            soapNote: soapNote,
            toolChips: toolChips,
            structuredLogs: [],
            success: true,
            errorMessage: nil
        )

        addStep(.response, content: "Entry recorded successfully ✓")
        latestResult = result
        isProcessing = false
        return result
    }

    // MARK: - Agent Loop

    private func runAgentLoop(sessionId: String, transcript: String) async -> ([AgentStep], [ToolChip]) {
        var messages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt],
            ["role": "user", "content": transcript]
        ]

        // Expose all tools except pipeline-internal ones
        let tools = AgentToolName.allCases
            .filter { $0 != .extractEntities && $0 != .generateSoap }
            .map { $0.functionDefinition }

        var allChips: [ToolChip] = []

        for round in 0..<maxToolCallRounds {
            do {
                let response = try await aiService.chatCompletion(
                    messages: messages,
                    tools: tools,
                    toolChoice: round == 0 ? "auto" : nil
                )

                if response.hasToolCalls {
                    for toolCall in response.toolCalls {
                        addStep(.toolCall,
                                content: formatToolCall(toolCall),
                                toolName: toolCall.functionName)

                        let (result, chip) = executeToolCall(
                            sessionId: sessionId,
                            name: toolCall.functionName,
                            arguments: toolCall.arguments
                        )

                        if let chip = chip {
                            allChips.append(chip)
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                                currentToolChips.append(chip)
                            }
                        }

                        addStep(.toolResult, content: result, toolName: toolCall.functionName)

                        messages.append([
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
                        messages.append([
                            "role": "tool",
                            "tool_call_id": toolCall.id,
                            "content": result
                        ])
                    }
                } else {
                    if let content = response.content {
                        addStep(.response, content: content)
                    }
                    break
                }
            } catch {
                addStep(.error, content: "Agent error: \(error.localizedDescription)")
                break
            }
        }

        return (agentSteps, allChips)
    }

    // MARK: - Execute Tool Call

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    private func executeToolCall(sessionId: String,
                                 name: String,
                                 arguments: [String: Any]) -> (String, ToolChip?) {
        let id = UUID().uuidString

        guard let tool = AgentToolName(rawValue: name) else {
            return ("Unknown tool: \(name)", nil)
        }

        switch tool {

        // ── Mood ──────────────────────────────────────────────────────────────
        case .logMood:
            let score    = intArg(arguments, "score") ?? 5
            let loggedAt = arguments["logged_at"] as? String
            let notes    = arguments["notes"] as? String
            db.insertMood(id: id, sessionId: sessionId, score: score,
                          loggedAt: loggedAt, notes: notes)
            let chip = ToolChip(label: "Mood \(score)/10", category: tool.chipCategory,
                                value: "\(score)/10")
            return ("✓ Logged mood: \(score)/10\(notes.map { " – \($0)" } ?? "")", chip)

        // ── Weight ────────────────────────────────────────────────────────────
        case .logWeight:
            let kg         = doubleArg(arguments, "kg")
            let measuredAt = arguments["measured_at"] as? String
            db.insertWeight(id: id, sessionId: sessionId, kg: kg, measuredAt: measuredAt)
            let kgStr = kg.map { String(format: "%.1f kg", $0) } ?? "?"
            let chip  = ToolChip(label: kgStr, category: tool.chipCategory, value: kgStr)
            return ("✓ Logged weight: \(kgStr)", chip)

        // ── Sleep ─────────────────────────────────────────────────────────────
        case .logSleep:
            let from      = arguments["from"] as? String
            let to        = arguments["to"] as? String
            let wakeCount = intArg(arguments, "wake_count")
            let restedness = intArg(arguments, "restedness")
            db.insertSleep(id: id, sessionId: sessionId,
                           sleepFrom: from, sleepTo: to,
                           wakeCount: wakeCount, restedness: restedness)
            var label = "Sleep"
            if let f = from, let t = to { label = "\(f.prefix(10)) → \(t.prefix(10))" }
            let chip = ToolChip(label: label, category: tool.chipCategory,
                                value: restedness.map { "rest \($0)/10" })
            var msg = "✓ Logged sleep"
            if let f = from { msg += " from \(f)" }
            if let t = to   { msg += " to \(t)" }
            if let w = wakeCount   { msg += ", woke \(w)×" }
            if let r = restedness  { msg += ", restedness \(r)/10" }
            return (msg, chip)

        // ── Menstruation ──────────────────────────────────────────────────────
        case .logMenstruation:
            let startedOn = arguments["started_on"] as? String
            let endedOn   = arguments["ended_on"] as? String
            let intensity  = intArg(arguments, "intensity")
            let painLevel  = intArg(arguments, "pain_level")
            db.insertMenstruation(id: id, sessionId: sessionId,
                                  startedOn: startedOn, endedOn: endedOn,
                                  intensity: intensity, painLevel: painLevel)
            let chip = ToolChip(label: "Period", category: tool.chipCategory,
                                value: intensity.map { "intensity \($0)/10" })
            var msg = "✓ Logged menstruation"
            if let s = startedOn { msg += " started \(s)" }
            if let e = endedOn   { msg += " ended \(e)" }
            if let i = intensity  { msg += ", intensity \(i)/10" }
            if let p = painLevel  { msg += ", pain \(p)/10" }
            return (msg, chip)

        // ── Medication ────────────────────────────────────────────────────────
        case .logMedication:
            let medName  = arguments["name"] as? String
            let amountMg = doubleArg(arguments, "amount_mg")
            let takenAt  = arguments["taken_at"] as? String
            db.insertMedication(id: id, sessionId: sessionId,
                                name: medName, amountMg: amountMg, takenAt: takenAt)
            let label = medName ?? "Medication"
            let chip  = ToolChip(label: label, category: tool.chipCategory,
                                 value: amountMg.map { "\(Int($0)) mg" })
            var msg = "✓ Logged medication: \(label)"
            if let mg = amountMg { msg += " (\(Int(mg)) mg)" }
            if let t  = takenAt  { msg += " at \(t)" }
            return (msg, chip)

        // ── Meal ──────────────────────────────────────────────────────────────
        case .logMeal:
            let mealName     = arguments["name"] as? String ?? "Meal"
            let eatenAt      = arguments["eaten_at"] as? String
            let calories     = doubleArg(arguments, "calories")
            let protein      = doubleArg(arguments, "protein_g")
            let carbs        = doubleArg(arguments, "carbs_g")
            let sugars       = doubleArg(arguments, "sugars_g")
            let fat          = doubleArg(arguments, "fat_g")
            let saturatedFat = doubleArg(arguments, "saturated_fat_g")
            db.insertMeal(id: id, sessionId: sessionId,
                          name: mealName, eatenAt: eatenAt,
                          calories: calories, protein: protein,
                          carbs: carbs, sugars: sugars,
                          fat: fat, saturatedFat: saturatedFat)
            let calStr = calories.map { "\(Int($0)) kcal" }
            let chip   = ToolChip(label: mealName, category: tool.chipCategory, value: calStr)
            var msg = "✓ Logged meal: \(mealName)"
            if let c = calStr { msg += " (\(c))" }
            return (msg, chip)

        // ── Fluid ─────────────────────────────────────────────────────────────
        case .logFluid:
            let fluidType  = arguments["type"] as? String
            let amountMl   = doubleArg(arguments, "amount_ml")
            let consumedAt = arguments["consumed_at"] as? String
            db.insertFluid(id: id, sessionId: sessionId,
                           type: fluidType, amountMl: amountMl, consumedAt: consumedAt)
            let label  = fluidType?.capitalized ?? "Fluid"
            let mlStr  = amountMl.map { "\(Int($0)) ml" }
            let chip   = ToolChip(label: label, category: tool.chipCategory, value: mlStr)
            var msg = "✓ Logged fluid: \(label)"
            if let ml = mlStr { msg += " (\(ml))" }
            return (msg, chip)

        // ── Vitamin ───────────────────────────────────────────────────────────
        case .logVitamin:
            let vitName = arguments["name"] as? String
            let takenAt = arguments["taken_at"] as? String
            db.insertVitamin(id: id, sessionId: sessionId, name: vitName, takenAt: takenAt)
            let label = vitName ?? "Vitamin"
            let chip  = ToolChip(label: label, category: tool.chipCategory, value: nil)
            return ("✓ Logged vitamin: \(label)\(takenAt.map { " at \($0)" } ?? "")", chip)

        // ── Physical Activity ─────────────────────────────────────────────────
        case .logActivity:
            let actName       = arguments["name"] as? String
            let durationMin   = intArg(arguments, "duration_min")
            let performedAt   = arguments["performed_at"] as? String
            let intensity     = intArg(arguments, "intensity")
            let caloriesBurned = doubleArg(arguments, "calories_burned")
            db.insertActivity(id: id, sessionId: sessionId,
                              name: actName, durationMin: durationMin,
                              performedAt: performedAt, intensity: intensity,
                              caloriesBurned: caloriesBurned)
            let label = actName ?? "Activity"
            let durStr = durationMin.map { "\($0) min" }
            let chip  = ToolChip(label: label, category: tool.chipCategory, value: durStr)
            var msg = "✓ Logged activity: \(label)"
            if let d = durStr      { msg += " (\(d))" }
            if let i = intensity   { msg += ", intensity \(i)/10" }
            if let c = caloriesBurned { msg += ", ~\(Int(c)) kcal burned" }
            return (msg, chip)

        // ── Blood Pressure ────────────────────────────────────────────────────
        case .logBloodPressure:
            let systole    = intArg(arguments, "systole")
            let diastole   = intArg(arguments, "diastole")
            let measuredAt = arguments["measured_at"] as? String
            db.insertBloodPressure(id: id, sessionId: sessionId,
                                   systole: systole, diastole: diastole,
                                   measuredAt: measuredAt)
            let bpStr = [systole, diastole].compactMap { $0 }.map { "\($0)" }.joined(separator: "/")
            let chip  = ToolChip(label: "BP \(bpStr)", category: tool.chipCategory,
                                 value: bpStr.isEmpty ? nil : bpStr)

            // Clinical alert logic
            var alertMsg = ""
            if let sys = systole, sys >= 140 {
                alertMsg += " ⚠️ Systolic ≥140 mmHg — consider seeing a doctor."
            }
            if let dia = diastole, dia >= 90 {
                alertMsg += " ⚠️ Diastolic ≥90 mmHg — consider seeing a doctor."
            }

            let msg = "✓ Logged blood pressure: \(bpStr.isEmpty ? "(no values)" : bpStr + " mmHg")\(alertMsg)"
            return (msg, chip)

        // ── Blood Sugar ───────────────────────────────────────────────────────
        case .logBloodSugar:
            let mmolL      = doubleArg(arguments, "mmol_l")
            let measuredAt = arguments["measured_at"] as? String
            db.insertBloodSugar(id: id, sessionId: sessionId, mmolL: mmolL, measuredAt: measuredAt)
            let valStr = mmolL.map { String(format: "%.1f mmol/L", $0) } ?? "?"
            let chip   = ToolChip(label: "Glucose \(valStr)", category: tool.chipCategory,
                                  value: valStr)

            // Clinical range alerts
            var alertMsg = ""
            if let v = mmolL {
                if v < 3.6 {
                    alertMsg = " ⚠️ Below normal range (3.6 mmol/L) — seek medical advice."
                } else if v >= 7.0 {
                    alertMsg = " ⚠️ Above 7.0 mmol/L — if sustained, consult a doctor."
                } else if v >= 6.1 {
                    alertMsg = " ℹ️ In borderline range (6.1–7.0 mmol/L). Monitor closely."
                }
            }

            return ("✓ Logged blood sugar: \(valStr)\(alertMsg)", chip)

        // ── Urine ─────────────────────────────────────────────────────────────
        case .logUrine:
            let loggedAt   = arguments["logged_at"] as? String
            let colorScore = intArg(arguments, "color_score")
            db.insertUrine(id: id, sessionId: sessionId,
                           loggedAt: loggedAt, colorScore: colorScore)
            let colorLabel = colorScore.map { "color \($0)/10" } ?? "logged"
            let chip = ToolChip(label: "Urine", category: tool.chipCategory, value: colorLabel)
            var msg = "✓ Logged urine"
            if let c = colorScore { msg += " (color \(c)/10)" }
            if let t = loggedAt   { msg += " at \(t)" }
            return (msg, chip)

        // ── Stool ─────────────────────────────────────────────────────────────
        case .logStool:
            let loggedAt = arguments["logged_at"] as? String
            let hardness = intArg(arguments, "hardness")
            let darkness = intArg(arguments, "darkness")
            db.insertStool(id: id, sessionId: sessionId,
                           loggedAt: loggedAt, hardness: hardness, darkness: darkness)
            var valueStr = [hardness.map { "hardness \($0)/10" },
                            darkness.map { "dark \($0)/10" }].compactMap { $0 }.joined(separator: ", ")
            if valueStr.isEmpty { valueStr = "logged" }
            let chip = ToolChip(label: "Stool", category: tool.chipCategory, value: valueStr)
            var msg = "✓ Logged stool"
            if let h = hardness { msg += ", hardness \(h)/10" }
            if let d = darkness { msg += ", darkness \(d)/10" }
            if let t = loggedAt { msg += " at \(t)" }
            return (msg, chip)

        // ── Symptom (legacy) ──────────────────────────────────────────────────
        case .logSymptom:
            let symptomName = arguments["name"] as? String ?? "Symptom"
            let severity    = intArg(arguments, "severity") ?? 5
            let duration    = arguments["duration"] as? String
            let bodyArea    = arguments["body_area"] as? String
            db.insertSymptom(id: id, sessionId: sessionId,
                             name: symptomName, severity: severity,
                             duration: duration, bodyArea: bodyArea)
            let chip = ToolChip(label: symptomName, category: tool.chipCategory,
                                value: "\(severity)/10")
            return ("✓ Logged symptom: \(symptomName) (severity \(severity))", chip)

        // ── Event (legacy catch-all) ───────────────────────────────────────────
        case .logEvent:
            let type   = arguments["type"] as? String ?? "other"
            let title  = arguments["title"] as? String ?? "Event"
            let desc   = arguments["description"] as? String
            db.insertEvent(id: id, sessionId: sessionId,
                           type: type, title: title,
                           description: desc, metadataJson: nil)
            let chip = ToolChip(label: title, category: tool.chipCategory, value: type)
            return ("✓ Logged event: \(title)", chip)

        // ── Pipeline-internal tools ───────────────────────────────────────────
        case .extractEntities:
            return ("Entity extraction handled via pipeline", nil)
        case .generateSoap:
            return ("SOAP note will be generated", nil)
        }
    }

    // MARK: - Argument Helpers

    private func intArg(_ args: [String: Any], _ key: String) -> Int? {
        if let v = args[key] as? Int    { return v }
        if let v = args[key] as? Double { return Int(v) }
        if let v = args[key] as? Int64  { return Int(v) }
        return nil
    }

    private func doubleArg(_ args: [String: Any], _ key: String) -> Double? {
        if let v = args[key] as? Double { return v }
        if let v = args[key] as? Int    { return Double(v) }
        if let v = args[key] as? Int64  { return Double(v) }
        return nil
    }

    // MARK: - SOAP Note Generation

    private func generateSOAPNote(sessionId: String, transcript: String) async -> SOAPNote? {
        let moods    = db.getSessionMoods(sessionId: sessionId)
        let mealRows = db.query("SELECT * FROM meals WHERE session_id = ?", params: [sessionId])
        let bpRows   = db.query("SELECT * FROM blood_pressure_records WHERE session_id = ?",
                                params: [sessionId])
        let bsRows   = db.query("SELECT * FROM blood_sugar_records WHERE session_id = ?",
                                params: [sessionId])
        let sleepRows = db.query("SELECT * FROM sleep_records WHERE session_id = ?",
                                 params: [sessionId])
        let actRows  = db.query("SELECT * FROM activity_records WHERE session_id = ?",
                                params: [sessionId])
        let symptomRows = db.query("SELECT * FROM symptoms WHERE session_id = ?",
                                   params: [sessionId])

        var objectiveMetrics: [ObjectiveMetric] = []

        for mood in moods {
            if let score = mood["score"] as? Int64 {
                objectiveMetrics.append(ObjectiveMetric(label: "Mood",
                                                        value: "\(score)/10",
                                                        icon: "face.smiling.fill"))
            }
        }

        for bp in bpRows {
            let sys = bp["systole"] as? Int64
            let dia = bp["diastole"] as? Int64
            let bpStr = [sys, dia].compactMap { $0 }.map { "\($0)" }.joined(separator: "/")
            if !bpStr.isEmpty {
                objectiveMetrics.append(ObjectiveMetric(label: "Blood Pressure",
                                                        value: "\(bpStr) mmHg",
                                                        icon: "heart.text.square"))
            }
        }

        for bs in bsRows {
            if let v = bs["mmol_l"] as? Double {
                objectiveMetrics.append(ObjectiveMetric(label: "Blood Sugar",
                                                        value: String(format: "%.1f mmol/L", v),
                                                        icon: "waveform.path.ecg"))
            }
        }

        for sleep in sleepRows {
            var sleepLabel = "Sleep"
            if let r = sleep["restedness"] as? Int64 {
                sleepLabel = "Sleep (rest \(r)/10)"
            }
            objectiveMetrics.append(ObjectiveMetric(label: sleepLabel,
                                                    value: "Logged",
                                                    icon: "moon.fill"))
        }

        for act in actRows {
            let actName = act["name"] as? String ?? "Activity"
            let dur     = (act["duration_min"] as? Int64).map { "\($0) min" } ?? ""
            objectiveMetrics.append(ObjectiveMetric(label: actName,
                                                    value: dur,
                                                    icon: "figure.run"))
        }

        for symptom in symptomRows {
            let sName = symptom["name"] as? String ?? "Symptom"
            let sev   = symptom["severity"] as? Int64 ?? 0
            objectiveMetrics.append(ObjectiveMetric(label: sName,
                                                    value: "\(sev)/10",
                                                    icon: "bolt.fill"))
        }

        // Assessment
        var assessmentParts: [String] = []
        if !moods.isEmpty, let score = moods.first?["score"] as? Int64 {
            if score >= 7 { assessmentParts.append("Positive mood state reported.") }
            else if score <= 4 { assessmentParts.append("Low mood reported; worth monitoring.") }
        }
        if !symptomRows.isEmpty {
            let names = symptomRows.compactMap { $0["name"] as? String }
            assessmentParts.append("Symptoms: \(names.joined(separator: ", ")).")
        }
        if !mealRows.isEmpty { assessmentParts.append("\(mealRows.count) meal(s) logged.") }
        if assessmentParts.isEmpty {
            assessmentParts.append("General diary entry recorded. No acute concerns identified.")
        }
        let assessment = assessmentParts.joined(separator: " ")

        // Plan
        var plan: [String] = []
        if bpRows.contains(where: { ($0["systole"] as? Int64 ?? 0) >= 140 || ($0["diastole"] as? Int64 ?? 0) >= 90 }) {
            plan.append("⚠️ Blood pressure reading elevated — see a doctor if this persists")
        }
        if bsRows.contains(where: { ($0["mmol_l"] as? Double ?? 0) >= 7.0 }) {
            plan.append("⚠️ Blood sugar above 7.0 mmol/L — consult your doctor if this is sustained")
        }
        if symptomRows.contains(where: { ($0["severity"] as? Int64 ?? 0) >= 7 }) {
            plan.append("Monitor high-severity symptoms closely")
        }
        if !moods.isEmpty, let score = moods.first?["score"] as? Int64, score <= 4 {
            plan.append("Practice self-care; consider talking to someone")
        }
        plan.append("Continue regular health logging")
        plan.append("Review trends in the Analytics tab")

        let soapNote = SOAPNote(subjective: transcript,
                                objective: objectiveMetrics,
                                assessment: assessment,
                                plan: plan)

        // Persist
        if let objData = try? JSONSerialization.data(withJSONObject: objectiveMetrics.map {
                ["label": $0.label, "value": $0.value, "icon": $0.icon]
           }),
           let objStr = String(data: objData, encoding: .utf8),
           let planData = try? JSONSerialization.data(withJSONObject: plan),
           let planStr = String(data: planData, encoding: .utf8) {
            db.insertSOAPNote(id: UUID().uuidString,
                              sessionId: sessionId,
                              subjective: transcript,
                              objectiveJson: objStr,
                              assessment: assessment,
                              planJson: planStr)
        }

        return soapNote
    }

    // MARK: - Helpers

    private func addStep(_ type: AgentStep.StepType, content: String, toolName: String? = nil) {
        agentSteps.append(AgentStep(type: type, content: content,
                                    toolName: toolName, timestamp: Date()))
    }

    func deleteStep(id: UUID) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            agentSteps.removeAll { $0.id == id }
        }
    }

    func updateStepContent(id: UUID, newContent: String) {
        if let index = agentSteps.firstIndex(where: { $0.id == id }) {
            withAnimation(.spring(response: 0.3)) {
                agentSteps[index].content = newContent
                agentSteps[index].isEdited = true
            }
        }
    }

    private func formatToolCall(_ toolCall: AIToolCall) -> String {
        guard let tool = AgentToolName(rawValue: toolCall.functionName) else {
            return "Calling \(toolCall.functionName)…"
        }
        switch tool {
        case .logMood:
            let score = intArg(toolCall.arguments, "score") ?? 0
            return "😊 Recording mood: \(score)/10"
        case .logWeight:
            let kg = doubleArg(toolCall.arguments, "kg")
            return "⚖️ Logging weight: \(kg.map { String(format: "%.1f kg", $0) } ?? "?")"
        case .logSleep:
            return "🌙 Logging sleep session"
        case .logMenstruation:
            return "🌸 Logging menstruation data"
        case .logMedication:
            let name = toolCall.arguments["name"] as? String ?? "medication"
            return "💊 Logging medication: \(name)"
        case .logMeal:
            let name = toolCall.arguments["name"] as? String ?? "meal"
            return "🍽 Logging meal: \(name)"
        case .logFluid:
            let type = toolCall.arguments["type"] as? String ?? "fluid"
            return "💧 Logging fluid: \(type)"
        case .logVitamin:
            let name = toolCall.arguments["name"] as? String ?? "vitamin"
            return "💊 Logging vitamin: \(name)"
        case .logActivity:
            let name = toolCall.arguments["name"] as? String ?? "activity"
            return "🏃 Logging activity: \(name)"
        case .logBloodPressure:
            let sys = intArg(toolCall.arguments, "systole")
            let dia = intArg(toolCall.arguments, "diastole")
            let str = [sys, dia].compactMap { $0 }.map { "\($0)" }.joined(separator: "/")
            return "❤️ Logging blood pressure: \(str.isEmpty ? "?" : str + " mmHg")"
        case .logBloodSugar:
            let v = doubleArg(toolCall.arguments, "mmol_l")
            return "🩸 Logging blood sugar: \(v.map { String(format: "%.1f mmol/L", $0) } ?? "?")"
        case .logUrine:
            return "🚿 Logging urine event"
        case .logStool:
            return "🚽 Logging bowel movement"
        case .logSymptom:
            let name = toolCall.arguments["name"] as? String ?? "symptom"
            return "🏥 Recording symptom: \(name)"
        case .logEvent:
            let title = toolCall.arguments["title"] as? String ?? "event"
            return "📅 Logging event: \(title)"
        case .extractEntities:
            return "🔍 Extracting health entities…"
        case .generateSoap:
            return "📋 Generating SOAP note…"
        }
    }

    private func errorResult(sessionId: String, error: String) -> SessionResult {
        addStep(.error, content: error)
        isProcessing = false
        return SessionResult(sessionId: sessionId, transcript: "",
                             steps: agentSteps, soapNote: nil,
                             toolChips: [], structuredLogs: [],
                             success: false, errorMessage: error)
    }

    // MARK: - System Prompt

    private var systemPrompt: String {
        """
        You are Habitus, an intelligent health diary assistant. Your job is to analyze \
        the user's diary entry (which may be a voice transcript, typed text, or image description) \
        and call the MOST SPECIFIC available tool for EVERY piece of health data you can identify.

        TOOL USAGE RULES (follow strictly):
        1. MOOD: If the user mentions how they feel emotionally or rates their mood → call log_mood with score (1-10). \
           Include logged_at if a time is mentioned, otherwise omit it.
        2. WEIGHT: If the user mentions their body weight in kg or any other unit → call log_weight with kg.
        3. SLEEP: If the user mentions sleep → call log_sleep. Use from/to for sleep times, \
           wake_count for wake-ups, restedness for subjective refreshment (1-10). Omit any fields not mentioned.
        4. MENSTRUATION: If the user mentions their period or menstruation → call log_menstruation. \
           Include started_on/ended_on (YYYY-MM-DD), intensity (0-10), pain_level (0-10) only if mentioned.
        5. MEDICATION: If the user mentions taking a medicine, pill, or drug → call log_medication. \
           Include name, amount_mg, and taken_at only if mentioned.
        6. MEAL/FOOD: If the user mentions eating something → call log_meal. \
           Fill name (required), and any of: eaten_at, calories, protein_g, carbs_g, sugars_g, fat_g, saturated_fat_g. \
           Make reasonable nutritional estimates from food descriptions. Omit fields with no basis.
        7. FLUID/DRINK: If the user mentions drinking something → call log_fluid with type, amount_ml (if given), consumed_at.
        8. VITAMINS/SUPPLEMENTS: If the user mentions vitamins or dietary supplements → call log_vitamin. \
           Do NOT use log_medication for vitamins.
        9. PHYSICAL ACTIVITY: If the user mentions exercise, sport, or physical activity → call log_activity. \
           Include name, duration_min, performed_at, intensity (1-10), calories_burned only if mentioned or estimable.
        10. BLOOD PRESSURE: If the user mentions a blood pressure reading → call log_blood_pressure \
            with systole, diastole, and measured_at.
        11. BLOOD SUGAR: If the user mentions blood glucose or blood sugar → call log_blood_sugar \
            with mmol_l (convert from mg/dL if needed: divide by 18) and measured_at.
        12. URINE: If the user mentions urinating or describes urine color/appearance → call log_urine \
            with optional logged_at and color_score (1=clear/pale, 10=very dark yellow/amber). Omit fields not mentioned.
        13. STOOL/BOWEL MOVEMENT: If the user mentions a bowel movement or stool characteristics → call log_stool \
            with optional logged_at, hardness (1=watery, 5=normal, 10=very hard), darkness (1=pale, 5=normal brown, 10=very dark). Omit fields not mentioned.
        14. PHYSICAL SYMPTOMS: For any physical complaints (pain, nausea, headache, etc.) → call log_symptom \
            with name and severity (1-10).
        15. OTHER EVENTS: For any other notable life events (appointment, social activity, work event) that \
            don't fit into any other tool → call log_event.

        IMPORTANT RULES:
        - Call a tool for EVERY piece of health data. Do not skip.
        - ALL parameters except the explicitly required ones are NULLABLE — omit them if the user did not mention them.
        - Do NOT guess values with no basis in the transcript, but DO make reasonable nutritional estimates for food.
        - After all tools are called, respond with a brief, warm summary of what you logged.
        - Todays date/time context: \(ISO8601DateFormatter().string(from: Date()))

        PRIVACY NOTICE: All data stays on the user's device. Processing synthetic/anonymized content for demonstration.
        """
    }
}
