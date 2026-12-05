/// AIDraftBoardView.swift
///
/// Main AI Draft mode screen: a live snake draft between the user and 19
/// AI-controlled teams. Shows who's on the clock, lets the user pick a player
/// on their turn, auto-resolves AI picks on a short timer (with skip
/// controls), and lets the user browse any team's roster so far.
import SwiftUI

/// Drives one full AI Draft session from the revealed draft position through
/// to a completed squad for every participant, then reports completion so
/// `GameView` can move on to the normal post-draft lineup screen.
struct AIDraftBoardView: View {
    @EnvironmentObject var gameState: GameState
    let userDraftPosition: Int
    let onComplete: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var participants: [AIDraftParticipant] = []
    @State private var pickOrder: [Int] = []
    @State private var currentPickIndex = 0
    @State private var availablePlayers: [Player] = []
    @State private var draftLog: [AIDraftPick] = []
    @State private var pendingTask: Task<Void, Never>?
    @State private var countdownRemaining: Double = 0
    @State private var showTeamSheet: AIDraftParticipant?
    @State private var searchText = ""
    @State private var showOnlyNeededPositions = true

    private var formation: Formation { gameState.selectedFormation }
    private var rounds: Int { formation.slots.count }
    private var totalPicks: Int { pickOrder.count }
    private var currentRound: Int { min(rounds, currentPickIndex / max(1, participants.count) + 1) }
    private var currentParticipantIndex: Int? {
        currentPickIndex < pickOrder.count ? pickOrder[currentPickIndex] : nil
    }
    private var isUsersTurn: Bool {
        guard let idx = currentParticipantIndex else { return false }
        return participants[idx].isUser
    }
    private var userParticipantIndex: Int { userDraftPosition - 1 }

