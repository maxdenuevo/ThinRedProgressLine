//
//  Theme.swift
//  ThinRedLine
//
//  The color tokens, by lighting. Foyer is before the film: neutral grays.
//  Sala is with the lights down: red on black, nothing else lit.
//
//  SHARED FILE: member of the iPhone app, the watch app and the widget
//  extension, so the red is defined once.
//

import SwiftUI

nonisolated struct Palette {
    /// Bars, panels and posters without an image.
    let surface: Color
    /// Behind the line. Decorative and barely visible on purpose.
    let track: Color
    /// Secondary text.
    let ink2: Color
    /// The line: #FF3B30, the product's signature red.
    let line = Color(hex: 0xFF3B30)
    /// The line while the film is paused.
    let linePaused = Color(hex: 0xB3261E)

    static let foyer = Palette(surface: Color(hex: 0x141414),
                               track: Color(hex: 0x262626),
                               ink2: Color(hex: 0x8E8E93))
    static let sala = Palette(surface: .black,
                              track: Color(hex: 0x2E0B09),
                              ink2: Color(hex: 0xE0352B))
}

extension EnvironmentValues {
    /// Set once at the root of a screen; the watch and cinema mode use `.sala`.
    @Entry var palette = Palette.foyer
}

nonisolated extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255,
                  green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Shorthands for the iPhone screens

extension Color {
    static let trplRed = Palette.foyer.line
    static let trplBlack = Color.black
    static let trplSecondary = Palette.foyer.ink2
}

/// Lets the palette be used with leading-dot syntax in `foregroundStyle`, `tint`, etc.
extension ShapeStyle where Self == Color {
    static var trplRed: Color { .trplRed }
    static var trplBlack: Color { .trplBlack }
    static var trplSecondary: Color { .trplSecondary }
}
