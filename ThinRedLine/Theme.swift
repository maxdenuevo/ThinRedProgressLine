//
//  Theme.swift
//  ThinRedLine
//
//  Centralized color palette per the design spec:
//    Background  #000000   Accent (red)  #FF3B30   Text  #FFFFFF
//

import SwiftUI

extension Color {
    /// The product's signature red (#FF3B30) — used for the progress line and accents.
    static let trplRed = Color(red: 1.0, green: 0x3B / 255, blue: 0x30 / 255)
    /// Pure black background (#000000).
    static let trplBlack = Color.black
    /// Secondary / muted text (#8E8E93).
    static let trplSecondary = Color(red: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255)
}

/// Lets the palette be used with leading-dot syntax in `foregroundStyle`, `tint`, etc.
extension ShapeStyle where Self == Color {
    static var trplRed: Color { .trplRed }
    static var trplBlack: Color { .trplBlack }
    static var trplSecondary: Color { .trplSecondary }
}
