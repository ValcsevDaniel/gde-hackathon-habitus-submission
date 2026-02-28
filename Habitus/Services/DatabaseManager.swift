import Foundation
import SQLite3

// MARK: - DatabaseManager

/// Singleton SQLite manager for the Habitus diary database.
/// All diary data is persisted locally. This is the single source of truth for the app.
final class DatabaseManager {
    static let shared = DatabaseManager()

    private var db: OpaquePointer?
    private let dbName = "habitus.sqlite3"

    private init() {
        openDatabase()
        createTables()
        runMigrations()
    }

    deinit {
        sqlite3_close(db)
    }

    // MARK: - Database Setup

    private func openDatabase() {
        let fileURL = getDocumentsDirectory().appendingPathComponent(dbName)
        if sqlite3_open(fileURL.path, &db) != SQLITE_OK {
            print("❌ DatabaseManager: Failed to open database at \(fileURL.path)")
        } else {
            print("✅ DatabaseManager: Opened database at \(fileURL.path)")
            execute("PRAGMA journal_mode=WAL;")
            execute("PRAGMA foreign_keys=ON;")
        }
    }

    // MARK: - Schema Migrations
    //
    // How to add a new migration:
    //   1. Append a new Migration(...) entry to the `migrations` array below.
    //   2. Give it the next sequential version number.
    //   3. Add the SQL statements that transform the schema.
    //
    // Rules:
    //   • Never edit or reorder existing migration entries — only append.
    //   • Each migration runs exactly once per device (tracked via PRAGMA user_version).
    //   • If a migration's SQL fails, the version is NOT bumped and an error is printed.

    private struct Migration {
        let version: Int32
        let label: String
        let steps: [String]
    }

    /// Ordered list of all schema migrations ever applied to this database.
    /// The baseline schema is defined by createTables() above (v0).
    /// Append new entries at the bottom; never modify existing ones.
    private let migrations: [Migration] = [

        // ── Add future migrations here, starting at v1 ────────────────────────
        // Example:
        // Migration(version: 1, label: "add notes to weight_records", steps: [
        //     "ALTER TABLE weight_records ADD COLUMN notes TEXT;"
        // ]),

    ]

