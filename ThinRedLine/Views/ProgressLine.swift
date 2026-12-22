//
//  ProgressLine.swift
//  ThinRedLine
//
//  The line. The same view on the iPhone and on the watch: straight ends, two
//  points thick, its length proportional to elapsed/total runtime. The caller
//  supplies the progress and decides how often to refresh it.
//
//  SHARED FILE: member of the iPhone app and the watch app. The widget can't
//  use it: only the system's `ProgressView(timerInterval:)` advances by itself.
//

import SwiftUI

struct ProgressLine: View {
    /// `0...1`.
    let progress: Double
    var isPaused = false
    /// Thicker while a finger is dragging it.
    var isScrubbing = false
    var label = "Progress"

    @Environment(\.palette) private var palette
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        Rectangle()
            .fill(isLuminanceReduced ? .clear : palette.track)
            .overlay {
                Rectangle()
                    .fill(isPaused ? palette.linePaused : palette.line)
                    .scaleEffect(x: progress, y: 1, anchor: .leading)
            }
            .frame(height: isScrubbing ? 4 : 2)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}

#Preview {
    VStack(spacing: 32) {
        ProgressLine(progress: 0.43)
        ProgressLine(progress: 0.43, isPaused: true)
        ProgressLine(progress: 0.43).environment(\.palette, .sala)
    }
    .padding()
    .preferredColorScheme(.dark)
}
