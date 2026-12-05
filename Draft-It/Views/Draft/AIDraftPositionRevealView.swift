/// AIDraftPositionRevealView.swift
///
/// Pre-draft reveal screen for AI Draft mode: cycles through random pick
/// numbers before settling on the user's actual draft position among the
/// 20 teams (the user plus 19 AI-controlled real league clubs).
import SwiftUI

/// Lottery-style reveal of the user's snake-draft position, matching the
/// cycling-animation convention used by the manager reveal and team roll.
struct AIDraftPositionRevealView: View {
    let totalTeams: Int
    let onComplete: (_ userPosition: Int) -> Void

    @State private var isRevealing = true
    @State private var displayNumber: Int = 1
    @State private var revealedPosition: Int = 1
    @State private var animationId = 0

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "number.circle.fill")
                .font(.system(size: 50))
                .foregroundColor(.teal)

            Text("Draft Position")
                .font(.title2.weight(.bold))

            Text("\(isRevealing ? displayNumber : revealedPosition)")
                .font(.system(size: 64, weight: .heavy, design: .rounded))
                .foregroundColor(isRevealing ? .secondary : .teal)
                .frame(minWidth: 120)

            Text(isRevealing
                 ? "Finding your spot in the draft order..."
                 : "You'll draft \(ordinal(revealedPosition)) out of \(totalTeams) teams")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .frame(minHeight: 40)

            if !isRevealing {
                Button(action: { onComplete(revealedPosition) }) {
                    Text("Continue to Draft")
                        .frame(maxWidth: .infinity)
                        .font(.headline.weight(.bold))
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 10))
                .controlSize(.large)
                .tint(.teal)
                .padding(.horizontal, 40)
                .transition(.opacity)
            }
        }
        .padding(32)
        .frame(maxWidth: 360)
        .onAppear { startReveal() }
    }

    /// Rolls the final draft position, then either shows it immediately in
    /// fast mode or cycles random numbers before locking in, mirroring the
    /// manager-reveal and team-roll animation timing elsewhere in the app.
    private func startReveal() {
        let finalPosition = Int.random(in: 1...totalTeams)
        animationId += 1
        let currentId = animationId

        guard !UserDefaults.standard.bool(forKey: "fastMode") else {
            revealedPosition = finalPosition
            isRevealing = false
            return
        }

        var count = 0
        func cycle() {
            guard currentId == animationId else { return }
            guard count < 20 else {
                revealedPosition = finalPosition
                withAnimation { isRevealing = false }
                return
            }
            displayNumber = Int.random(in: 1...totalTeams)
            count += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { cycle() }
        }
        cycle()
    }
}

#Preview {
    AIDraftPositionRevealView(totalTeams: 20, onComplete: { _ in })
}
