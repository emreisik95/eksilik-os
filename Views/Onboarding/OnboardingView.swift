import SwiftUI
import UIKit

/// The questions asked on first launch, also reachable from settings. Every
/// answer is applied at once, so the screens themselves are the preview.
struct OnboardingView: View {
    @EnvironmentObject private var preferences: UserPreferences
    @EnvironmentObject private var themeManager: ThemeManager

    var skipTitle = "atla"
    let onFinish: () -> Void

    var body: some View {
        OnboardingFlow(
            controller: ExperienceSetupController(
                preferences: preferences,
                themeManager: themeManager,
                experience: .shared
            ),
            skipTitle: skipTitle,
            onFinish: onFinish
        )
    }
}

private struct OnboardingFlow: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var model: OnboardingModel

    let skipTitle: String
    let onFinish: () -> Void

    init(controller: ExperienceSetupController, skipTitle: String, onFinish: @escaping () -> Void) {
        _model = StateObject(wrappedValue: OnboardingModel(controller: controller))
        self.skipTitle = skipTitle
        self.onFinish = onFinish
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button(action: onFinish) {
                    Text(skipTitle)
                        .settingsFont(baseSize: 16, weight: .medium)
                        .foregroundColor(themeManager.current.dateColor)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("onboarding.skip")
            }
            .padding(.horizontal, 20)

            ScrollView {
                Group {
                    switch model.step {
                    case .previousApp: OnboardingClientStep(model: model)
                    case .look: OnboardingLookStep()
                    case .usage: OnboardingUsageStep()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            // A fresh scroll view starts every step at the top.
            .id(model.step)
            .transition(.opacity)

            bottomBar
        }
        .background(themeManager.current.backgroundColor.ignoresSafeArea())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: model.step)
        .preferredColorScheme(themeManager.current.colorScheme)
        .onChange(of: model.step) { _ in
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    private var bottomBar: some View {
        HStack {
            // Added and removed instead of hidden: on an iOS 26.2 simulator the hidden
            // button was seen to stay unreachable for UI tests after it was shown.
            ZStack(alignment: .leading) {
                if model.step.previous != nil {
                    Button(action: model.goBack) {
                        Text("geri")
                            .settingsFont(baseSize: 17, weight: .medium)
                            .foregroundColor(themeManager.current.accentColor)
                            .frame(minWidth: 88, minHeight: 50, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("onboarding.back")
                }
            }
            .frame(minWidth: 88, minHeight: 50, alignment: .leading)

            Spacer(minLength: 8)

            HStack(spacing: 7) {
                ForEach(OnboardingStep.allCases) { step in
                    Capsule()
                        .fill(step == model.step
                            ? themeManager.current.accentColor
                            : themeManager.current.dateColor.opacity(0.35))
                        .frame(width: step == model.step ? 20 : 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("adım \(model.step.rawValue + 1) / \(OnboardingStep.allCases.count)")

            Spacer(minLength: 8)

            Button {
                if !model.advance() { onFinish() }
            } label: {
                Text(model.step.next == nil ? "başla" : "devam")
                    .settingsFont(baseSize: 17, weight: .semibold)
                    .foregroundColor(themeManager.current.backgroundColor)
                    .padding(.horizontal, 20)
                    .frame(minWidth: 88, minHeight: 50)
                    .background(themeManager.current.accentColor, in: Capsule())
            }
            .disabled(!model.canAdvance)
            .opacity(model.canAdvance ? 1 : 0.4)
            .accessibilityIdentifier("onboarding.next")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(themeManager.current.backgroundColor)
    }
}

struct OnboardingHeading: View {
    @EnvironmentObject private var themeManager: ThemeManager

    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .settingsFont(baseSize: 27, weight: .bold)
                .foregroundColor(themeManager.current.labelColor)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .settingsFont(baseSize: 15)
                .foregroundColor(themeManager.current.dateColor)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A full-width answer with an icon, a name and one explaining line.
struct OnboardingChoiceRow: View {
    @EnvironmentObject private var themeManager: ThemeManager

    let name: String
    let summary: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundColor(themeManager.current.accentColor)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name)
                        .settingsFont(baseSize: 17, weight: .semibold)
                        .foregroundColor(themeManager.current.labelColor)
                    Text(summary)
                        .settingsFont(baseSize: 13)
                        .foregroundColor(themeManager.current.dateColor)
                        .multilineTextAlignment(.leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(isSelected
                        ? themeManager.current.accentColor
                        : themeManager.current.dateColor.opacity(0.45))
            }
            .padding(16)
            .onboardingCard(isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(summary)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct OnboardingCardModifier: ViewModifier {
    @EnvironmentObject private var themeManager: ThemeManager

    let isSelected: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .background(themeManager.current.cellPrimaryColor, in: shape)
            .overlay {
                shape.strokeBorder(
                    isSelected
                        ? themeManager.current.accentColor
                        : themeManager.current.dateColor.opacity(0.22),
                    lineWidth: isSelected ? 2 : 1
                )
            }
            .contentShape(shape)
    }
}

extension View {
    func onboardingCard(isSelected: Bool) -> some View {
        modifier(OnboardingCardModifier(isSelected: isSelected))
    }
}