    private var adaptiveOverlay: Color { adaptiveOverlayColor(for: colorScheme) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                header
                onTheClockCard
                lastPickCard
                if let idx = currentParticipantIndex, participants[idx].isUser {
                    playerPicker
                } else if currentParticipantIndex != nil {
                    aiTimerCard
                }
                nextUpStrip
                teamsStrip
                draftLogSection
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .overlay {
            if let team = showTeamSheet {
                adaptiveOverlay
                    .ignoresSafeArea()
                    .onTapGesture { showTeamSheet = nil }

                teamRosterCard(for: team)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: showTeamSheet != nil)
        .onAppear { if participants.isEmpty { setupDraft() } }
    }

    // MARK: - Header / On the Clock

    private var header: some View {
        VStack(spacing: 2) {
            Text("AI Draft")
                .font(.title2.weight(.bold))
            Text("Round \(currentRound) of \(rounds) · Pick \(min(currentPickIndex + 1, totalPicks)) of \(totalPicks)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    @ViewBuilder
    private var onTheClockCard: some View {
        if let idx = currentParticipantIndex {
            let participant = participants[idx]
            VStack(spacing: 4) {
                Text("ON THE CLOCK")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
                HStack(spacing: 6) {
                    Text(participant.name)
                        .font(.title3.weight(.bold))
                    if participant.isUser {
                        Text("YOU")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.teal)
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                    }
                }
            }
            .id(idx)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .animation(.easeOut(duration: 0.25), value: currentPickIndex)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(participant.isUser ? Color.teal.opacity(0.15) : Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(participant.isUser ? Color.teal : Color.clear, lineWidth: 2)
            )
        } else {
            VStack(spacing: 4) {
                Text("Draft Complete!")
                    .font(.title3.weight(.bold))
                    .foregroundColor(.green)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.green.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    /// The most recent pick, shown prominently near the top so it's obvious
    /// at a glance who was just taken and by which team.
    @ViewBuilder
    private var lastPickCard: some View {
        if let pick = draftLog.first {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(pick.participantName) drafted \(pick.player.name)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(pick.player.team) · \(pick.player.effectivePositions.map(\.rawValue).joined(separator: "/"))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text("\(pick.player.ovrRating)")
                    .font(.title3.weight(.bold))
                    .foregroundColor(.blue)
            }
            .padding(10)
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .id(pick.id)
            .transition(.move(edge: .top).combined(with: .opacity))
            .animation(.easeOut(duration: 0.25), value: pick.id)
        }
    }

    private var nextUpStrip: some View {
        let start = currentPickIndex + 1
        let end = min(currentPickIndex + 5, pickOrder.count)
        let upcoming: [String] = start < end ? (start..<end).map { participants[pickOrder[$0]].name } : []
        return Group {
            if !upcoming.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("NEXT UP")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(upcoming.enumerated()), id: \.offset) { _, name in
                                Text(name)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color(.systemGray6))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - AI Turn

    private var aiTimerCard: some View {
        let fast = UserDefaults.standard.bool(forKey: "fastMode")
        let total = fast ? 0.4 : 5.0
        return VStack(spacing: 10) {
            ProgressView(value: total - countdownRemaining, total: total)
                .tint(.teal)
            Text("Picking in \(String(format: "%.1f", max(0, countdownRemaining)))s...")
                .font(.caption)
                .foregroundColor(.secondary)
            HStack(spacing: 12) {
                Button("Skip This Pick") { skipCurrentPick() }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 10))
                Button("Skip to My Pick") { skipToMyPick() }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 10))
                    .tint(.teal)
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(.vertical, 8)
    }

    // MARK: - User Turn

    private var userOpenPositions: Set<Position> {
        AIDraftLogic.openPositions(roster: participants.indices.contains(userParticipantIndex) ? participants[userParticipantIndex].roster : [:], formation: formation)
    }

    private var filteredAvailablePlayers: [Player] {
        var players = availablePlayers
        if showOnlyNeededPositions {
            let needed = userOpenPositions
            players = players.filter { $0.effectivePositions.contains(where: needed.contains) }
        }
        if !searchText.isEmpty {
            players = players.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
        return players.sorted { $0.ovrRating > $1.ovrRating }
    }

    private var playerPicker: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search players", text: $searchText)
                Toggle(isOn: $showOnlyNeededPositions) {
                    Text("Needed only")
                        .font(.caption.weight(.semibold))
                }
                .toggleStyle(.button)
                .controlSize(.small)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            LazyVStack(spacing: 6) {
                ForEach(filteredAvailablePlayers.prefix(150)) { player in
                    Button(action: { userDidPick(player) }) {
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(player.positions.first?.categoryColor ?? .clear)
                                .frame(width: 5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(player.name).font(.headline)
                                Text(player.team).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(player.ovrRating)").font(.title3.weight(.bold)).foregroundColor(.blue)
                                Text(player.effectivePositions.map(\.rawValue).joined(separator: "/"))
                                    .font(.caption2).foregroundColor(.secondary)
                            }
                        }
                        .padding(10)
                        .background(Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
                if filteredAvailablePlayers.isEmpty {
                    Text("No eligible players match this filter.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 12)
                }
            }
        }
    }

    // MARK: - Teams Strip / Roster Viewer

    private var teamsStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("TEAMS")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
            LazyVGrid(columns: Array(repeating: .init(.flexible()), count: 2), spacing: 8) {
                ForEach(participants) { participant in
                    Button(action: { showTeamSheet = participant }) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(participant.name)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                        .foregroundColor(.primary)
                                    Text("\(participant.roster.count)/\(rounds) drafted")
                                        .font(.system(size: 9))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            if !participant.roster.isEmpty {
                                Text(draftedNames(for: participant))
                                    .font(.system(size: 8))
                                    .foregroundColor(.secondary)
                                    .lineLimit(3)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(8)
                        .background(participant.isUser ? Color.teal.opacity(0.12) : Color(.systemGray6))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// The names of everyone a team has drafted so far, in slot order, for
    /// the compact inline summary shown directly on the draft screen.
    private func draftedNames(for participant: AIDraftParticipant) -> String {
        participant.roster.sorted { $0.key < $1.key }.map { $0.value.name }.joined(separator: ", ")
    }

    private func teamRosterCard(for participant: AIDraftParticipant) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(participant.name)
                    .font(.title3.weight(.bold))
                Spacer()
                Button(action: { showTeamSheet = nil }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            FieldView(
                formation: formation,
                assignedPlayers: participant.roster,
                onEmptySlotTap: { _, _ in },
                onFilledSlotTap: nil
            )
            .frame(height: 320)
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: 380)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.2), radius: 20)
        .padding(32)
    }

    // MARK: - Draft Log

    private var draftLogSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("DRAFT BOARD")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
            LazyVStack(spacing: 4) {
                ForEach(draftLog) { pick in
                    HStack {
                        Text("R\(pick.round)")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(.secondary)
                            .frame(width: 28, alignment: .leading)
                        Text(pick.participantName)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(pick.isUser ? .teal : .primary)
                            .lineLimit(1)
                            .frame(width: 90, alignment: .leading)
                        Text(pick.player.name)
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Text("\(pick.player.ovrRating)")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
                if draftLog.isEmpty {
                    Text("No picks yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - Draft Engine

    /// Builds the 20 participants (the user at their revealed slot, 19 AI
    /// teams named after real league clubs), the snake pick order, and the
    /// shared player pool, then kicks off the first pick.
    private func setupDraft() {
        let clubNames = Array(leagueTeams.shuffled().prefix(19)).map(\.name)
        var names: [String] = []
        var cursor = 0
        for position in 1...20 {
            if position == userDraftPosition {
                names.append(customTeamName())
            } else {
                names.append(clubNames[cursor])
                cursor += 1
            }
        }
        participants = names.enumerated().map { idx, name in
            AIDraftParticipant(id: UUID(), name: name, isUser: idx + 1 == userDraftPosition)
        }
        pickOrder = AIDraftLogic.buildPickOrder(participantCount: participants.count, rounds: rounds)

        // Not every eligible player makes it into a given draft: randomly hold
        // back a chunk of the pool so the available talent varies run to run,
        // as long as enough remains to actually fill every team's roster.
        var pool = gameState.leagueFiltered(GameData.players)
        let needed = pickOrder.count
        let keepFraction = Double.random(in: 0.6...0.9)
        let targetCount = max(needed, Int(Double(pool.count) * keepFraction))
        if pool.count > targetCount {
            pool = Array(pool.shuffled().prefix(targetCount))
        }
        if pool.count < needed {
            pool = GameData.players
        }
        availablePlayers = pool

        currentPickIndex = 0
        draftLog = []
        scheduleCurrentPick()
    }

    /// Starts (or restarts) the countdown toward auto-resolving the current
    /// pick, unless it's the user's turn, in which case nothing is scheduled
    /// and the picker UI simply waits for a tap.
    private func scheduleCurrentPick() {
        guard let idx = currentParticipantIndex else {
            finishDraft()
            return
        }
        guard !participants[idx].isUser else {
            countdownRemaining = 0
            return
        }
        pendingTask?.cancel()
        let capturedIndex = currentPickIndex
        let totalDelay = UserDefaults.standard.bool(forKey: "fastMode") ? 0.4 : 5.0
        countdownRemaining = totalDelay
        pendingTask = Task { @MainActor in
            var remaining = totalDelay
            while remaining > 0 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled || capturedIndex != currentPickIndex { return }
                remaining -= 0.1
                countdownRemaining = max(0, remaining)
            }
            guard !Task.isCancelled, capturedIndex == currentPickIndex else { return }
            resolveOnePick()
            scheduleCurrentPick()
        }
    }

    /// Resolves exactly the current pick synchronously (no delay): an AI pick
    /// via `AIDraftLogic`, or the user's chosen player when provided. Assigns
    /// the player into the drafting team's roster and, for the user, into
    /// `gameState.assignedPlayers` directly so the squad stays live-synced.
    private func resolveOnePick(userPlayer: Player? = nil) {
        guard let idx = currentParticipantIndex else { return }
        let player: Player?
        if participants[idx].isUser {
            player = userPlayer
        } else {
            player = AIDraftLogic.pick(for: participants[idx].roster, formation: formation, from: availablePlayers)
        }
        guard let player,
              let slot = AIDraftLogic.firstOpenSlot(for: player, roster: participants[idx].roster, formation: formation) else {
            currentPickIndex += 1
            return
        }
        participants[idx].roster[slot] = player
        availablePlayers.removeAll { $0.id == player.id }
        draftLog.insert(
            AIDraftPick(round: currentRound, pickNumber: currentPickIndex + 1, participantName: participants[idx].name, isUser: participants[idx].isUser, player: player),
            at: 0
        )
        if participants[idx].isUser {
            gameState.assignPlayer(player, toSlot: slot)
        }
        currentPickIndex += 1
    }

    /// Instantly resolves the current AI pick (bypassing the timer) and moves on.
    private func skipCurrentPick() {
        guard let idx = currentParticipantIndex, !participants[idx].isUser else { return }
        pendingTask?.cancel()
        resolveOnePick()
        scheduleCurrentPick()
    }

    /// Instantly resolves every consecutive AI pick until the user is back on
    /// the clock (or the draft ends).
    private func skipToMyPick() {
        pendingTask?.cancel()
        while let idx = currentParticipantIndex, !participants[idx].isUser {
            resolveOnePick()
        }
        scheduleCurrentPick()
    }

    /// Called when the user taps a player during their own turn.
    private func userDidPick(_ player: Player) {
        resolveOnePick(userPlayer: player)
        scheduleCurrentPick()
    }

    /// Converts every AI team's finished roster into a `Team` strength rating
    /// and stores them on `GameState` for the season simulation to use.
    private func finishDraft() {
        pendingTask?.cancel()
        let results: [AIDraftTeamResult] = participants.filter { !$0.isUser }.map { p in
            AIDraftTeamResult(
                id: p.id,
                name: p.name,
                roster: p.roster,
                team: AIDraftLogic.teamRating(from: p.roster, formation: formation, name: p.name)
            )
        }
        gameState.aiDraftOpponents = results
        SavedGame.save(gameState)
        onComplete()
    }
}
