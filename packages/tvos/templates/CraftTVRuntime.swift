import Foundation
import JavaScriptCore
import Network
import Security
import TVServices
import UIKit
import zlib

/// Swappable JavaScript engine seam for Craft tvOS (default: Apple `JavaScriptCore.framework`).
protocol CraftTVScriptEngine {
    func evaluate(_ script: String, sourceURL: String)
    func setGlobal(_ name: String, value: Any)
}

final class CraftTVJSCEngine: CraftTVScriptEngine {
    let vm = JSVirtualMachine()
    let context: JSContext

    init() {
        self.context = JSContext(virtualMachine: vm)
        self.context.exceptionHandler = { _, exception in
            if let message = exception?.toString() {
                NSLog("[CraftTV JS] Exception: %@", message)
            }
        }
    }

    func evaluate(_ script: String, sourceURL: String) {
        _ = context.evaluateScript(script, withSourceURL: URL(string: "craft://\(sourceURL)"))
    }

    func setGlobal(_ name: String, value: Any) {
        context.setObject(value, forKeyedSubscript: name as NSString)
    }
}

/// Dedicated script runtime thread hosting STX bundles, fetch, SSE EventSource,
/// native WebSocket (for live data + STX Hot Reload), tvOS tiered storage, Bonjour, and `craft.tv`.
final class CraftTVRuntime: NSObject, URLSessionDataDelegate {
    private let config: CraftTVConfig
    private weak var renderer: CraftTVRenderer?
    private let scriptQueue = DispatchQueue(label: "craft.tv.script", qos: .userInteractive)
    private let engine = CraftTVJSCEngine()
    private let mutationDoc = CraftNativeMutationDocument()
    private var session: URLSession!
    private var sseTasks: [Int: (id: String, buffer: String)] = [:]
    private var wsTasks: [String: URLSessionWebSocketTask] = [:]
    private var bonjourBrowser: NWBrowser?
    private var timers: [Int: DispatchSourceTimer] = [:]
    private var timerSeq = 0

    var onHasDismissibleLayerChanged: ((Bool) -> Void)?

    // tvOS enforces a 500 KB hard UserDefaults cap; stay safely below 400 KB.
    private static let maxUserDefaultsBytes = 400 * 1024

    init(config: CraftTVConfig, renderer: CraftTVRenderer) {
        self.config = config
        self.renderer = renderer
        super.init()
        let urlConfig = URLSessionConfiguration.default
        urlConfig.timeoutIntervalForRequest = 15
        self.session = URLSession(configuration: urlConfig, delegate: self, delegateQueue: nil)
    }

    func start(route: String, viewport: CGSize, colorScheme: String) {
        scriptQueue.async { [weak self] in
            guard let self else { return }
            self.installBridge(route: route, viewport: viewport, colorScheme: colorScheme)
            self.loadBundle(route: route)
        }
    }

