/// WhatsNewView.swift
///
/// Popup summarizing the latest update, shown once per version the first
/// time the app launches after that version's notes have been published.
import SwiftUI

/// Tracks which "what's new" version the user has already seen, persisted in
/// UserDefaults. Bump `currentVersion` and update `WhatsNewView`'s copy
/// whenever a new update should show its own popup.
enum WhatsNew {
    static let currentVersion = "3.0"
    private static let lastSeenKey = "lastSeenWhatsNewVersion"

    /// Whether the popup should be shown: true on a fresh install or whenever
    /// the user hasn't yet seen `currentVersion`'s notes.
    static var shouldShow: Bool {
        UserDefaults.standard.string(forKey: lastSeenKey) != currentVersion
    }

    /// Records that the user has seen `currentVersion`'s update notes.
    static func markSeen() {
        UserDefaults.standard.set(currentVersion, forKey: lastSeenKey)
    }
}

/// Modal popup listing the headline changes for the current update.
struct WhatsNewView: View {
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "sparkles")
                .font(.system(size: 40))
                .foregroundColor(.yellow)

            Text("New Update: \(WhatsNew.currentVersion)")
                .font(.title2.weight(.bold))

            VStack(alignment: .leading, spacing: 12) {
                whatsNewRow(icon: "person.fill.badge.plus", text: "Added 2 new players")
                whatsNewRow(icon: "trophy.fill", text: "New game mode: Tournament mode")
                whatsNewRow(icon: "person.3.fill", text: "New game mode: AI Draft")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("Have fun playing Draft It!")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button(action: onDismiss) {
                Text("Got it!")
                    .frame(maxWidth: .infinity)
                    .font(.headline.weight(.bold))
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 10))
            .controlSize(.large)
            .tint(.green)
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.2), radius: 20)
        .padding(32)
    }

    private func whatsNewRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundColor(.green)
                .frame(width: 22)
            Text(text)
                .font(.subheadline)
        }
    }
}

#Preview {
    WhatsNewView(onDismiss: {})
}
