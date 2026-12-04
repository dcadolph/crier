import SwiftUI

import CrierKit

// ThemeKey carries the reader's colors down to the lists and rows, or nil for the system's own.
private struct ThemeKey: EnvironmentKey {
    // defaultValue draws in the system's colors.
    static let defaultValue: BandTheme? = nil
}

extension EnvironmentValues {
    // crierTheme is the reader's colors, or nil for the system's own.
    var crierTheme: BandTheme? {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

// Themed paints a news list in the reader's colors: the background behind the list, the text, the tint, and
// light or dark controls to suit the background. With no theme it leaves the system's colors alone.
struct Themed: ViewModifier {
    // theme is the reader's colors, or nil for the system's own.
    let theme: BandTheme?

    // body paints the content.
    func body(content: Content) -> some View {
        if let theme {
            content
                .scrollContentBackground(.hidden)
                .background(theme.background)
                .foregroundStyle(theme.foreground)
                .tint(theme.accent)
                .environment(\.colorScheme, theme.isDark ? .dark : .light)
                .environment(\.crierTheme, theme)
                .toolbarBackground(theme.background, for: .navigationBar)
        } else {
            content
        }
    }
}

// ThemedRow paints one list row's background in the reader's colors.
struct ThemedRow: ViewModifier {
    // theme is the reader's colors, read from the list around the row.
    @Environment(\.crierTheme) private var theme

    // body paints the row.
    func body(content: Content) -> some View {
        if let theme {
            content.listRowBackground(theme.background)
        } else {
            content
        }
    }
}

extension View {
    // themed paints a news list in the reader's colors.
    func themed(_ theme: BandTheme?) -> some View {
        modifier(Themed(theme: theme))
    }

    // themedRow paints a list row's background in the reader's colors.
    func themedRow() -> some View {
        modifier(ThemedRow())
    }
}
