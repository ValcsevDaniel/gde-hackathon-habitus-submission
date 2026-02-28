import SwiftUI
import Foundation

// MARK: - Session

struct Session: Identifiable {
    let id = UUID()
    let date: Date
    let duration: TimeInterval
    let transcript: String
    let toolChips: [ToolChip]
    let soapNote: SOAPNote
}

// MARK: - Structured Logs

/// Typed representation of every kind of health entry the AI can log.
/// Each associated struct mirrors the underlying SQLite table columns,
/// with dates lifted to native `Date` values for SwiftUI DatePicker use.
enum StructuredLog: Identifiable {
    case sleep(SleepLog)
    case mood(MoodLog)
    case weight(WeightLog)
    case meal(MealLog)
    case fluid(FluidLog)
    case medication(MedicationLog)
    case activity(ActivityLog)
    case bloodPressure(BloodPressureLog)
    case bloodSugar(BloodSugarLog)
    case urine(UrineLog)
    case stool(StoolLog)
    case menstruation(MenstruationLog)

    var id: String {
        switch self {
        case .sleep(let v):         return v.id
        case .mood(let v):          return v.id
        case .weight(let v):        return v.id
        case .meal(let v):          return v.id
        case .fluid(let v):         return v.id
        case .medication(let v):    return v.id
        case .activity(let v):      return v.id
        case .bloodPressure(let v): return v.id
        case .bloodSugar(let v):    return v.id
        case .urine(let v):         return v.id
        case .stool(let v):         return v.id
        case .menstruation(let v):  return v.id
        }
    }

    var category: ToolChip.ChipCategory {
        switch self {
        case .sleep:         return .sleep
        case .mood:          return .mood
        case .weight:        return .weight
        case .meal:          return .meal
        case .fluid:         return .fluid
        case .medication:    return .medication
        case .activity:      return .activity
        case .bloodPressure: return .bloodPressure
        case .bloodSugar:    return .bloodSugar
        case .urine:         return .urine
        case .stool:         return .stool
        case .menstruation:  return .menstruation
        }
    }

    /// A human-readable one-line summary for list display.
    var summary: String {
        switch self {
        case .sleep(let v):
            let fmt = DateFormatter()
            fmt.timeStyle = .short
            let from = v.sleepFrom.map { fmt.string(from: $0) } ?? "?"
            let to   = v.sleepTo.map   { fmt.string(from: $0) } ?? "?"
            return "\(from) → \(to)"
        case .mood(let v):
            return "Score: \(v.score)/10\(v.notes.map { " · \($0)" } ?? "")"
        case .weight(let v):
            return v.kg.map { String(format: "%.1f kg", $0) } ?? "—"
        case .meal(let v):
            return v.name + (v.calories.map { String(format: " · %.0f kcal", $0) } ?? "")
        case .fluid(let v):
            let t = v.type ?? "Fluid"
            let a = v.amountMl.map { String(format: " · %.0f ml", $0) } ?? ""
            return t + a
        case .medication(let v):
            let n = v.name ?? "Medication"
            let d = v.amountMg.map { String(format: " · %.1f mg", $0) } ?? ""
            return n + d
        case .activity(let v):
            let n = v.name ?? "Activity"
            let d = v.durationMin.map { " · \($0) min" } ?? ""
            return n + d
        case .bloodPressure(let v):
            let s = v.systole.map { "\($0)" } ?? "?"
            let d = v.diastole.map { "\($0)" } ?? "?"
            return "\(s)/\(d) mmHg"
        case .bloodSugar(let v):
            return v.mmolL.map { String(format: "%.1f mmol/L", $0) } ?? "—"
        case .urine(let v):
            return v.colorScore.map { "Color score: \($0)/10" } ?? "Logged"
        case .stool(let v):
            let h = v.hardness.map { "Hardness \($0)/10" } ?? "—"
            let d = v.darkness.map { " · Darkness \($0)/10" } ?? ""
            return h + d
        case .menstruation(let v):
            let fmt = DateFormatter(); fmt.dateStyle = .short
            let s = v.startedOn.map { fmt.string(from: $0) } ?? "?"
            let e = v.endedOn.map   { fmt.string(from: $0) } ?? "ongoing"
            return "\(s) → \(e)"
        }
    }
}

// MARK: - Structured Log Inner Structs

