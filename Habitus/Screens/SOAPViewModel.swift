import Foundation
import SwiftUI

// MARK: - Session Summary (lightweight row for the picker)

struct SessionSummary: Identifiable {
    let id: String          // session_id
    let date: Date
    let entityCount: Int
    let inputType: String
}

// MARK: - SOAPViewModel

@MainActor
class SOAPViewModel: ObservableObject {
    @Published var sessions: [SessionSummary] = []
    @Published var selectedResult: SessionResult?
    @Published var selectedId: String?
    @Published var isLoading = false

    private let db = DatabaseManager.shared

    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime,
                           .withDashSeparatorInDate,
                           .withColonSeparatorInTime,
                           .withTimeZone]
        return f
    }()

    // Simpler fallback — SQLite stores dates as "YYYY-MM-DD HH:MM:SS"
    private let sqlFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    // MARK: - Public API

    /// Load the session list and auto-select the most recent one.
    /// All SQLite work is dispatched to a background task so the main thread is never blocked.
    func loadSessions(preselectedId: String? = nil) {
        guard !isLoading else { return }
        isLoading = true

        let dbRef     = db
        let iso       = isoFormatter
        let sql       = sqlFormatter

        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }

            // ── 1. Fetch session list (expensive COUNT query) off-thread ───────
            let rows    = dbRef.getCompletedSessions(limit: 30)
            let summaries: [SessionSummary] = rows.compactMap { row in
                guard let sid = row["id"] as? String else { return nil }
                let tsRaw = row["timestamp"] as? String ?? ""
                let date  = iso.date(from: tsRaw) ?? sql.date(from: tsRaw) ?? Date()
                let count = Int(row["entity_count"] as? Int64 ?? 0)
                let type  = row["input_type"] as? String ?? "text"
                return SessionSummary(id: sid, date: date, entityCount: count, inputType: type)
            }

            // ── 2. Determine which session to open ────────────────────────────
            let targetId = preselectedId ?? summaries.first?.id

            // ── 3. Hydrate the selected session (also off-thread) ─────────────
            var initialResult: SessionResult? = nil
            if let tid = targetId {
                initialResult = dbRef.loadSessionResult(for: tid)
            }

            // ── 4. Push back to main thread for UI update ─────────────────────
            await MainActor.run { [weak self] in
                guard let self else { return }
                withAnimation(.easeInOut(duration: 0.22)) {
                    self.sessions       = summaries
                    self.selectedId     = targetId
                    self.selectedResult = initialResult
                    self.isLoading      = false
                }
            }
        }
    }

    /// Select a session by id and hydrate the full result (off main thread).
    func select(id: String) {
        guard selectedId != id else { return }
        selectedId = id
        isLoading  = true

        let dbRef = db
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            let result = dbRef.loadSessionResult(for: id)
            await MainActor.run { [weak self] in
                guard let self else { return }
                withAnimation(.easeInOut(duration: 0.22)) {
                    self.selectedResult = result
                    self.isLoading      = false
                }
            }
        }
    }

    /// Call after a fresh session completes to refresh the list and jump to it.
    func refresh(selectingId newId: String? = nil) {
        // Reset isLoading guard so a fresh fetch always runs
        isLoading = false
        loadSessions(preselectedId: newId)
    }

    // MARK: - Session Deletion

    /// Deletes the session from SQLite and removes it from the UI list.
    func deleteSession(id: String) {
        DatabaseManager.shared.deleteSession(sessionId: id)
        sessions.removeAll { $0.id == id }
        if selectedId == id {
            selectedResult = nil
            selectedId = sessions.first?.id
            if let newId = selectedId {
                select(id: newId)
            }
        }
    }

    // MARK: - Structured Log Editing

    /// Persists an edited StructuredLog to SQLite and updates selectedResult in-memory.
    func saveLog(_ log: StructuredLog) {
        let db = DatabaseManager.shared
        switch log {
        case .sleep(let v):
            db.updateSleepRecord(id: v.id, sleepFrom: v.sleepFrom, sleepTo: v.sleepTo,
                                  wakeCount: v.wakeCount, restedness: v.restedness)
        case .mood(let v):
            db.updateMoodRecord(id: v.id, score: v.score, notes: v.notes, loggedAt: v.loggedAt)
        case .weight(let v):
            db.updateWeightRecord(id: v.id, kg: v.kg, measuredAt: v.measuredAt)
        case .meal(let v):
            db.updateMealRecord(id: v.id, name: v.name, eatenAt: v.eatenAt,
                                 calories: v.calories, protein: v.protein, carbs: v.carbs,
                                 sugars: v.sugars, fat: v.fat, saturatedFat: v.saturatedFat)
        case .fluid(let v):
            db.updateFluidRecord(id: v.id, type: v.type, amountMl: v.amountMl, consumedAt: v.consumedAt)
        case .medication(let v):
            db.updateMedicationRecord(id: v.id, name: v.name, amountMg: v.amountMg, takenAt: v.takenAt)
        case .activity(let v):
            db.updateActivityRecord(id: v.id, name: v.name, durationMin: v.durationMin,
                                     performedAt: v.performedAt, intensity: v.intensity,
                                     caloriesBurned: v.caloriesBurned)
        case .bloodPressure(let v):
            db.updateBloodPressureRecord(id: v.id, systole: v.systole, diastole: v.diastole,
                                          measuredAt: v.measuredAt)
        case .bloodSugar(let v):
            db.updateBloodSugarRecord(id: v.id, mmolL: v.mmolL, measuredAt: v.measuredAt)
        case .urine(let v):
            db.updateUrineRecord(id: v.id, loggedAt: v.loggedAt, colorScore: v.colorScore)
        case .stool(let v):
            db.updateStoolRecord(id: v.id, loggedAt: v.loggedAt, hardness: v.hardness, darkness: v.darkness)
        case .menstruation(let v):
            db.updateMenstruationRecord(id: v.id, startedOn: v.startedOn, endedOn: v.endedOn,
                                         intensity: v.intensity, painLevel: v.painLevel)
        }

        // Update in-memory so the UI reflects the change instantly
        if let idx = selectedResult?.structuredLogs.firstIndex(where: { $0.id == log.id }) {
            selectedResult?.structuredLogs[idx] = log
        }
    }
}
