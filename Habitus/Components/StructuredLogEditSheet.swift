import SwiftUI

// MARK: - StructuredLogEditSheet
//
// A bottom sheet that presents type-appropriate controls for each field
// of a StructuredLog entry. The caller passes a Binding<StructuredLog>
// so edits are reflected immediately on save.
//
// Control mapping (by data type):
//   Date (datetime)   → DatePicker(.dateAndTime)
//   Date (date only)  → DatePicker(.date)
//   Int 1–10 scale    → ScaleSlider (custom dot-row + stepper)
//   Int general       → TextField(.numberPad)
//   Double (physical) → TextField(.decimalPad) + unit label
//   String optional   → TextField(.default)

struct StructuredLogEditSheet: View {

    @Environment(\.dismiss) private var dismiss
    var log: StructuredLog
    var onSave: (StructuredLog) -> Void

    // Working copies — one for each possible case
    @State private var draft: StructuredLog
    @State private var validationError: String? = nil

    init(log: StructuredLog, onSave: @escaping (StructuredLog) -> Void) {
        self.log = log
        self.onSave = onSave
        _draft = State(initialValue: log)
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        // Category badge
                        categoryBadge
                            .padding(.top, 8)
                            .padding(.bottom, 20)

                        // Validation error banner
                        if let err = validationError {
                            validationBanner(err)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 12)
                        }

                        // Type-specific form fields
                        Group {
                            switch draft {
                            case .sleep(let v):      sleepForm(v)
                            case .mood(let v):        moodForm(v)
                            case .weight(let v):      weightForm(v)
                            case .meal(let v):        mealForm(v)
                            case .fluid(let v):       fluidForm(v)
                            case .medication(let v):  medicationForm(v)
                            case .activity(let v):    activityForm(v)
                            case .bloodPressure(let v): bloodPressureForm(v)
                            case .bloodSugar(let v):  bloodSugarForm(v)
                            case .urine(let v):       urineForm(v)
                            case .stool(let v):       stoolForm(v)
                            case .menstruation(let v): menstruationForm(v)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(.secondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if validate() {
                            onSave(draft)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(.accentColor)
                }
            }
        }
    }

    // MARK: - Header

    private var navigationTitle: String {
        switch draft {
        case .sleep:         return "Edit Sleep"
        case .mood:          return "Edit Mood"
        case .weight:        return "Edit Weight"
        case .meal:          return "Edit Meal"
        case .fluid:         return "Edit Fluid"
        case .medication:    return "Edit Medication"
        case .activity:      return "Edit Activity"
        case .bloodPressure: return "Edit Blood Pressure"
        case .bloodSugar:    return "Edit Blood Sugar"
        case .urine:         return "Edit Urine Log"
        case .stool:         return "Edit Stool Log"
        case .menstruation:  return "Edit Menstruation"
        }
    }

    private var categoryBadge: some View {
        let cat = draft.category
        return HStack(spacing: 8) {
            Image(systemName: categoryIcon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(cat.color)
            Text(cat.rawValue)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(cat.color)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(cat.bgColor)
        .clipShape(Capsule())
    }

    private var categoryIcon: String {
        switch draft.category {
        case .sleep:         return "moon.fill"
        case .mood:          return "face.smiling"
        case .weight:        return "scalemass"
        case .meal:          return "fork.knife"
        case .fluid:         return "drop.circle.fill"
        case .medication:    return "pills.fill"
        case .activity:      return "figure.run"
        case .bloodPressure: return "heart.text.square"
        case .bloodSugar:    return "waveform.path.ecg"
        case .urine:         return "drop.triangle"
        case .stool:         return "circle.hexagongrid"
        case .menstruation:  return "drop.fill"
        default:             return "pencil.circle"
        }
    }

    // MARK: - Validation Banner

    private func validationBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.primary)
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .cornerRadius(10)
    }

    // MARK: - Validation

    private func validate() -> Bool {
        validationError = nil
        switch draft {
        case .mood(let v):
            guard (1...10).contains(v.score) else {
                validationError = "Mood score must be between 1 and 10."
                return false
            }
        case .sleep(let v):
            if let from = v.sleepFrom, let to = v.sleepTo, to <= from {
                validationError = "Wake time must be after sleep time."
                return false
            }
        case .activity(let v):
            if let dur = v.durationMin, dur < 0 {
                validationError = "Duration cannot be negative."
                return false
            }
        case .bloodPressure(let v):
            if let sys = v.systole, (sys < 40 || sys > 300) {
                validationError = "Systolic value out of plausible range (40–300)."
                return false
            }
            if let dia = v.diastole, (dia < 20 || dia > 200) {
                validationError = "Diastolic value out of plausible range (20–200)."
                return false
            }
        default: break
        }
        return true
    }

