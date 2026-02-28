import Foundation

// MARK: - Diary Schema
// This file defines the structured records that the agent can create.
// Each record type represents a category of health/diary data the agent
// is permitted to log. This is the "contract" between the AI and storage.

// MARK: - Entry Input (Multi-modal)

enum EntryInput {
    case voice(audioData: Data)
    case text(String)
    case photo(imageData: Data, caption: String?)
    case mixed([EntryInput])

    var displayDescription: String {
        switch self {
        case .voice: return "Voice Recording"
        case .text(let t): return t.prefix(50) + (t.count > 50 ? "…" : "")
        case .photo(_, let caption): return caption ?? "Photo"
        case .mixed(let inputs): return "\(inputs.count) inputs"
        }
    }

    var inputType: String {
        switch self {
        case .voice: return "voice"
        case .text: return "text"
        case .photo: return "photo"
        case .mixed: return "mixed"
        }
    }
}

// MARK: - Agent Step (Activity Log)

struct AgentStep: Identifiable {
    let id = UUID()
    let type: StepType
    var content: String
    let toolName: String?
    let timestamp: Date
    var isEdited: Bool = false

    enum StepType: String {
        case thinking = "thinking"
        case toolCall = "tool_call"
        case toolResult = "tool_result"
        case response = "response"
        case error = "error"

        var icon: String {
            switch self {
            case .thinking: return "brain.head.profile"
            case .toolCall: return "wrench.and.screwdriver.fill"
            case .toolResult: return "checkmark.circle.fill"
            case .response: return "text.bubble.fill"
            case .error: return "exclamationmark.triangle.fill"
            }
        }
    }
}

// MARK: - Session Result

struct SessionResult: Equatable {
    let sessionId: String
    let transcript: String
    let steps: [AgentStep]
    let soapNote: SOAPNote?
    let toolChips: [ToolChip]
    var structuredLogs: [StructuredLog]
    let success: Bool
    let errorMessage: String?

    static func == (lhs: SessionResult, rhs: SessionResult) -> Bool {
        lhs.sessionId == rhs.sessionId
    }
}

// MARK: - Agent Tool Definitions
// These define the tools the agent can call. Each maps to a DB insert.

enum AgentToolName: String, CaseIterable {
    // Core logging tools
    case logMood         = "log_mood"
    case logWeight       = "log_weight"
    case logSleep        = "log_sleep"
    case logMenstruation = "log_menstruation"
    case logMedication   = "log_medication"
    case logMeal         = "log_meal"
    case logFluid        = "log_fluid"
    case logVitamin      = "log_vitamin"
    case logActivity     = "log_activity"
    case logBloodPressure = "log_blood_pressure"
    case logBloodSugar   = "log_blood_sugar"
    case logUrine        = "log_urine"
    case logStool        = "log_stool"
    // Generic / legacy
    case logSymptom      = "log_symptom"
    case logEvent        = "log_event"
    // Pipeline-only (not exposed to agent as tools)
    case extractEntities = "extract_entities"
    case generateSoap    = "generate_soap"

    var displayName: String {
        switch self {
        case .logMood:          return "Log Mood"
        case .logWeight:        return "Log Weight"
        case .logSleep:         return "Log Sleep"
        case .logMenstruation:  return "Log Menstruation"
        case .logMedication:    return "Log Medication"
        case .logMeal:          return "Log Meal"
        case .logFluid:         return "Log Fluid"
        case .logVitamin:       return "Log Vitamin"
        case .logActivity:      return "Log Activity"
        case .logBloodPressure: return "Log Blood Pressure"
        case .logBloodSugar:    return "Log Blood Sugar"
        case .logUrine:         return "Log Urine"
        case .logStool:         return "Log Stool"
        case .logSymptom:       return "Log Symptom"
        case .logEvent:         return "Log Event"
        case .extractEntities:  return "Extract Entities"
        case .generateSoap:     return "Generate SOAP"
        }
    }

