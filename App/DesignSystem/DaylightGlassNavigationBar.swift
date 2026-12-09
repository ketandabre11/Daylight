import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public extension Notification.Name {
    static let daylightScrollPositionChanged = Notification.Name("daylightScrollPositionChanged")
}

private struct DaylightScrollNavigationReporter: ViewModifier {
    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: Int.self) { geometry in
            let offset = geometry.contentOffset.y + geometry.contentInsets.top
            if offset > 24 {
                return 2
            }
            return offset <= 4 ? 0 : 1
        } action: { _, scrollState in
            guard scrollState != 1 else { return }
            NotificationCenter.default.post(
                name: .daylightScrollPositionChanged,
                object: nil,
                userInfo: ["isCompact": scrollState == 2]
            )
        }
    }
}

public extension View {
    func reportsDaylightScrollPosition() -> some View {
        modifier(DaylightScrollNavigationReporter())
    }
}

/// A floating native iOS translucent glass bottom navigation bar with a sliding selection highlight,
/// equal touch target distribution, and a prominent central AI Assistant action.
public struct DaylightGlassNavigationBar: View {
    @Binding public var selectedSection: AppNavigationSection
    @Binding public var isCompact: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var navIndicatorNamespace

    @State private var activeIndicatorSection: AppNavigationSection = .overview

    public init(
        selectedSection: Binding<AppNavigationSection>,
        isCompact: Binding<Bool> = .constant(false)
    ) {
        self._selectedSection = selectedSection
        self._isCompact = isCompact
    }