    // MARK: - Form Sections (per category)

    // ── Sleep ────────────────────────────────────────────────────────────────

    private func sleepForm(_ v: SleepLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalDateRow(label: "Fell Asleep", date: Binding(
                get: { s.sleepFrom },
                set: { s.sleepFrom = $0; draft = .sleep(s) }
            ), displayComponents: [.date, .hourAndMinute])

            EHDivider()

            OptionalDateRow(label: "Woke Up", date: Binding(
                get: { s.sleepTo },
                set: { s.sleepTo = $0; draft = .sleep(s) }
            ), displayComponents: [.date, .hourAndMinute])

            EHDivider()

            OptionalIntRow(label: "Wake-ups During Night", unit: "times",
                           value: Binding(
                get: { s.wakeCount },
                set: { s.wakeCount = $0; draft = .sleep(s) }
            ), range: 0...20)

            EHDivider()

            OptionalScaleRow(label: "Restedness", range: 1...10,
                             lowLabel: "Exhausted", highLabel: "Refreshed",
                             value: Binding(
                get: { s.restedness },
                set: { s.restedness = $0; draft = .sleep(s) }
            ))
        }
    }

    // ── Mood ─────────────────────────────────────────────────────────────────

    private func moodForm(_ v: MoodLog) -> some View {
        var s = v
        return EHFormSection {
            ScaleRow(label: "Mood Score", range: 1...10,
                     lowLabel: "Very Low", highLabel: "Excellent",
                     value: Binding(
                get: { s.score },
                set: { s.score = $0; draft = .mood(s) }
            ))

            EHDivider()

            OptionalDateRow(label: "Time Experienced", date: Binding(
                get: { s.loggedAt },
                set: { s.loggedAt = $0; draft = .mood(s) }
            ), displayComponents: [.date, .hourAndMinute])

            EHDivider()

            OptionalTextRow(label: "Notes", placeholder: "How were you feeling?",
                            text: Binding(
                get: { s.notes ?? "" },
                set: { s.notes = $0.isEmpty ? nil : $0; draft = .mood(s) }
            ))
        }
    }

    // ── Weight ───────────────────────────────────────────────────────────────

    private func weightForm(_ v: WeightLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalDoubleRow(label: "Weight", unit: "kg",
                              decimals: 1,
                              value: Binding(
                get: { s.kg },
                set: { s.kg = $0; draft = .weight(s) }
            ))

            EHDivider()

            OptionalDateRow(label: "Measured At", date: Binding(
                get: { s.measuredAt },
                set: { s.measuredAt = $0; draft = .weight(s) }
            ), displayComponents: [.date, .hourAndMinute])
        }
    }

    // ── Meal ─────────────────────────────────────────────────────────────────

    private func mealForm(_ v: MealLog) -> some View {
        var s = v
        return Group {
            EHFormSection {
                TextRow(label: "Name", placeholder: "What did you eat?",
                        text: Binding(
                    get: { s.name },
                    set: { s.name = $0; draft = .meal(s) }
                ))

                EHDivider()

                OptionalDateRow(label: "Eaten At", date: Binding(
                    get: { s.eatenAt },
                    set: { s.eatenAt = $0; draft = .meal(s) }
                ), displayComponents: [.date, .hourAndMinute])
            }

            sectionHeader("Nutrition (optional)")

            EHFormSection {
                OptionalDoubleRow(label: "Calories", unit: "kcal", decimals: 0,
                                  value: Binding(get: { s.calories },
                                                  set: { s.calories = $0; draft = .meal(s) }))
                EHDivider()
                OptionalDoubleRow(label: "Protein", unit: "g", decimals: 1,
                                  value: Binding(get: { s.protein },
                                                  set: { s.protein = $0; draft = .meal(s) }))
                EHDivider()
                OptionalDoubleRow(label: "Carbohydrates", unit: "g", decimals: 1,
                                  value: Binding(get: { s.carbs },
                                                  set: { s.carbs = $0; draft = .meal(s) }))
                EHDivider()
                OptionalDoubleRow(label: "Sugars", unit: "g", decimals: 1,
                                  value: Binding(get: { s.sugars },
                                                  set: { s.sugars = $0; draft = .meal(s) }))
                EHDivider()
                OptionalDoubleRow(label: "Fat", unit: "g", decimals: 1,
                                  value: Binding(get: { s.fat },
                                                  set: { s.fat = $0; draft = .meal(s) }))
                EHDivider()
                OptionalDoubleRow(label: "Saturated Fat", unit: "g", decimals: 1,
                                  value: Binding(get: { s.saturatedFat },
                                                  set: { s.saturatedFat = $0; draft = .meal(s) }))
            }
        }
    }

    // ── Fluid ────────────────────────────────────────────────────────────────

    private func fluidForm(_ v: FluidLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalTextRow(label: "Type", placeholder: "e.g. water, coffee, juice",
                            text: Binding(
                get: { s.type ?? "" },
                set: { s.type = $0.isEmpty ? nil : $0; draft = .fluid(s) }
            ))

            EHDivider()

            OptionalDoubleRow(label: "Amount", unit: "ml", decimals: 0,
                              value: Binding(
                get: { s.amountMl },
                set: { s.amountMl = $0; draft = .fluid(s) }
            ))

            EHDivider()

            OptionalDateRow(label: "Consumed At", date: Binding(
                get: { s.consumedAt },
                set: { s.consumedAt = $0; draft = .fluid(s) }
            ), displayComponents: [.date, .hourAndMinute])
        }
    }

    // ── Medication ───────────────────────────────────────────────────────────

    private func medicationForm(_ v: MedicationLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalTextRow(label: "Name", placeholder: "e.g. Ibuprofen",
                            text: Binding(
                get: { s.name ?? "" },
                set: { s.name = $0.isEmpty ? nil : $0; draft = .medication(s) }
            ))

            EHDivider()

            OptionalDoubleRow(label: "Dose", unit: "mg", decimals: 1,
                              value: Binding(
                get: { s.amountMg },
                set: { s.amountMg = $0; draft = .medication(s) }
            ))

            EHDivider()

            OptionalDateRow(label: "Taken At", date: Binding(
                get: { s.takenAt },
                set: { s.takenAt = $0; draft = .medication(s) }
            ), displayComponents: [.date, .hourAndMinute])
        }
    }

    // ── Activity ─────────────────────────────────────────────────────────────

    private func activityForm(_ v: ActivityLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalTextRow(label: "Activity", placeholder: "e.g. Running, Yoga",
                            text: Binding(
                get: { s.name ?? "" },
                set: { s.name = $0.isEmpty ? nil : $0; draft = .activity(s) }
            ))

            EHDivider()

            OptionalIntRow(label: "Duration", unit: "min",
                           value: Binding(
                get: { s.durationMin },
                set: { s.durationMin = $0; draft = .activity(s) }
            ), range: 0...600)

            EHDivider()

            OptionalDateRow(label: "Performed At", date: Binding(
                get: { s.performedAt },
                set: { s.performedAt = $0; draft = .activity(s) }
            ), displayComponents: [.date, .hourAndMinute])

            EHDivider()

            OptionalScaleRow(label: "Intensity", range: 1...10,
                             lowLabel: "Light", highLabel: "Maximal",
                             value: Binding(
                get: { s.intensity },
                set: { s.intensity = $0; draft = .activity(s) }
            ))

            EHDivider()

            OptionalDoubleRow(label: "Calories Burned", unit: "kcal", decimals: 0,
                              value: Binding(
                get: { s.caloriesBurned },
                set: { s.caloriesBurned = $0; draft = .activity(s) }
            ))
        }
    }

    // ── Blood Pressure ───────────────────────────────────────────────────────

    private func bloodPressureForm(_ v: BloodPressureLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalIntRow(label: "Systolic", unit: "mmHg",
                           value: Binding(
                get: { s.systole },
                set: { s.systole = $0; draft = .bloodPressure(s) }
            ), range: 40...300)

            EHDivider()

            OptionalIntRow(label: "Diastolic", unit: "mmHg",
                           value: Binding(
                get: { s.diastole },
                set: { s.diastole = $0; draft = .bloodPressure(s) }
            ), range: 20...200)

            EHDivider()

            OptionalDateRow(label: "Measured At", date: Binding(
                get: { s.measuredAt },
                set: { s.measuredAt = $0; draft = .bloodPressure(s) }
            ), displayComponents: [.date, .hourAndMinute])
        }
    }

    // ── Blood Sugar ──────────────────────────────────────────────────────────

    private func bloodSugarForm(_ v: BloodSugarLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalDoubleRow(label: "Blood Glucose", unit: "mmol/L", decimals: 1,
                              value: Binding(
                get: { s.mmolL },
                set: { s.mmolL = $0; draft = .bloodSugar(s) }
            ))

            EHDivider()

            OptionalDateRow(label: "Measured At", date: Binding(
                get: { s.measuredAt },
                set: { s.measuredAt = $0; draft = .bloodSugar(s) }
            ), displayComponents: [.date, .hourAndMinute])
        }
    }

    // ── Urine ────────────────────────────────────────────────────────────────

    private func urineForm(_ v: UrineLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalDateRow(label: "Logged At", date: Binding(
                get: { s.loggedAt },
                set: { s.loggedAt = $0; draft = .urine(s) }
            ), displayComponents: [.date, .hourAndMinute])

            EHDivider()

            OptionalScaleRow(label: "Urine Color", range: 1...10,
                             lowLabel: "Clear", highLabel: "Very Dark",
                             value: Binding(
                get: { s.colorScore },
                set: { s.colorScore = $0; draft = .urine(s) }
            ))
        }
    }

    // ── Stool ────────────────────────────────────────────────────────────────

    private func stoolForm(_ v: StoolLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalDateRow(label: "Logged At", date: Binding(
                get: { s.loggedAt },
                set: { s.loggedAt = $0; draft = .stool(s) }
            ), displayComponents: [.date, .hourAndMinute])

            EHDivider()

            OptionalScaleRow(label: "Consistency", range: 1...10,
                             lowLabel: "Watery", highLabel: "Very Hard",
                             value: Binding(
                get: { s.hardness },
                set: { s.hardness = $0; draft = .stool(s) }
            ))

            EHDivider()

            OptionalScaleRow(label: "Color Darkness", range: 1...10,
                             lowLabel: "Pale", highLabel: "Very Dark",
                             value: Binding(
                get: { s.darkness },
                set: { s.darkness = $0; draft = .stool(s) }
            ))
        }
    }

    // ── Menstruation ─────────────────────────────────────────────────────────

    private func menstruationForm(_ v: MenstruationLog) -> some View {
        var s = v
        return EHFormSection {
            OptionalDateRow(label: "Start Date", date: Binding(
                get: { s.startedOn },
                set: { s.startedOn = $0; draft = .menstruation(s) }
            ), displayComponents: [.date])

            EHDivider()

            OptionalDateRow(label: "End Date", date: Binding(
                get: { s.endedOn },
                set: { s.endedOn = $0; draft = .menstruation(s) }
            ), displayComponents: [.date])

            EHDivider()

            OptionalScaleRow(label: "Flow Intensity", range: 0...10,
                             lowLabel: "None", highLabel: "Very Heavy",
                             value: Binding(
                get: { s.intensity },
                set: { s.intensity = $0; draft = .menstruation(s) }
            ))

            EHDivider()

            OptionalScaleRow(label: "Pain / Cramping", range: 0...10,
                             lowLabel: "None", highLabel: "Severe",
                             value: Binding(
                get: { s.painLevel },
                set: { s.painLevel = $0; draft = .menstruation(s) }
            ))
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.top, 20)
            .padding(.bottom, 4)
    }
}

