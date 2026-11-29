import ActivityKit

@available(iOS 16.1, *)
struct CraftActivityAttributes: ActivityAttributes {
    struct Transition: Codable, Hashable {
        let at: Double
        let detail: String
        let duration: Double?
    }
    /// A button on the Lock Screen and the expanded island. It opens the app
    /// at its deep link; a widget cannot run the app's code any other way.
    struct Action: Codable, Hashable {
        let label: String
        let deepLink: String
    }
    /// A row of stars in place of the segment bar: `max` drawn, `value` of
    /// them filled. An invitation to rate, not five buttons: the card opens
    /// the app at its deep link like the rest of it.
    struct Rating: Codable, Hashable {
        let max: Int
        var value: Int?
    }
    struct ContentState: Codable, Hashable {
        var status: String
        let distanceMeters: Double
        let durationSeconds: Double
        var progress: Double
        var staleStatus: String?
        var detail: String?
        /// Epoch milliseconds. SwiftUI advances these timers without app updates.
        var sessionStartedAt: Double?
        var timerStartedAt: Double?
        var timerEndsAt: Double?
        var paused: Bool?
        var remainingSeconds: Double?
        var heartRate: Double?
        var showsDistance: Bool?
        /// Staged progress (an order, a delivery, a booking): `steps` segments,
        /// filled up to `step` (1-based), the current one by `stepProgress`.
        /// Absent, the activity is the timed session it always was.
        var steps: Int?
        var step: Int?
        var stepProgress: Double?
        /// The compact island's trailing text, such as "49-76 min".
        var trailingText: String?
        var actions: [Action]?
        /// A few words drawn before `detail` in a tone of their own, such as
        /// "On-time" before "Arriving now". The tone is "positive" unless it
        /// says "warning".
        var detailAccent: String?
        var detailAccentTone: String?
        var rating: Rating?
    }

    let activityId: String
    let title: String
    var symbol: String?
    var deepLink: String?
    var tint: String?
}


/// The whole plan stays in the app process. Only ContentState crosses
/// ActivityKit's 4 KB payload boundary, regardless of the workout's length.
@available(iOS 16.1, *)
struct CraftActivityTimeline {
    var pending: [CraftActivityAttributes.Transition]

    mutating func advance(_ state: inout CraftActivityAttributes.ContentState, to milliseconds: Double) {
        let due = pending.prefix { $0.at <= milliseconds }
        guard let next = due.last else { return }
        pending.removeFirst(due.count)
        state.detail = next.detail
        state.timerStartedAt = next.duration == nil ? state.sessionStartedAt : next.at
        state.timerEndsAt = next.duration.map { next.at + $0 * 1000 }
        state.remainingSeconds = next.duration.map { max(0, $0 - (milliseconds - next.at) / 1000) }
        state.progress = 0
        if next.duration == 0 { state.status = next.detail; state.paused = true; state.progress = 1 }
    }
}
