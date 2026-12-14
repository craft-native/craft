import ActivityKit
import Foundation
import HealthKit

/// ActivityKit belongs to the process, not a web view or a retained STX screen.
/// A stable application activityId reattaches after a screen or app restart.
enum CraftLiveActivities {
    private static var scheduled: [String: Task<Void, Never>] = [:]
    private static var watching: [String: Task<Void, Never>] = [:]
    private static var tokenWatching: [String: Task<Void, Never>] = [:]
    private static var lastPushTokens: [String: String] = [:]
    private static var workoutOwner: (key: String, id: String)?
    private static var startingWorkout: String?
    private static let remoteStorageKey = "craft.liveActivities.remoteIds"
    /// Activities this process asked ActivityKit to keep reachable from a
    /// server. Persisted across launches so reattached activities keep watching
    /// push token rotations after an app restart.
    private static var remote: Set<String> = Set(UserDefaults.standard.stringArray(forKey: remoteStorageKey) ?? [])

    private static func persistRemote() {
        UserDefaults.standard.set(Array(remote), forKey: remoteStorageKey)
    }

    private static func markRemote(_ id: String) {
        if remote.insert(id).inserted { persistRemote() }
    }

    private static func unmarkRemote(_ id: String) {
        if remote.remove(id) != nil { persistRemote() }
    }

    @available(iOS 16.2, *)
    private static func isRemote(_ activity: Activity<CraftActivityAttributes>) -> Bool {
        remote.contains(activity.id) || activity.pushToken != nil
    }

    @available(iOS 16.2, *)
    private static func stateName(_ state: ActivityState) -> String {
        switch state {
        case .active: return "active"
        case .stale: return "stale"
        case .ended: return "ended"
        case .dismissed: return "dismissed"
        #if compiler(>=6.0)
        case .pending: return "pending"
        #endif
        @unknown default: return "unknown"
        }
    }

    @available(iOS 16.2, *)
    private static func pruneRemote(keeping activeIds: Set<String>) {
        let filtered = remote.intersection(activeIds)
        if filtered.count != remote.count {
            remote = filtered
            persistRemote()
        }
    }

