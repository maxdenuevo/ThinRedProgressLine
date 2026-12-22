//
//  NowPlayingView.swift
//  ThinRedLine
//
//  Movie detail + session control. Before starting: runtime (or a manual
//  runtime entry when TMDB has none), a "started … ago" offset, and "Start
//  Movie". While active: the live red line, elapsed/remaining, nudge buttons,
//  a scrubber, watch delivery status, and "End Session".
//

import SwiftUI

struct NowPlayingView: View {
    let movie: Movie
    @EnvironmentObject private var viewModel: MovieSearchViewModel

    @State private var startedMinutesAgo = 0
    @State private var manualRuntime = 120
    @State private var isScrubbing = false
    @State private var scrubElapsed: TimeInterval = 0
    @State private var confirmReplace = false
    @State private var showCinemaMode = false

    private static let startOffsets = [0, 1, 5, 10, 15]

    /// The movie enriched with runtime, once details have loaded.
    private var current: Movie {
        if let d = viewModel.detailedMovie, d.id == movie.id { return d }
        return movie
    }

    private var isActive: Bool { viewModel.activeSession?.id == movie.id }

    /// No watch to show the line, so the phone itself is the display.
    private var noWatch: Bool {
        switch viewModel.watchStatus {
        case .notPaired, .appNotInstalled, .unsupported: return true
        default: return false
        }
    }

    private var runtimeUnknown: Bool {
        !viewModel.isLoadingDetails && current.runtime <= 0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                PosterImage(provider: current)
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .frame(maxWidth: 220)
                    .padding(.top)
                    .accessibilityHidden(true)

                VStack(spacing: 6) {
                    Text(current.title)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)

                    if viewModel.isLoadingDetails {
                        ProgressView().tint(.trplRed)
                    } else if !current.subtitle.isEmpty {
                        Label(current.subtitle, systemImage: "clock")
                            .font(.subheadline)
                            .foregroundStyle(.trplSecondary)
                    }

                    creditScenesLabel
                }

                if let overview = current.overview, !overview.isEmpty, !isActive {
                    Text(overview)
                        .font(.footnote)
                        .foregroundStyle(.trplSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal)
                }

