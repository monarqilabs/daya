import Foundation

enum ReminderKind: String, Codable, CaseIterable {
    case water, stretch, eyes, posture, breathe, pomodoro, bedtime, prayer, calendar, mac   // mac: read-only Mac care cards
}
enum CardAction: String, Codable { case log, snooze, skip, start }

struct Card: Equatable {
    var id: String
    var kind: ReminderKind
    var title: String
    var subtitle: String
    var actions: [CardAction]
    var clip: String   // "hold_card" or "run_card"
}

/// Implemented by the pet UI layer (later); engines only talk to this.
@MainActor protocol PetDirector: AnyObject {
    func deliver(card: Card)
    func play(clip: String)
    func quiet(_ on: Bool)
}

extension Card {
    static func make(_ k: ReminderKind, id: String? = nil) -> Card {
        let (t, s, a, c): (String, String, [CardAction], String) = {
            switch k {
            case .water: return (L10n.t("card.water"), L10n.t("card.water.s"), [.log, .snooze, .skip], "hold_card")
            case .stretch, .posture: return (L10n.t("card.stretch"), L10n.t("card.stretch.s"), [.log, .snooze, .skip], "run_card")
            case .eyes: return (L10n.t("card.eyes"), L10n.t("card.eyes.s"), [.start, .snooze, .skip], "hold_card")
            case .breathe: return (L10n.t("breathe"), L10n.t("card.breathe.s"), [.start, .skip], "hold_card")
            case .pomodoro: return (L10n.t("focus"), L10n.t("card.pomo.s"), [.start, .skip], "run_card")
            case .bedtime: return (L10n.t("card.bed"), L10n.t("card.bed.s"), [.snooze, .skip], "hold_card")
            case .prayer: return (L10n.t("card.prayer"), "", [.skip], "hold_card")
            case .calendar: return (L10n.t("card.event"), "", [.skip], "hold_card")
            case .mac: return ("", "", [.start, .skip], "think")
            }
        }()
        return Card(id: id ?? k.rawValue, kind: k, title: t, subtitle: s, actions: a, clip: c)
    }
}
