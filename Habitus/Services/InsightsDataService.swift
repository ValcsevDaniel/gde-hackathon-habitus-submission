import Foundation
import SwiftUI

// MARK: - InsightSnapshot

/// Lightweight snapshot of all logged health data for the current time window.
/// Each array maps to a DB table; empty arrays signal "no data for this category".
struct InsightSnapshot {
    // Raw rows from DB
    var moods:          [[String: Any]] = []
    var sleep:          [[String: Any]] = []
    var weights:        [[String: Any]] = []
    var meals:          [[String: Any]] = []
    var fluids:         [[String: Any]] = []
    var activities:     [[String: Any]] = []
    var bloodPressure:  [[String: Any]] = []
    var bloodSugar:     [[String: Any]] = []
    var symptoms:       [[String: Any]] = []
    var urine:          [[String: Any]] = []
    var stool:          [[String: Any]] = []
    var menstruation:   [[String: Any]] = []

    // MARK: Convenience flags

    var hasAnyData: Bool {
        [moods, sleep, weights, meals, fluids,
         activities, bloodPressure, bloodSugar,
         symptoms, urine, stool, menstruation].contains { !$0.isEmpty }
    }

    /// True only if at least one meal has actual macro data logged.
    var hasMacroData: Bool {
        meals.contains { row in
            (row["protein_g"] as? Double ?? 0) > 0 ||
            (row["carbs_g"]   as? Double ?? 0) > 0 ||
            (row["fat_g"]     as? Double ?? 0) > 0
        }
    }

    /// Categories with at least one logged record.
    var availableCategories: [ToolChip.ChipCategory] {
        var cats: [ToolChip.ChipCategory] = []
        if !moods.isEmpty          { cats.append(.mood) }
        if !sleep.isEmpty          { cats.append(.sleep) }
        if !weights.isEmpty        { cats.append(.weight) }
        if !meals.isEmpty          { cats.append(.meal) }
        if !fluids.isEmpty         { cats.append(.fluid) }
        if !activities.isEmpty     { cats.append(.activity) }
        if !bloodPressure.isEmpty  { cats.append(.bloodPressure) }
        if !bloodSugar.isEmpty     { cats.append(.bloodSugar) }
        if !symptoms.isEmpty       { cats.append(.symptom) }
        if !urine.isEmpty          { cats.append(.urine) }
        if !stool.isEmpty          { cats.append(.stool) }
        if !menstruation.isEmpty   { cats.append(.menstruation) }
        return cats
    }

    // MARK: - Derived Typed Helpers

    struct MoodPoint: Identifiable {
        let id = UUID()
        let date: Date
        let score: Double
        let notes: String?
    }

    struct SleepPoint: Identifiable {
        let id = UUID()
        let date: Date
        let hours: Double?
        let restedness: Int?
        let wakeCount: Int?
    }

    struct WeightPoint: Identifiable {
        let id = UUID()
        let date: Date
        let kg: Double
    }

    struct BPPoint: Identifiable {
        let id = UUID()
        let date: Date
        let systole: Int?
        let diastole: Int?
    }

    struct BSPoint: Identifiable {
        let id = UUID()
        let date: Date
        let mmolL: Double
    }

    struct ActivityPoint: Identifiable {
        let id = UUID()
        let date: Date
        let name: String
        let durationMin: Int?
        let intensity: Int?
        let caloriesBurned: Double?
    }

    struct MacroDay: Identifiable {
        let id = UUID()
        let date: Date
        let calories: Double
        let protein: Double
        let carbs: Double
        let fat: Double
    }

    struct FluidDay: Identifiable {
        let id = UUID()
        let date: Date
        let totalMl: Double
    }

    // MARK: - Parsed Collections

    var moodPoints: [MoodPoint] {
        moods.compactMap { row in
            guard let ts = row["created_at"] as? String,
                  let date = sqlDate(ts),
                  let score = row["score"] as? Int64 else { return nil }
            return MoodPoint(date: date, score: Double(score),
                             notes: row["notes"] as? String)
        }
    }

    var sleepPoints: [SleepPoint] {
        sleep.compactMap { row in
            guard let ts = row["created_at"] as? String,
                  let date = sqlDate(ts) else { return nil }
            var hours: Double? = nil
            if let from = row["sleep_from"] as? String,
               let to   = row["sleep_to"] as? String,
               let fDate = isoDate(from), let tDate = isoDate(to) {
                hours = max(0, tDate.timeIntervalSince(fDate) / 3600)
            }
            return SleepPoint(
                date: date,
                hours: hours,
                restedness: (row["restedness"] as? Int64).map { Int($0) },
                wakeCount: (row["wake_count"] as? Int64).map { Int($0) }
            )
        }
    }