                if let session = viewModel.activeSession, isActive {
                    activeSession(session)
                } else {
                    startControls
                }
            }
            .padding()
        }
        .background(Color.trplBlack.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetails(for: movie) }
        .fullScreenCover(isPresented: $showCinemaMode) {
            CinemaModeView()
        }
        .confirmationDialog(
            "Replace “\(viewModel.activeMovie?.title ?? "")”?",
            isPresented: $confirmReplace,
            titleVisibility: .visible
        ) {
            Button("Start “\(current.title)”", role: .destructive) { start() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The watch will switch to this film.")
        }
    }

    // MARK: - Before start

    @ViewBuilder
    private var startControls: some View {
        VStack(spacing: 16) {
            if runtimeUnknown {
                manualRuntimeEntry
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Started")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.trplSecondary)
                    .textCase(.uppercase)
                Picker("Started", selection: $startedMinutesAgo) {
                    ForEach(Self.startOffsets, id: \.self) { minutes in
                        Text(minutes == 0 ? "Now" : "\(minutes)m ago").tag(minutes)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Started how long ago")
            }

            Button {
                if let other = viewModel.activeMovie, other.id != current.id {
                    confirmReplace = true
                } else {
                    start()
                }
            } label: {
                Text("Start Movie")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.trplRed)
            .disabled(current.runtime <= 0)
        }
        .padding(.horizontal)
    }

    private var manualRuntimeEntry: some View {
        VStack(spacing: 8) {
            Text(viewModel.detailsFailed
                 ? "Couldn't fetch the runtime. Enter it from the ticket or listing."
                 : "TMDB doesn't list a runtime for this film. Enter it from the ticket or listing.")
                .font(.footnote)
                .foregroundStyle(.trplSecondary)
                .multilineTextAlignment(.center)
            Stepper(value: $manualRuntime, in: 5...360, step: 5) {
                HStack {
                    Text("Runtime")
                    Spacer()
                    Text("\(manualRuntime) min")
                        .foregroundStyle(.trplSecondary)
                        .monospacedDigit()
                }
            }
            .onChange(of: manualRuntime) { _, value in
                viewModel.setManualRuntime(value, for: movie)
            }
            Button("Use \(manualRuntime) min") {
                viewModel.setManualRuntime(manualRuntime, for: movie)
            }
            .buttonStyle(.bordered)
            .tint(.trplRed)
        }
        .padding()
        .background(Color(white: 0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func start() {
        viewModel.startMovie(current, startedMinutesAgo: startedMinutesAgo)
        startedMinutesAgo = 0
    }

    // MARK: - Active session

    @ViewBuilder
    private func activeSession(_ session: ActiveMovie) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let liveElapsed = session.elapsed(at: context.date)
            let elapsed = isScrubbing ? scrubElapsed : liveElapsed
            let progress = session.durationInSeconds > 0 ? elapsed / session.durationInSeconds : 0

            VStack(spacing: 16) {
                ProgressLinePreview(session: session,
                                    overrideProgress: isScrubbing ? progress : nil)

                HStack {
                    Text(timeString(elapsed))
                    Spacer()
                    if session.isPaused {
                        Text("Paused")
                    } else if session.hasEnded(at: context.date) {
                        Text("Ended")
                    } else {
                        Text("-" + timeString(session.durationInSeconds - elapsed))
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.trplSecondary)
                .accessibilityElement(children: .combine)

                Slider(
                    value: Binding(
                        get: { isScrubbing ? scrubElapsed : liveElapsed },
                        set: { scrubElapsed = $0 }
                    ),
                    in: 0...max(session.durationInSeconds, 1),
                    onEditingChanged: { editing in
                        isScrubbing = editing
                        if !editing { viewModel.scrub(toElapsed: scrubElapsed) }
                    }
                )
                .tint(.trplRed)
                .accessibilityLabel("Elapsed time")
                .accessibilityValue(timeString(elapsed))

                Button {
                    viewModel.togglePause()
                } label: {
                    Label(session.isPaused ? "Resume" : "Pause",
                          systemImage: session.isPaused ? "play.fill" : "pause.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .tint(.trplRed)

                nudgeRow

                WatchStatusView(status: viewModel.watchStatus,
                                lastDelivery: viewModel.lastDelivery)

                cinemaModeButton

                Button(role: .destructive) {
                    viewModel.endSession()
                } label: {
                    Text("End Session").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.trplRed)
            }
            .padding(.horizontal)
        }
    }

    /// Mid/post-credits scene tags from TMDB. Shown only when TMDB has one —
    /// its keywords are community-maintained, so absence proves nothing.
    @ViewBuilder
    private var creditScenesLabel: some View {
        if let scenes = current.creditScenes, !scenes.isEmpty {
            let text = [
                scenes.contains(.during) ? "Mid-credits scene" : nil,
                scenes.contains(.after) ? "Post-credits scene" : nil,
            ].compactMap { $0 }.joined(separator: " · ")
            Label(text, systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.trplRed)
        }
    }

    @ViewBuilder
    private var cinemaModeButton: some View {
        if noWatch {
            Button { showCinemaMode = true } label: {
                Label("No watch? Use cinema mode", systemImage: "moon.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.trplRed)
        } else {
            Button { showCinemaMode = true } label: {
                Label("Cinema mode", systemImage: "moon.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.trplSecondary)
        }
    }

    private var nudgeRow: some View {
        HStack(spacing: 12) {
            nudgeButton(minutes: -5)
            nudgeButton(minutes: -1)
            nudgeButton(minutes: 1)
            nudgeButton(minutes: 5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Adjust elapsed time")
    }

    private func nudgeButton(minutes: Int) -> some View {
        Button {
            viewModel.nudge(by: TimeInterval(minutes * 60))
        } label: {
            Text(minutes > 0 ? "+\(minutes)m" : "\(minutes)m")
                .font(.subheadline.monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(.trplSecondary)
        .accessibilityLabel(minutes > 0
                            ? "Forward \(minutes) minute\(minutes == 1 ? "" : "s")"
                            : "Back \(-minutes) minute\(minutes == -1 ? "" : "s")")
    }

    private func timeString(_ seconds: TimeInterval) -> String {
        Self.timeString(seconds)
    }

    static func timeString(_ seconds: TimeInterval) -> String {
        let total = Int(max(seconds, 0))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s)
                     : String(format: "%d:%02d", m, s)
    }
}

/// One line telling the user whether the watch has (or will get) the session.
struct WatchStatusView: View {
    let status: WatchConnectivityService.DeliveryStatus
    let lastDelivery: Date?

    private var text: String {
        switch status {
        case .unsupported: return "Watch Connectivity isn't available on this device"
        case .activating: return "Connecting to your watch…"
        case .notPaired: return "No Apple Watch is paired"
        case .appNotInstalled: return "Install Thin Red Line on your watch"
        case .ready(reachable: true): return lastDelivery == nil ? "Watch connected" : "Sent to watch"
        case .ready(reachable: false): return "Queued — syncs when your watch connects"
        case .failed(let message): return "Couldn't send: \(message)"
        }
    }

    private var icon: String {
        switch status {
        case .ready(reachable: true): return "checkmark.circle"
        case .ready(reachable: false): return "clock.arrow.circlepath"
        case .activating: return "applewatch.radiowaves.left.and.right"
        default: return "exclamationmark.triangle"
        }
    }

    private var isWarning: Bool {
        switch status {
        case .ready, .activating: return false
        default: return true
        }
    }

    var body: some View {
        Label(text, systemImage: icon)
            .font(.footnote)
            .foregroundStyle(isWarning ? Color.trplRed : Color.trplSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Watch status: \(text)")
    }
}
