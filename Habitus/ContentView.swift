import SwiftUI

struct ContentView: View {
    @State private var selectedTab: Tab = .home
    @State private var tabBarVisible = true

    enum Tab: Int, CaseIterable {
        case home, review, analytics, privacy

        var icon: String {
            switch self {
            case .home: return "waveform.circle.fill"
            case .review: return "doc.text.fill"
            case .analytics: return "chart.xyaxis.line"
            case .privacy: return "shield.fill"
            }
        }

        var label: String {
            switch self {
            case .home: return "Pulse"
            case .review: return "SOAP"
            case .analytics: return "Insights"
            case .privacy: return "Shield"
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Content
            TabView(selection: $selectedTab) {
                HomeView()
                    .tag(Tab.home)

                ReviewView()
                    .tag(Tab.review)

                InsightsView()
                    .tag(Tab.analytics)

                PrivacyView()
                    .tag(Tab.privacy)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            // Custom tab bar
            if tabBarVisible {
                customTabBar
                    .transition(.move(edge: .bottom))
            }
        }
        .ignoresSafeArea(.keyboard)
    }

    // MARK: - Custom Tab Bar

    private var customTabBar: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .padding(.bottom, 16)
        .background(
            ZStack {
                // Frosted glass
                RoundedRectangle(cornerRadius: 32)
                    .fill(.ultraThinMaterial)

                // Subtle top border
                RoundedRectangle(cornerRadius: 32)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.5),
                                Color.white.opacity(0.1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
            }
        )
        .shadow(color: Color.oceanGlass.opacity(0.08), radius: 20, x: 0, y: -4)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    private func tabButton(_ tab: Tab) -> some View {
        Button(action: {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                selectedTab = tab
            }
        }) {
            VStack(spacing: 5) {
                ZStack {
                    if selectedTab == tab {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color.oceanGlass.opacity(0.15), Color.oceanGlass.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 56, height: 32)
                    }

                    Image(systemName: tab.icon)
                        .font(.system(size: selectedTab == tab ? 20 : 18, weight: selectedTab == tab ? .semibold : .regular))
                        .foregroundColor(selectedTab == tab ? .oceanGlass : .overcast)
                        .scaleEffect(selectedTab == tab ? 1.1 : 1.0)
                }

                Text(tab.label)
                    .font(EHFonts.dataMono())
                    .foregroundColor(selectedTab == tab ? .oceanGlass : .overcast)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