    private func currentSchemaVersion() -> Int32 {
        // PRAGMA user_version returns a single row with one integer column.
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "PRAGMA user_version;", -1, &stmt, nil) == SQLITE_OK,
              sqlite3_step(stmt) == SQLITE_ROW
        else { return 0 }
        return sqlite3_column_int(stmt, 0)
    }

    private func setSchemaVersion(_ version: Int32) {
        // user_version cannot be set via parameter binding — use string interpolation.
        execute("PRAGMA user_version = \(version);")
    }

    private func runMigrations() {
        let current = currentSchemaVersion()
        let pending = migrations.filter { $0.version > current }

        guard !pending.isEmpty else {
            print("✅ DatabaseManager: Schema is up-to-date (v\(current))")
            return
        }

        for migration in pending.sorted(by: { $0.version < $1.version }) {
            print("⬆️  DatabaseManager: Applying migration v\(migration.version) — \(migration.label)")
            var allSucceeded = true
            for sql in migration.steps {
                var stmt: OpaquePointer?
                let prepareResult = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
                if prepareResult != SQLITE_OK {
                    let error = String(cString: sqlite3_errmsg(db))
                    print("❌ DatabaseManager migration v\(migration.version) prepare error: \(error)\n   SQL: \(sql)")
                    allSucceeded = false
                    sqlite3_finalize(stmt)
                    break
                }
                let stepResult = sqlite3_step(stmt)
                sqlite3_finalize(stmt)
                if stepResult != SQLITE_DONE && stepResult != SQLITE_ROW {
                    let error = String(cString: sqlite3_errmsg(db))
                    print("❌ DatabaseManager migration v\(migration.version) step error: \(error)\n   SQL: \(sql)")
                    allSucceeded = false
                    break
                }
            }
            if allSucceeded {
                setSchemaVersion(migration.version)
                print("✅ DatabaseManager: Migration v\(migration.version) applied — schema now at v\(migration.version)")
            } else {
                print("⛔ DatabaseManager: Migration v\(migration.version) FAILED — stopping migration chain")
                break
            }
        }
    }

    private func createTables() {
        let tables = [
            // ── Sessions ──────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS sessions (
                id TEXT PRIMARY KEY,
                timestamp TEXT NOT NULL,
                transcript TEXT,
                input_type TEXT NOT NULL DEFAULT 'text',
                duration_seconds REAL DEFAULT 0,
                status TEXT NOT NULL DEFAULT 'active',
                created_at TEXT NOT NULL DEFAULT (datetime('now'))
            );
            """,

            // ── Moods ─────────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS moods (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                score INTEGER NOT NULL CHECK(score BETWEEN 1 AND 10),
                logged_at TEXT,
                notes TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Weight ────────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS weight_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                kg REAL,
                measured_at TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Sleep ─────────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS sleep_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                sleep_from TEXT,
                sleep_to TEXT,
                wake_count INTEGER,
                restedness INTEGER CHECK(restedness BETWEEN 1 AND 10),
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Menstruation ──────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS menstruation_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                started_on TEXT,
                ended_on TEXT,
                intensity INTEGER CHECK(intensity BETWEEN 0 AND 10),
                pain_level INTEGER CHECK(pain_level BETWEEN 0 AND 10),
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Medications ───────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS medication_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                name TEXT,
                amount_mg REAL,
                taken_at TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Meals ─────────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS meals (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                name TEXT NOT NULL,
                eaten_at TEXT,
                calories REAL,
                protein_g REAL,
                carbs_g REAL,
                sugars_g REAL,
                fat_g REAL,
                saturated_fat_g REAL,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Fluids ────────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS fluid_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                type TEXT,
                amount_ml REAL,
                consumed_at TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Vitamins ──────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS vitamin_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                name TEXT,
                taken_at TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Physical Activity ─────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS activity_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                name TEXT,
                duration_min INTEGER,
                performed_at TEXT,
                intensity INTEGER CHECK(intensity BETWEEN 1 AND 10),
                calories_burned REAL,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Blood Pressure ────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS blood_pressure_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                systole INTEGER,
                diastole INTEGER,
                measured_at TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Blood Sugar ───────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS blood_sugar_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                mmol_l REAL,
                measured_at TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Urine ─────────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS urine_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                logged_at TEXT,
                color_score INTEGER CHECK(color_score BETWEEN 1 AND 10),
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Stool ─────────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS stool_records (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                logged_at TEXT,
                hardness INTEGER CHECK(hardness BETWEEN 1 AND 10),
                darkness INTEGER CHECK(darkness BETWEEN 1 AND 10),
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Symptoms (retained) ───────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS symptoms (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                timestamp TEXT NOT NULL,
                name TEXT NOT NULL,
                severity INTEGER NOT NULL CHECK(severity BETWEEN 1 AND 10),
                duration TEXT,
                body_area TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Events (retained) ─────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS events (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                timestamp TEXT NOT NULL,
                type TEXT NOT NULL,
                title TEXT NOT NULL,
                description TEXT,
                metadata_json TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── SOAP Notes ────────────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS soap_notes (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                subjective TEXT NOT NULL,
                objective_json TEXT NOT NULL,
                assessment TEXT NOT NULL,
                plan_json TEXT NOT NULL,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """,

            // ── Medical Entities ──────────────────────────────────────────────────
            """
            CREATE TABLE IF NOT EXISTS medical_entities (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL,
                text TEXT NOT NULL,
                category TEXT NOT NULL,
                confidence REAL NOT NULL DEFAULT 0.0,
                linked_code TEXT,
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                FOREIGN KEY (session_id) REFERENCES sessions(id)
            );
            """
        ]

        for sql in tables {
            execute(sql)
        }
    }

    // MARK: - Core Execute / Query

    @discardableResult
    func execute(_ sql: String, params: [Any?] = []) -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            let error = String(cString: sqlite3_errmsg(db))
            print("❌ SQL prepare error: \(error)\n   SQL: \(sql)")
            return false
        }

        bindParams(statement: statement, params: params)

        let result = sqlite3_step(statement)
        if result != SQLITE_DONE && result != SQLITE_ROW {
            let error = String(cString: sqlite3_errmsg(db))
            print("❌ SQL execute error: \(error)\n   SQL: \(sql)")
        }

        sqlite3_finalize(statement)
        return result == SQLITE_DONE || result == SQLITE_ROW
    }

    func query(_ sql: String, params: [Any?] = []) -> [[String: Any]] {
        var statement: OpaquePointer?
        var results: [[String: Any]] = []

        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            let error = String(cString: sqlite3_errmsg(db))
            print("❌ SQL query error: \(error)\n   SQL: \(sql)")
            return []
        }

        bindParams(statement: statement, params: params)

        let columnCount = sqlite3_column_count(statement)

        while sqlite3_step(statement) == SQLITE_ROW {
            var row: [String: Any] = [:]
            for i in 0..<columnCount {
                let name = String(cString: sqlite3_column_name(statement, i))
                switch sqlite3_column_type(statement, i) {
                case SQLITE_INTEGER:
                    row[name] = sqlite3_column_int64(statement, i)
                case SQLITE_FLOAT:
                    row[name] = sqlite3_column_double(statement, i)
                case SQLITE_TEXT:
                    if let cString = sqlite3_column_text(statement, i) {
                        row[name] = String(cString: cString)
                    }
                case SQLITE_NULL:
                    row[name] = NSNull()
                default:
                    break
                }
            }
            results.append(row)
        }

        sqlite3_finalize(statement)
        return results
    }

    // MARK: - Param Binding

    private func bindParams(statement: OpaquePointer?, params: [Any?]) {
        for (index, param) in params.enumerated() {
            let i = Int32(index + 1)
            if param == nil {
                sqlite3_bind_null(statement, i)
            } else if let val = param as? String {
                sqlite3_bind_text(statement, i, (val as NSString).utf8String, -1,
                                  unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else if let val = param as? Int {
                sqlite3_bind_int64(statement, i, Int64(val))
            } else if let val = param as? Int64 {
                sqlite3_bind_int64(statement, i, val)
            } else if let val = param as? Double {
                sqlite3_bind_double(statement, i, val)
            } else {
                sqlite3_bind_text(statement, i, ("\(param!)" as NSString).utf8String, -1,
                                  unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
        }
    }

    // MARK: - Helpers

    private func getDocumentsDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    // MARK: - Session Operations

    func createSession(id: String, transcript: String?, inputType: String, duration: Double = 0) {
        let sql = """
            INSERT INTO sessions (id, timestamp, transcript, input_type, duration_seconds)
            VALUES (?, datetime('now'), ?, ?, ?);
        """
        execute(sql, params: [id, transcript, inputType, duration])
    }

    func updateSessionTranscript(sessionId: String, transcript: String) {
        execute("UPDATE sessions SET transcript = ? WHERE id = ?;", params: [transcript, sessionId])
    }

    func completeSession(sessionId: String) {
        execute("UPDATE sessions SET status = 'completed' WHERE id = ?;", params: [sessionId])
    }

    func getRecentSessions(limit: Int = 10) -> [[String: Any]] {
        let sql = """
            SELECT s.*,
                   (SELECT COUNT(*) FROM moods WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM weight_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM sleep_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM menstruation_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM medication_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM meals WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM fluid_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM vitamin_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM activity_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM blood_pressure_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM blood_sugar_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM urine_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM stool_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM symptoms WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM events WHERE session_id = s.id) as entity_count
            FROM sessions s
            ORDER BY s.timestamp DESC
            LIMIT ?;
        """
        return query(sql, params: [limit])
    }

    // MARK: - Insert Operations (called by AgentService tool execution)

    func insertMood(id: String, sessionId: String, score: Int, loggedAt: String?, notes: String?) {
        let sql = """
            INSERT INTO moods (id, session_id, score, logged_at, notes)
            VALUES (?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, score, loggedAt, notes])
    }

    func insertWeight(id: String, sessionId: String, kg: Double?, measuredAt: String?) {
        let sql = """
            INSERT INTO weight_records (id, session_id, kg, measured_at)
            VALUES (?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, kg, measuredAt])
    }

    func insertSleep(id: String, sessionId: String,
                     sleepFrom: String?, sleepTo: String?,
                     wakeCount: Int?, restedness: Int?) {
        let sql = """
            INSERT INTO sleep_records (id, session_id, sleep_from, sleep_to, wake_count, restedness)
            VALUES (?, ?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, sleepFrom, sleepTo, wakeCount, restedness])
    }

    func insertMenstruation(id: String, sessionId: String,
                            startedOn: String?, endedOn: String?,
                            intensity: Int?, painLevel: Int?) {
        let sql = """
            INSERT INTO menstruation_records (id, session_id, started_on, ended_on, intensity, pain_level)
            VALUES (?, ?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, startedOn, endedOn, intensity, painLevel])
    }

    func insertMedication(id: String, sessionId: String,
                          name: String?, amountMg: Double?, takenAt: String?) {
        let sql = """
            INSERT INTO medication_records (id, session_id, name, amount_mg, taken_at)
            VALUES (?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, name, amountMg, takenAt])
    }

    func insertMeal(id: String, sessionId: String,
                    name: String,
                    eatenAt: String?,
                    calories: Double?,
                    protein: Double?,
                    carbs: Double?,
                    sugars: Double?,
                    fat: Double?,
                    saturatedFat: Double?) {
        let sql = """
            INSERT INTO meals
                (id, session_id, name, eaten_at, calories, protein_g, carbs_g, sugars_g, fat_g, saturated_fat_g)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, name, eatenAt, calories, protein, carbs, sugars, fat, saturatedFat])
    }

    func insertFluid(id: String, sessionId: String,
                     type: String?, amountMl: Double?, consumedAt: String?) {
        let sql = """
            INSERT INTO fluid_records (id, session_id, type, amount_ml, consumed_at)
            VALUES (?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, type, amountMl, consumedAt])
    }

    func insertVitamin(id: String, sessionId: String, name: String?, takenAt: String?) {
        let sql = """
            INSERT INTO vitamin_records (id, session_id, name, taken_at)
            VALUES (?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, name, takenAt])
    }

    func insertActivity(id: String, sessionId: String,
                        name: String?,
                        durationMin: Int?,
                        performedAt: String?,
                        intensity: Int?,
                        caloriesBurned: Double?) {
        let sql = """
            INSERT INTO activity_records
                (id, session_id, name, duration_min, performed_at, intensity, calories_burned)
            VALUES (?, ?, ?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, name, durationMin, performedAt, intensity, caloriesBurned])
    }

    func insertBloodPressure(id: String, sessionId: String,
                             systole: Int?, diastole: Int?, measuredAt: String?) {
        let sql = """
            INSERT INTO blood_pressure_records (id, session_id, systole, diastole, measured_at)
            VALUES (?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, systole, diastole, measuredAt])
    }

    func insertBloodSugar(id: String, sessionId: String, mmolL: Double?, measuredAt: String?) {
        let sql = """
            INSERT INTO blood_sugar_records (id, session_id, mmol_l, measured_at)
            VALUES (?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, mmolL, measuredAt])
    }

    func insertUrine(id: String, sessionId: String, loggedAt: String?, colorScore: Int?) {
        let sql = """
            INSERT INTO urine_records (id, session_id, logged_at, color_score)
            VALUES (?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, loggedAt, colorScore])
    }

    func insertStool(id: String, sessionId: String,
                     loggedAt: String?, hardness: Int?, darkness: Int?) {
        let sql = """
            INSERT INTO stool_records (id, session_id, logged_at, hardness, darkness)
            VALUES (?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, loggedAt, hardness, darkness])
    }

    // ── Legacy inserts (retained) ─────────────────────────────────────────────

    func insertSymptom(id: String, sessionId: String,
                       name: String, severity: Int,
                       duration: String?, bodyArea: String?) {
        let sql = """
            INSERT INTO symptoms (id, session_id, timestamp, name, severity, duration, body_area)
            VALUES (?, ?, datetime('now'), ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, name, severity, duration, bodyArea])
    }

    func insertEvent(id: String, sessionId: String,
                     type: String, title: String,
                     description: String?, metadataJson: String?) {
        let sql = """
            INSERT INTO events (id, session_id, timestamp, type, title, description, metadata_json)
            VALUES (?, ?, datetime('now'), ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, type, title, description, metadataJson])
    }

    func insertSOAPNote(id: String, sessionId: String,
                        subjective: String, objectiveJson: String,
                        assessment: String, planJson: String) {
        let sql = """
            INSERT INTO soap_notes (id, session_id, subjective, objective_json, assessment, plan_json)
            VALUES (?, ?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, subjective, objectiveJson, assessment, planJson])
    }

    func insertMedicalEntity(id: String, sessionId: String,
                             text: String, category: String,
                             confidence: Double, linkedCode: String?) {
        let sql = """
            INSERT INTO medical_entities (id, session_id, text, category, confidence, linked_code)
            VALUES (?, ?, ?, ?, ?, ?);
        """
        execute(sql, params: [id, sessionId, text, category, confidence, linkedCode])
    }

    // MARK: - Query Operations (used by views & SOAP generation)

    func getSessionSOAPNote(sessionId: String) -> [String: Any]? {
        query("SELECT * FROM soap_notes WHERE session_id = ? ORDER BY created_at DESC LIMIT 1;",
              params: [sessionId]).first
    }

    func getSessionEntities(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM medical_entities WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionMoods(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM moods WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getMoodHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM moods
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getSleepHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM sleep_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getSymptomHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM symptoms
            WHERE timestamp >= datetime('now', '-\(days) days')
            ORDER BY timestamp ASC;
        """)
    }

    func getMealHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM meals
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getBloodPressureHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM blood_pressure_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getBloodSugarHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM blood_sugar_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getActivityHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM activity_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getWeightHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM weight_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getFluidHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM fluid_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getMenstruationHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM menstruation_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getUrineHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM urine_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    func getStoolHistory(days: Int = 30) -> [[String: Any]] {
        query("""
            SELECT * FROM stool_records
            WHERE created_at >= datetime('now', '-\(days) days')
            ORDER BY created_at ASC;
        """)
    }

    // MARK: - Session History (for SOAP tab)

    /// Returns the most recent completed sessions with their entity counts.
    func getCompletedSessions(limit: Int = 20) -> [[String: Any]] {
        let sql = """
            SELECT s.*,
                   (SELECT COUNT(*) FROM moods WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM weight_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM sleep_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM menstruation_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM medication_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM meals WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM fluid_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM vitamin_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM activity_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM blood_pressure_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM blood_sugar_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM urine_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM stool_records WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM symptoms WHERE session_id = s.id) +
                   (SELECT COUNT(*) FROM events WHERE session_id = s.id) as entity_count
            FROM sessions s
            WHERE s.status = 'completed'
            ORDER BY s.timestamp DESC
            LIMIT ?;
        """
        return query(sql, params: [limit])
    }

    /// Reconstructs a full `SessionResult` from what was persisted for a given session.
    /// Steps are not stored, so the returned result has an empty steps array.
    func loadSessionResult(for sessionId: String) -> SessionResult? {
        // 1. Fetch session row
        guard let sessionRow = query(
            "SELECT * FROM sessions WHERE id = ? LIMIT 1;",
            params: [sessionId]
        ).first else { return nil }

        let transcript = sessionRow["transcript"] as? String ?? ""

        // 2. Fetch SOAP note
        var soapNote: SOAPNote? = nil
        if let soapRow = getSessionSOAPNote(sessionId: sessionId) {
            let subjective  = soapRow["subjective"]    as? String ?? transcript
            let assessment  = soapRow["assessment"]    as? String ?? ""
            let objectiveJS = soapRow["objective_json"] as? String ?? "[]"
            let planJS      = soapRow["plan_json"]      as? String ?? "[]"

            // Decode objective metrics from JSON
            var objectiveMetrics: [ObjectiveMetric] = []
            if let data = objectiveJS.data(using: .utf8),
               let arr  = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] {
                objectiveMetrics = arr.map { dict in
                    ObjectiveMetric(
                        label: dict["label"] ?? "",
                        value: dict["value"] ?? "",
                        icon:  dict["icon"]  ?? "circle"
                    )
                }
            }

            // Decode plan from JSON
            var plan: [String] = []
            if let data = planJS.data(using: .utf8),
               let arr  = try? JSONSerialization.jsonObject(with: data) as? [String] {
                plan = arr
            }

            soapNote = SOAPNote(
                subjective: subjective,
                objective:  objectiveMetrics,
                assessment: assessment,
                plan:       plan
            )
        }

        // 3. Build ToolChips from medical_entities
        let entityRows = getSessionEntities(sessionId: sessionId)
        var toolChips: [ToolChip] = []
        for row in entityRows {
            let text     = row["text"]     as? String ?? ""
            let category = row["category"] as? String ?? ""
            let chipCat  = chipCategory(from: category)
            toolChips.append(ToolChip(label: text, category: chipCat, value: nil))
        }

        // 4. If no entities were stored, derive chips from objective metrics
        if toolChips.isEmpty, let soap = soapNote {
            toolChips = soap.objective.map { metric in
                ToolChip(label: "\(metric.label): \(metric.value)",
                         category: chipCategory(from: metric.label),
                         value: metric.value)
            }
        }

        // 4. Build structured logs from every domain table
        let isoFmt: ISO8601DateFormatter = {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate,
                               .withColonSeparatorInTime, .withTimeZone]
            return f
        }()
        // Also accept simple SQLite datetime format
        let sqlFmt: DateFormatter = {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd HH:mm:ss"
            f.locale = Locale(identifier: "en_US_POSIX")
            return f
        }()
        func parseDate(_ raw: String?) -> Date? {
            guard let s = raw else { return nil }
            return isoFmt.date(from: s) ?? sqlFmt.date(from: s)
               ?? DateFormatter().date(from: s)
        }

        var structuredLogs: [StructuredLog] = []

        // Sleep
        for row in getSessionSleepLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.sleep(SleepLog(
                id: id,
                sleepFrom: parseDate(row["sleep_from"] as? String),
                sleepTo:   parseDate(row["sleep_to"] as? String),
                wakeCount: (row["wake_count"] as? Int64).map { Int($0) },
                restedness: (row["restedness"] as? Int64).map { Int($0) }
            )))
        }
        // Mood
        for row in getSessionMoods(sessionId: sessionId) {
            guard let id = row["id"] as? String,
                  let score = row["score"] as? Int64 else { continue }
            structuredLogs.append(.mood(MoodLog(
                id: id, score: Int(score),
                notes: row["notes"] as? String,
                loggedAt: parseDate(row["logged_at"] as? String)
            )))
        }
        // Weight
        for row in getSessionWeightLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.weight(WeightLog(
                id: id,
                kg: row["kg"] as? Double,
                measuredAt: parseDate(row["measured_at"] as? String)
            )))
        }
        // Meals
        for row in getSessionMealLogs(sessionId: sessionId) {
            guard let id   = row["id"] as? String,
                  let name = row["name"] as? String else { continue }
            structuredLogs.append(.meal(MealLog(
                id: id, name: name,
                eatenAt:  parseDate(row["eaten_at"] as? String),
                calories: row["calories"]        as? Double,
                protein:  row["protein_g"]       as? Double,
                carbs:    row["carbs_g"]         as? Double,
                sugars:   row["sugars_g"]        as? Double,
                fat:      row["fat_g"]           as? Double,
                saturatedFat: row["saturated_fat_g"] as? Double
            )))
        }
        // Fluid
        for row in getSessionFluidLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.fluid(FluidLog(
                id: id,
                type: row["type"] as? String,
                amountMl: row["amount_ml"] as? Double,
                consumedAt: parseDate(row["consumed_at"] as? String)
            )))
        }
        // Medication
        for row in getSessionMedicationLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.medication(MedicationLog(
                id: id,
                name: row["name"] as? String,
                amountMg: row["amount_mg"] as? Double,
                takenAt: parseDate(row["taken_at"] as? String)
            )))
        }
        // Activity
        for row in getSessionActivityLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.activity(ActivityLog(
                id: id,
                name: row["name"] as? String,
                durationMin: (row["duration_min"] as? Int64).map { Int($0) },
                performedAt: parseDate(row["performed_at"] as? String),
                intensity:   (row["intensity"] as? Int64).map { Int($0) },
                caloriesBurned: row["calories_burned"] as? Double
            )))
        }
        // Blood Pressure
        for row in getSessionBloodPressureLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.bloodPressure(BloodPressureLog(
                id: id,
                systole:  (row["systole"]  as? Int64).map { Int($0) },
                diastole: (row["diastole"] as? Int64).map { Int($0) },
                measuredAt: parseDate(row["measured_at"] as? String)
            )))
        }
        // Blood Sugar
        for row in getSessionBloodSugarLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.bloodSugar(BloodSugarLog(
                id: id,
                mmolL: row["mmol_l"] as? Double,
                measuredAt: parseDate(row["measured_at"] as? String)
            )))
        }
        // Urine
        for row in getSessionUrineRecords(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.urine(UrineLog(
                id: id,
                loggedAt:   parseDate(row["logged_at"] as? String),
                colorScore: (row["color_score"] as? Int64).map { Int($0) }
            )))
        }
        // Stool
        for row in getSessionStoolRecords(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.stool(StoolLog(
                id: id,
                loggedAt: parseDate(row["logged_at"] as? String),
                hardness: (row["hardness"] as? Int64).map { Int($0) },
                darkness: (row["darkness"] as? Int64).map { Int($0) }
            )))
        }
        // Menstruation
        for row in getSessionMenstruationLogs(sessionId: sessionId) {
            guard let id = row["id"] as? String else { continue }
            structuredLogs.append(.menstruation(MenstruationLog(
                id: id,
                startedOn: parseDate(row["started_on"] as? String),
                endedOn:   parseDate(row["ended_on"]   as? String),
                intensity: (row["intensity"]  as? Int64).map { Int($0) },
                painLevel: (row["pain_level"] as? Int64).map { Int($0) }
            )))
        }

        return SessionResult(
            sessionId:      sessionId,
            transcript:     transcript,
            steps:          [],
            soapNote:       soapNote,
            toolChips:      toolChips,
            structuredLogs: structuredLogs,
            success:        true,
            errorMessage:   nil
        )
    }

    /// Maps a text category string (from DB) to a ChipCategory.
    private func chipCategory(from raw: String) -> ToolChip.ChipCategory {
        switch raw.lowercased() {
        case "mood":            return .mood
        case "weight":          return .weight
        case "sleep":           return .sleep
        case "menstruation":    return .menstruation
        case "medication":      return .medication
        case "meal", "food":    return .meal
        case "fluid":           return .fluid
        case "vitamin":         return .vitamin
        case "activity":        return .activity
        case "blood pressure":  return .bloodPressure
        case "blood sugar":     return .bloodSugar
        case "urine":           return .urine
        case "stool":           return .stool
        case "symptom":         return .symptom
        case "trigger":         return .trigger
        case "vital":           return .vital
        case "severity":        return .severity
        case "duration":        return .duration
        default:                return .symptom
        }
    }

    /// Aggregate health metrics for the analytics view
    func getHealthMetrics(days: Int = 30) -> [HealthMetric] {
        let moodRows    = getMoodHistory(days: days)
        let sleepRows   = getSleepHistory(days: days)
        let symptomRows = getSymptomHistory(days: days)

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"

        var metricsByDay: [String: (mood: Double?, pain: Double?, sleep: Double?)] = [:]

        for row in moodRows {
            if let ts = row["created_at"] as? String {
                let dayKey = String(ts.prefix(10))
                var entry = metricsByDay[dayKey] ?? (nil, nil, nil)
                entry.mood = Double(row["score"] as? Int64 ?? 0)
                metricsByDay[dayKey] = entry
            }
        }

        for row in sleepRows {
            // Derive approximate hours from sleep_from / sleep_to if available
            if let fromStr = row["sleep_from"] as? String,
               let toStr   = row["sleep_to"] as? String {
                let fmt = ISO8601DateFormatter()
                fmt.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate,
                                     .withColonSeparatorInTime, .withTimeZone]
                if let fromDate = fmt.date(from: fromStr),
                   let toDate   = fmt.date(from: toStr) {
                    let hours  = toDate.timeIntervalSince(fromDate) / 3600.0
                    let dayKey = String(fromStr.prefix(10))
                    var entry  = metricsByDay[dayKey] ?? (nil, nil, nil)
                    entry.sleep = max(0, hours)
                    metricsByDay[dayKey] = entry
                }
            } else if let ts = row["created_at"] as? String {
                // No from/to — just mark the day as having a sleep record
                let dayKey = String(ts.prefix(10))
                var entry = metricsByDay[dayKey] ?? (nil, nil, nil)
                entry.sleep = entry.sleep ?? 7.0  // unknown duration placeholder
                metricsByDay[dayKey] = entry
            }
        }

        for row in symptomRows {
            if let ts = row["timestamp"] as? String {
                let dayKey = String(ts.prefix(10))
                var entry = metricsByDay[dayKey] ?? (nil, nil, nil)
                entry.pain = Double(row["severity"] as? Int64 ?? 0)
                metricsByDay[dayKey] = entry
            }
        }

        return metricsByDay.compactMap { (dayKey, values) in
            guard let date = dayFormatter.date(from: dayKey) else { return nil }
            return HealthMetric(
                date: date,
                moodScore: values.mood ?? 5.0,
                painLevel: values.pain,
                sleepHours: values.sleep,
                category: "Diary"
            )
        }.sorted { $0.date < $1.date }
    }

    // MARK: - Session Deletion

    /// Cascade-deletes all rows belonging to `sessionId` then removes the session itself.
    func deleteSession(sessionId: String) {
        let childTables = [
            "moods", "weight_records", "sleep_records",
            "menstruation_records", "medication_records", "meals",
            "fluid_records", "vitamin_records", "activity_records",
            "blood_pressure_records", "blood_sugar_records",
            "urine_records", "stool_records",
            "symptoms", "events", "soap_notes", "medical_entities"
        ]
        for table in childTables {
            execute("DELETE FROM \(table) WHERE session_id = ?;", params: [sessionId])
        }
        execute("DELETE FROM sessions WHERE id = ?;", params: [sessionId])
    }

    // MARK: - Per-Category Session Fetch

    func getSessionSleepLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM sleep_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionWeightLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM weight_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionMealLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM meals WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionFluidLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM fluid_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionMedicationLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM medication_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionActivityLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM activity_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionBloodPressureLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM blood_pressure_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionBloodSugarLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM blood_sugar_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionUrineRecords(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM urine_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionStoolRecords(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM stool_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    func getSessionMenstruationLogs(sessionId: String) -> [[String: Any]] {
        query("SELECT * FROM menstruation_records WHERE session_id = ? ORDER BY created_at;",
              params: [sessionId])
    }

    // MARK: - Per-Record Update (called by StructuredLogEditSheet on save)

    private func isoString(from date: Date?) -> String? {
        guard let d = date else { return nil }
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate,
                             .withColonSeparatorInTime, .withTimeZone]
        return fmt.string(from: d)
    }

    func updateSleepRecord(id: String, sleepFrom: Date?, sleepTo: Date?,
                           wakeCount: Int?, restedness: Int?) {
        execute("""
            UPDATE sleep_records
            SET sleep_from = ?, sleep_to = ?, wake_count = ?, restedness = ?
            WHERE id = ?;
        """, params: [isoString(from: sleepFrom), isoString(from: sleepTo),
                      wakeCount, restedness, id])
    }

    func updateMoodRecord(id: String, score: Int, notes: String?, loggedAt: Date?) {
        execute("""
            UPDATE moods SET score = ?, notes = ?, logged_at = ? WHERE id = ?;
        """, params: [score, notes, isoString(from: loggedAt), id])
    }

    func updateWeightRecord(id: String, kg: Double?, measuredAt: Date?) {
        execute("""
            UPDATE weight_records SET kg = ?, measured_at = ? WHERE id = ?;
        """, params: [kg, isoString(from: measuredAt), id])
    }

    func updateMealRecord(id: String, name: String, eatenAt: Date?,
                          calories: Double?, protein: Double?, carbs: Double?,
                          sugars: Double?, fat: Double?, saturatedFat: Double?) {
        execute("""
            UPDATE meals
            SET name = ?, eaten_at = ?, calories = ?, protein_g = ?,
                carbs_g = ?, sugars_g = ?, fat_g = ?, saturated_fat_g = ?
            WHERE id = ?;
        """, params: [name, isoString(from: eatenAt), calories, protein, carbs,
                      sugars, fat, saturatedFat, id])
    }

    func updateFluidRecord(id: String, type: String?, amountMl: Double?, consumedAt: Date?) {
        execute("""
            UPDATE fluid_records SET type = ?, amount_ml = ?, consumed_at = ? WHERE id = ?;
        """, params: [type, amountMl, isoString(from: consumedAt), id])
    }

    func updateMedicationRecord(id: String, name: String?, amountMg: Double?, takenAt: Date?) {
        execute("""
            UPDATE medication_records SET name = ?, amount_mg = ?, taken_at = ? WHERE id = ?;
        """, params: [name, amountMg, isoString(from: takenAt), id])
    }

    func updateActivityRecord(id: String, name: String?, durationMin: Int?,
                              performedAt: Date?, intensity: Int?, caloriesBurned: Double?) {
        execute("""
            UPDATE activity_records
            SET name = ?, duration_min = ?, performed_at = ?, intensity = ?, calories_burned = ?
            WHERE id = ?;
        """, params: [name, durationMin, isoString(from: performedAt), intensity, caloriesBurned, id])
    }

    func updateBloodPressureRecord(id: String, systole: Int?, diastole: Int?, measuredAt: Date?) {
        execute("""
            UPDATE blood_pressure_records SET systole = ?, diastole = ?, measured_at = ? WHERE id = ?;
        """, params: [systole, diastole, isoString(from: measuredAt), id])
    }

    func updateBloodSugarRecord(id: String, mmolL: Double?, measuredAt: Date?) {
        execute("""
            UPDATE blood_sugar_records SET mmol_l = ?, measured_at = ? WHERE id = ?;
        """, params: [mmolL, isoString(from: measuredAt), id])
    }

    func updateUrineRecord(id: String, loggedAt: Date?, colorScore: Int?) {
        execute("""
            UPDATE urine_records SET logged_at = ?, color_score = ? WHERE id = ?;
        """, params: [isoString(from: loggedAt), colorScore, id])
    }

    func updateStoolRecord(id: String, loggedAt: Date?, hardness: Int?, darkness: Int?) {
        execute("""
            UPDATE stool_records SET logged_at = ?, hardness = ?, darkness = ? WHERE id = ?;
        """, params: [isoString(from: loggedAt), hardness, darkness, id])
    }

    func updateMenstruationRecord(id: String, startedOn: Date?, endedOn: Date?,
                                  intensity: Int?, painLevel: Int?) {
        execute("""
            UPDATE menstruation_records
            SET started_on = ?, ended_on = ?, intensity = ?, pain_level = ?
            WHERE id = ?;
        """, params: [isoString(from: startedOn), isoString(from: endedOn),
                      intensity, painLevel, id])
    }

    // MARK: - Cross-Metric Summary (for AI correlation analysis)

    /// Returns a compact dict with 30-day averages across the key vitals.
    /// Used by the InsightsAnalyser `query_cross_summary` tool so the AI can
    /// answer multi-category questions in a single tool call.
    func getCrossMetricSummary(days: Int = 30) -> [String: Any] {
        // Mood average
        let moodRows = getMoodHistory(days: days)
        let moodScores = moodRows.compactMap { $0["score"] as? Int64 }.map { Double($0) }
        let avgMood = moodScores.isEmpty ? nil : moodScores.reduce(0, +) / Double(moodScores.count)

        // Sleep average hours
        let sleepRows = getSleepHistory(days: days)
        var sleepHours: [Double] = []
        let isoFmt = ISO8601DateFormatter()
        isoFmt.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate,
                                .withColonSeparatorInTime, .withTimeZone]
        for row in sleepRows {
            if let fromStr = row["sleep_from"] as? String,
               let toStr   = row["sleep_to"]   as? String,
               let fd = isoFmt.date(from: fromStr),
               let td = isoFmt.date(from: toStr) {
                sleepHours.append(max(0, td.timeIntervalSince(fd) / 3600))
            }
        }
        let avgSleep = sleepHours.isEmpty ? nil : sleepHours.reduce(0, +) / Double(sleepHours.count)

        // Activity: distinct days with at least one record
        let actRows = getActivityHistory(days: days)
        let actDays = Set(actRows.compactMap {
            ($0["created_at"] as? String).map { String($0.prefix(10)) }
        }).count
        let totalActMin = actRows.compactMap {
            ($0["duration_min"] as? Int64).map { Int($0) }
        }.reduce(0, +)

        // Hydration average ml/day
        let fluidRows = getFluidHistory(days: days)
        var fluidByDay: [String: Double] = [:]
        for row in fluidRows {
            guard let ts = row["created_at"] as? String else { continue }
            let day = String(ts.prefix(10))
            fluidByDay[day, default: 0] += row["amount_ml"] as? Double ?? 0
        }
        let avgFluidMl = fluidByDay.isEmpty ? nil :
            fluidByDay.values.reduce(0, +) / Double(fluidByDay.count)

        // Blood pressure average
        let bpRows = getBloodPressureHistory(days: days)
        let systoles  = bpRows.compactMap { ($0["systole"]  as? Int64).map { Int($0) } }
        let diastoles = bpRows.compactMap { ($0["diastole"] as? Int64).map { Int($0) } }
        let avgSys = systoles.isEmpty  ? nil :
            Double(systoles.reduce(0, +))  / Double(systoles.count)
        let avgDia = diastoles.isEmpty ? nil :
            Double(diastoles.reduce(0, +)) / Double(diastoles.count)

        // Weight latest
        let weightRows = getWeightHistory(days: days)
        let latestWeight = weightRows.last?["kg"] as? Double

        // Blood sugar average
        let bsRows = getBloodSugarHistory(days: days)
        let bsVals = bsRows.compactMap { $0["mmol_l"] as? Double }
        let avgBS = bsVals.isEmpty ? nil :
            bsVals.reduce(0, +) / Double(bsVals.count)

        var result: [String: Any] = [
            "days_analysed": days,
            "mood_records": moodScores.count,
            "sleep_records": sleepRows.count,
            "activity_days": actDays,
            "total_activity_minutes": totalActMin,
            "hydration_days_tracked": fluidByDay.count,
            "bp_records": bpRows.count,
        ]
        if let v = avgMood      { result["avg_mood_score"]          = round(v * 10) / 10 }
        if let v = avgSleep     { result["avg_sleep_hours"]         = round(v * 10) / 10 }
        if let v = avgFluidMl   { result["avg_fluid_ml_per_day"]    = Int(v) }
        if let v = avgSys       { result["avg_systole"]             = Int(v) }
        if let v = avgDia       { result["avg_diastole"]            = Int(v) }
        if let v = latestWeight { result["latest_weight_kg"]        = v }
        if let v = avgBS        { result["avg_blood_sugar_mmol_l"]  = round(v * 10) / 10 }

        return result
    }

    // MARK: - Daily Summary (for correlation analysis)

    /// Returns one dictionary per calendar day covering the requested window.
    /// Each row joins all health tables so the AI can reason about cross-metric
    /// patterns (e.g. "on days I exercised, was my mood higher?") without
    /// needing to fire and mentally join multiple separate queries.
    ///
    /// Keys per row: date, mood_score?, sleep_hours?, sleep_restedness?,
    /// wake_count?, activity_minutes, activity_sessions, fluid_ml, calories,
    /// protein_g, carbs_g, fat_g, systole?, diastole?, blood_sugar?,
    /// urine_color?, has_headache (0/1), headache_severity?, weight_kg?
    func getDailySummary(days: Int = 30) -> [[String: Any]] {
        let cutoff = "datetime('now', '-\(days) days')"

        let daySQL = """
            SELECT DISTINCT substr(created_at,1,10) AS day FROM moods WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM sleep_records WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM activity_records WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM fluid_records WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM meals WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM blood_pressure_records WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM blood_sugar_records WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM urine_records WHERE created_at >= \(cutoff)
            UNION SELECT DISTINCT substr(created_at,1,10) FROM weight_records WHERE created_at >= \(cutoff)
            ORDER BY day ASC;
        """
        let dayList = query(daySQL).compactMap { $0["day"] as? String }

        let isoFmt = ISO8601DateFormatter()
        isoFmt.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate,
                                .withColonSeparatorInTime, .withTimeZone]

        var results: [[String: Any]] = []
        for day in dayList {
            var row: [String: Any] = ["date": day]

            // Mood
            let moodScores = query(
                "SELECT score FROM moods WHERE substr(created_at,1,10)=?;", params: [day])
                .compactMap { ($0["score"] as? Int64).map { Double($0) } }
            if !moodScores.isEmpty {
                row["mood_score"] = round(moodScores.reduce(0,+) / Double(moodScores.count) * 10) / 10
            }

            // Sleep
            let sleepRows = query(
                "SELECT sleep_from,sleep_to,restedness,wake_count FROM sleep_records WHERE substr(created_at,1,10)=? LIMIT 1;",
                params: [day])
            if let sr = sleepRows.first {
                if let fromStr = sr["sleep_from"] as? String,
                   let toStr   = sr["sleep_to"]   as? String,
                   let fd = isoFmt.date(from: fromStr), let td = isoFmt.date(from: toStr) {
                    row["sleep_hours"] = round(max(0, td.timeIntervalSince(fd) / 3600) * 10) / 10
                }
                if let r = sr["restedness"] as? Int64 { row["sleep_restedness"] = Int(r) }
                if let w = sr["wake_count"]  as? Int64 { row["wake_count"] = Int(w) }
            }

            // Activity
            let actRows = query(
                "SELECT duration_min FROM activity_records WHERE substr(created_at,1,10)=?;", params: [day])
            row["activity_minutes"]  = actRows.compactMap { ($0["duration_min"] as? Int64).map { Int($0) } }.reduce(0,+)
            row["activity_sessions"] = actRows.count

            // Fluids
            let fluidMl = query(
                "SELECT amount_ml FROM fluid_records WHERE substr(created_at,1,10)=?;", params: [day])
                .compactMap { $0["amount_ml"] as? Double }.reduce(0,+)
            row["fluid_ml"] = Int(fluidMl)

            // Meals
            let mealRows = query(
                "SELECT calories,protein_g,carbs_g,fat_g FROM meals WHERE substr(created_at,1,10)=?;", params: [day])
            row["calories"]  = Int(mealRows.compactMap { $0["calories"]  as? Double }.reduce(0,+))
            row["protein_g"] = Int(mealRows.compactMap { $0["protein_g"] as? Double }.reduce(0,+))
            row["carbs_g"]   = Int(mealRows.compactMap { $0["carbs_g"]   as? Double }.reduce(0,+))
            row["fat_g"]     = Int(mealRows.compactMap { $0["fat_g"]     as? Double }.reduce(0,+))

            // Blood Pressure
            let bpRows = query(
                "SELECT systole,diastole FROM blood_pressure_records WHERE substr(created_at,1,10)=? ORDER BY created_at DESC LIMIT 1;",
                params: [day])
            if let bp = bpRows.first {
                if let s = bp["systole"]  as? Int64 { row["systole"]  = Int(s) }
                if let d = bp["diastole"] as? Int64 { row["diastole"] = Int(d) }
            }

            // Blood Sugar
            let bsRows = query(
                "SELECT mmol_l FROM blood_sugar_records WHERE substr(created_at,1,10)=? ORDER BY created_at DESC LIMIT 1;",
                params: [day])
            if let v = bsRows.first?["mmol_l"] as? Double { row["blood_sugar"] = v }

            // Urine
            let colors = query(
                "SELECT color_score FROM urine_records WHERE substr(created_at,1,10)=?;", params: [day])
                .compactMap { ($0["color_score"] as? Int64).map { Double($0) } }
            if !colors.isEmpty {
                row["urine_color"] = round(colors.reduce(0,+) / Double(colors.count) * 10) / 10
            }

            // Headache
            let headacheRows = query(
                "SELECT severity FROM symptoms WHERE name LIKE '%eadache%' AND substr(timestamp,1,10)=?;",
                params: [day])
            row["has_headache"] = headacheRows.isEmpty ? 0 : 1
            if let maxSev = headacheRows.compactMap({ ($0["severity"] as? Int64).map { Int($0) } }).max() {
                row["headache_severity"] = maxSev
            }

            // Weight
            let wRows = query(
                "SELECT kg FROM weight_records WHERE substr(created_at,1,10)=? ORDER BY created_at DESC LIMIT 1;",
                params: [day])
            if let kg = wRows.first?["kg"] as? Double { row["weight_kg"] = kg }

            results.append(row)
        }
        return results
    }
}