    var icon: String {
        switch self {
        case .logMood:          return "face.smiling"
        case .logWeight:        return "scalemass"
        case .logSleep:         return "moon.fill"
        case .logMenstruation:  return "drop.fill"
        case .logMedication:    return "pills.fill"
        case .logMeal:          return "fork.knife"
        case .logFluid:         return "drop.circle.fill"
        case .logVitamin:       return "capsule.fill"
        case .logActivity:      return "figure.run"
        case .logBloodPressure: return "heart.text.square"
        case .logBloodSugar:    return "waveform.path.ecg"
        case .logUrine:         return "drop.triangle"
        case .logStool:         return "circle.hexagongrid"
        case .logSymptom:       return "bolt.heart"
        case .logEvent:         return "calendar.badge.plus"
        case .extractEntities:  return "text.magnifyingglass"
        case .generateSoap:     return "doc.text.fill"
        }
    }

    var chipCategory: ToolChip.ChipCategory {
        switch self {
        case .logMood:          return .mood
        case .logWeight:        return .weight
        case .logSleep:         return .sleep
        case .logMenstruation:  return .menstruation
        case .logMedication:    return .medication
        case .logMeal:          return .meal
        case .logFluid:         return .fluid
        case .logVitamin:       return .vitamin
        case .logActivity:      return .activity
        case .logBloodPressure: return .bloodPressure
        case .logBloodSugar:    return .bloodSugar
        case .logUrine:         return .urine
        case .logStool:         return .stool
        case .logSymptom:       return .symptom
        case .logEvent:         return .trigger
        case .extractEntities:  return .symptom
        case .generateSoap:     return .trigger
        }
    }

    // MARK: - Parameter Schemas

