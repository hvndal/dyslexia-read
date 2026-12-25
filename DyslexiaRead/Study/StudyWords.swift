import SwiftUI
import DRCore

/// The sentences about time and sound on the Study screens, and the few rules behind them. Every case is written out as a
/// whole sentence, so each language can word it in its own way. Times are words ("25 minutes"), never a clock.
enum StudyWords {
    static func length(_ minutes: Int) -> LocalizedStringKey {
        return LocalizedStringKey("\(minutes) minutes")
    }

    /// `minutes` as `StudyModel.minutesLeft` gives it, rounded up: 1 is the last minute.
    static func timeLeft(_ minutes: Int) -> LocalizedStringKey {
        if minutes <= 1 { return LocalizedStringKey("Less than a minute") }
        return LocalizedStringKey("\(minutes) minutes left")
    }

    /// From an hour on, the total is rounded to five minutes. "About" needs no more, and a sentence with two numbers never has
    /// to say "1 minutes".
    static func about(_ total: Int) -> LocalizedStringKey {
        let shown: Int = total < 60 ? total : (total + 2) / 5 * 5
        let hourCount: Int = shown / 60
        let restMinutes: Int = shown % 60
        if hourCount == 0 { return LocalizedStringKey("About \(restMinutes) minutes") }
        if hourCount == 1 && restMinutes == 0 { return LocalizedStringKey("About 1 hour") }
        if hourCount == 1 { return LocalizedStringKey("About 1 hour \(restMinutes) minutes") }
        if restMinutes == 0 { return LocalizedStringKey("About \(hourCount) hours") }
        return LocalizedStringKey("About \(hourCount) hours and \(restMinutes) minutes")
    }

    static func wasRead(_ minutes: Int) -> LocalizedStringKey {
        if minutes <= 0 { return LocalizedStringKey("That was less than a minute") }
        return LocalizedStringKey("That was \(minutes) minutes")
    }

    static func breakAfter(_ minutes: Int) -> LocalizedStringKey {
        return LocalizedStringKey("then a break of \(minutes) minutes")
    }

    static func rounds(_ roundCount: Int) -> LocalizedStringKey {
        return LocalizedStringKey("\(roundCount) rounds")
    }

    static func roundDone(_ roundNumber: Int, of roundCount: Int) -> LocalizedStringKey {
        return LocalizedStringKey("Round \(roundNumber) of \(roundCount) is done")
    }

    /// Reading and breaks together. There is no break after the last round.
    static func totalMinutes(_ plan: StudyPlan) -> Int {
        let rounds = max(1, plan.rounds)
        return plan.readMinutes * rounds + plan.restMinutes * (rounds - 1)
    }

    /// The widths of the blocks that draw a session, in proportion to their minutes. Beside long readings a short break still
    /// gets `least`, or it could not be seen.
    static func blockWidths(_ plan: StudyPlan, room: Double, least: Double) -> (read: Double, rest: Double) {
        let readings = Double(max(1, plan.rounds))
        let breaks = readings - 1
        let rest = breaks > 0 ? max(least, room * Double(plan.restMinutes) / Double(max(1, totalMinutes(plan)))) : 0
        return (max(least, (room - rest * breaks) / readings), rest)
    }

    /// Under the blocks. They differ in height, so the words need no colours.
    static func aboutBlocks(_ plan: StudyPlan) -> LocalizedStringKey {
        if plan.rounds <= 1 {
            return LocalizedStringKey("With one round there is no break. You can stop whenever you want.")
        }
        return LocalizedStringKey("Tall blocks are reading, low blocks are breaks. You can stop whenever you want.")
    }

    // MARK: Volume

    static func volume(_ volume: Double) -> LocalizedStringKey {
        if volume < 0.2 { return LocalizedStringKey("Very quiet") }
        if volume < 0.4 { return LocalizedStringKey("Quiet") }
        if volume < 0.6 { return LocalizedStringKey("Medium") }
        if volume < 0.8 { return LocalizedStringKey("Loud") }
        return LocalizedStringKey("Very loud")
    }

    // MARK: Sounds

    static func soundName(_ sound: StudySound?) -> LocalizedStringKey {
        guard let sound else { return LocalizedStringKey("Off") }
        switch sound {
        case .white: return LocalizedStringKey("White")
        case .pink: return LocalizedStringKey("Pink")
        case .brown: return LocalizedStringKey("Brown")
        case .green: return LocalizedStringKey("Green")
        case .rain: return LocalizedStringKey("Rain")
        case .stream: return LocalizedStringKey("Stream")
        case .waves: return LocalizedStringKey("Waves")
        case .wind: return LocalizedStringKey("Wind")
        case .fan: return LocalizedStringKey("Fan")
        case .train: return LocalizedStringKey("Train")
        case .night: return LocalizedStringKey("Night")
        case .pulse: return LocalizedStringKey("Pulse")
        }
    }

    static func soundSymbol(_ sound: StudySound?) -> String {
        guard let sound else { return "speaker.slash" }
        switch sound {
        case .white: return "waveform"
        case .pink: return "waveform.path"
        case .brown: return "waveform.circle"
        case .green: return "leaf"
        case .rain: return "cloud.rain"
        case .stream: return "drop"
        case .waves: return "water.waves"
        case .wind: return "wind"
        case .fan: return "fanblades"
        case .train: return "tram"
        case .night: return "moon.stars"
        case .pulse: return "waveform.path.ecg"
        }
    }

    // MARK: What a session starts with

    /// The text a session would open: the last one, if it is still there, otherwise the newest. A text that waits for Plus
    /// cannot be opened yet, so it is never put forward.
    static func text(lastID: UUID?, newestFirst documents: [Document], waiting: Set<UUID>) -> Document? {
        let ready = documents.filter { !waiting.contains($0.id) }
        return ready.first { $0.id == lastID } ?? ready.first
    }

    /// The plan the Study screen shows and starts. The numbers of "My own session" can also be changed in Settings.
    static func plan(_ settings: StudySettings) -> StudyPlan {
        settings.plan.kind == .own ? settings.own : settings.plan
    }
}

/// "Next time": the answer to whether the length was good. It is always worked out from the plan that was just used, so
/// tapping twice does not climb twice.
enum NextLength: CaseIterable {
    case shorter, same, longer

    /// The plan to save, or nil when there is nothing shorter or longer to offer.
    func plan(after used: StudyPlan) -> StudyPlan? {
        if self == .same { return used }
        let step = self == .shorter ? -1 : 1
        switch used.kind {
        case .short, .classic, .long:
            let ladder: [StudyPlan] = [.short, .classic, .long]
            guard let index = ladder.firstIndex(where: { $0.kind == used.kind }), ladder.indices.contains(index + step) else { return nil }
            return ladder[index + step]
        case .own:
            let read = used.readMinutes + step * 5
            guard StudyPlan.ownReadRange.contains(read) else { return nil }
            var plan = used
            plan.readMinutes = read
            return plan
        case .chapter:
            // A chapter is as long as it is. A shorter time can still be offered.
            return self == .shorter ? .short : nil
        }
    }
}
