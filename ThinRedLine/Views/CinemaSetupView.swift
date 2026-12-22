//
//  CinemaSetupView.swift
//  ThinRedLine
//
//  One-time (and re-openable) checklist covering the watchOS settings the
//  journey depends on: the app must be frontmost for raise-to-wake to show
//  the line, Return to Clock would otherwise hide it after two minutes, and
//  Theater Mode swaps raise-to-wake for tap-to-wake.
//

import SwiftUI

struct CinemaSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var viewModel: MovieSearchViewModel
    @AppStorage(LiveActivitySettings.enabledKey) private var liveActivityEnabled = true

    fileprivate struct Step: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let detail: String
    }

    private let steps = [
        Step(icon: "applewatch",
             title: "Open Thin Red Line on your watch",
             detail: "Raise-to-wake shows whichever app is in front. Open the watch app before the film so the line is what you see."),
        Step(icon: "clock.arrow.circlepath",
             title: "Set Return to Clock to 1 hour",
             detail: "On the watch: Settings › General › Return to Clock › Thin Red Line › Custom › After 1 hour. Otherwise the watch face comes back after two minutes."),
        Step(icon: "theatermasks",
             title: "Theater Mode means tap to wake",
             detail: "Theater Mode silences the watch but turns off raise-to-wake. Tap the screen to see the line. For notifications, a Focus is quieter still."),
        Step(icon: "digitalcrown.horizontal.arrow.clockwise",
             title: "Adjust from the watch",
             detail: "Turn the Digital Crown to move the line if you started late. No need to take your phone out."),
        Step(icon: "moon.zzz",
             title: "It ends on its own",
             detail: "The line clears a few minutes after the runtime. You don't have to touch anything when the credits roll."),
    ]

    /// For the phone as the display. Apps can't change the white point or
    /// color filters, so this sets up the system's own triple-click shortcut.
    private let noWatchSteps = [
        Step(icon: "moon.fill",
             title: "Cinema mode",
             detail: "During a session, tap Cinema mode: red on black, brightness at its minimum. It restores your brightness when you leave."),
        Step(icon: "camera.filters",
             title: "Red color filter",
             detail: "Settings › Accessibility › Display & Text Size › Color Filters › Color Tint. Pick red and set Intensity and Hue to the max. Then turn Color Filters off again."),
        Step(icon: "sun.min",
             title: "Reduce White Point",
             detail: "Same screen: turn on Reduce White Point and set it high. Turn it off again for now."),
        Step(icon: "accessibility",
             title: "Triple-click shortcut",
             detail: "Settings › Accessibility › Accessibility Shortcut: tick Color Filters and Reduce White Point. Triple-click the side button in the cinema to toggle them."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("A minute of setup keeps the phone in your pocket for the whole film.")
                        .font(.subheadline)
                        .foregroundStyle(.trplSecondary)

                    ForEach(steps, content: stepRow)

                    sectionHeader("No watch")
                    ForEach(noWatchSteps, content: stepRow)

                    sectionHeader("Lock Screen")
                    Toggle(isOn: $liveActivityEnabled) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Live Activity")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("Shows the line on the Lock Screen and in the Dynamic Island. It also appears in the watch's Smart Stack — turn it off if it gets in the way of the watch app.")
                                .font(.subheadline)
                                .foregroundStyle(.trplSecondary)
                        }
                    }
                    .tint(.trplRed)
                    .onChange(of: liveActivityEnabled) { viewModel.refreshLiveActivity() }
                }
                .padding()
            }
            .background(Color.trplBlack.ignoresSafeArea())
            .navigationTitle("Before the lights go down")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(.trplRed)
        .preferredColorScheme(.dark)
    }
}

private extension CinemaSetupView {
    func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.trplSecondary)
            .textCase(.uppercase)
            .padding(.top, 8)
    }

    func stepRow(_ step: Step) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: step.icon)
                .font(.title3)
                .foregroundStyle(.trplRed)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(step.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(step.detail)
                    .font(.subheadline)
                    .foregroundStyle(.trplSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    CinemaSetupView()
        .environmentObject(MovieSearchViewModel(liveActivity: NoLiveActivities()))
}