    private func installBridge(route: String, viewport: CGSize, colorScheme: String) {
        let postMessage: @convention(block) (String) -> Void = { [weak self] text in
            self?.handleBridgeMessage(text)
        }
        let logFn: @convention(block) (String, String) -> Void = { level, msg in
            NSLog("[CraftTV:%@] %@", level, msg)
        }
        let storageGet: @convention(block) (String) -> String? = { key in
            UserDefaults.standard.string(forKey: "craft.tv." + key)
        }
        let storageSet: @convention(block) (String, String) -> Void = { key, value in
            if value.utf8.count > Self.maxUserDefaultsBytes {
                NSLog("[CraftTV] Storage value for %@ exceeds tvOS UserDefaults safety budget", key)
                return
            }
            UserDefaults.standard.set(value, forKey: "craft.tv." + key)
        }
        let setTimeoutBlock: @convention(block) (JSValue, Double) -> Int = { [weak self] fn, delayMs in
            guard let self else { return 0 }
            self.timerSeq += 1
            let id = self.timerSeq
            let timer = DispatchSource.makeTimerSource(queue: self.scriptQueue)
            timer.schedule(deadline: .now() + .milliseconds(max(1, Int(delayMs))))
            timer.setEventHandler { [weak self] in
                self?.timers.removeValue(forKey: id)?.cancel()
                fn.call(withArguments: [])
            }
            self.timers[id] = timer
            timer.resume()
            return id
        }
        let clearTimeoutBlock: @convention(block) (Int) -> Void = { [weak self] id in
            self?.timers.removeValue(forKey: id)?.cancel()
        }
        let fetchBlock: @convention(block) (String, String, String?, String?, JSValue) -> Void = { [weak self] urlStr, method, body, headersJson, cb in
            guard let self, let url = URL(string: urlStr) else {
                cb.call(withArguments: [["ok": false, "status": 0, "error": "Invalid URL"]])
                return
            }
            var req = URLRequest(url: url)
            req.httpMethod = method
            if let body, !body.isEmpty { req.httpBody = Data(body.utf8) }
            if let headersJson, let data = headersJson.data(using: .utf8),
               let map = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
                for (k, v) in map { req.setValue(v, forHTTPHeaderField: k) }
            }
            self.session.dataTask(with: req) { data, response, error in
                self.scriptQueue.async {
                    if let error {
                        cb.call(withArguments: [["ok": false, "status": 0, "error": error.localizedDescription]])
                        return
                    }
                    let http = response as? HTTPURLResponse
                    let text = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
                    cb.call(withArguments: [["ok": (http?.statusCode ?? 0) >= 200 && (http?.statusCode ?? 0) < 300, "status": http?.statusCode ?? 0, "body": text]])
                }
            }.resume()
        }
        let setKeepAwakeBlock: @convention(block) (Bool) -> Void = { enabled in
            DispatchQueue.main.async { UIApplication.shared.isIdleTimerDisabled = enabled }
        }
        let setDismissibleBlock: @convention(block) (Bool) -> Void = { [weak self] hasLayer in
            DispatchQueue.main.async { self?.onHasDismissibleLayerChanged?(hasLayer) }
        }
        let updateTopShelfBlock: @convention(block) (String) -> Void = { [weak self] json in
            guard let group = self?.config.appGroup,
                  let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return }
            let target = container.appendingPathComponent("top-shelf.json")
            try? Data(json.utf8).write(to: target, options: .atomic)
            TVTopShelfContentProvider.topShelfContentDidChange()
        }
        let browseBonjourBlock: @convention(block) (String) -> Void = { [weak self] serviceType in
            self?.startBonjourBrowse(type: serviceType)
        }
        let openSSEBlock: @convention(block) (String, String) -> Void = { [weak self] id, urlStr in
            guard let self, let url = URL(string: urlStr) else { return }
            var req = URLRequest(url: url)
            req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            req.timeoutInterval = 300
            let task = self.session.dataTask(with: req)
            self.sseTasks[task.taskIdentifier] = (id: id, buffer: "")
            task.resume()
        }
        let closeSSEBlock: @convention(block) (String) -> Void = { [weak self] id in
            guard let self else { return }
            for (tid, entry) in self.sseTasks where entry.id == id {
                self.sseTasks.removeValue(forKey: tid)
            }
        }
        let openWSBlock: @convention(block) (String, String) -> Void = { [weak self] id, urlStr in
            self?.openWebSocket(id: id, urlStr: urlStr)
        }
        let sendWSBlock: @convention(block) (String, String) -> Void = { [weak self] id, text in
            self?.wsTasks[id]?.send(.string(text)) { _ in }
        }
        let closeWSBlock: @convention(block) (String) -> Void = { [weak self] id in
            self?.wsTasks.removeValue(forKey: id)?.cancel(with: .normalClosure, reason: nil)
        }

        engine.setGlobal("craftNativePostMessage", value: postMessage)
        engine.setGlobal("craftNativeLog", value: logFn)
        engine.setGlobal("craftNativeStorageGet", value: storageGet)
        engine.setGlobal("craftNativeStorageSet", value: storageSet)
        engine.setGlobal("craftNativeSetTimeout", value: setTimeoutBlock)
        engine.setGlobal("craftNativeClearTimeout", value: clearTimeoutBlock)
        engine.setGlobal("craftNativeFetch", value: fetchBlock)
        engine.setGlobal("craftTVSetKeepAwake", value: setKeepAwakeBlock)
        engine.setGlobal("craftTVSetDismissible", value: setDismissibleBlock)
        engine.setGlobal("craftTVUpdateTopShelf", value: updateTopShelfBlock)
        engine.setGlobal("craftTVBrowseBonjour", value: browseBonjourBlock)
        engine.setGlobal("craftTVOpenSSE", value: openSSEBlock)
        engine.setGlobal("craftTVCloseSSE", value: closeSSEBlock)
        engine.setGlobal("craftTVOpenWS", value: openWSBlock)
        engine.setGlobal("craftTVSendWS", value: sendWSBlock)
        engine.setGlobal("craftTVCloseWS", value: closeWSBlock)
        engine.setGlobal("__stxNativeRoute", value: route)

        let info = Bundle.main.infoDictionary ?? [:]
        let bridgeInfo: [String: Any] = [
            "platform": "tvos",
            "mutationProtocolVersion": 1,
            "capabilityProtocolVersion": 1,
            "capabilities": ["tv": true, "fetch": true, "eventStream": true, "webSocket": true, "bonjour": true, "storage": true, "nativeGrid2D": true, "topShelf": true],
            "initialAppState": "active",
            "colorScheme": colorScheme,
            "viewport": ["width": viewport.width, "height": viewport.height],
            "appURL": config.url ?? "",
            "appVersion": info["CFBundleShortVersionString"] as? String ?? "1.0.0",
            "appBuild": info["CFBundleVersion"] as? String ?? "1",
        ]
        let bridgeJSON = String(data: try! JSONSerialization.data(withJSONObject: bridgeInfo), encoding: .utf8)!

        engine.evaluate("""
        globalThis.__stxNativeCallback = null;
        globalThis.__stxNativeBridge = \(bridgeJSON);
        __stxNativeBridge.postMessage = function(t) { craftNativePostMessage(String(t)); };
        __stxNativeBridge.onMessage = function(cb) { globalThis.__stxNativeCallback = cb; };
        globalThis.console = {
          log: function() { craftNativeLog('log', Array.from(arguments).map(String).join(' ')); },
          info: function() { craftNativeLog('info', Array.from(arguments).map(String).join(' ')); },
          warn: function() { craftNativeLog('warn', Array.from(arguments).map(String).join(' ')); },
          error: function() { craftNativeLog('error', Array.from(arguments).map(String).join(' ')); },
        };
        globalThis.setTimeout = function(cb, ms) { return craftNativeSetTimeout(cb, Number(ms) || 0); };
        globalThis.clearTimeout = function(id) { craftNativeClearTimeout(Number(id) || 0); };
        (function() {
          var ivs = new Map(), seq = 100000;
          globalThis.setInterval = function(cb, ms) {
            var id = ++seq;
            function tick() { if (!ivs.has(id)) return; ivs.set(id, setTimeout(tick, Math.max(16, Number(ms) || 16))); cb(); }
            ivs.set(id, setTimeout(tick, Math.max(16, Number(ms) || 16)));
            return id;
          };
          globalThis.clearInterval = function(id) { var t = ivs.get(id); if (t) clearTimeout(t); ivs.delete(id); };
        })();
        globalThis.fetch = function(url, opts) {
          opts = opts || {};
          var resolved = String(url);
          if (resolved.startsWith('/') && __stxNativeBridge.appURL) resolved = __stxNativeBridge.appURL.replace(/\\/$/, '') + resolved;
          return new Promise(function(resolve, reject) {
            craftNativeFetch(resolved, (opts.method || 'GET').toUpperCase(), opts.body ? String(opts.body) : null, opts.headers ? JSON.stringify(opts.headers) : null, function(res) {
              if (res.error) return reject(new Error(res.error));
              resolve({
                ok: !!res.ok, status: res.status || 0,
                text: function() { return Promise.resolve(res.body || ''); },
                json: function() { return Promise.resolve(JSON.parse(res.body || 'null')); }
              });
            });
          });
        };
        globalThis.__craftSSEHandlers = {};
        globalThis.EventSource = function(url) {
          var id = 'sse-' + Math.random().toString(36).slice(2);
          var self = this;
          this.listeners = {};
          this.addEventListener = function(name, fn) { (self.listeners[name] = self.listeners[name] || []).push(fn); };
          this.close = function() { delete __craftSSEHandlers[id]; craftTVCloseSSE(id); };
          __craftSSEHandlers[id] = self;
          var resolved = String(url);
          if (resolved.startsWith('/') && __stxNativeBridge.appURL) resolved = __stxNativeBridge.appURL.replace(/\\/$/, '') + resolved;
          craftTVOpenSSE(id, resolved);
        };
        globalThis.__craftWSHandlers = {};
        globalThis.WebSocket = function(url) {
          var id = 'ws-' + Math.random().toString(36).slice(2);
          var self = this;
          this.readyState = 0;
          this.send = function(data) { craftTVSendWS(id, String(data)); };
          this.close = function() { self.readyState = 3; delete __craftWSHandlers[id]; craftTVCloseWS(id); };
          __craftWSHandlers[id] = self;
          craftTVOpenWS(id, String(url));
        };
        globalThis.WebSocket.OPEN = 1;
        globalThis.craft = {
          platform: 'tvos',
          isTV: true, isDesktop: false, isMobile: false,
          app: { url: __stxNativeBridge.appURL, version: __stxNativeBridge.appVersion, build: __stxNativeBridge.appBuild },
          storage: {
            getSync: function(k) { var v = craftNativeStorageGet(String(k)); if (v == null) return null; try { return JSON.parse(v); } catch(e) { return v; } },
            setSync: function(k, v) { craftNativeStorageSet(String(k), JSON.stringify(v === undefined ? null : v)); }
          },
          tv: {
            _remoteListeners: [],
            setKeepAwake: function(e) { craftTVSetKeepAwake(!!e); return Promise.resolve(); },
            safeAreaInsets: function() { return { top: 60, right: 80, bottom: 60, left: 80 }; },
            setHasDismissibleLayer: function(h) { craftTVSetDismissible(!!h); },
            updateTopShelf: function(items) { craftTVUpdateTopShelf(JSON.stringify(items || [])); return Promise.resolve(); },
            onRemotePress: function(cb) {
              this._remoteListeners.push(cb);
              return function() { var i = craft.tv._remoteListeners.indexOf(cb); if (i >= 0) craft.tv._remoteListeners.splice(i, 1); };
            },
            requestFocus: function(nodeId) {}
          },
          bonjour: {
            _listeners: [],
            browse: function(type, cb) {
              this._listeners.push(cb);
              craftTVBrowseBonjour(String(type));
              return function() { var i = craft.bonjour._listeners.indexOf(cb); if (i >= 0) craft.bonjour._listeners.splice(i, 1); };
            }
          }
        };
        """, sourceURL: "craft-tv-bootstrap.js")
    }

    private func loadBundle(route: String) {
        let base = Bundle.main.resourceURL?.appendingPathComponent("dist")
        let runtimeFile = base?.appendingPathComponent("native-screens/__runtime.js")
        let routeFile = base?.appendingPathComponent("native-screens/\(route).js")
        let singleFile = base?.appendingPathComponent("native-screen.js")

        if let runtimeFile, let routeFile, FileManager.default.fileExists(atPath: runtimeFile.path), FileManager.default.fileExists(atPath: routeFile.path) {
            if let rt = readMaybeGzipped(runtimeFile) { engine.evaluate(rt, sourceURL: "__runtime.js") }
            if let sc = readMaybeGzipped(routeFile) { engine.evaluate(sc, sourceURL: "\(route).js") }
        } else if let singleFile, let code = readMaybeGzipped(singleFile) {
            engine.evaluate(code, sourceURL: "native-screen.js")
        }
    }

    private func readMaybeGzipped(_ url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if data.count >= 2, data[0] == 0x1f, data[1] == 0x8b {
            var stream = z_stream()
            if inflateInit2_(&stream, 16 + MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) != Z_OK { return nil }
            defer { inflateEnd(&stream) }
            var output = Data()
            data.withUnsafeBytes { raw in
                guard let ptr = raw.bindMemory(to: Bytef.self).baseAddress else { return }
                stream.next_in = UnsafeMutablePointer(mutating: ptr)
                stream.avail_in = uInt(data.count)
                let chunkCapacity = 65536
                var chunk = [UInt8](repeating: 0, count: chunkCapacity)
                repeat {
                    chunk.withUnsafeMutableBytes { outRaw in
                        guard let base = outRaw.bindMemory(to: UInt8.self).baseAddress else { return }
                        stream.next_out = base
                        stream.avail_out = uInt(chunkCapacity)
                        let status = inflate(&stream, Z_NO_FLUSH)
                        let produced = chunkCapacity - Int(stream.avail_out)
                        if produced > 0 { output.append(base, count: produced) }
                        if status == Z_STREAM_END { stream.avail_in = 0 }
                    }
                } while stream.avail_out == 0
            }
            return String(decoding: output, as: UTF8.self)
        }
        return String(decoding: data, as: UTF8.self)
    }

    private func handleBridgeMessage(_ raw: String) {
        guard let data = raw.data(using: .utf8),
              let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = msg["type"] as? String else { return }
        let payload = msg["payload"] as? [String: Any] ?? [:]

        switch type {
        case "RENDER":
            if let doc = payload["document"] as? [String: Any] {
                let root = (doc["root"] as? [String: Any]) ?? doc
                mutationDoc.replace(with: root)
                DispatchQueue.main.async { [weak self] in
                    self?.renderer?.render(document: root)
                }
            }
        case "MUTATE":
            do {
                let result = try mutationDoc.apply(payload)
                if let doc = result.document {
                    DispatchQueue.main.async { [weak self] in
                        self?.renderer?.render(document: doc)
                    }
                }
                sendToJS(type: "MUTATION_ACK", payload: ["version": 1, "batchId": result.batchId, "revision": result.revision])
            } catch let fail as CraftNativeMutationFailure {
                sendToJS(type: "MUTATION_ERROR", payload: ["version": 1, "batchId": payload["batchId"] as? String ?? "", "code": fail.code, "message": fail.message])
            } catch {}
        default:
            break
        }
    }

    private func sendToJS(type: String, payload: [String: Any]) {
        scriptQueue.async { [weak self] in
            guard let self else { return }
            let envelope: [String: Any] = ["type": type, "payload": payload, "source": "native", "timestamp": Date().timeIntervalSince1970 * 1000]
            if let data = try? JSONSerialization.data(withJSONObject: envelope),
               let json = String(data: data, encoding: .utf8) {
                self.engine.evaluate("if (typeof globalThis.__stxNativeCallback === 'function') globalThis.__stxNativeCallback(\(json));", sourceURL: "dispatch.js")
            }
        }
    }

    func dispatchEvent(nodeId: String, eventName: String, payload: [String: Any] = [:]) {
        sendToJS(type: "EVENT", payload: ["nodeId": nodeId, "event": eventName, "data": payload])
    }

    func dispatchRemotePress(button: String, phase: String) {
        scriptQueue.async { [weak self] in
            let js = "if (globalThis.craft && craft.tv) craft.tv._remoteListeners.slice().forEach(function(fn){ try{ fn({button:'\(button)',phase:'\(phase)'}); }catch(e){} });"
            self?.engine.evaluate(js, sourceURL: "remote.js")
        }
        sendToJS(type: "REMOTE_PRESS", payload: ["button": button, "phase": phase])
    }

    func dispatchViewport(_ size: CGSize) {
        sendToJS(type: "VIEWPORT", payload: ["width": size.width, "height": size.height])
    }

    func dispatchAppearance(_ scheme: String) {
        sendToJS(type: "APPEARANCE", payload: ["colorScheme": scheme])
    }

    func dispatchLifecycle(_ state: String) {
        sendToJS(type: "APP_STATE", payload: ["state": state])
    }

    func dispatchDeepLink(_ url: String) {
        sendToJS(type: "DEEP_LINK", payload: ["url": url])
    }

    // MARK: - Bonjour LAN Discovery
    private func startBonjourBrowse(type: String) {
        bonjourBrowser?.cancel()
        let descriptor = NWBrowser.Descriptor.bonjour(type: type, domain: "local.")
        let params = NWParameters()
        params.includePeerToPeer = true
        let browser = NWBrowser(for: descriptor, using: params)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let list: [[String: Any]] = results.compactMap { res in
                if case let .service(name, svcType, domain, _) = res.endpoint {
                    return ["name": name, "type": svcType, "host": "\(name).\(domain)", "port": 3280, "txt": [:]]
                }
                return nil
            }
            if let data = try? JSONSerialization.data(withJSONObject: list),
               let json = String(data: data, encoding: .utf8) {
                self?.scriptQueue.async {
                    self?.engine.evaluate("if (globalThis.craft && craft.bonjour) craft.bonjour._listeners.slice().forEach(function(fn){ try{ fn(\(json)); }catch(e){} });", sourceURL: "bonjour.js")
                }
            }
        }
        browser.start(queue: scriptQueue)
        bonjourBrowser = browser
    }

    // MARK: - Native WebSocket
    private func openWebSocket(id: String, urlStr: String) {
        guard let url = URL(string: urlStr) else { return }
        let task = session.webSocketTask(with: url)
        wsTasks[id] = task
        task.resume()
        scriptQueue.async { [weak self] in
            self?.engine.evaluate("var w = __craftWSHandlers['\(id)']; if (w) { w.readyState = 1; if (w.onopen) w.onopen({}); }", sourceURL: "ws-open.js")
        }
        receiveWebSocket(id: id, task: task)
    }

    private func receiveWebSocket(id: String, task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(.string(let text)):
                if let encoded = try? JSONSerialization.data(withJSONObject: [text]),
                   let arr = String(data: encoded, encoding: .utf8) {
                    self.scriptQueue.async {
                        self.engine.evaluate("var w = __craftWSHandlers['\(id)']; if (w && w.onmessage) w.onmessage({ data: (\(arr))[0] });", sourceURL: "ws-msg.js")
                    }
                }
                self.receiveWebSocket(id: id, task: task)
            case .failure:
                self.wsTasks.removeValue(forKey: id)
                self.scriptQueue.async {
                    self.engine.evaluate("var w = __craftWSHandlers['\(id)']; if (w) { w.readyState = 3; if (w.onclose) w.onclose({}); }", sourceURL: "ws-close.js")
                }
            default:
                self.receiveWebSocket(id: id, task: task)
            }
        }
    }

    // MARK: - Streaming SSE (URLSessionDataDelegate)
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let entry = sseTasks[dataTask.taskIdentifier] {
            scriptQueue.async { [weak self] in
                self?.engine.evaluate("var s = __craftSSEHandlers['\(entry.id)']; if (s && s.onopen) s.onopen({});", sourceURL: "sse-open.js")
            }
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard var entry = sseTasks[dataTask.taskIdentifier] else { return }
        entry.buffer += String(decoding: data, as: UTF8.self)
        let chunks = entry.buffer.components(separatedBy: "\n\n")
        entry.buffer = chunks.last ?? ""
        sseTasks[dataTask.taskIdentifier] = entry
        for block in chunks.dropLast() {
            var eventName = "message"
            var dataLines: [String] = []
            for line in block.components(separatedBy: "\n") {
                if line.hasPrefix("event:") { eventName = line.dropFirst(6).trimmingCharacters(in: .whitespaces) }
                else if line.hasPrefix("data:") { dataLines.append(line.dropFirst(5).trimmingCharacters(in: .whitespaces)) }
            }
            if !dataLines.isEmpty,
               let encoded = try? JSONSerialization.data(withJSONObject: [dataLines.joined(separator: "\n")]),
               let arr = String(data: encoded, encoding: .utf8) {
                let id = entry.id
                scriptQueue.async { [weak self] in
                    self?.engine.evaluate("""
                    var s = __craftSSEHandlers['\(id)'];
                    if (s) {
                      var ev = { data: (\(arr))[0] };
                      if ('\(eventName)' === 'message' && s.onmessage) s.onmessage(ev);
                      (s.listeners['\(eventName)'] || []).forEach(function(fn){ try{ fn(ev); }catch(e){} });
                    }
                    """, sourceURL: "sse-ev.js")
                }
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let entry = sseTasks.removeValue(forKey: task.taskIdentifier) {
            scriptQueue.async { [weak self] in
                self?.engine.evaluate("var s = __craftSSEHandlers['\(entry.id)']; if (s && s.onerror) s.onerror({});", sourceURL: "sse-err.js")
            }
        }
    }
}
