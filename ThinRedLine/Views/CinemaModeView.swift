//
//  CinemaModeView.swift
//  ThinRedLine
//
//  The phone as the display when there's no watch (or you'd rather glance at
//  the phone): red on pure black, screen brightness at its minimum, nothing
//  else lit, and no auto-lock while it's open. Both are restored on exit and
//  whenever the app leaves the foreground. Apps can't touch the system white
//  point or color filters — the setup sheet explains the Accessibility
//  Shortcut for that.
//

import SwiftUI
import UIKit

struct CinemaModeView: View {
    @EnvironmentObject private var viewModel: MovieSearchViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    /// Brightness before we dimmed, restored on exit. nil while not dimmed.
    @State private var savedBrightness: CGFloat?

    private let dim = Color.trplRed.opacity(0.35)
    private let faint = Color.trplRed.opacity(0.18)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let session = viewModel.activeSession {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let elapsed = session.elapsed(at: context.date)
                    VStack(spacing: 20) {
                        closeButton
                        Spacer()
                        ProgressLine(progress: session.progress(at: context.date),
                                     isPaused: session.isPaused)
                        HStack {
                            Text(NowPlayingView.timeString(elapsed))
                            Spacer()
                            Text(session.isPaused
                                 ? "Paused"
                                 : "-" + NowPlayingView.timeString(session.durationInSeconds - elapsed))
                        }
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(dim)
                        Spacer()
                        Button {
                            viewModel.togglePause()
                        } label: {
                            Image(systemName: session.isPaused ? "play.fill" : "pause.fill")
                                .font(.title2)
                                .frame(width: 72, height: 72)
                                .contentShape(Rectangle())
                        }
                        .foregroundStyle(dim)
                        .accessibilityLabel(session.isPaused ? "Resume" : "Pause")
                    }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 16)
                }
            }
        }
        .environment(\.palette, .sala)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 40).onEnded { value in
                if value.translation.height > 80 { dismiss() }
            }
        )
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear(perform: dimScreen)
        .onDisappear(perform: restoreScreen)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { dimScreen() } else { restoreScreen() }
        }
        .onChange(of: viewModel.activeSession == nil) { _, ended in
            if ended { dismiss() }
        }
    }

    private var closeButton: some View {
        HStack {
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .foregroundStyle(faint)
            .accessibilityLabel("Exit cinema mode")
        }
    }

    // MARK: - Screen

    /// Not filtered by activation state: restoring happens while the scene is
    /// already going inactive.
    private var screen: UIScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen
    }

    private func dimScreen() {
        UIApplication.shared.isIdleTimerDisabled = true
        guard let screen, savedBrightness == nil else { return }
        savedBrightness = screen.brightness
        screen.brightness = 0
    }

    private func restoreScreen() {
        UIApplication.shared.isIdleTimerDisabled = false
        guard let saved = savedBrightness else { return }
        screen?.brightness = saved
        savedBrightness = nil
    }
}
