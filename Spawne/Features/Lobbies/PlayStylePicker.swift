import SwiftUI

/// Casual or competitive, and where the player usually plays.
struct PlayStylePicker: View {
    // One column at the largest text sizes, so names fit.
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var preferences: PlayerPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Mode").font(.headline)
                Picker("Mode", selection: $preferences.style) {
                    ForEach(PlayStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Region").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 260 : 145), spacing: 10)], spacing: 10) {
                    ForEach(PlayRegion.all, id: \.self) { region in
                        ChoiceButton(title: region, isSelected: preferences.region == region) {
                            preferences.region = preferences.region == region ? "" : region
                        }
                    }
                }
            }
        }
    }
}
