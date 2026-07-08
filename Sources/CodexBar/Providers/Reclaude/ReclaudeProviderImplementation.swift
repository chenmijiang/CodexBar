import AppKit
import CodexBarCore
import Foundation

struct ReclaudeProviderImplementation: ProviderImplementation {
    let id: UsageProvider = .reclaude

    @MainActor
    func presentation(context _: ProviderPresentationContext) -> ProviderPresentation {
        ProviderPresentation { _ in "api" }
    }

    @MainActor
    func observeSettings(_ settings: SettingsStore) {
        _ = settings.reclaudeAPIToken
        _ = settings.reclaudeBaseURL
    }

    @MainActor
    func isAvailable(context: ProviderAvailabilityContext) -> Bool {
        if ReclaudeSettingsReader.apiKey(environment: context.environment) != nil {
            return true
        }
        return !context.settings.reclaudeAPIToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @MainActor
    func settingsFields(context: ProviderSettingsContext) -> [ProviderSettingsFieldDescriptor] {
        [
            ProviderSettingsFieldDescriptor(
                id: "reclaude-api-key",
                title: "API key",
                subtitle: "Stored in ~/.codexbar/config.json. You can also provide RECLAUDE_API_KEY.",
                kind: .secure,
                placeholder: "reclaude API key",
                binding: context.stringBinding(\.reclaudeAPIToken),
                actions: [
                    ProviderSettingsActionDescriptor(
                        id: "reclaude-open-settings",
                        title: "Get API key",
                        style: .link,
                        isVisible: nil,
                        perform: { [settings = context.settings] in
                            if let url = ReclaudeSettingsReader.pageURL(
                                path: "/settings",
                                override: settings.reclaudeBaseURL)
                            {
                                NSWorkspace.shared.open(url)
                            }
                        }),
                ],
                isVisible: nil,
                onActivate: nil),
            ProviderSettingsFieldDescriptor(
                id: "reclaude-base-url",
                title: "Base URL",
                subtitle: "Optional. Defaults to https://www.reclaude.ai. Override for self-hosted or proxy deployments.",
                kind: .plain,
                placeholder: "https://www.reclaude.ai",
                binding: context.stringBinding(\.reclaudeBaseURL),
                actions: [],
                isVisible: nil,
                onActivate: nil),
        ]
    }
}