    var weightPoints: [WeightPoint] {
        weights.compactMap { row in
            guard let ts = row["created_at"] as? String,
                  let date = sqlDate(ts),
                  let kg = row["kg"] as? Double else { return nil }
            return WeightPoint(date: date, kg: kg)
        }
    }

    var bpPoints: [BPPoint] {
        bloodPressure.compactMap { row in
            guard let ts = row["created_at"] as? String,
                  let date = sqlDate(ts) else { return nil }
            return BPPoint(
                date: date,
                systole:  (row["systole"]  as? Int64).map { Int($0) },
                diastole: (row["diastole"] as? Int64).map { Int($0) }
            )
        }
    }

    var bsPoints: [BSPoint] {
        bloodSugar.compactMap { row in
            guard let ts = row["created_at"] as? String,
                  let date = sqlDate(ts),
                  let v = row["mmol_l"] as? Double else { return nil }
            return BSPoint(date: date, mmolL: v)
        }
    }

    var activityPoints: [ActivityPoint] {
        activities.compactMap { row in
            guard let ts = row["created_at"] as? String,
                  let date = sqlDate(ts) else { return nil }
            return ActivityPoint(
                date: date,
                name: row["name"] as? String ?? "Activity",
                durationMin: (row["duration_min"] as? Int64).map { Int($0) },
                intensity:   (row["intensity"]    as? Int64).map { Int($0) },
                caloriesBurned: row["calories_burned"] as? Double
            )
        }
    }

    var macrosByDay: [MacroDay] {
        var byDay: [String: (cal: Double, pro: Double, carbs: Double, fat: Double)] = [:]
        for row in meals {
            guard let ts = row["created_at"] as? String else { continue }
            let day = String(ts.prefix(10))
            var entry = byDay[day] ?? (0,0,0,0)
            entry.cal  += row["calories"]  as? Double ?? 0
            entry.pro  += row["protein_g"] as? Double ?? 0
            entry.carbs += row["carbs_g"]  as? Double ?? 0
            entry.fat  += row["fat_g"]     as? Double ?? 0
            byDay[day] = entry
        }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        return byDay.compactMap { (day, v) in
            guard let date = fmt.date(from: day) else { return nil }
            return MacroDay(date: date, calories: v.cal, protein: v.pro,
                            carbs: v.carbs, fat: v.fat)
        }.sorted { $0.date < $1.date }
    }

    struct ActivityDayTotal: Identifiable {
        let id = UUID()
        let date: Date
        let totalMinutes: Int
        let sessions: Int
    }

    var activityByDay: [ActivityDayTotal] {
        var byDay: [String: (minutes: Int, sessions: Int)] = [:]
        for row in activities {
            guard let ts = row["created_at"] as? String else { continue }
            let day = String(ts.prefix(10))
            let min = (row["duration_min"] as? Int64).map { Int($0) } ?? 0
            var entry = byDay[day] ?? (0, 0)
            entry.minutes  += min
            entry.sessions += 1
            byDay[day] = entry
        }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        return byDay.compactMap { (day, v) in
            guard let date = fmt.date(from: day) else { return nil }
            return ActivityDayTotal(date: date, totalMinutes: v.minutes, sessions: v.sessions)
        }.sorted { $0.date < $1.date }
    }

    var fluidByDay: [FluidDay] {
        var byDay: [String: Double] = [:]
        for row in fluids {
            guard let ts = row["created_at"] as? String else { continue }
            let day = String(ts.prefix(10))
            byDay[day, default: 0] += row["amount_ml"] as? Double ?? 0
        }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        return byDay.compactMap { (day, ml) in
            guard let date = fmt.date(from: day) else { return nil }
            return FluidDay(date: date, totalMl: ml)
        }.sorted { $0.date < $1.date }
    }

    // MARK: - Private date parsers

    private func sqlDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: s) ?? isoDate(s)
    }

    private func isoDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate,
                           .withColonSeparatorInTime, .withTimeZone]
        return f.date(from: s)
    }
}

// MARK: - InsightsDataService

@MainActor
class InsightsDataService: ObservableObject {
    @Published var snapshot = InsightSnapshot()
    @Published var isLoading = false

    private let db = DatabaseManager.shared

    func load(days: Int = 30) {
        isLoading = true
        snapshot = InsightSnapshot(
            moods:         db.getMoodHistory(days: days),
            sleep:         db.getSleepHistory(days: days),
            weights:       db.getWeightHistory(days: days),
            meals:         db.getMealHistory(days: days),
            fluids:        db.getFluidHistory(days: days),
            activities:    db.getActivityHistory(days: days),
            bloodPressure: db.getBloodPressureHistory(days: days),
            bloodSugar:    db.getBloodSugarHistory(days: days),
            symptoms:      db.getSymptomHistory(days: days),
            urine:         db.getUrineHistory(days: days),
            stool:         db.getStoolHistory(days: days),
            menstruation:  db.getMenstruationHistory(days: days)
        )
        isLoading = false
    }
}
