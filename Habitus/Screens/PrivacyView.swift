import SwiftUI

struct PrivacyView: View {
    @State private var settings = MockData.privacySettings
    @State private var showToast = false
    @State private var toastMessage = ""
    @State private var appeared = false
    @State private var isExporting = false
    @State private var showShareSheet = false
    @State private var exportedPDFURL: URL?

    var body: some View {
        ZStack {
            MistGradientBackground()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: EHTokens.spacingLG) {
                    // Header
                    header

                    // Compliance Badge
                    complianceBadge

                    // Encryption Status
                    encryptionStatus

                    // Settings toggles
                    settingsSection

                    // Export button
                    exportSection

                    Spacer()
                        .frame(height: 100)
                }
                .padding(.horizontal, EHTokens.screenPadding)
                .padding(.top, 16)
            }

            // Toast
            if showToast {
                VStack {
                    Spacer()

                    toastView
                        .padding(.horizontal, EHTokens.screenPadding)
                        .padding(.bottom, 120)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let url = exportedPDFURL {
                ShareSheet(activityItems: [url])
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Privacy")
                .font(EHFonts.headingXL())
                .foregroundColor(.deepSlate)

            Text("Your data, your control")
                .font(EHFonts.caption())
                .foregroundColor(.overcast)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Compliance Badge

    private var complianceBadge: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.sageLeaf.opacity(0.12))
                    .frame(width: 80, height: 80)

                Circle()
                    .fill(Color.sageLeaf.opacity(0.06))
                    .frame(width: 100, height: 100)

                Image(systemName: "shield.checkered")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundColor(.sageLeaf)
            }
            .scaleEffect(appeared ? 1.0 : 0.5)
            .opacity(appeared ? 1.0 : 0)

            Text("HIPAA Compliant")
                .font(EHFonts.headingL())
                .foregroundColor(.sageLeaf)

            Text("All data handling follows healthcare privacy regulations")
                .font(EHFonts.caption())
                .foregroundColor(.overcast)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                .fill(Color.clinicalWhite)
                .overlay(
                    RoundedRectangle(cornerRadius: EHTokens.radiusCard)
                        .stroke(Color.sageLeaf.opacity(0.2), lineWidth: 1)
                )
        )
        .shadow(color: Color.sageLeaf.opacity(0.08), radius: 16, x: 0, y: 8)
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.6).delay(0.2)) {
                appeared = true
            }
        }
    }

    // MARK: - Encryption Status

    private var encryptionStatus: some View {
        HStack(spacing: 14) {
            encryptionBadge(label: "At Rest", status: "Encrypted", icon: "lock.fill")
            encryptionBadge(label: "In Transit", status: "TLS 1.3", icon: "lock.shield.fill")
        }
    }

    private func encryptionBadge(label: String, status: String, icon: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .medium))
                .foregroundColor(.oceanGlass)

            VStack(spacing: 3) {
                Text(label)
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast)

                Text(status)
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(Color.clinicalWhite)
        .cornerRadius(20)
        .shadow(color: Color.oceanGlass.opacity(0.06), radius: 10, x: 0, y: 4)
    }

    // MARK: - Settings Section

    private var settingsSection: some View {
        VStack(spacing: 0) {
            ForEach(Array(settings.enumerated()), id: \.element.id) { index, setting in
                VStack(spacing: 0) {
                    settingRow(setting: setting, index: index)

                    if index < settings.count - 1 {
                        Divider()
                            .background(Color.overcast.opacity(0.1))
                            .padding(.leading, 56)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .softCard()
    }

    private func settingRow(setting: PrivacySetting, index: Int) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.oceanGlass.opacity(0.1))
                    .frame(width: 38, height: 38)

                Image(systemName: setting.icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.oceanGlass)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(setting.title)
                    .font(EHFonts.bodyMedium())
                    .foregroundColor(.deepSlate)

                Text(setting.description)
                    .font(EHFonts.dataMono())
                    .foregroundColor(.overcast)
                    .lineLimit(2)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { settings[index].isEnabled },
                set: { newValue in
                    settings[index].isEnabled = newValue
                    triggerToast(for: settings[index])
                }
            ))
            .tint(.oceanGlass)
            .labelsHidden()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    // MARK: - Export Section

    private var exportSection: some View {
        VStack(spacing: 14) {
            Button(action: exportPDF) {
                HStack(spacing: 10) {
                    if isExporting {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .oceanGlass))
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "square.and.arrow.up.fill")
                            .font(.system(size: 16, weight: .medium))
                    }

                    Text(isExporting ? "Generating Report…" : "Export All Records")
                        .font(EHFonts.button())
                        .tracking(0.3)
                }
                .foregroundColor(.oceanGlass)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: EHTokens.radiusButton)
                        .stroke(Color.oceanGlass, lineWidth: 1.5)
                )
            }
            .disabled(isExporting)
            .opacity(isExporting ? 0.7 : 1.0)

            HStack(spacing: 8) {
                exportFormatChip("PDF", active: true)
                exportFormatChip("JSON", active: false)
                exportFormatChip("FHIR", active: false)
            }
        }
    }

    private func exportFormatChip(_ format: String, active: Bool = false) -> some View {
        Text(format)
            .font(EHFonts.dataMono())
            .foregroundColor(active ? .oceanGlass : .overcast)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(active ? Color.oceanGlass.opacity(0.12) : Color.overcast.opacity(0.1))
            .cornerRadius(EHTokens.radiusPill)
            .overlay(
                RoundedRectangle(cornerRadius: EHTokens.radiusPill)
                    .stroke(active ? Color.oceanGlass.opacity(0.3) : Color.clear, lineWidth: 1)
            )
    }

    // MARK: - Toast

    private var toastView: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.sageLeaf)

            Text(toastMessage)
                .font(EHFonts.caption())
                .foregroundColor(.deepSlate)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(
            Capsule()
                .fill(Color.clinicalWhite)
                .shadow(color: Color.oceanGlass.opacity(0.12), radius: 16, x: 0, y: 8)
        )
    }

    // MARK: - Logic

    private func exportPDF() {
        let feedback = UIImpactFeedbackGenerator(style: .medium)
        feedback.impactOccurred()

        isExporting = true

        DispatchQueue.global(qos: .userInitiated).async {
            let service = PDFExportService()
            let url = service.generateReport(days: 30)

            DispatchQueue.main.async {
                isExporting = false
                if let url = url {
                    exportedPDFURL = url
                    showShareSheet = true
                } else {
                    toastMessage = "Export failed — please try again"
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        showToast = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        withAnimation(.easeOut(duration: 0.3)) {
                            showToast = false
                        }
                    }
                }
            }
        }
    }

    private func triggerToast(for setting: PrivacySetting) {
        let message = setting.isEnabled
            ? "\(setting.title) is now enabled"
            : "\(setting.title) is now disabled"

        toastMessage = message

        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            showToast = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation(.easeOut(duration: 0.3)) {
                showToast = false
            }
        }
    }
}

// MARK: - Share Sheet (UIActivityViewController wrapper)

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    var applicationActivities: [UIActivity]? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems,
                                 applicationActivities: applicationActivities)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
