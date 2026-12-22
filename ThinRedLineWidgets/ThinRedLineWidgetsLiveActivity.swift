//
//  ThinRedLineWidgetsLiveActivity.swift
//  ThinRedLineWidgets
//
//  The Live Activity: the same thin red line as the watch, on black. While
//  playing it's a `ProgressView(timerInterval:)`, which the system animates
//  without any updates from the app; while paused it's a static value.
//

import ActivityKit
import SwiftUI
import WidgetKit

private let red = Color(red: 1.0, green: 0x3B / 255, blue: 0x30 / 255)
private let gray = Color(red: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255)

struct ThinRedLineWidgetsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MovieActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(red)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(context.attributes.title)
                            .font(.caption)
                            .foregroundStyle(gray)
                            .lineLimit(1)
                        RedLine(attributes: context.attributes, state: context.state)
                    }
                }
            } compactLeading: {
                Circle()
                    .fill(red)
                    .frame(width: 8, height: 8)
                    .opacity(context.state.pausedElapsed == nil ? 1 : 0.4)
            } compactTrailing: {
                Remaining(attributes: context.attributes, state: context.state)
                    .frame(maxWidth: 44)
            } minimal: {
                Circle()
                    .fill(red)
                    .frame(width: 8, height: 8)
            }
            .keylineTint(red)
        }
    }
}

private struct LockScreenView: View {
    let attributes: MovieActivityAttributes
    let state: MovieActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(attributes.title)
                    .lineLimit(1)
                Spacer()
                Remaining(attributes: attributes, state: state)
            }
            .font(.caption)
            .foregroundStyle(gray)
            RedLine(attributes: attributes, state: state)
        }
        .padding()
    }
}

/// Thin red line, advancing on its own unless paused.
private struct RedLine: View {
    let attributes: MovieActivityAttributes
    let state: MovieActivityAttributes.ContentState

    var body: some View {
        Group {
            if state.pausedElapsed != nil {
                ProgressView(value: attributes.progress(for: state))
            } else {
                ProgressView(timerInterval: state.startTime...attributes.endTime(for: state),
                             countsDown: false,
                             label: { EmptyView() },
                             currentValueLabel: { EmptyView() })
            }
        }
        .progressViewStyle(.linear)
        .tint(red)
    }
}

/// Time remaining, or "Paused".
private struct Remaining: View {
    let attributes: MovieActivityAttributes
    let state: MovieActivityAttributes.ContentState

    var body: some View {
        let now = Date()
        let end = attributes.endTime(for: state)
        if state.pausedElapsed != nil {
            Text("Paused")
                .foregroundStyle(gray)
        } else if end <= now {
            Text("Ended")
                .foregroundStyle(gray)
        } else {
            Text(timerInterval: now...end, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(red)
        }
    }
}
