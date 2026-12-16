import Foundation

// The updater's rules, run outside an app: the test hands this a file of cases (manifests signed
// with a real Ed25519 key, versions, strings, feeds, URLs) and compares each answer with what the
// JavaScript updater gives for the same input.
@main struct UpdaterChecks {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { fatalError("usage: updater-checks <cases.json>") }
        // Read as the updater reads a feed: every string exactly as written.
        let cases = try CraftUpdateJSON.parse(Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as? [String: Any] ?? [:]
        func message(_ error: Error) -> String { (error as? CraftUpdateFailure)?.message ?? error.localizedDescription }

        let manifests: [[String: Any]] = (cases["manifests"] as? [[String: Any]] ?? []).map { item in
            var answer: [String: Any] = ["name": item["name"] ?? ""]
            // The canonical bytes of whatever parses, signed or not.
            if let parsed = try? CraftUpdateManifest(item["manifest"]) { answer["payload"] = parsed.payload.base64EncodedString() }
            do {
                let accepted = try CraftUpdateRules.accept(item["manifest"], trustedKeys: item["keys"] as? [String: String] ?? [:],
                    currentVersion: item["currentVersion"] as? String ?? "", architecture: item["architecture"] as? String ?? CraftUpdateRules.architecture)
                answer["outcome"] = accepted == nil ? "current" : "available"
                if let accepted { answer["version"] = accepted.version }
            } catch { answer["outcome"] = "error"; answer["error"] = message(error) }
            return answer
        }
        let versions: [Any] = (cases["versions"] as? [[String]] ?? []).map { pair in
            (try? CraftUpdateRules.compare(pair[0], pair[1])) as Any? ?? "error"
        }
        let strings = (cases["strings"] as? [String] ?? []).map(CraftUpdateRules.jsonString)
        let feeds: [String] = (cases["feeds"] as? [[String: String]] ?? []).map { feed in
            do { return try CraftUpdateRules.feedURL(feed["feed"] ?? "", architecture: feed["architecture"] ?? "", channel: feed["channel"] ?? "", currentVersion: feed["currentVersion"] ?? "").absoluteString }
            catch { return "error: \(message(error))" }
        }
        let urls = (cases["urls"] as? [String] ?? []).map { (try? CraftUpdateRules.assertSecure($0)) != nil }
        // The swap on a volume that cannot exchange two folders in one step: aside, in, and back on failure.
        let swaps: [String] = (cases["swaps"] as? [[String: String]] ?? []).map { swap in
            do { try CraftMacUpdater.swap(URL(fileURLWithPath: swap["next"] ?? ""), into: URL(fileURLWithPath: swap["bundle"] ?? ""), exchange: swap["exchange"] == "yes"); return "swapped" }
            catch { return "error: \(message(error))" }
        }
        var lifecycle: [String: Any] = [:]
        if let probe = cases["lifecycle"] as? [String: Any],
           let redirectFeed = probe["redirectFeedUrl"] as? String,
           let insecureFeed = probe["insecureDownloadFeedUrl"] as? String,
           let bundlePath = probe["bundle"] as? String {
            let probeKeys = probe["keys"] as? [String: String] ?? [:]
            let nanCfg = CraftMacUpdater.Config(["feedUrl": redirectFeed, "checkEveryHours": Double.nan])
            let infCfg = CraftMacUpdater.Config(["feedUrl": redirectFeed, "checkEveryHours": Double.infinity])
            let negCfg = CraftMacUpdater.Config(["feedUrl": redirectFeed, "checkEveryHours": -5.0])
            let zeroCfg = CraftMacUpdater.Config(["feedUrl": redirectFeed, "checkEveryHours": 0.0])
            let okCfg = CraftMacUpdater.Config(["feedUrl": redirectFeed, "checkEveryHours": 12.5])
            lifecycle["hours"] = [
                "nan": nanCfg?.checkEveryHours ?? -1,
                "inf": infCfg?.checkEveryHours ?? -1,
                "neg": negCfg?.checkEveryHours ?? -1,
                "zero": zeroCfg?.checkEveryHours ?? -1,
                "ok": okCfg?.checkEveryHours ?? -1,
            ]

            func waitFor(_ block: (@escaping ([String: Any]) -> Void) -> Void) -> [String: Any] {
                var result: [String: Any]?
                block { status in result = status }
                let deadline = Date().addingTimeInterval(15)
                while result == nil && Date() < deadline {
                    RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
                }
                return result ?? ["state": "timeout"]
            }

            let bundleURL = URL(fileURLWithPath: bundlePath)
            // 1. Redirected feed check cleans up redirectCounts on completion-handler dataTask.
            let redirected = CraftMacUpdater(
                config: ["feedUrl": redirectFeed, "publicKeys": probeKeys, "checkEveryHours": 0],
                currentVersion: "1.0.0",
                bundle: bundleURL,
                allowAdHoc: true
            )
            let checkStatus = waitFor { redirected.check($0) }
            lifecycle["redirectCheckState"] = checkStatus["state"] ?? ""
            lifecycle["redirectCheckCountAfter"] = redirected.redirectTrackingCount
            redirected.stop()
            redirected.stop()
            let afterStop = waitFor { redirected.check($0) }
            lifecycle["afterStopState"] = afterStop["state"] ?? ""

            // 2. Download redirecting to non-HTTPS target fails cleanly with explicit reason and zero leaked redirectCounts.
            let insecure = CraftMacUpdater(
                config: ["feedUrl": insecureFeed, "publicKeys": probeKeys, "checkEveryHours": 0],
                currentVersion: "1.0.0",
                bundle: bundleURL,
                allowAdHoc: true
            )
            let avail = waitFor { insecure.check($0) }
            let installErr = waitFor { insecure.install($0) }
            lifecycle["insecureCheckState"] = avail["state"] ?? ""
            lifecycle["insecureInstallState"] = installErr["state"] ?? ""
            lifecycle["insecureInstallError"] = installErr["error"] ?? ""
            lifecycle["insecureRedirectCountAfter"] = insecure.redirectTrackingCount
            insecure.stop()

            // 3. Overflowing checkEveryHours (1e308 * 3600 = inf) starts and stops without creating an infinite timer.
            let huge = CraftMacUpdater(
                config: ["feedUrl": "\(redirectFeed)-huge", "publicKeys": probeKeys, "checkEveryHours": 1e308],
                currentVersion: "1.0.0",
                bundle: bundleURL,
                allowAdHoc: true
            )
            huge.start()
            huge.stop()
            lifecycle["hugeHoursStopped"] = true
        }
        let output: [String: Any] = ["architecture": CraftUpdateRules.architecture, "swaps": swaps, "manifests": manifests, "versions": versions, "strings": strings, "feeds": feeds, "urls": urls, "lifecycle": lifecycle]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: output))
    }
}