    /// JSON schema for the Azure OpenAI function calling definition.
    /// All fields not marked with "required" are nullable — the agent omits them if not mentioned.
    var parameterSchema: [String: Any] {
        switch self {

        case .logMood:
            return [
                "type": "object",
                "properties": [
                    "score":     ["type": "integer", "minimum": 1, "maximum": 10,
                                  "description": "Mood score from 1 (very bad) to 10 (excellent)"],
                    "logged_at": ["type": "string",
                                  "description": "ISO 8601 datetime when the mood was experienced, if mentioned (e.g. '2024-02-27T14:30:00'). Omit if not specified."],
                    "notes":     ["type": "string",
                                  "description": "Any additional notes about the mood state. Omit if not specified."]
                ],
                "required": ["score"]
            ]

        case .logWeight:
            return [
                "type": "object",
                "properties": [
                    "kg":          ["type": "number",
                                    "description": "Body weight in kilograms. Omit if not specified."],
                    "measured_at": ["type": "string",
                                    "description": "ISO 8601 datetime of measurement. Omit if not specified."]
                ],
                "required": []
            ]

        case .logSleep:
            return [
                "type": "object",
                "properties": [
                    "from":       ["type": "string",
                                   "description": "ISO 8601 datetime when the person fell asleep or went to bed. Omit if not specified."],
                    "to":         ["type": "string",
                                   "description": "ISO 8601 datetime when the person woke up. Omit if not specified."],
                    "wake_count": ["type": "integer",
                                   "description": "Number of times the person woke up during the night. Omit if not specified."],
                    "restedness": ["type": "integer", "minimum": 1, "maximum": 10,
                                   "description": "Subjective restedness / how refreshed the person felt on waking, 1-10. Omit if not specified."]
                ],
                "required": []
            ]

        case .logMenstruation:
            return [
                "type": "object",
                "properties": [
                    "started_on":  ["type": "string",
                                    "description": "Calendar date (YYYY-MM-DD) when menstruation started. Omit if not specified."],
                    "ended_on":    ["type": "string",
                                    "description": "Calendar date (YYYY-MM-DD) when menstruation ended. Omit if not specified."],
                    "intensity":   ["type": "integer", "minimum": 0, "maximum": 10,
                                    "description": "Flow intensity 0 (none) to 10 (very heavy). Omit if not specified."],
                    "pain_level":  ["type": "integer", "minimum": 0, "maximum": 10,
                                    "description": "Pain/cramp level 0 (none) to 10 (severe). Omit if not specified."]
                ],
                "required": []
            ]

        case .logMedication:
            return [
                "type": "object",
                "properties": [
                    "name":      ["type": "string",
                                  "description": "Name of the medication or supplement. Omit if not specified."],
                    "amount_mg": ["type": "number",
                                  "description": "Dose in milligrams. Omit if not specified."],
                    "taken_at":  ["type": "string",
                                  "description": "ISO 8601 datetime when the medication was taken. Omit if not specified."]
                ],
                "required": []
            ]

        case .logMeal:
            return [
                "type": "object",
                "properties": [
                    "name":             ["type": "string",
                                         "description": "Name or description of what was eaten"],
                    "eaten_at":         ["type": "string",
                                         "description": "ISO 8601 datetime when it was eaten. Omit if not specified."],
                    "calories":         ["type": "number",
                                         "description": "Total calories (kcal). Omit if not specified."],
                    "protein_g":        ["type": "number",
                                         "description": "Protein in grams. Omit if not specified."],
                    "carbs_g":          ["type": "number",
                                         "description": "Total carbohydrates in grams. Omit if not specified."],
                    "sugars_g":         ["type": "number",
                                         "description": "Sugars (subset of carbs) in grams. Omit if not specified."],
                    "fat_g":            ["type": "number",
                                         "description": "Total fat in grams. Omit if not specified."],
                    "saturated_fat_g":  ["type": "number",
                                         "description": "Saturated fatty acids (subset of fat) in grams. Omit if not specified."]
                ],
                "required": ["name"]
            ]

        case .logFluid:
            return [
                "type": "object",
                "properties": [
                    "type":         ["type": "string",
                                     "description": "Type of fluid, e.g. 'water', 'coffee', 'juice', 'tea', 'soda'. Omit if not specified."],
                    "amount_ml":    ["type": "number",
                                     "description": "Amount consumed in millilitres. Omit if not specified."],
                    "consumed_at":  ["type": "string",
                                     "description": "ISO 8601 datetime of consumption. Omit if not specified."]
                ],
                "required": []
            ]

        case .logVitamin:
            return [
                "type": "object",
                "properties": [
                    "name":     ["type": "string",
                                  "description": "Name of the vitamin or supplement (e.g. 'Vitamin C', 'Vitamin D3', 'Magnesium'). Omit if not specified."],
                    "taken_at": ["type": "string",
                                  "description": "ISO 8601 datetime when the vitamin was taken. Omit if not specified."]
                ],
                "required": []
            ]

        case .logActivity:
            return [
                "type": "object",
                "properties": [
                    "name":            ["type": "string",
                                        "description": "Name of the activity, e.g. 'Running', 'Yoga', 'Cycling'. Omit if not specified."],
                    "duration_min":    ["type": "integer",
                                        "description": "Duration in minutes. Omit if not specified."],
                    "performed_at":    ["type": "string",
                                        "description": "ISO 8601 datetime when the activity was performed. Omit if not specified."],
                    "intensity":       ["type": "integer", "minimum": 1, "maximum": 10,
                                        "description": "Intensity level 1 (light) to 10 (maximal). Omit if not specified."],
                    "calories_burned": ["type": "number",
                                        "description": "Estimated calories burned. Omit if not specified."]
                ],
                "required": []
            ]

        case .logBloodPressure:
            return [
                "type": "object",
                "properties": [
                    "systole":     ["type": "integer",
                                    "description": "Systolic blood pressure in mmHg (the higher number). Omit if not specified."],
                    "diastole":    ["type": "integer",
                                    "description": "Diastolic blood pressure in mmHg (the lower number). Omit if not specified."],
                    "measured_at": ["type": "string",
                                    "description": "ISO 8601 datetime of measurement. Omit if not specified."]
                ],
                "required": []
            ]

        case .logBloodSugar:
            return [
                "type": "object",
                "properties": [
                    "mmol_l":      ["type": "number",
                                    "description": "Blood glucose level in mmol/L. Normal range: 3.6–6.1. Omit if not specified."],
                    "measured_at": ["type": "string",
                                    "description": "ISO 8601 datetime of measurement. Omit if not specified."]
                ],
                "required": []
            ]

        case .logUrine:
            return [
                "type": "object",
                "properties": [
                    "logged_at":    ["type": "string",
                                     "description": "ISO 8601 datetime of urination. Omit if not specified."],
                    "color_score":  ["type": "integer", "minimum": 1, "maximum": 10,
                                     "description": "Yellowness/color score: 1=nearly clear/pale, 10=very dark yellow/amber. Omit if not specified."]
                ],
                "required": []
            ]

        case .logStool:
            return [
                "type": "object",
                "properties": [
                    "logged_at":  ["type": "string",
                                   "description": "ISO 8601 datetime. Omit if not specified."],
                    "hardness":   ["type": "integer", "minimum": 1, "maximum": 10,
                                   "description": "Stool consistency: 1=watery/liquid, 5=normal/formed, 10=very hard/lumpy. Omit if not specified."],
                    "darkness":   ["type": "integer", "minimum": 1, "maximum": 10,
                                   "description": "Color darkness: 1=pale/light, 5=normal brown, 10=very dark/black. Omit if not specified."]
                ],
                "required": []
            ]

        case .logSymptom:
            return [
                "type": "object",
                "properties": [
                    "name":      ["type": "string", "description": "Name of the symptom"],
                    "severity":  ["type": "integer", "minimum": 1, "maximum": 10, "description": "Severity 1-10"],
                    "duration":  ["type": "string", "description": "How long the symptom has lasted. Omit if not specified."],
                    "body_area": ["type": "string", "description": "Where in the body. Omit if not specified."]
                ],
                "required": ["name", "severity"]
            ]

        case .logEvent:
            return [
                "type": "object",
                "properties": [
                    "type":        ["type": "string",
                                    "description": "Event type, e.g. 'social', 'appointment', 'other'"],
                    "title":       ["type": "string", "description": "Short title for the event"],
                    "description": ["type": "string", "description": "Detailed description. Omit if not specified."]
                ],
                "required": ["type", "title"]
            ]

        case .extractEntities:
            return [
                "type": "object",
                "properties": [
                    "text": ["type": "string", "description": "Text to extract medical entities from"]
                ],
                "required": ["text"]
            ]

        case .generateSoap:
            return [
                "type": "object",
                "properties": [
                    "session_id": ["type": "string", "description": "Session ID to generate SOAP note for"]
                ],
                "required": ["session_id"]
            ]
        }
    }

