import CodexBarCore
import Foundation

extension SettingsStore {
    var reclaudeAPIToken: String {
        get { self.configSnapshot.providerConfig(for: .reclaude)?.sanitizedAPIKey ?? "" }
        set {
            self.updateProviderConfig(provider: .reclaude) { entry in
                entry.apiKey = self.normalizedConfigValue(newValue)
            }
            self.logSecretUpdate(provider: .reclaude, field: "apiKey", value: newValue)
        }
    }

    var reclaudeBaseURL: String {
        get { self.configSnapshot.providerConfig(for: .reclaude)?.sanitizedEnterpriseHost ?? "" }
        set {
            self.updateProviderConfig(provider: .reclaude) { entry in
                entry.enterpriseHost = self.normalizedConfigValue(newValue)
            }
        }
    }
}