// MARK: - Form Building Blocks

/// Rounded card wrapping a set of form rows — matches iOS Settings style.
private struct EHFormSection<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }
}

private struct EHDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, 16)
    }
}

// MARK: - Row Controls

/// A DatePicker row that also supports a nil state (no date set).
private struct OptionalDateRow: View {
    let label: String
    @Binding var date: Date?
    let displayComponents: DatePickerComponents

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle(isOn: Binding(
                    get: { date != nil },
                    set: { date = $0 ? Date() : nil }
                )) {
                    Text(label)
                        .font(.system(size: 15))
                }
                .toggleStyle(SwitchToggleStyle(tint: .accentColor))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if let d = date {
                Divider().padding(.leading, 16)
                DatePicker("", selection: Binding(
                    get: { d },
                    set: { date = $0 }
                ), displayedComponents: displayComponents)
                .datePickerStyle(.graphical)
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
    }
}

/// A required text field row.
private struct TextRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 15))
            Spacer()
            TextField(placeholder, text: $text)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 15))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// An optional text field row.
private struct OptionalTextRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 15))
            Spacer()
            TextField(placeholder, text: $text)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 15))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// A Double field with toggle-enable, Stepper and inline decimal TextField.
private struct OptionalDoubleRow: View {
    let label: String
    let unit: String
    let decimals: Int
    @Binding var value: Double?
    @State private var textValue: String = ""
    @State private var isEnabled: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle(isOn: Binding(
                    get: { value != nil },
                    set: { on in
                        if on {
                            isEnabled = true
                            value = 0
                            textValue = "0"
                        } else {
                            isEnabled = false
                            value = nil
                            textValue = ""
                        }
                    }
                )) {
                    Text(label)
                        .font(.system(size: 15))
                }
                .toggleStyle(SwitchToggleStyle(tint: .accentColor))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if value != nil {
                Divider().padding(.leading, 16)
                HStack {
                    Text(unit)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                    Spacer()
                    TextField("0", text: $textValue)
                        .keyboardType(decimals > 0 ? .decimalPad : .numberPad)
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary)
                        .frame(maxWidth: 120)
                        .onChange(of: textValue) { newVal in
                            let fmt = NumberFormatter()
                            fmt.locale = Locale.current
                            if let parsed = fmt.number(from: newVal)?.doubleValue {
                                value = parsed
                            } else if let parsed = Double(newVal) {
                                value = parsed
                            }
                        }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .onAppear {
            if let v = value {
                isEnabled = true
                textValue = decimals > 0
                    ? String(format: "%.\(decimals)f", v)
                    : String(Int(v))
            }
        }
    }
}

