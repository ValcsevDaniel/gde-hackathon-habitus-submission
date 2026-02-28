import UIKit
import Foundation

// MARK: - PDFExportService
/// Generates a comprehensive, multi-page clinical health report PDF
/// suitable for sharing with medical professionals.

final class PDFExportService {

    // MARK: - Layout Constants

    private struct Layout {
        static let pageWidth: CGFloat = 612   // US Letter
        static let pageHeight: CGFloat = 792
        static let margin: CGFloat = 50
        static let contentWidth: CGFloat = pageWidth - margin * 2

        // Colors (UIKit equivalents of design system)
        static let accentColor = UIColor(red: 0.353, green: 0.608, blue: 0.702, alpha: 1)  // oceanGlass
        static let darkText = UIColor(red: 0.173, green: 0.243, blue: 0.314, alpha: 1)     // deepSlate
        static let grayText = UIColor(red: 0.553, green: 0.639, blue: 0.710, alpha: 1)     // overcast
        static let greenAccent = UIColor(red: 0.533, green: 0.788, blue: 0.631, alpha: 1)  // sageLeaf
        static let roseAccent = UIColor(red: 0.902, green: 0.647, blue: 0.647, alpha: 1)   // paleRose
        static let headerBg = UIColor(red: 0.353, green: 0.608, blue: 0.702, alpha: 0.08)
        static let altRowBg = UIColor(red: 0.961, green: 0.969, blue: 0.976, alpha: 1)     // morningMist
        static let borderColor = UIColor(red: 0.353, green: 0.608, blue: 0.702, alpha: 0.2)
    }

    // MARK: - Fonts

    private struct Fonts {
        static let title = UIFont.systemFont(ofSize: 28, weight: .bold)
        static let subtitle = UIFont.systemFont(ofSize: 14, weight: .regular)
        static let sectionHeader = UIFont.systemFont(ofSize: 18, weight: .bold)
        static let sectionSubheader = UIFont.systemFont(ofSize: 14, weight: .semibold)
        static let body = UIFont.systemFont(ofSize: 10, weight: .regular)
        static let bodyBold = UIFont.systemFont(ofSize: 10, weight: .semibold)
        static let caption = UIFont.systemFont(ofSize: 8, weight: .regular)
        static let statValue = UIFont.systemFont(ofSize: 22, weight: .bold)
        static let statLabel = UIFont.systemFont(ofSize: 9, weight: .medium)
        static let tableHeader = UIFont.systemFont(ofSize: 9, weight: .bold)
        static let tableCell = UIFont.systemFont(ofSize: 9, weight: .regular)
        static let referenceRange = UIFont.systemFont(ofSize: 8, weight: .regular)
    }

    // MARK: - Date Formatters

