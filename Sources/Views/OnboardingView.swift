import SwiftUI

/// First-launch onboarding window that guides the user through setup.
struct OnboardingView: View {
    @ObservedObject var appState: AppState
    var onComplete: () -> Void

    @State private var currentStep = 0

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 48))
                    .foregroundStyle(.white)
                Text("onboarding.title")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                Text("onboarding.subtitle")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.top, 32)
            .padding(.bottom, 24)

            // Steps
            VStack(spacing: 16) {
                switch currentStep {
                case 0:
                    welcomeStep
                case 1:
                    playerStep
                case 2:
                    permissionStep
                default:
                    readyStep
                }
            }
            .padding(.horizontal, 32)
            .frame(minHeight: 180)

            Spacer()

            // Navigation
            HStack {
                if currentStep > 0 {
                    Button(String(localized: "onboarding.back")) { currentStep -= 1 }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                Button(action: advance) {
                    Text(currentStep >= 3 ? "onboarding.get_started" : "onboarding.continue")
                        .fontWeight(.medium)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(.plain)
            }
            .padding(24)
        }
        .frame(width: 420, height: 480)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(nsColor: .init(white: 0.1, alpha: 1)))
        )
    }

    // MARK: - Steps

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            stepTitle(String(localized: "onboarding.how_it_works"))
            stepItem(
                icon: "desktopcomputer",
                text: String(localized: "onboarding.step.automation")
            )
            stepItem(icon: "text.quote", text: String(localized: "onboarding.step.lyrics"))
            stepItem(icon: "sparkles.rectangle.stack", text: String(localized: "onboarding.step.display"))
        }
    }

    private var playerStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            stepTitle(String(localized: "onboarding.player_check"))

            Picker(String(localized: "onboarding.player_check"), selection: playerSelection) {
                ForEach(PlayerKind.allCases) { player in
                    Text(player.displayName).tag(player)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            let player = appState.player
            let status = appState.playerStatus
            HStack(spacing: 12) {
                Image(systemName: statusIcon(for: status))
                    .font(.system(size: 28))
                    .foregroundStyle(statusColor(for: status))
                VStack(alignment: .leading, spacing: 4) {
                    Text(statusTitle(for: status, player: player))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white)
                    Text(statusSubtitle(for: status, player: player))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.06)))

            if status == .notRunning {
                Button(String(localized: "onboarding.open_player \(player.displayName)")) {
                    open(player)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.green)
            }

            Button(String(localized: "onboarding.refresh")) { appState.refresh() }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.5))
                .font(.system(size: 12))
        }
        .onAppear {
            // Preselect only before any choice is stored, so a choice survives going back or relaunching.
            if UserDefaults.standard.string(forKey: PlayerKind.defaultsKey) == nil {
                appState.player = PlayerKind.onboardingDefault(spotifyInstalled: appState.isInstalled(.spotify))
            }
            appState.refresh()
        }
    }

    /// Refreshes the status for the newly picked player.
    private var playerSelection: Binding<PlayerKind> {
        Binding(
            get: { appState.player },
            set: { player in
                appState.player = player
                appState.refresh()
            }
        )
    }

    private func open(_ player: PlayerKind) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleIdentifier) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            appState.refresh()
        }
    }

    private var permissionStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            stepTitle(String(localized: "onboarding.permission"))
            stepItem(
                icon: "lock.shield",
                text: String(localized: "onboarding.permission.desc \(appState.player.displayName)")
            )
            stepItem(
                icon: "hand.tap",
                text: String(localized: "onboarding.permission.guide")
            )

            HStack(spacing: 8) {
                Circle()
                    .fill(appState.permissionStatus == .granted ? .green : .orange)
                    .frame(width: 8, height: 8)
                Text(appState.permissionStatus == .granted
                    ? String(localized: "onboarding.permission.granted")
                    : String(localized: "onboarding.permission.pending \(appState.player.displayName)"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.top, 4)
        }
    }

    private var readyStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)
            Text("onboarding.ready")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 8) {
                tipItem(String(localized: "onboarding.tip.click"))
                tipItem(String(localized: "onboarding.tip.menu"))
                tipItem(String(localized: "onboarding.tip.offset"))
            }
        }
    }

    // MARK: - Helpers

    private func advance() {
        if currentStep >= 3 {
            appState.hasCompletedOnboarding = true
            onComplete()
        } else {
            currentStep += 1
        }
    }

    private func stepTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
    }

    private func stepItem(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 20)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tipItem(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text("•").foregroundStyle(.green)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
        }
    }

    private func statusIcon(for status: AppState.PlayerStatus) -> String {
        switch status {
        case .notInstalled: "xmark.circle.fill"
        case .notRunning: "moon.circle.fill"
        case .running: "checkmark.circle.fill"
        }
    }

    private func statusColor(for status: AppState.PlayerStatus) -> Color {
        switch status {
        case .notInstalled: .red
        case .notRunning: .orange
        case .running: .green
        }
    }

    private func statusTitle(for status: AppState.PlayerStatus, player: PlayerKind) -> String {
        switch status {
        case .notInstalled: String(localized: "onboarding.player.not_found \(player.displayName)")
        case .notRunning: String(localized: "onboarding.player.not_running \(player.displayName)")
        case .running: String(localized: "onboarding.player.running \(player.displayName)")
        }
    }

    private func statusSubtitle(for status: AppState.PlayerStatus, player: PlayerKind) -> String {
        switch status {
        case .notInstalled: String(localized: "onboarding.player.install_hint \(player.displayName)")
        case .notRunning: String(localized: "onboarding.player.launch_hint \(player.displayName)")
        case .running: String(localized: "onboarding.player.ready_hint")
        }
    }
}
