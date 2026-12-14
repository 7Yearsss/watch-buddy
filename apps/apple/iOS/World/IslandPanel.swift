import SwiftUI

/// The island's panels (the board, a spot to set things out, the pocket, the sign's list) are pages of the same
/// journal: its paper, its ink, its pixel title, its leather and paper buttons, whatever the phone's light or dark.
extension View {
    func islandPanel() -> some View {
        foregroundStyle(Paper.ink)
            .environment(\.colorScheme, .light)
            .environment(\.inJournal, true)
            .presentationBackground(Paper.card)
            .presentationCornerRadius(28)
            .presentationDragIndicator(.visible)
            // A tap or a scroll inside goes to what's inside first, not to the sheet's own drag.
            .presentationContentInteraction(.scrolls)
            .preferredColorScheme(.light)
    }
}

/// A panel's title in the journal's pixel lettering, with what it counts (beans, say) on the right.
struct PanelTitle<Trailing: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Text(title).font(PixelFont.font(24)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
    }
}

extension PanelTitle where Trailing == EmptyView {
    init(_ title: LocalizedStringKey) {
        self.title = title
        trailing = EmptyView()
    }
}