    static func perform(method: String, args: [Any], enabled: Bool, appName: String, healthEnabled: Bool = false, pushEnabled: Bool = false, completion: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        guard enabled else {
            if method == "isAvailable" { completion(.success(false)); return }
            completion(.failure(CraftNativeActionError(code: "CAPABILITY_DISABLED", message: "Live Activities are disabled")))
            return
        }
        guard #available(iOS 16.2, *) else {
            if method == "isAvailable" { completion(.success(false)) }
            else { completion(.failure(CraftNativeActionError(code: "UNSUPPORTED", message: "Live Activities require iOS 16.2"))) }
            return
        }
        Task { @MainActor in
            do {
                let activities = Activity<CraftActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
                pruneRemote(keeping: Set(activities.map(\.id)))
                for activity in activities where isRemote(activity) {
                    markRemote(activity.id)
                    watch(activity)
                }
                switch method {
                case "isAvailable": completion(.success(ActivityAuthorizationInfo().areActivitiesEnabled))
                case "list":
                    completion(.success(activities.map { activity -> [String: Any] in
                        var entry: [String: Any] = [
                            "id": activity.id,
                            "activityId": activity.attributes.activityId,
                            "title": activity.attributes.title,
                            "state": stateName(activity.activityState),
                            "staleDate": activity.content.staleDate.map { $0.timeIntervalSince1970 * 1000 } ?? NSNull(),
                        ]
                        if let token = activity.pushToken {
                            entry["pushToken"] = hex(token)
                        }
                        return entry
                    }))
                case "start":
                    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                        throw CraftNativeActionError(code: "NOT_ALLOWED", message: "Live Activities are turned off in Settings")
                    }
                    let body = args.first as? [String: Any] ?? [:]
                    guard let key = body["activityId"] as? String, !key.isEmpty,
                          let title = body["title"] as? String, !title.isEmpty else {
                        throw CraftNativeActionError(code: "INVALID_ARGUMENT", message: "A Live Activity needs activityId and title")
                    }
                    let state = content(body)
                    if let existing = activities.first(where: { $0.attributes.activityId == key }) {
                        await existing.update(ActivityContent(state: state, staleDate: staleDate(body)))
                        if (pushEnabled && body["remoteUpdates"] as? Bool == true) || existing.pushToken != nil {
                            markRemote(existing.id)
                        }
                        watch(existing)
                        schedule(existing, plan: plan(body))
                        startWorkout(existing, body: body, enabled: healthEnabled)
                        completion(.success(["id": existing.id]))
                        return
                    }
                    let attributes = CraftActivityAttributes(activityId: key, title: String(title.prefix(160)), symbol: body["symbol"] as? String, deepLink: safeURL(body["deepLink"] as? String), tint: body["tint"] as? String)
                    // A push token is asked for only by an app that can receive
                    // pushes at all: without the entitlement none would arrive.
                    let reachable = pushEnabled && body["remoteUpdates"] as? Bool == true
                    let activity = try Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: staleDate(body)), pushType: reachable ? .token : nil)
                    if reachable { markRemote(activity.id) }
                    watch(activity)
                    schedule(activity, plan: plan(body))
                    startWorkout(activity, body: body, enabled: healthEnabled)
                    completion(.success(["id": activity.id]))
                case "pushToken":
                    let id = args.first as? String
                    guard let activity = id == nil ? activities.first : activities.first(where: { $0.id == id }) else {
                        completion(.success(NSNull()))
                        return
                    }
                    if let token = activity.pushToken {
                        markRemote(activity.id)
                        watch(activity)
                        let encoded = hex(token)
                        lastPushTokens[activity.id] = encoded
                        completion(.success(encoded))
                        return
                    }
                    guard isRemote(activity) else { completion(.success(NSNull())); return }
                    watch(activity)
                    completion(.success(await firstPushToken(activity) ?? NSNull()))
                case "update", "end":
                    let id = args.first as? String
                    let activity = id == nil ? activities.first : activities.first(where: { $0.id == id })
                    guard let activity else {
                        if method == "end" { completion(.success(["ended": false])); return }
                        throw CraftNativeActionError(code: "NOT_FOUND", message: "No matching Live Activity is running")
                    }
                    let body = args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]
                    let previous = activity.content.state
                    let state = content(body, previous: previous)
                    if method == "end" {
                        unmarkRemote(activity.id)
                        watching.removeValue(forKey: activity.id)?.cancel()
                        tokenWatching.removeValue(forKey: activity.id)?.cancel()
                        lastPushTokens.removeValue(forKey: activity.id)
                        scheduled.removeValue(forKey: activity.id)?.cancel()
                        stopWorkout(activity.attributes.activityId)
                        // An ended activity leaves at once unless its last
                        // word is worth reading: "Delivered at 12:27", "Saved".
                        let options = args.count > 2 ? args[2] as? [String: Any] ?? [:] : [:]
                        await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: dismissal(options["dismissAfterSeconds"] ?? body["dismissAfterSeconds"]))
                        completion(.success(["ended": true]))
                    } else {
                        await activity.update(ActivityContent(state: state, staleDate: staleDate(body)))
                        watch(activity)
                        schedule(activity, plan: plan(body))
                        #if CRAFT_PERMISSION_HEALTH
                        if let owner = workoutOwner, owner.key == activity.attributes.activityId, previous.paused != state.paused {
                            if state.paused == true { CraftHealth.shared.pauseWorkout { _ in } }
                            else { CraftHealth.shared.resumeWorkout { _ in } }
                        }
                        #endif
                        completion(.success(["updated": true]))
                    }
                default: throw CraftNativeActionError(code: "UNKNOWN_ACTION", message: "Unsupported Live Activities method")
                }
            } catch let error as CraftNativeActionError { completion(.failure(error)) }
            catch { completion(.failure(CraftNativeActionError(code: "ACTIVITY_ERROR", message: error.localizedDescription))) }
        }
    }

    /// Dismissing a Live Activity must release its own background workout
    /// runtime as well, even though it no longer appears in the active list.
    /// For remote-updatable activities, continuously observe pushTokenUpdates
    /// so Apple token rotations are delivered to JS via craftLiveActivityPushToken.
    @available(iOS 16.2, *)
    @MainActor private static func watch(_ activity: Activity<CraftActivityAttributes>) {
        if isRemote(activity) {
            watchPushTokens(activity)
        }
        guard watching[activity.id] == nil else { return }
        watching[activity.id] = Task { @MainActor in
            for await state in activity.activityStateUpdates {
                if Task.isCancelled { return }
                if state == .ended || state == .dismissed {
                    unmarkRemote(activity.id)
                    tokenWatching.removeValue(forKey: activity.id)?.cancel()
                    lastPushTokens.removeValue(forKey: activity.id)
                    scheduled.removeValue(forKey: activity.id)?.cancel()
                    stopWorkout(activity.attributes.activityId)
                    watching.removeValue(forKey: activity.id)
                    return
                }
            }
        }
    }

    @available(iOS 16.2, *)
    @MainActor private static func watchPushTokens(_ activity: Activity<CraftActivityAttributes>) {
        guard tokenWatching[activity.id] == nil else { return }
        if let current = activity.pushToken, lastPushTokens[activity.id] == nil {
            lastPushTokens[activity.id] = hex(current)
        }
        tokenWatching[activity.id] = Task { @MainActor in
            for await tokenData in activity.pushTokenUpdates {
                if Task.isCancelled { return }
                let token = hex(tokenData)
                if lastPushTokens[activity.id] == token { continue }
                lastPushTokens[activity.id] = token
                markRemote(activity.id)
                CraftEventManager.shared.sendToWeb("craftLiveActivityPushToken", data: [
                    "id": activity.id,
                    "activityId": activity.attributes.activityId,
                    "token": token,
                ])
            }
            tokenWatching.removeValue(forKey: activity.id)
        }
    }

    private static func hex(_ token: Data) -> String { token.map { String(format: "%02x", $0) }.joined() }

    /// ActivityKit issues the token shortly after the request, not with it.
    /// The wait is bounded below the bridge's own deadline, and an activity
    /// that never receives one answers null instead of failing the caller.
    @available(iOS 16.2, *)
    private static func firstPushToken(_ activity: Activity<CraftActivityAttributes>, within seconds: Double = 8) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask {
                for await token in activity.pushTokenUpdates { return hex(token) }
                return nil
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// The real HealthKit workout owns background execution on iOS 26. It
    /// collects while training; the caller's existing save path writes the
    /// final workout once. Never stop an unrelated HealthKit session.
    @available(iOS 16.2, *)
    @MainActor private static func startWorkout(_ activity: Activity<CraftActivityAttributes>, body: [String: Any], enabled: Bool) {
        #if CRAFT_PERMISSION_HEALTH
        guard enabled, #available(iOS 26.0, *), let type = body["workoutType"] as? String,
              workoutOwner == nil, startingWorkout == nil,
              HKHealthStore().authorizationStatus(for: .workoutType()) == .sharingAuthorized else { return }
        let key = activity.attributes.activityId
        startingWorkout = key
        CraftHealth.shared.startWorkout(body: ["type": type]) { result in
            Task { @MainActor in
                startingWorkout = nil
                guard case .success(let value) = result, let value = value as? [String: Any], let id = value["id"] as? String else { return }
                guard activity.activityState == .active || activity.activityState == .stale else {
                    CraftHealth.shared.discardActivityWorkout(expectedID: id)
                    return
                }
                workoutOwner = (key, id)
                if activity.content.state.paused == true { CraftHealth.shared.pauseWorkout { _ in } }
            }
        }
        #endif
    }

    @MainActor private static func stopWorkout(_ key: String) {
        #if CRAFT_PERMISSION_HEALTH
        guard let owner = workoutOwner, owner.key == key else { return }
        workoutOwner = nil
        CraftHealth.shared.discardActivityWorkout(expectedID: owner.id)
        #endif
    }

    /// Step boundaries, independently of a retained screen or JS timer.
    /// HealthKit, GPS and BLE use their documented background execution;
    /// without permission iOS may suspend updates until the next app wake.
    @available(iOS 16.2, *)
    @MainActor private static func schedule(_ activity: Activity<CraftActivityAttributes>, plan: [CraftActivityAttributes.Transition]) {
        scheduled.removeValue(forKey: activity.id)?.cancel()
        guard activity.content.state.paused != true, !plan.isEmpty else { return }
        scheduled[activity.id] = Task { @MainActor in
            var timeline = CraftActivityTimeline(pending: plan)
            while !Task.isCancelled, let next = timeline.pending.first {
                let delay = max(0, next.at / 1000 - Date().timeIntervalSince1970)
                do { try await Task.sleep(nanoseconds: UInt64(min(delay, 86400) * 1_000_000_000)) }
                catch { return }
                guard !Task.isCancelled, activity.activityState == .active || activity.activityState == .stale else { return }
                var state = activity.content.state
                timeline.advance(&state, to: Date().timeIntervalSince1970 * 1000)
                if state.paused == true { stopWorkout(activity.attributes.activityId) }
                await activity.update(ActivityContent(state: state, staleDate: timeline.pending.last.map { Date(timeIntervalSince1970: $0.at / 1000 + ($0.duration ?? 8 * 3600) + 1) }))
            }
            scheduled.removeValue(forKey: activity.id)
        }
    }

    @available(iOS 16.1, *)
    private static func plan(_ body: [String: Any]) -> [CraftActivityAttributes.Transition] {
        let steps = (body["transitions"] as? [[String: Any]] ?? []).prefix(1000).compactMap { item -> CraftActivityAttributes.Transition? in
            guard let at = finite(item, "at"), let detail = item["detail"] as? String else { return nil }
            return .init(at: at, detail: String(detail.prefix(96)), duration: finite(item, "duration"))
        }.sorted { $0.at < $1.at }
        // An untimed exercise waits for the athlete. Never infer its completion.
        if let stop = steps.firstIndex(where: { $0.duration == nil || $0.duration == 0 }) { return Array(steps.prefix(stop + 1)) }
        return steps
    }

    private static func safeURL(_ value: String?) -> String? {
        guard let value, let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              !["javascript", "data", "file"].contains(scheme) else { return nil }
        return value
    }

    private static func finite(_ body: [String: Any], _ key: String, _ fallback: Double? = nil) -> Double? {
        guard body.keys.contains(key) else { return fallback }
        guard let number = craftNativeNumber(body[key]), number.doubleValue.isFinite else { return nil }
        return max(0, number.doubleValue)
    }

    /// How long an ended activity stays on the Lock Screen. The system keeps
    /// one for four hours at most, so a longer wish is that wish, capped.
    @available(iOS 16.2, *)
    private static func dismissal(_ value: Any?) -> ActivityUIDismissalPolicy {
        guard let number = craftNativeNumber(value), number.doubleValue.isFinite, number.doubleValue > 0 else { return .immediate }
        return .after(Date().addingTimeInterval(min(number.doubleValue, 4 * 3600)))
    }

    private static func staleDate(_ body: [String: Any]) -> Date? {
        finite(body, "staleAt").map { Date(timeIntervalSince1970: $0 / 1000) }
    }

    @available(iOS 16.2, *)
    private static func content(_ body: [String: Any], previous: CraftActivityAttributes.ContentState? = nil) -> CraftActivityAttributes.ContentState {
        // Fewer than two segments is no staged presentation at all.
        let steps = whole(body, "steps", previous?.steps, 0...12).flatMap { $0 >= 2 ? $0 : nil }
        let accent = text(body, "detailAccent", previous?.detailAccent, limit: 24)
        return CraftActivityAttributes.ContentState(
            status: String((body["status"] as? String ?? previous?.status ?? "").prefix(120)),
            distanceMeters: finite(body, "distanceMeters", previous?.distanceMeters) ?? 0,
            durationSeconds: finite(body, "durationSeconds", previous?.durationSeconds) ?? 0,
            progress: min(finite(body, "progress", previous?.progress) ?? 0, 1),
            staleStatus: body["staleStatus"] as? String ?? previous?.staleStatus,
            detail: body["detail"] as? String ?? previous?.detail,
            sessionStartedAt: finite(body, "sessionStartedAt", previous?.sessionStartedAt),
            timerStartedAt: finite(body, "timerStartedAt", previous?.timerStartedAt),
            timerEndsAt: finite(body, "timerEndsAt", previous?.timerEndsAt),
            paused: body["paused"] as? Bool ?? previous?.paused,
            remainingSeconds: finite(body, "remainingSeconds", previous?.remainingSeconds),
            heartRate: finite(body, "heartRate", previous?.heartRate),
            showsDistance: body["showsDistance"] as? Bool ?? previous?.showsDistance,
            steps: steps,
            step: steps == nil ? nil : whole(body, "step", previous?.step, 0...(steps ?? 0)) ?? 0,
            stepProgress: steps == nil ? nil : finite(body, "stepProgress", previous?.stepProgress).map { min($0, 1) },
            trailingText: text(body, "trailingText", previous?.trailingText, limit: 16),
            actions: actions(body, previous?.actions),
            detailAccent: accent,
            detailAccentTone: accent == nil ? nil : tone(body, previous?.detailAccentTone),
            rating: rating(body, previous?.rating)
        )
    }

    /// Two tones and no more: an accent says "good" or "mind this". Anything
    /// else sent is the good one, so a typo never paints a status red.
    private static func tone(_ body: [String: Any], _ fallback: String?) -> String? {
        guard body.keys.contains("detailAccentTone") else { return fallback }
        return body["detailAccentTone"] as? String == "warning" ? "warning" : nil
    }

    /// One to five stars, and never more filled than drawn.
    @available(iOS 16.1, *)
    private static func rating(_ body: [String: Any], _ fallback: CraftActivityAttributes.Rating?) -> CraftActivityAttributes.Rating? {
        guard body.keys.contains("rating") else { return fallback }
        guard let item = body["rating"] as? [String: Any], let max = whole(item, "max", nil, 1...5) else { return nil }
        return .init(max: max, value: whole(item, "value", nil, 0...max))
    }

    /// A sent value replaces the previous one, and `null` clears it, so one
    /// activity can leave its staged presentation as readily as enter it.
    private static func whole(_ body: [String: Any], _ key: String, _ fallback: Int?, _ range: ClosedRange<Int>) -> Int? {
        guard body.keys.contains(key) else { return fallback.map { min(max($0, range.lowerBound), range.upperBound) } }
        guard let number = craftNativeNumber(body[key]), number.doubleValue.isFinite else { return nil }
        return min(max(Int(number.doubleValue.rounded(.down)), range.lowerBound), range.upperBound)
    }

    private static func text(_ body: [String: Any], _ key: String, _ fallback: String?, limit: Int) -> String? {
        guard body.keys.contains(key) else { return fallback }
        guard let value = (body[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return String(value.prefix(limit))
    }

    /// At most two, each a label and a link the app may open. An entry that
    /// names no usable link is left out, never drawn as a dead button.
    @available(iOS 16.1, *)
    private static func actions(_ body: [String: Any], _ fallback: [CraftActivityAttributes.Action]?) -> [CraftActivityAttributes.Action]? {
        guard body.keys.contains("actions") else { return fallback }
        let listed = (body["actions"] as? [[String: Any]] ?? []).compactMap { item -> CraftActivityAttributes.Action? in
            guard let label = (item["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty,
                  let link = safeURL(item["deepLink"] as? String) else { return nil }
            return .init(label: String(label.prefix(24)), deepLink: link)
        }
        return listed.isEmpty ? nil : Array(listed.prefix(2))
    }
}