struct SleepLog: Identifiable {
    let id: String
    var sleepFrom: Date?
    var sleepTo: Date?
    var wakeCount: Int?
    var restedness: Int?   // 1–10
}

struct MoodLog: Identifiable {
    let id: String
    var score: Int         // 1–10
    var notes: String?
    var loggedAt: Date?
}

struct WeightLog: Identifiable {
    let id: String
    var kg: Double?
    var measuredAt: Date?
}

struct MealLog: Identifiable {
    let id: String
    var name: String
    var eatenAt: Date?
    var calories: Double?
    var protein: Double?
    var carbs: Double?
    var sugars: Double?
    var fat: Double?
    var saturatedFat: Double?
}

struct FluidLog: Identifiable {
    let id: String
    var type: String?
    var amountMl: Double?
    var consumedAt: Date?
}

struct MedicationLog: Identifiable {
    let id: String
    var name: String?
    var amountMg: Double?
    var takenAt: Date?
}

struct ActivityLog: Identifiable {
    let id: String
    var name: String?
    var durationMin: Int?
    var performedAt: Date?
    var intensity: Int?    // 1–10
    var caloriesBurned: Double?
}

struct BloodPressureLog: Identifiable {
    let id: String
    var systole: Int?
    var diastole: Int?
    var measuredAt: Date?
}

struct BloodSugarLog: Identifiable {
    let id: String
    var mmolL: Double?
    var measuredAt: Date?
}

struct UrineLog: Identifiable {
    let id: String
    var loggedAt: Date?
    var colorScore: Int?   // 1–10
}

struct StoolLog: Identifiable {
    let id: String
    var loggedAt: Date?
    var hardness: Int?     // 1–10
    var darkness: Int?     // 1–10
}

struct MenstruationLog: Identifiable {
    let id: String
    var startedOn: Date?
    var endedOn: Date?
    var intensity: Int?    // 0–10
    var painLevel: Int?    // 0–10
}

// MARK: - SOAP Note

struct SOAPNote: Identifiable {
    let id = UUID()
    let subjective: String
    let objective: [ObjectiveMetric]
    let assessment: String
    let plan: [String]
}

struct ObjectiveMetric: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let icon: String
}

// MARK: - Tool Chip (Parsed Entity)

struct ToolChip: Identifiable {
    let id = UUID()
    let label: String
    let category: ChipCategory
    let value: String?

    enum ChipCategory: String {
        // Health-domain specific categories
        case mood          = "Mood"
        case weight        = "Weight"
        case sleep         = "Sleep"
        case menstruation  = "Menstruation"
        case medication    = "Medication"
        case meal          = "Meal"
        case fluid         = "Fluid"
        case vitamin       = "Vitamin"
        case activity      = "Activity"
        case bloodPressure = "Blood Pressure"
        case bloodSugar    = "Blood Sugar"
        case urine         = "Urine"
        case stool         = "Stool"
        // Legacy / generic categories (retained for symptom/event chips)
        case symptom       = "Symptom"
        case trigger       = "Trigger"
        case vital         = "Vital"
        case severity      = "Severity"
        case duration      = "Duration"

        var color: Color {
            switch self {
            case .mood:          return Color(hex: "8B7ED8")   // soft purple
            case .weight:        return Color(hex: "5BA4A4")   // teal
            case .sleep:         return Color(hex: "6B8CBE")   // slate blue
            case .menstruation:  return Color(hex: "D4698A")   // rose
            case .medication:    return Color(hex: "5B9E6B")   // sage green
            case .meal:          return Color(hex: "D4A86C")   // warm amber
            case .fluid:         return Color(hex: "4EAFD4")   // sky blue
            case .vitamin:       return Color(hex: "9DC45A")   // lime green
            case .activity:      return Color(hex: "E07B54")   // coral
            case .bloodPressure: return Color(hex: "C45A5A")   // muted red
            case .bloodSugar:    return Color(hex: "9B6BB5")   // violet
            case .urine:         return Color(hex: "D4C14A")   // pale yellow
            case .stool:         return Color(hex: "8B6340")   // warm brown
            case .symptom:       return .oceanGlass
            case .trigger:       return Color(hex: "D4A86C")
            case .vital:         return .sageLeaf
            case .severity:      return .paleRose
            case .duration:      return .overcast
            }
        }