    private let dateFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    private let dateTimeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    private let sqlDateFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private let isoFmt: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate,
                           .withColonSeparatorInTime, .withTimeZone]
        return f
    }()

    // MARK: - State

    private var currentY: CGFloat = 0
    private let db = DatabaseManager.shared

    // MARK: - Public API

    /// Generates a PDF file at a temp path and returns the URL.
    func generateReport(days: Int = 30) -> URL? {
        let pageRect = CGRect(x: 0, y: 0, width: Layout.pageWidth, height: Layout.pageHeight)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        // Gather all data upfront
        let data = gatherData(days: days)

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Habitus_Report_\(dateFilenameSuffix()).pdf")

        do {
            try renderer.writePDF(to: outputURL) { context in
                // Page 1: Cover & Summary
                self.drawCoverPage(context: context, pageRect: pageRect, data: data, days: days)

                // Page 2: Vitals
                if !data.bloodPressure.isEmpty || !data.bloodSugar.isEmpty || !data.weights.isEmpty {
                    self.drawVitalsPage(context: context, pageRect: pageRect, data: data)
                }

                // Page 3: Sleep & Mood
                if !data.sleep.isEmpty || !data.moods.isEmpty {
                    self.drawSleepMoodPage(context: context, pageRect: pageRect, data: data)
                }

                // Page 4: Nutrition & Hydration
                if !data.meals.isEmpty || !data.fluids.isEmpty || !data.urine.isEmpty {
                    self.drawNutritionPage(context: context, pageRect: pageRect, data: data)
                }

                // Page 5: Activity & Medications
                if !data.activities.isEmpty || !data.medications.isEmpty || !data.vitamins.isEmpty {
                    self.drawActivityMedsPage(context: context, pageRect: pageRect, data: data)
                }

                // Page 6: GI & Reproductive
                if !data.stool.isEmpty || !data.menstruation.isEmpty {
                    self.drawGIReproPage(context: context, pageRect: pageRect, data: data)
                }

                // Page 7: Symptoms & SOAP
                if !data.symptoms.isEmpty || !data.soapNotes.isEmpty {
                    self.drawSymptomsSOAPPage(context: context, pageRect: pageRect, data: data)
                }
            }
            return outputURL
        } catch {
            print("❌ PDFExportService: Failed to generate PDF: \(error)")
            return nil
        }
    }

    // MARK: - Data Container

    private struct ReportData {
        let moods: [[String: Any]]
        let sleep: [[String: Any]]
        let weights: [[String: Any]]
        let meals: [[String: Any]]
        let fluids: [[String: Any]]
        let medications: [[String: Any]]
        let vitamins: [[String: Any]]
        let activities: [[String: Any]]
        let bloodPressure: [[String: Any]]
        let bloodSugar: [[String: Any]]
        let urine: [[String: Any]]
        let stool: [[String: Any]]
        let menstruation: [[String: Any]]
        let symptoms: [[String: Any]]
        let soapNotes: [[String: Any]]
        let crossSummary: [String: Any]
    }

    private func gatherData(days: Int) -> ReportData {
        ReportData(
            moods:          db.getMoodHistory(days: days),
            sleep:          db.getSleepHistory(days: days),
            weights:        db.getWeightHistory(days: days),
            meals:          db.getMealHistory(days: days),
            fluids:         db.getFluidHistory(days: days),
            medications:    db.query("SELECT * FROM medication_records WHERE created_at >= datetime('now', '-\(days) days') ORDER BY created_at ASC;"),
            vitamins:       db.query("SELECT * FROM vitamin_records WHERE created_at >= datetime('now', '-\(days) days') ORDER BY created_at ASC;"),
            activities:     db.getActivityHistory(days: days),
            bloodPressure:  db.getBloodPressureHistory(days: days),
            bloodSugar:     db.getBloodSugarHistory(days: days),
            urine:          db.getUrineHistory(days: days),
            stool:          db.getStoolHistory(days: days),
            menstruation:   db.getMenstruationHistory(days: days),
            symptoms:       db.getSymptomHistory(days: days),
            soapNotes:      db.query("SELECT * FROM soap_notes WHERE created_at >= datetime('now', '-\(days) days') ORDER BY created_at DESC;"),
            crossSummary:   db.getCrossMetricSummary(days: days)
        )
    }

    // MARK: - Page 1: Cover & Summary

    private func drawCoverPage(context: UIGraphicsPDFRendererContext,
                               pageRect: CGRect, data: ReportData, days: Int) {
        context.beginPage()
        currentY = Layout.margin

        // Accent bar across top
        let barRect = CGRect(x: 0, y: 0, width: Layout.pageWidth, height: 6)
        Layout.accentColor.setFill()
        UIRectFill(barRect)

        currentY = 40

        // Title
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.title,
            .foregroundColor: Layout.darkText
        ]
        drawText("Habitus", at: CGPoint(x: Layout.margin, y: currentY), attrs: titleAttrs)
        currentY += 36

        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.subtitle,
            .foregroundColor: Layout.grayText
        ]
        drawText("Patient Health Report", at: CGPoint(x: Layout.margin, y: currentY), attrs: subtitleAttrs)
        currentY += 30

        // Divider line
        drawHorizontalLine(y: currentY, color: Layout.borderColor)
        currentY += 16

        // Report meta
        let metaAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.body,
            .foregroundColor: Layout.darkText
        ]
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -days, to: endDate)!
        drawText("Report Period: \(dateFmt.string(from: startDate)) — \(dateFmt.string(from: endDate))",
                 at: CGPoint(x: Layout.margin, y: currentY), attrs: metaAttrs)
        currentY += 16
        drawText("Generated: \(dateTimeFmt.string(from: Date()))",
                 at: CGPoint(x: Layout.margin, y: currentY), attrs: metaAttrs)
        currentY += 30

        // ── Summary Statistics Grid ──
        drawSectionHeader("Summary Overview", icon: "📊")
        currentY += 8

        let summary = data.crossSummary
        var stats: [(String, String)] = []

        if let v = summary["latest_weight_kg"] as? Double {
            stats.append(("\(String(format: "%.1f", v)) kg", "Latest Weight"))
        }
        if let v = summary["avg_mood_score"] as? Double {
            stats.append(("\(String(format: "%.1f", v))/10", "Avg Mood"))
        }
        if let v = summary["avg_sleep_hours"] as? Double {
            stats.append(("\(String(format: "%.1f", v)) h", "Avg Sleep"))
        }
        if let s = summary["avg_systole"] as? Int, let d = summary["avg_diastole"] as? Int {
            stats.append(("\(s)/\(d)", "Avg BP (mmHg)"))
        }
        if let v = summary["avg_blood_sugar_mmol_l"] as? Double {
            stats.append(("\(String(format: "%.1f", v))", "Avg Glucose (mmol/L)"))
        }
        if let v = summary["activity_days"] as? Int {
            stats.append(("\(v)", "Active Days"))
        }
        if let v = summary["avg_fluid_ml_per_day"] as? Int {
            stats.append(("\(v) ml", "Avg Daily Fluids"))
        }
        stats.append(("\(data.moods.count)", "Mood Entries"))

        drawStatGrid(stats, columns: 4)
        currentY += 20

        // ── Data Coverage ──
        drawSectionHeader("Data Coverage", icon: "📋")
        currentY += 8

        var categories: [(String, Int)] = []
        if !data.moods.isEmpty         { categories.append(("Mood Entries", data.moods.count)) }
        if !data.sleep.isEmpty         { categories.append(("Sleep Records", data.sleep.count)) }
        if !data.weights.isEmpty       { categories.append(("Weight Measurements", data.weights.count)) }
        if !data.meals.isEmpty         { categories.append(("Meal Logs", data.meals.count)) }
        if !data.fluids.isEmpty        { categories.append(("Fluid Intake Records", data.fluids.count)) }
        if !data.activities.isEmpty    { categories.append(("Activity Sessions", data.activities.count)) }
        if !data.bloodPressure.isEmpty { categories.append(("Blood Pressure Readings", data.bloodPressure.count)) }
        if !data.bloodSugar.isEmpty    { categories.append(("Blood Sugar Readings", data.bloodSugar.count)) }
        if !data.urine.isEmpty         { categories.append(("Urine Observations", data.urine.count)) }
        if !data.stool.isEmpty         { categories.append(("Stool Records", data.stool.count)) }
        if !data.menstruation.isEmpty  { categories.append(("Menstruation Records", data.menstruation.count)) }
        if !data.medications.isEmpty   { categories.append(("Medication Records", data.medications.count)) }
        if !data.vitamins.isEmpty      { categories.append(("Vitamin Records", data.vitamins.count)) }
        if !data.symptoms.isEmpty      { categories.append(("Symptom Reports", data.symptoms.count)) }
        if !data.soapNotes.isEmpty     { categories.append(("SOAP Notes", data.soapNotes.count)) }

        let coverageRows = categories.map { [$0.0, "\($0.1)"] }
        drawTable(headers: ["Category", "Records"],
                  rows: coverageRows,
                  columnWidths: [Layout.contentWidth * 0.7, Layout.contentWidth * 0.3])

        // Footer
        drawPageFooter(pageRect: pageRect, pageNumber: 1)
    }

    // MARK: - Page 2: Vitals

    private func drawVitalsPage(context: UIGraphicsPDFRendererContext,
                                pageRect: CGRect, data: ReportData) {
        context.beginPage()
        currentY = Layout.margin
        drawPageHeader("Vital Signs")

        // Blood Pressure
        if !data.bloodPressure.isEmpty {
            drawSectionHeader("Blood Pressure", icon: "❤️")
            currentY += 4
            drawReferenceRange("Normal: <120/<80 mmHg  |  Elevated: 120–129/<80  |  Stage 1 HTN: ≥130/≥80  |  Stage 2: ≥140/≥90")
            currentY += 6

            let bpRows = data.bloodPressure.prefix(25).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["measured_at"] as? String)
                let sys = (row["systole"] as? Int64).map { "\($0)" } ?? "—"
                let dia = (row["diastole"] as? Int64).map { "\($0)" } ?? "—"
                let reading = "\(sys)/\(dia)"
                let status = bpStatus(sys: Int(row["systole"] as? Int64 ?? 0),
                                      dia: Int(row["diastole"] as? Int64 ?? 0))
                return [date, reading, status]
            }
            drawTable(headers: ["Date", "Reading (mmHg)", "Status"],
                      rows: Array(bpRows),
                      columnWidths: [Layout.contentWidth * 0.35, Layout.contentWidth * 0.3, Layout.contentWidth * 0.35])
            currentY += 14
        }

        // Blood Sugar
        if !data.bloodSugar.isEmpty {
            if currentY > Layout.pageHeight - 200 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Vital Signs (cont.)")
            }
            drawSectionHeader("Blood Glucose", icon: "🩸")
            currentY += 4
            drawReferenceRange("Normal fasting: 3.9–5.6 mmol/L  |  Prediabetes: 5.6–6.9  |  Diabetic: ≥7.0")
            currentY += 6

            let bsRows = data.bloodSugar.prefix(20).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["measured_at"] as? String)
                let val = (row["mmol_l"] as? Double).map { String(format: "%.1f", $0) } ?? "—"
                let status = bsStatus(row["mmol_l"] as? Double)
                return [date, val, status]
            }
            drawTable(headers: ["Date", "mmol/L", "Status"],
                      rows: Array(bsRows),
                      columnWidths: [Layout.contentWidth * 0.35, Layout.contentWidth * 0.3, Layout.contentWidth * 0.35])
            currentY += 14
        }

        // Weight
        if !data.weights.isEmpty {
            if currentY > Layout.pageHeight - 180 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Vital Signs (cont.)")
            }
            drawSectionHeader("Body Weight", icon: "⚖️")
            currentY += 6

            let wRows = data.weights.prefix(20).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["measured_at"] as? String)
                let kg = (row["kg"] as? Double).map { String(format: "%.1f kg", $0) } ?? "—"
                return [date, kg]
            }
            drawTable(headers: ["Date", "Weight"],
                      rows: Array(wRows),
                      columnWidths: [Layout.contentWidth * 0.5, Layout.contentWidth * 0.5])
        }

        drawPageFooter(pageRect: pageRect, pageNumber: 2)
    }

    // MARK: - Page 3: Sleep & Mood

    private func drawSleepMoodPage(context: UIGraphicsPDFRendererContext,
                                   pageRect: CGRect, data: ReportData) {
        context.beginPage()
        currentY = Layout.margin
        drawPageHeader("Sleep & Mood")

        // Sleep
        if !data.sleep.isEmpty {
            drawSectionHeader("Sleep Records", icon: "🌙")
            currentY += 4
            drawReferenceRange("Recommended: 7–9 hours/night  |  <6h: short sleep  |  Restedness: 1=poor, 10=excellent")
            currentY += 6

            let sleepRows = data.sleep.prefix(20).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String)
                var hours = "—"
                if let fromStr = row["sleep_from"] as? String,
                   let toStr = row["sleep_to"] as? String,
                   let fromDate = isoFmt.date(from: fromStr),
                   let toDate = isoFmt.date(from: toStr) {
                    let h = max(0, toDate.timeIntervalSince(fromDate) / 3600)
                    hours = String(format: "%.1f h", h)
                }
                let rest = (row["restedness"] as? Int64).map { "\($0)/10" } ?? "—"
                let wakes = (row["wake_count"] as? Int64).map { "\($0)" } ?? "—"
                return [date, hours, rest, wakes]
            }
            drawTable(headers: ["Date", "Duration", "Restedness", "Wake-ups"],
                      rows: Array(sleepRows),
                      columnWidths: [Layout.contentWidth * 0.28, Layout.contentWidth * 0.22,
                                     Layout.contentWidth * 0.25, Layout.contentWidth * 0.25])
            currentY += 14
        }

        // Mood
        if !data.moods.isEmpty {
            if currentY > Layout.pageHeight - 200 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Sleep & Mood (cont.)")
            }
            drawSectionHeader("Mood Log", icon: "😊")
            currentY += 4
            drawReferenceRange("Scale: 1 (very low) — 10 (excellent)")
            currentY += 6

            let moodRows = data.moods.prefix(25).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["logged_at"] as? String)
                let score = (row["score"] as? Int64).map { "\($0)/10" } ?? "—"
                let notes = row["notes"] as? String ?? ""
                let truncated = notes.count > 60 ? String(notes.prefix(57)) + "…" : notes
                return [date, score, truncated]
            }
            drawTable(headers: ["Date", "Score", "Notes"],
                      rows: Array(moodRows),
                      columnWidths: [Layout.contentWidth * 0.22, Layout.contentWidth * 0.13,
                                     Layout.contentWidth * 0.65])
        }

        drawPageFooter(pageRect: pageRect, pageNumber: 3)
    }

    // MARK: - Page 4: Nutrition & Hydration

    private func drawNutritionPage(context: UIGraphicsPDFRendererContext,
                                   pageRect: CGRect, data: ReportData) {
        context.beginPage()
        currentY = Layout.margin
        drawPageHeader("Nutrition & Hydration")

        // Meals
        if !data.meals.isEmpty {
            drawSectionHeader("Meal Log", icon: "🍽️")
            currentY += 6

            let mealRows = data.meals.prefix(25).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["eaten_at"] as? String)
                let name = row["name"] as? String ?? "—"
                let cal = (row["calories"] as? Double).map { String(format: "%.0f", $0) } ?? "—"
                let pro = (row["protein_g"] as? Double).map { String(format: "%.0f g", $0) } ?? "—"
                let carbs = (row["carbs_g"] as? Double).map { String(format: "%.0f g", $0) } ?? "—"
                let fat = (row["fat_g"] as? Double).map { String(format: "%.0f g", $0) } ?? "—"
                return [date, name, cal, pro, carbs, fat]
            }
            drawTable(headers: ["Date", "Meal", "Kcal", "Protein", "Carbs", "Fat"],
                      rows: Array(mealRows),
                      columnWidths: [Layout.contentWidth * 0.16, Layout.contentWidth * 0.28,
                                     Layout.contentWidth * 0.12, Layout.contentWidth * 0.14,
                                     Layout.contentWidth * 0.15, Layout.contentWidth * 0.15])
            currentY += 14
        }

        // Fluid Intake (aggregated by day)
        if !data.fluids.isEmpty {
            if currentY > Layout.pageHeight - 180 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Nutrition & Hydration (cont.)")
            }
            drawSectionHeader("Daily Fluid Intake", icon: "💧")
            currentY += 4
            drawReferenceRange("Recommended: 2000–2500 ml/day")
            currentY += 6

            // Aggregate by day
            var fluidByDay: [(String, Double)] = []
            var dayBuckets: [String: Double] = [:]
            for row in data.fluids {
                guard let ts = row["created_at"] as? String else { continue }
                let day = String(ts.prefix(10))
                dayBuckets[day, default: 0] += row["amount_ml"] as? Double ?? 0
            }
            fluidByDay = dayBuckets.sorted { $0.key < $1.key }

            let fluidRows = fluidByDay.prefix(20).map { (day, ml) -> [String] in
                let status = ml >= 2000 ? "✅ Adequate" : (ml >= 1500 ? "⚠️ Low" : "❌ Dehydrated")
                return [day, String(format: "%.0f ml", ml), status]
            }
            drawTable(headers: ["Date", "Total Intake", "Status"],
                      rows: Array(fluidRows),
                      columnWidths: [Layout.contentWidth * 0.3, Layout.contentWidth * 0.35,
                                     Layout.contentWidth * 0.35])
            currentY += 14
        }

        // Urine
        if !data.urine.isEmpty {
            if currentY > Layout.pageHeight - 160 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Nutrition & Hydration (cont.)")
            }
            drawSectionHeader("Urine Color (Hydration Indicator)", icon: "🔬")
            currentY += 4
            drawReferenceRange("1 = clear (well hydrated)  |  5 = normal  |  8–10 = dark amber (dehydrated)")
            currentY += 6

            let urineRows = data.urine.prefix(20).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["logged_at"] as? String)
                let score = (row["color_score"] as? Int64).map { "\($0)/10" } ?? "—"
                let scoreInt = Int(row["color_score"] as? Int64 ?? 5)
                let status = scoreInt <= 3 ? "Well hydrated" : (scoreInt <= 6 ? "Normal" : "Dehydrated")
                return [date, score, status]
            }
            drawTable(headers: ["Date", "Color Score", "Hydration Status"],
                      rows: Array(urineRows),
                      columnWidths: [Layout.contentWidth * 0.3, Layout.contentWidth * 0.3,
                                     Layout.contentWidth * 0.4])
        }

        drawPageFooter(pageRect: pageRect, pageNumber: 4)
    }

    // MARK: - Page 5: Activity & Medications

    private func drawActivityMedsPage(context: UIGraphicsPDFRendererContext,
                                      pageRect: CGRect, data: ReportData) {
        context.beginPage()
        currentY = Layout.margin
        drawPageHeader("Activity & Medications")

        // Activity
        if !data.activities.isEmpty {
            drawSectionHeader("Physical Activity", icon: "🏃")
            currentY += 6

            let actRows = data.activities.prefix(20).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["performed_at"] as? String)
                let name = row["name"] as? String ?? "Activity"
                let dur = (row["duration_min"] as? Int64).map { "\($0) min" } ?? "—"
                let intensity = (row["intensity"] as? Int64).map { "\($0)/10" } ?? "—"
                let cal = (row["calories_burned"] as? Double).map { String(format: "%.0f", $0) } ?? "—"
                return [date, name, dur, intensity, cal]
            }
            drawTable(headers: ["Date", "Activity", "Duration", "Intensity", "Cal Burned"],
                      rows: Array(actRows),
                      columnWidths: [Layout.contentWidth * 0.2, Layout.contentWidth * 0.25,
                                     Layout.contentWidth * 0.18, Layout.contentWidth * 0.17,
                                     Layout.contentWidth * 0.2])
            currentY += 14
        }

        // Medications
        if !data.medications.isEmpty {
            if currentY > Layout.pageHeight - 180 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Activity & Medications (cont.)")
            }
            drawSectionHeader("Medication Log", icon: "💊")
            currentY += 6

            let medRows = data.medications.prefix(20).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["taken_at"] as? String)
                let name = row["name"] as? String ?? "—"
                let dose = (row["amount_mg"] as? Double).map { String(format: "%.1f mg", $0) } ?? "—"
                return [date, name, dose]
            }
            drawTable(headers: ["Date", "Medication", "Dose"],
                      rows: Array(medRows),
                      columnWidths: [Layout.contentWidth * 0.3, Layout.contentWidth * 0.4,
                                     Layout.contentWidth * 0.3])
            currentY += 14
        }

        // Vitamins
        if !data.vitamins.isEmpty {
            if currentY > Layout.pageHeight - 160 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Activity & Medications (cont.)")
            }
            drawSectionHeader("Vitamin & Supplement Log", icon: "💚")
            currentY += 6

            let vitRows = data.vitamins.prefix(15).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["taken_at"] as? String)
                let name = row["name"] as? String ?? "Supplement"
                return [date, name]
            }
            drawTable(headers: ["Date", "Supplement"],
                      rows: Array(vitRows),
                      columnWidths: [Layout.contentWidth * 0.4, Layout.contentWidth * 0.6])
        }

        drawPageFooter(pageRect: pageRect, pageNumber: 5)
    }

    // MARK: - Page 6: GI & Reproductive

    private func drawGIReproPage(context: UIGraphicsPDFRendererContext,
                                 pageRect: CGRect, data: ReportData) {
        context.beginPage()
        currentY = Layout.margin
        drawPageHeader("Gastrointestinal & Reproductive Health")

        // Stool
        if !data.stool.isEmpty {
            drawSectionHeader("Bowel Movement Log", icon: "🔎")
            currentY += 4
            drawReferenceRange("Hardness: 1=watery, 5=normal/formed, 10=very hard  |  Darkness: 1=pale, 5=normal brown, 10=very dark")
            currentY += 6

            let stoolRows = data.stool.prefix(20).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String ?? row["logged_at"] as? String)
                let hard = (row["hardness"] as? Int64).map { "\($0)/10" } ?? "—"
                let dark = (row["darkness"] as? Int64).map { "\($0)/10" } ?? "—"
                return [date, hard, dark]
            }
            drawTable(headers: ["Date", "Consistency", "Color Darkness"],
                      rows: Array(stoolRows),
                      columnWidths: [Layout.contentWidth * 0.35, Layout.contentWidth * 0.3,
                                     Layout.contentWidth * 0.35])
            currentY += 14
        }

        // Menstruation
        if !data.menstruation.isEmpty {
            if currentY > Layout.pageHeight - 180 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("GI & Reproductive (cont.)")
            }
            drawSectionHeader("Menstrual Cycle Log", icon: "🩸")
            currentY += 6

            let menRows = data.menstruation.prefix(15).map { row -> [String] in
                let date = formatDate(row["created_at"] as? String)
                let start = formatDate(row["started_on"] as? String)
                let end = (row["ended_on"] as? String).flatMap { formatDate($0) }.map { $0 } ?? "Ongoing"
                let intensity = (row["intensity"] as? Int64).map { "\($0)/10" } ?? "—"
                let pain = (row["pain_level"] as? Int64).map { "\($0)/10" } ?? "—"
                return [start, end, intensity, pain]
            }
            drawTable(headers: ["Start", "End", "Flow Intensity", "Pain Level"],
                      rows: Array(menRows),
                      columnWidths: [Layout.contentWidth * 0.22, Layout.contentWidth * 0.22,
                                     Layout.contentWidth * 0.28, Layout.contentWidth * 0.28])
        }

        drawPageFooter(pageRect: pageRect, pageNumber: 6)
    }

    // MARK: - Page 7: Symptoms & SOAP Notes

    private func drawSymptomsSOAPPage(context: UIGraphicsPDFRendererContext,
                                      pageRect: CGRect, data: ReportData) {
        context.beginPage()
        currentY = Layout.margin
        drawPageHeader("Symptoms & Clinical Notes")

        // Symptoms
        if !data.symptoms.isEmpty {
            drawSectionHeader("Reported Symptoms", icon: "⚡")
            currentY += 6

            let symRows = data.symptoms.prefix(20).map { row -> [String] in
                let date = formatDate(row["timestamp"] as? String ?? row["created_at"] as? String)
                let name = row["name"] as? String ?? "—"
                let severity = (row["severity"] as? Int64).map { "\($0)/10" } ?? "—"
                let area = row["body_area"] as? String ?? "—"
                let duration = row["duration"] as? String ?? "—"
                return [date, name, severity, area, duration]
            }
            drawTable(headers: ["Date", "Symptom", "Severity", "Location", "Duration"],
                      rows: Array(symRows),
                      columnWidths: [Layout.contentWidth * 0.18, Layout.contentWidth * 0.22,
                                     Layout.contentWidth * 0.15, Layout.contentWidth * 0.2,
                                     Layout.contentWidth * 0.25])
            currentY += 14
        }

        // SOAP Notes
        if !data.soapNotes.isEmpty {
            if currentY > Layout.pageHeight - 200 {
                context.beginPage(); currentY = Layout.margin; drawPageHeader("Clinical Notes (cont.)")
            }
            drawSectionHeader("SOAP Notes", icon: "📝")
            currentY += 8

            for (idx, note) in data.soapNotes.prefix(5).enumerated() {
                if currentY > Layout.pageHeight - 150 {
                    context.beginPage(); currentY = Layout.margin; drawPageHeader("Clinical Notes (cont.)")
                }

                let date = formatDate(note["created_at"] as? String)
                let subjective = note["subjective"] as? String ?? "—"
                let assessment = note["assessment"] as? String ?? "—"

                // Note header
                let headerAttrs: [NSAttributedString.Key: Any] = [
                    .font: Fonts.bodyBold,
                    .foregroundColor: Layout.accentColor
                ]
                drawText("Session \(idx + 1) — \(date)", at: CGPoint(x: Layout.margin, y: currentY), attrs: headerAttrs)
                currentY += 14

                // S: Subjective
                drawSOAPLabel("S:", text: truncateText(subjective, maxLen: 200))
                // A: Assessment
                drawSOAPLabel("A:", text: truncateText(assessment, maxLen: 200))

                // P: Plan
                if let planJson = note["plan_json"] as? String,
                   let planData = planJson.data(using: .utf8),
                   let planItems = try? JSONSerialization.jsonObject(with: planData) as? [String] {
                    let planText = planItems.prefix(3).enumerated()
                        .map { "  \($0.offset + 1). \($0.element)" }.joined(separator: "\n")
                    drawSOAPLabel("P:", text: planText)
                }

                currentY += 8
                if idx < min(data.soapNotes.count, 5) - 1 {
                    drawHorizontalLine(y: currentY, color: Layout.altRowBg)
                    currentY += 8
                }
            }
        }

        drawPageFooter(pageRect: pageRect, pageNumber: 7)
    }

    // MARK: - Drawing Helpers

    private func drawPageHeader(_ title: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.sectionHeader,
            .foregroundColor: Layout.darkText
        ]
        drawText(title, at: CGPoint(x: Layout.margin, y: currentY), attrs: attrs)
        currentY += 24

        // Thin accent line under header
        let lineRect = CGRect(x: Layout.margin, y: currentY, width: Layout.contentWidth, height: 2)
        Layout.accentColor.setFill()
        UIRectFill(lineRect)
        currentY += 12
    }

    private func drawSectionHeader(_ title: String, icon: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.sectionSubheader,
            .foregroundColor: Layout.darkText
        ]
        drawText("\(icon)  \(title)", at: CGPoint(x: Layout.margin, y: currentY), attrs: attrs)
        currentY += 20
    }

    private func drawReferenceRange(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.referenceRange,
            .foregroundColor: Layout.grayText
        ]
        let refRect = CGRect(x: Layout.margin, y: currentY, width: Layout.contentWidth, height: 12)
        Layout.headerBg.setFill()
        let refPath = UIBezierPath(roundedRect: refRect, cornerRadius: 3)
        refPath.fill()
        drawText("ℹ️  \(text)", at: CGPoint(x: Layout.margin + 6, y: currentY + 2), attrs: attrs)
        currentY += 16
    }

    private func drawTable(headers: [String], rows: [[String]], columnWidths: [CGFloat]) {
        let rowHeight: CGFloat = 16
        let headerHeight: CGFloat = 18
        let x0 = Layout.margin

        // Header row
        let headerRect = CGRect(x: x0, y: currentY, width: Layout.contentWidth, height: headerHeight)
        Layout.accentColor.withAlphaComponent(0.12).setFill()
        let headerPath = UIBezierPath(roundedRect: headerRect,
                                      byRoundingCorners: [.topLeft, .topRight],
                                      cornerRadii: CGSize(width: 4, height: 4))
        headerPath.fill()

        var colX = x0
        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.tableHeader,
            .foregroundColor: Layout.darkText
        ]
        for (i, header) in headers.enumerated() {
            drawText(header, at: CGPoint(x: colX + 6, y: currentY + 4), attrs: headerAttrs)
            colX += columnWidths[i]
        }
        currentY += headerHeight

        // Data rows
        let cellAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.tableCell,
            .foregroundColor: Layout.darkText
        ]

        for (rowIdx, row) in rows.enumerated() {
            // Alternate row background
            if rowIdx % 2 == 1 {
                let rowRect = CGRect(x: x0, y: currentY, width: Layout.contentWidth, height: rowHeight)
                Layout.altRowBg.setFill()
                UIRectFill(rowRect)
            }

            colX = x0
            for (i, cell) in row.enumerated() {
                let maxWidth = columnWidths[i] - 12
                let truncated = truncateToFit(cell, font: Fonts.tableCell, maxWidth: maxWidth)
                drawText(truncated, at: CGPoint(x: colX + 6, y: currentY + 3), attrs: cellAttrs)
                colX += columnWidths[i]
            }
            currentY += rowHeight
        }

        // Bottom border
        let bottomRect = CGRect(x: x0, y: currentY, width: Layout.contentWidth, height: 0.5)
        Layout.borderColor.setFill()
        UIRectFill(bottomRect)
        currentY += 1
    }

    private func drawStatGrid(_ stats: [(String, String)], columns: Int) {
        let cellWidth = Layout.contentWidth / CGFloat(columns)
        let cellHeight: CGFloat = 58

        for (idx, stat) in stats.enumerated() {
            let col = idx % columns
            let row = idx / columns
            let x = Layout.margin + CGFloat(col) * cellWidth
            let y = currentY + CGFloat(row) * cellHeight

            // Card background
            let cardRect = CGRect(x: x + 3, y: y, width: cellWidth - 6, height: cellHeight - 6)
            UIColor.white.setFill()
            let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 6)
            cardPath.fill()
            Layout.borderColor.setStroke()
            cardPath.lineWidth = 0.5
            cardPath.stroke()

            // Value
            let valAttrs: [NSAttributedString.Key: Any] = [
                .font: Fonts.statValue,
                .foregroundColor: Layout.accentColor
            ]
            let valStr = stat.0 as NSString
            let valSize = valStr.size(withAttributes: valAttrs)
            valStr.draw(at: CGPoint(x: x + (cellWidth - valSize.width) / 2, y: y + 8), withAttributes: valAttrs)

            // Label
            let labAttrs: [NSAttributedString.Key: Any] = [
                .font: Fonts.statLabel,
                .foregroundColor: Layout.grayText
            ]
            let labStr = stat.1 as NSString
            let labSize = labStr.size(withAttributes: labAttrs)
            labStr.draw(at: CGPoint(x: x + (cellWidth - labSize.width) / 2, y: y + 36), withAttributes: labAttrs)
        }

        let totalRows = (stats.count + columns - 1) / columns
        currentY += CGFloat(totalRows) * cellHeight
    }

    private func drawSOAPLabel(_ label: String, text: String) {
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.bodyBold,
            .foregroundColor: Layout.accentColor
        ]
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.body,
            .foregroundColor: Layout.darkText
        ]

        drawText(label, at: CGPoint(x: Layout.margin, y: currentY), attrs: labelAttrs)

        let textRect = CGRect(x: Layout.margin + 20, y: currentY,
                              width: Layout.contentWidth - 20, height: 200)
        let attrStr = NSAttributedString(string: text, attributes: textAttrs)
        let boundingRect = attrStr.boundingRect(with: CGSize(width: textRect.width, height: 200),
                                                options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                context: nil)
        attrStr.draw(in: CGRect(x: textRect.minX, y: currentY, width: textRect.width, height: boundingRect.height + 4))
        currentY += boundingRect.height + 6
    }

    private func drawPageFooter(pageRect: CGRect, pageNumber: Int) {
        let footerY = pageRect.height - 30

        // Divider
        drawHorizontalLine(y: footerY - 8, color: Layout.borderColor)

        let footerAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.caption,
            .foregroundColor: Layout.grayText
        ]
        drawText("Habitus — Confidential Patient Health Report",
                 at: CGPoint(x: Layout.margin, y: footerY), attrs: footerAttrs)

        let pageStr = "Page \(pageNumber)" as NSString
        let pageSize = pageStr.size(withAttributes: footerAttrs)
        pageStr.draw(at: CGPoint(x: Layout.pageWidth - Layout.margin - pageSize.width, y: footerY),
                     withAttributes: footerAttrs)

        let disclaimerAttrs: [NSAttributedString.Key: Any] = [
            .font: Fonts.caption,
            .foregroundColor: Layout.grayText
        ]
        let disclaimer = "This report is auto-generated from self-reported data and is not a substitute for professional medical assessment."
        drawText(disclaimer, at: CGPoint(x: Layout.margin, y: footerY + 10), attrs: disclaimerAttrs)
    }

    private func drawHorizontalLine(y: CGFloat, color: UIColor) {
        let lineRect = CGRect(x: Layout.margin, y: y, width: Layout.contentWidth, height: 0.5)
        color.setFill()
        UIRectFill(lineRect)
    }

    private func drawText(_ text: String, at point: CGPoint, attrs: [NSAttributedString.Key: Any]) {
        (text as NSString).draw(at: point, withAttributes: attrs)
    }

    // MARK: - Formatting Helpers

    private func formatDate(_ raw: String?) -> String {
        guard let s = raw else { return "—" }
        if let d = isoFmt.date(from: s) { return dateFmt.string(from: d) }
        if let d = sqlDateFmt.date(from: s) { return dateFmt.string(from: d) }
        // Try just the date part
        if s.count >= 10 { return String(s.prefix(10)) }
        return s
    }

    private func bpStatus(sys: Int, dia: Int) -> String {
        if sys == 0 && dia == 0 { return "—" }
        if sys >= 140 || dia >= 90 { return "⚠️ Stage 2 HTN" }
        if sys >= 130 || dia >= 80 { return "⚠️ Stage 1 HTN" }
        if sys >= 120 && dia < 80 { return "↗️ Elevated" }
        return "✅ Normal"
    }

    private func bsStatus(_ val: Double?) -> String {
        guard let v = val else { return "—" }
        if v >= 7.0 { return "⚠️ High" }
        if v >= 5.6 { return "↗️ Borderline" }
        if v < 3.9 { return "↘️ Low" }
        return "✅ Normal"
    }

    private func truncateText(_ text: String, maxLen: Int) -> String {
        if text.count <= maxLen { return text }
        return String(text.prefix(maxLen - 1)) + "…"
    }

    private func truncateToFit(_ text: String, font: UIFont, maxWidth: CGFloat) -> String {
        var current = text
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        while (current as NSString).size(withAttributes: attrs).width > maxWidth && current.count > 3 {
            current = String(current.dropLast(2)) + "…"
        }
        return current
    }

    private func dateFilenameSuffix() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HHmm"
        return f.string(from: Date())
    }
}
