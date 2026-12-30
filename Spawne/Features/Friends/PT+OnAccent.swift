import SwiftUI

extension PT {
    /// Text and icons placed on top of the accent colour. In dark mode the default purple needs white,
    /// and every other theme's accent is bright enough to need its dark background colour.
    /// Light mode darkens every accent, so white always works there.
    static var onAccent: Color {
        adaptive(theme.id == RewardCatalog.defaultThemeID ? .white : theme.backgroundColor, light: .white)
    }
}