/// An Int field with toggle-enable and stepper.
private struct OptionalIntRow: View {
    let label: String
    let unit: String
    @Binding var value: Int?
    let range: ClosedRange<Int>

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle(isOn: Binding(
                    get: { value != nil },
                    set: { value = $0 ? range.lowerBound : nil }
                )) {
                    Text(label)
                        .font(.system(size: 15))
                }
                .toggleStyle(SwitchToggleStyle(tint: .accentColor))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if let v = value {
                Divider().padding(.leading, 16)
                Stepper(value: Binding(
                    get: { v },
                    set: { value = max(range.lowerBound, min(range.upperBound, $0)) }
                ), in: range) {
                    HStack(spacing: 4) {
                        Text("\(v)")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                        Text(unit)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
    }
}

/// A required 1–N integer scale rendered as a highlighted dot row + Stepper.
private struct ScaleRow: View {
    let label: String
    let range: ClosedRange<Int>
    let lowLabel: String
    let highLabel: String
    @Binding var value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(label)
                    .font(.system(size: 15))
                Spacer()
                Text("\(value)/\(range.upperBound)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.accentColor)
            }

            DotScaleView(value: value, range: range)

            HStack {
                Text(lowLabel)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Text(highLabel)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Stepper("", value: $value, in: range)
                .labelsHidden()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// Optional version of the scale (with a toggle to enable/disable).
private struct OptionalScaleRow: View {
    let label: String
    let range: ClosedRange<Int>
    let lowLabel: String
    let highLabel: String
    @Binding var value: Int?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle(isOn: Binding(
                    get: { value != nil },
                    set: { value = $0 ? range.lowerBound : nil }
                )) {
                    Text(label)
                        .font(.system(size: 15))
                }
                .toggleStyle(SwitchToggleStyle(tint: .accentColor))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if let v = value {
                Divider().padding(.leading, 16)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("\(v) / \(range.upperBound)")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .foregroundColor(.accentColor)
                        Spacer()
                        Stepper("", value: Binding(
                            get: { v },
                            set: { value = max(range.lowerBound, min(range.upperBound, $0)) }
                        ), in: range)
                        .labelsHidden()
                    }

                    DotScaleView(value: v, range: range)

                    HStack {
                        Text(lowLabel)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(highLabel)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
    }
}

/// A visual row of coloured dots indicating the current scale value.
private struct DotScaleView: View {
    let value: Int
    let range: ClosedRange<Int>

    private let dotSize: CGFloat = 8
    private let spacing: CGFloat = 5

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(range, id: \.self) { i in
                Circle()
                    .fill(i <= value
                          ? Color.accentColor
                          : Color.accentColor.opacity(0.15))
                    .frame(width: dotSize, height: dotSize)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: value)
            }
        }
    }
}