        var bgColor: Color {
            color.opacity(0.15)
        }
    }
}

// MARK: - Health Metric (Analytics)

struct HealthMetric: Identifiable {
    let id = UUID()
    let date: Date
    let moodScore: Double      // 1-10
    let painLevel: Double?     // 1-10
    let sleepHours: Double?
    let category: String
}

// MARK: - Privacy Setting

struct PrivacySetting: Identifiable {
    let id = UUID()
    let title: String
    let description: String
    let icon: String
    var isEnabled: Bool
}

// MARK: - Mock Data

struct MockData {
    static let toolChips: [ToolChip] = [
        ToolChip(label: "Headache", category: .symptom, value: nil),
        ToolChip(label: "7/10", category: .severity, value: "7"),
        ToolChip(label: "Since lunch", category: .duration, value: "~4 hours"),
        ToolChip(label: "Throbbing", category: .symptom, value: nil),
    ]

    static let soapNote = SOAPNote(
        subjective: "Patient reports a throbbing headache that began around lunchtime. Describes the pain as a 7 out of 10 in severity. Notes feeling slightly nauseous. No visual disturbances reported.",
        objective: [
            ObjectiveMetric(label: "Pain", value: "7/10", icon: "bolt.fill"),
            ObjectiveMetric(label: "Type", value: "Throbbing", icon: "waveform.path"),
            ObjectiveMetric(label: "Onset", value: "~4h ago", icon: "clock.fill"),
            ObjectiveMetric(label: "Nausea", value: "Mild", icon: "allergens"),
        ],
        assessment: "Likely tension-type headache, possibly triggered by dietary factors or dehydration. Pattern consistent with previous logged episodes occurring post-lunch.",
        plan: [
            "Hydrate — drink 500ml water over next hour",
            "Rest in a dimly lit room for 20 minutes",
            "Monitor symptoms for 2 hours",
            "If pain exceeds 8/10, consider OTC analgesic",
            "Log any dietary triggers from lunch"
        ]
    )

    static let session = Session(
        date: Date(),
        duration: 47,
        transcript: "I've had a throbbing headache since lunch, about a 7 out of 10. I feel a little nauseous too but no vision problems or anything like that.",
        toolChips: toolChips,
        soapNote: soapNote
    )

    static let recentSessions: [Session] = [
        Session(
            date: Calendar.current.date(byAdding: .hour, value: -3, to: Date())!,
            duration: 35,
            transcript: "Feeling pretty good today, energy levels are up.",
            toolChips: [ToolChip(label: "Energy Up", category: .vital, value: nil)],
            soapNote: soapNote
        ),
        Session(
            date: Calendar.current.date(byAdding: .day, value: -1, to: Date())!,
            duration: 62,
            transcript: "Had some lower back pain after sitting all day.",
            toolChips: [
                ToolChip(label: "Back Pain", category: .symptom, value: nil),
                ToolChip(label: "4/10", category: .severity, value: "4"),
            ],
            soapNote: soapNote
        ),
    ]

    static func healthMetrics() -> [HealthMetric] {
        let calendar = Calendar.current
        return (0..<30).map { dayOffset in
            let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date())!
            let mood = Double.random(in: 4...9)
            let pain = Bool.random() ? Double.random(in: 1...7) : nil
            let sleep = Double.random(in: 5...9)
            return HealthMetric(
                date: date,
                moodScore: mood,
                painLevel: pain,
                sleepHours: sleep,
                category: "General"
            )
        }.reversed()
    }

    static let privacySettings: [PrivacySetting] = [
        PrivacySetting(
            title: "Auto-Delete Audio",
            description: "Audio recordings are deleted immediately after transcription completes.",
            icon: "waveform.slash",
            isEnabled: true
        ),
        PrivacySetting(
            title: "On-Device Processing",
            description: "Process voice data locally when possible to minimize data transmission.",
            icon: "iphone.gen3",
            isEnabled: true
        ),
        PrivacySetting(
            title: "Share with Provider",
            description: "Allow your clinician to access structured SOAP notes from your sessions.",
            icon: "person.2.fill",
            isEnabled: false
        ),
        PrivacySetting(
            title: "Analytics Collection",
            description: "Help improve Habitus by sharing anonymized usage patterns.",
            icon: "chart.bar.fill",
            isEnabled: false
        ),
    ]
}