    /// Converts to the Azure OpenAI function definition format
    var functionDefinition: [String: Any] {
        return [
            "type": "function",
            "function": [
                "name": rawValue,
                "description": toolDescription,
                "parameters": parameterSchema
            ]
        ]
    }

    private var toolDescription: String {
        switch self {
        case .logMood:
            return "Record the person's mood on a scale of 1-10. Call this whenever the user mentions how they feel emotionally or rates their mood."
        case .logWeight:
            return "Record body weight in kilograms. Call this whenever the user mentions their weight."
        case .logSleep:
            return "Record sleep session with optional start time, end time, number of wake-ups, and subjective restedness (1-10). Call this whenever the user mentions sleep."
        case .logMenstruation:
            return "Record a menstruation event with optional start date, end date, flow intensity (0-10), and pain level (0-10). Call this when the user mentions their period or menstruation."
        case .logMedication:
            return "Record a medication or supplement intake with optional name, dose in mg, and time taken. Call this whenever the user mentions taking a medicine or pill."
        case .logMeal:
            return "Record a food item or meal with optional nutritional details (calories, protein, carbs, sugars, fat, saturated fat). Call this whenever the user mentions eating something."
        case .logFluid:
            return "Record fluid intake with optional type, amount in ml, and time consumed. Call this whenever the user mentions drinking something."
        case .logVitamin:
            return "Record a vitamin or supplement taken with optional name and time. Call this when the user mentions vitamins (e.g. 'Vitamin C', 'Vitamin D')."
        case .logActivity:
            return "Record a physical activity with optional name, duration in minutes, time, intensity (1-10), and calories burned. Call this whenever the user mentions exercise or physical activity."
        case .logBloodPressure:
            return "Record blood pressure with optional systole and diastole values in mmHg and measurement time. Call this whenever the user mentions their blood pressure reading."
        case .logBloodSugar:
            return "Record blood glucose in mmol/L with optional measurement time. Call this whenever the user mentions blood sugar or glucose levels."
        case .logUrine:
            return "Record a urination event with optional time and color/yellowness score (1=clear, 10=very dark). Call this when the user mentions urinating or urine color."
        case .logStool:
            return "Record a bowel movement with optional time, hardness (1=watery, 10=very hard), and darkness (1=pale, 10=very dark/black). Call this when the user mentions a bowel movement or stool."
        case .logSymptom:
            return "Record a health symptom with severity, optional duration, and body location. Call this for physical symptoms or complaints."
        case .logEvent:
            return "Log a general life event such as social activity, appointment, or other notable occurrence not covered by other tools."
        case .extractEntities:
            return "Extract medical/health entities from text using NER."
        case .generateSoap:
            return "Generate a SOAP (Subjective, Objective, Assessment, Plan) note from the session data."
        }
    }
}
