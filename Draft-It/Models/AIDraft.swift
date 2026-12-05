/// AIDraft.swift
///
/// Models and logic for AI Draft mode: a live snake draft where the user and
/// 19 AI-controlled teams (named after real league clubs) take turns picking
/// players, before the resulting rosters feed into the regular season.
import Foundation

/// A finalized AI-drafted opponent: its real club name, the roster it drafted
/// (keyed by formation slot index, matching `GameState.assignedPlayers`), and
/// the `Team` strength rating computed from that roster for the season sim.
struct AIDraftTeamResult: Codable, Identifiable {
    let id: UUID
    let name: String
    let roster: [Int: Player]
    let team: Team
}

/// One live participant in an in-progress AI Draft session (human or AI).
/// Transient view state; only the finished AI sides are persisted, as
/// `AIDraftTeamResult`, once the draft completes.
struct AIDraftParticipant: Identifiable {
    let id: UUID
    let name: String
    let isUser: Bool
    var roster: [Int: Player] = [:]
}

/// One completed pick, shown in the draft board/log (most recent first).
struct AIDraftPick: Identifiable {
    let id = UUID()
    let round: Int
    let pickNumber: Int
    let participantName: String
    let isUser: Bool
    let player: Player
}

/// Stateless helpers that drive an AI Draft session: building the snake pick
/// order, assigning a drafted player to the right formation slot, choosing a
/// pick for an AI team, and converting a finished roster into a `Team` rating.
enum AIDraftLogic {
    /// Builds a snake-order sequence of participant indices: round 1 goes
    /// 0..<count, round 2 reverses, and so on, for `rounds` total rounds.
    static func buildPickOrder(participantCount: Int, rounds: Int) -> [Int] {
        var order: [Int] = []
        order.reserveCapacity(participantCount * rounds)
        for round in 0..<rounds {
            let indices = Array(0..<participantCount)
            order.append(contentsOf: round % 2 == 0 ? indices : indices.reversed())
        }
        return order
    }

    /// The formation positions a roster still needs filled.
    static func openPositions(roster: [Int: Player], formation: Formation) -> Set<Position> {
        Set(formation.slots.enumerated().compactMap { idx, slot in
            roster[idx] == nil ? slot.position : nil
        })
    }

    /// The first open slot index `player` is eligible to fill, or `nil` if the
    /// roster has no compatible open slot left for them.
    static func firstOpenSlot(for player: Player, roster: [Int: Player], formation: Formation) -> Int? {
        for (idx, slot) in formation.slots.enumerated() where roster[idx] == nil {
            if player.effectivePositions.contains(slot.position) {
                return idx
            }
        }
        return nil
    }

    /// Picks a player for an AI team from the shared available pool. Favors
    /// overall rating plus the team's own positional need and how scarce good
    /// players at that position are league-wide, with random noise layered in
    /// so picks aren't deterministic, and an occasional (~12%) flatly
    /// suboptimal pick to simulate a human-like misjudgment.
    static func pick(for roster: [Int: Player], formation: Formation, from pool: [Player]) -> Player? {
        let needed = openPositions(roster: roster, formation: formation)
        guard !needed.isEmpty else { return nil }

        var eligible = pool.filter { $0.effectivePositions.contains(where: needed.contains) }
        if eligible.isEmpty { eligible = pool }
        guard !eligible.isEmpty else { return nil }

        if Double.random(in: 0...1) < 0.12 {
            return eligible.randomElement()
        }

        var supplyByPosition: [Position: Int] = [:]
        var needByPosition: [Position: Int] = [:]
        for pos in needed {
            supplyByPosition[pos] = pool.filter { $0.effectivePositions.contains(pos) }.count
            needByPosition[pos] = formation.slots.enumerated().filter { idx, slot in
                roster[idx] == nil && slot.position == pos
            }.count
        }

        func score(_ player: Player) -> Double {
            let bestPos = player.effectivePositions.first(where: needed.contains) ?? needed.first!
            let supply = supplyByPosition[bestPos] ?? 10
            let scarcityBonus = Double(max(0, 14 - supply)) * 1.4
            let needBonus = Double(needByPosition[bestPos] ?? 0) * 2.5
            let noise = Double.random(in: -7...7)
            return Double(player.ovrRating) + scarcityBonus + needBonus + noise
        }

        let scored = eligible.map { ($0, score($0)) }
        let ranked = scored.sorted { $0.1 > $1.1 }.map(\.0)
        let topN = min(ranked.count, Int.random(in: 1...3))
        return ranked.prefix(topN).randomElement()
    }

    /// Converts a finished roster into a `Team` strength rating, mirroring
    /// `GameState`'s own category-rating formula (average OVR per category,
    /// with a star-player boost for elite ratings) so AI teams are judged by
    /// the same yardstick as the user's squad.
    static func teamRating(from roster: [Int: Player], formation: Formation, name: String) -> Team {
        func category(for position: Position) -> PositionCategory {
            switch position {
            case .GK: return .gk
            case .LB, .CB, .RB, .LWB, .RWB: return .defense
            case .CDM, .CM, .CAM, .LM, .RM: return .midfield
            case .LW, .RW, .CF, .ST: return .attack
            }
        }
        func rating(for cat: PositionCategory) -> Double {
            let ratings: [Double] = formation.slots.enumerated().compactMap { idx, slot in
                guard category(for: slot.position) == cat, let player = roster[idx] else { return nil }
                let ovr = Double(player.ovrRating)
                if ovr >= 95 { return ovr + 4.0 }
                if ovr >= 92 { return ovr + 2.5 }
                if ovr >= 90 { return ovr + 1.5 }
                return ovr
            }
            guard !ratings.isEmpty else { return 70 }
            return ratings.reduce(0, +) / Double(ratings.count)
        }
        return Team(
            name: name,
            offense: Int(rating(for: .attack).rounded()),
            midfield: Int(rating(for: .midfield).rounded()),
            defense: Int(rating(for: .defense).rounded()),
            goalkeeper: Int(rating(for: .gk).rounded())
        )
    }
}
