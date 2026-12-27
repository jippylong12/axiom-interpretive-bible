import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Unified visual brand tokens for Axiom Interpretive Bible (`aibproject.org` family).
/// - Light: Warm Archival Linen (`#F7F3EB` paper, `#FDFBF7` surface, `#EFE9DC` sunken, `#1D1A16` ink)
/// - Dark: Obsidian Codex Vellum (`#121317` paper, `#181A20` surface, `#0D0E12` sunken, `#EFE9DE` ink)
public enum AIBTheme {
    // MARK: - Adaptive Surface & Ink Tokens

    public static let paper = adaptiveColor(light: 0xF7F3EB, dark: 0x121317)
    public static let paperElevated = adaptiveColor(light: 0xFDFBF7, dark: 0x181A20)
    public static let surface = paperElevated
    public static let paperSunken = adaptiveColor(light: 0xEFE9DC, dark: 0x0D0E12)
    public static let sunken = paperSunken

    public static let ink = adaptiveColor(light: 0x1D1A16, dark: 0xEFE9DE)
    public static let inkSecondary = adaptiveColor(light: 0x4A443B, dark: 0xBEB6A8)
    public static let inkMuted = adaptiveColor(light: 0x766D60, dark: 0x888073)
    public static let rule = adaptiveColor(light: 0xDCD3C2, dark: 0x282B33)

    public static let primary = adaptiveColor(light: 0x9A4420, dark: 0xE0A958)
    public static let accentGold = adaptiveColor(light: 0x966B1D, dark: 0xE0A958)

    /// Subtle warm wash applied across a target verse when arriving from Search or Saved.
    public static let searchArrivalVerseWash = adaptiveColor(
        light: 0xE8B949,
        dark: 0xE0A958,
        lightAlpha: 0.17,
        darkAlpha: 0.17
    )

    /// Stronger luminous callout applied behind matched search words inside the target verse.
    public static let searchArrivalTermFill = adaptiveColor(
        light: 0xE2A42B,
        dark: 0xE8B256,
        lightAlpha: 0.38,
        darkAlpha: 0.38
    )

    // MARK: - 4-Color Verse Highlight Fills & Swatches

    /// Translucent background fill applied behind highlighted scripture verses.
    public static func highlightFill(for color: HighlightColor) -> Color {
        switch color {
        case .gold:
            return adaptiveColor(light: 0xE8B949, dark: 0xD4A238, lightAlpha: 0.30, darkAlpha: 0.28)
        case .terracotta:
            return adaptiveColor(light: 0xC86B49, dark: 0xD97B59, lightAlpha: 0.26, darkAlpha: 0.28)
        case .sage:
            return adaptiveColor(light: 0x5E8C61, dark: 0x6CA370, lightAlpha: 0.26, darkAlpha: 0.28)
        case .indigo:
            return adaptiveColor(light: 0x5668A6, dark: 0x7286CC, lightAlpha: 0.24, darkAlpha: 0.30)
        }
    }

    /// Solid swatch dot color for the highlight picker & filter chips.
    public static func highlightSwatch(for color: HighlightColor) -> Color {
        switch color {
        case .gold:
            return adaptiveColor(light: 0xC99220, dark: 0xE0B24D)
        case .terracotta:
            return adaptiveColor(light: 0xB85635, dark: 0xDC7A59)
        case .sage:
            return adaptiveColor(light: 0x4E7D52, dark: 0x74AD78)
        case .indigo:
            return adaptiveColor(light: 0x4A5B96, dark: 0x7B8FD6)
        }
    }

    // MARK: - Editorial Typography Helpers

    public static func scriptureFont(scale: Double = ReaderPreferences.defaultFontScale) -> Font {
        let clamped = ReaderPreferences.clampFontScale(scale)
        return .system(size: 19.0 * clamped, weight: .regular, design: .serif)
    }

    public static func verseNumberFont(scale: Double = ReaderPreferences.defaultFontScale) -> Font {
        let clamped = ReaderPreferences.clampFontScale(scale)
        return .system(size: 12.0 * clamped, weight: .semibold, design: .default).monospacedDigit()
    }

    public static func footnoteFont(scale: Double = ReaderPreferences.defaultFontScale) -> Font {
        let clamped = ReaderPreferences.clampFontScale(scale)
        return .system(size: 14.0 * clamped, weight: .regular, design: .serif)
    }

    public static func colorScheme(for mode: AIBAppearanceMode) -> ColorScheme? {
        switch mode {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    // MARK: - Platform Adaptive Color Builder

    private static func adaptiveColor(
        light: UInt32,
        dark: UInt32,
        lightAlpha: CGFloat = 1.0,
        darkAlpha: CGFloat = 1.0
    ) -> Color {
        let lr = CGFloat((light >> 16) & 0xFF) / 255.0
        let lg = CGFloat((light >> 8) & 0xFF) / 255.0
        let lb = CGFloat(light & 0xFF) / 255.0

        let dr = CGFloat((dark >> 16) & 0xFF) / 255.0
        let dg = CGFloat((dark >> 8) & 0xFF) / 255.0
        let db = CGFloat(dark & 0xFF) / 255.0

        #if canImport(UIKit)
        return Color(
            uiColor: UIColor { traits in
                if traits.userInterfaceStyle == .dark {
                    return UIColor(red: dr, green: dg, blue: db, alpha: darkAlpha)
                }
                return UIColor(red: lr, green: lg, blue: lb, alpha: lightAlpha)
            }
        )
        #elseif canImport(AppKit)
        return Color(
            nsColor: NSColor(name: nil) { appearance in
                let match = appearance.bestMatch(from: [.darkAqua, .aqua])
                if match == .darkAqua {
                    return NSColor(srgbRed: dr, green: dg, blue: db, alpha: darkAlpha)
                }
                return NSColor(srgbRed: lr, green: lg, blue: lb, alpha: lightAlpha)
            }
        )
        #else
        return Color(red: lr, green: lg, blue: lb, opacity: lightAlpha)
        #endif
    }
}