    public var body: some View {
        HStack(spacing: 0) {
            // 1. Home / Overview
            tabItem(
                section: .overview,
                title: "Home",
                icon: "sun.max.fill"
            )

            // 2. Transactions / Activity
            tabItem(
                section: .transactions,
                title: "Activity",
                icon: "list.bullet.rectangle.portrait.fill"
            )

            // 3. Central AI Assistant Action
            centerAssistantButton

            // 4. Budgets
            tabItem(
                section: .budgets,
                title: "Budgets",
                icon: "chart.pie.fill"
            )

            // 5. Savings
            tabItem(
                section: .savings,
                title: "Savings",
                icon: "target"
            )
        }
        .padding(.horizontal, isCompact ? 6 : 8)
        .frame(height: 48)
        .background(glassCapsuleBackground)
        .overlay(glassCapsuleBorder.allowsHitTesting(false))
        .shadow(
            color: colorScheme == .dark
                ? Color.black.opacity(0.40)
                : Color(red: 7/255, green: 28/255, blue: 19/255).opacity(0.12),
            radius: 20,
            x: 0,
            y: 8
        )
        .padding(.horizontal, isCompact ? 42 : DaylightTheme.Spacing.screenMargin)
        .padding(.bottom, isCompact ? 2 : 6)
        .frame(height: 66, alignment: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bottom Navigation Bar")
        .onAppear {
            if isBarSection(selectedSection) {
                activeIndicatorSection = selectedSection
            }
        }
        .onChange(of: selectedSection) { _, newSection in
            if isBarSection(newSection) {
                let springAnimation: Animation = reduceMotion
                    ? .easeInOut(duration: 0.15)
                    : .spring(response: 0.38, dampingFraction: 0.86)
                withAnimation(springAnimation) {
                    activeIndicatorSection = newSection
                }
            }
        }
    }

    private func isBarSection(_ section: AppNavigationSection) -> Bool {
        section == .overview ||
        section == .transactions ||
        section == .assistant ||
        section == .budgets ||
        section == .savings
    }

    // MARK: - Tab Item with Sliding Highlight

    private func tabItem(section: AppNavigationSection, title: String, icon: String) -> some View {
        let isSelected = selectedSection == section || activeIndicatorSection == section
        let activeTint = colorScheme == .dark
            ? DaylightTheme.Lime.primary.opacity(0.30)
            : Color.white.opacity(0.44)
        let activeBorder = colorScheme == .dark
            ? Color.white.opacity(0.36)
            : Color.white.opacity(0.72)
        let activeHighlight = colorScheme == .dark
            ? Color.white.opacity(0.20)
            : Color.white.opacity(0.88)
        let activeShadow = colorScheme == .dark
            ? Color.black.opacity(0.20)
            : DaylightTheme.accentEmerald.opacity(0.10)

        return Button {
            selectSection(section)
        } label: {
            ZStack {
                // Sliding Selection Highlight Capsule
                if activeIndicatorSection == section {
                    Capsule()
                        .glassEffect(.regular.tint(activeTint).interactive(), in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(
                                    activeBorder,
                                    lineWidth: 1
                                )
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    activeHighlight,
                                    lineWidth: 0.75
                                )
                                .padding(1)
                        )
                        .frame(height: isCompact ? 40 : 44)
                        .shadow(
                            color: activeShadow,
                            radius: 7,
                            y: 3
                        )
                        .matchedGeometryEffect(id: "nav_sliding_indicator", in: navIndicatorNamespace)
                        .padding(.horizontal, 4)
                        .allowsHitTesting(false)
                }

                // Tab Content (Centered Icon + Label)
                VStack(spacing: 3) {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(itemColor(isSelected: isSelected))
                        .frame(width: 20, height: 20)
                        .scaleEffect(isCompact ? 0.88 : 1)

                    Text(title)
                        .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .rounded))
                        .foregroundStyle(itemColor(isSelected: isSelected))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(height: 12)
                        .scaleEffect(isCompact ? 0.8 : 1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(section == .overview ? "navigation.home" : section == .transactions ? "navigation.transactions" : "navigation.\(title.lowercased())")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - Central Prominent AI Assistant Action

    private var centerAssistantButton: some View {
        let isSelected = selectedSection == .assistant || activeIndicatorSection == .assistant

        return Button {
            selectSection(.assistant)
        } label: {
            ZStack {
                // When Assistant is the active indicator target, the sliding indicator smoothly docks here
                if activeIndicatorSection == .assistant {
                    Circle()
                        .glassEffect(
                            .regular.tint(
                                colorScheme == .dark
                                    ? DaylightTheme.Lime.primary.opacity(0.36)
                                    : Color.white.opacity(0.48)
                            ).interactive(),
                            in: Circle()
                        )
                        .overlay(
                            Circle()
                                .stroke(
                                    colorScheme == .dark
                                        ? DaylightTheme.Lime.primary.opacity(0.60)
                                        : Color.white.opacity(0.80),
                                    lineWidth: 1.5
                                )
                        )
                        .frame(
                            width: isCompact ? 42 : 48,
                            height: isCompact ? 42 : 48
                        )
                        .matchedGeometryEffect(id: "nav_sliding_indicator", in: navIndicatorNamespace)
                        .allowsHitTesting(false)
                }

                // Outer Ambient Glow
                Circle()
                    .fill(DaylightTheme.Lime.primary.opacity(colorScheme == .dark ? 0.28 : 0.20))
                    .frame(width: isCompact ? 38 : 46, height: isCompact ? 38 : 46)
                    .blur(radius: isSelected ? 6 : 3)
                    .allowsHitTesting(false)

                // Core Circular Action Button
                Circle()
                    .fill(DaylightTheme.Lime.primary)
                    .frame(width: isCompact ? 36 : 42, height: isCompact ? 36 : 42)
                    .shadow(
                        color: DaylightTheme.Lime.glow.opacity(colorScheme == .dark ? 0.5 : 0.25),
                        radius: 6,
                        x: 0,
                        y: 2
                    )

                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(DaylightTheme.Emerald.forest)
                    .scaleEffect(isSelected ? 1.08 : 1.0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Daylight AI Assistant")
        .accessibilityHint("Opens on-device AI financial intelligence and voice assistance")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - Color & Style Helpers

    private func itemColor(isSelected: Bool) -> Color {
        if isSelected {
            return colorScheme == .dark ? DaylightTheme.Lime.primary : Color.white
        } else {
            return colorScheme == .dark
                ? Color.white.opacity(0.76)
                : Color.white.opacity(0.82)
        }
    }

    private func selectSection(_ section: AppNavigationSection) {
        #if canImport(UIKit)
        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.prepare()
        impact.impactOccurred()
        #endif

        let springAnimation: Animation = reduceMotion
            ? .easeInOut(duration: 0.15)
            : .spring(response: 0.38, dampingFraction: 0.86)

        // Animate the sliding indicator capsule smoothly
        withAnimation(springAnimation) {
            activeIndicatorSection = section
        }

        // Switch destination cleanly without applying spring distortion to screen contents
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedSection = section
        }
    }

    // MARK: - Glass Backdrop Fallback & Native Glass

    private var glassCapsuleBackground: some View {
        Capsule()
            .fill(navigationBarTint)
            .glassEffect(.regular.tint(navigationBarTint).interactive(), in: Capsule())
            .frame(height: isCompact ? 48 : 60)
            .allowsHitTesting(false)
    }

    private var navigationBarTint: Color {
        colorScheme == .dark
            ? DaylightTheme.Emerald.dark
            : DaylightTheme.Emerald.vibrant
    }

    private var glassCapsuleBorder: some View {
        Capsule()
            .stroke(
                colorScheme == .dark
                    ? Color.white.opacity(0.26)
                    : Color.white.opacity(0.38),
                lineWidth: 1
            )
            .frame(height: isCompact ? 48 : 60)
    }
}
