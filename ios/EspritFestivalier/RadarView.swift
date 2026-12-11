import EFData
import EFDesign
import EFDomain
import SwiftUI

/// « Radar » (STORY-089), pushed from E5 when I go: my friends by proximity, in words, never meters.
struct RadarView: View {
    @State private var model: RadarModel

    init(environment: AppEnvironment) {
        _model = State(initialValue: RadarModel(
            service: environment.socialService, isDemo: environment.isDemo, now: { appNow() }))
    }

    var body: some View {
        List {
            Section {
                ForEach(Array(model.radar.entries.enumerated()), id: \.element.friend.id) { index, entry in
                    row(entry)
                        .listRowBackground(EFColorToken.card.color)
                        .accessibilityIdentifier("radar.friend.\(index)")
                }
            }
            if let caption = model.demoCaption {
                Section { DemoCaption(text: caption).accessibilityIdentifier("radar.demoCaption") }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .scrollContentBackground(.hidden)
        .background(EFColorToken.bg.color)
        .navigationTitle("Radar")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
    }

    private func row(_ entry: RadarEntry) -> some View {
        HStack {
            PersonRow(name: entry.friend.displayName, pseudo: entry.friend.pseudo.value)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.level.title).efText(.strongLabel).foregroundStyle(EFTextColor.accentDark.color)
                if let detail = entry.trend?.title ?? entry.lastSeenText {
                    Text(detail).efText(.caption).foregroundStyle(EFTextColor.muted.color)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.accessibilityLabel)
    }
}
