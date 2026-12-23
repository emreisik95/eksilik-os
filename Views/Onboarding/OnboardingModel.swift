import Combine
import Foundation

enum OnboardingStep: Int, CaseIterable, Identifiable {
    case previousApp
    case look
    case usage

    var id: Int { rawValue }
    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
}

/// Where somebody read Ekşi Sözlük before installing this app.
enum PreviousClient: String, CaseIterable, Identifiable {
    case eksiApp
    case eksiDeck
    case sukela
    case none

    var id: String { rawValue }

    /// `none` keeps the app's own defaults.
    var preset: ExperiencePreset? {
        switch self {
        case .eksiApp: return .eksiApp
        case .eksiDeck: return .eksiDeck
        case .sukela: return .sukela
        case .none: return nil
        }
    }

    var name: String { preset?.name ?? "hiçbiri" }
    var summary: String { preset?.summary ?? "siteden okuyordum ya da yeni başlıyorum" }
    var systemImage: String { preset?.systemImage ?? "sparkles" }
}

/// Swipe setups offered as a single choice; settings has every combination.
enum SwipeChoice: String, CaseIterable, Identifiable {
    case standard
    case voting
    case collapsing
    case disabled

    var id: String { rawValue }

    var configuration: EntrySwipeConfiguration {
        switch self {
        case .standard: return .standard
        case .voting: return .voting
        case .collapsing: return .collapsing
        case .disabled: return .disabled
        }
    }

    var name: String {
        switch self {
        case .standard: return "favori ve paylaş"
        case .voting: return "oy ve favori"
        case .collapsing: return "entry'yi daralt"
        case .disabled: return "kapalı"
        }
    }

    var summary: String {
        switch self {
        case .standard: return "sağa kaydırınca favori, sola kaydırınca paylaş"
        case .voting: return "sağa kaydırınca şükela, sola kaydırınca favori"
        case .collapsing: return "iki yöne kaydırmak da entry'yi kapatır"
        case .disabled: return "entry'ler kaydırmaya tepki vermez"
        }
    }

    var systemImage: String {
        switch self {
        case .standard: return "star"
        case .voting: return "chevron.up"
        case .collapsing: return "rectangle.compress.vertical"
        case .disabled: return "slash.circle"
        }
    }
}

@MainActor
final class OnboardingModel: ObservableObject {
    @Published private(set) var step: OnboardingStep = .previousApp
    @Published private(set) var client: PreviousClient?

    private let controller: ExperienceSetupController
    private let baseline: ExperienceSetup
    private let earlierUndo: ExperienceSetup?

    init(controller: ExperienceSetupController) {
        self.controller = controller
        baseline = controller.current
        earlierUndo = controller.experience.previousSetup
    }

    var canAdvance: Bool { step != .previousApp || client != nil }

    /// Tapping the same answer again keeps what was customised afterwards.
    func choose(_ client: PreviousClient) {
        guard client != self.client else { return }
        self.client = client
        controller.apply(client.preset, over: baseline, earlierUndo: earlierUndo)
    }

    /// Returns false on the last step.
    func advance() -> Bool {
        guard canAdvance, let next = step.next else { return false }
        step = next
        return true
    }

    func goBack() {
        guard let previous = step.previous else { return }
        step = previous
    }
}
