#!/usr/bin/env bash
# Build the Phase 1 fixture, install it on a simulator, and assert the round trip.
#
# Deliberately no Xcode project. `xcodegen` is an extra dependency for a
# four-file app, and a hand-written .pbxproj is worse. clang can build an app
# bundle directly, and doing it here keeps every step visible.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
ZIG="${CRAFT_ZIG:-$HOME/.cache/craft-ci-local/zig-aarch64-macos-0.17.0-dev.1963+e00c6c439/zig}"
FIXTURE="$ROOT/packages/ios/fixtures/zig-slice"
OUT="${1:-$FIXTURE/build}"
BUNDLE_ID="app.craft.slice"

ARCH="$(uname -m)"
if [ "$ARCH" = "arm64" ]; then LIB="libcraft-ios-simulator-arm64.a"; TRIPLE="arm64-apple-ios15.0-simulator"
else LIB="libcraft-ios-simulator-x64.a"; TRIPLE="x86_64-apple-ios15.0-simulator"; fi

echo "==> building the craft iOS simulator library"
(cd "$ROOT/packages/zig" && "$ZIG" build build-ios-simulator -Doptimize=ReleaseSafe)

SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
APP="$OUT/CraftSlice.app"
rm -rf "$OUT"; mkdir -p "$APP"
# Absolute, because the app writes its console to paths under here and resolves
# them from its own working directory, not this script's.
OUT="$(cd "$OUT" && pwd)"; APP="$OUT/CraftSlice.app"

echo "==> starting loopback fixture server for downloadFile"
DL_PORT_FILE="$OUT/dl-port"
python3 - "$DL_PORT_FILE" <<'PY' &
import http.server, socketserver, sys
port_file = sys.argv[1]
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = b"hello craft"
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, format, *args):
        pass
server = socketserver.TCPServer(("127.0.0.1", 0), Handler)
with open(port_file, "w") as f:
    f.write(str(server.server_address[1]))
server.serve_forever()
PY
DL_SERVER_PID=$!
trap 'kill "$DL_SERVER_PID" 2>/dev/null || true' EXIT
for _ in $(seq 1 50); do [ -s "$DL_PORT_FILE" ] && break; sleep 0.1; done
DL_PORT="$(cat "$DL_PORT_FILE")"
[ -n "$DL_PORT" ] || { echo "FAIL: loopback download server did not start"; exit 1; }

echo "==> compiling the fixture"
# The ObjC translation units first, then swiftc drives the link. swiftc is the
# linker rather than clang because Swift auto-links compatibility shims
# (swiftCompatibility56 and friends) that live in the toolchain, not the SDK —
# clang cannot find them and the link fails on undefined symbols.
clang -isysroot "$SDK" -target "$TRIPLE" -fobjc-arc -O1 -c \
    "$FIXTURE/main.m" -o "$OUT/main.o"
clang -isysroot "$SDK" -target "$TRIPLE" -fobjc-arc -O1 -c \
    -DCRAFT_SLICE_DOWNLOAD_URL="\"http://127.0.0.1:${DL_PORT}/slice-dl.txt\"" \
    "$FIXTURE/page.m" -o "$OUT/page.o"

# Simulator keychain identity. On the simulator, application-identifier and
# keychain-access-groups are NOT signed in — a signature carrying them is
# refused at launch (POSIX 163 from RunningBoard, bisected: the same signature
# without them launches). Xcode instead embeds them as a __TEXT,__entitlements
# section and the simulator's security layer reads them from there. Without
# any identity, SecItemAdd fails with errSecMissingEntitlement (-34018).
cat > "$OUT/sim.entitlements" <<'ENTS'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>application-identifier</key><string>SLICE00000.app.craft.slice</string>
    <key>keychain-access-groups</key>
    <array><string>SLICE00000.app.craft.slice</string></array>
</dict>
</plist>
ENTS

echo "==> linking CraftSlice"
# The shim class has to survive into the binary for
# `objc_getClass("CraftSwiftShim")` to find it at runtime. Compiling it into
# the executable directly (rather than through an archive) is what guarantees
# that: a linker is free to drop an archive member nothing references
# statically, and a class reached only by name is exactly that.
swiftc -target "$TRIPLE" -sdk "$SDK" \
    -parse-as-library -O \
    "$FIXTURE/shim.swift" \
    "$OUT/main.o" "$OUT/page.o" \
    "$ROOT/packages/zig/zig-out/lib/$LIB" \
    -framework UIKit -framework WebKit -framework Foundation -framework Security \
    -framework Vision -framework LocalAuthentication -framework PDFKit \
    -framework WatchConnectivity -framework CoreBluetooth -framework AVFoundation -framework HealthKit \
    -framework Speech -framework CoreLocation \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$OUT/sim.entitlements" \
    -o "$APP/CraftSlice"

cp "$FIXTURE/Info.plist" "$APP/Info.plist"

# The capability configuration, bundled exactly where a generated app puts it:
# `project.yml.template` copies craft.config.json into the app as a resource,
# and both runtimes read it from `[NSBundle mainBundle]`. Without it every
# capability is off — which is Swift's own fallback, and would take the
# Keychain, SQLite and notification assertions below down with it.
cp "$FIXTURE/craft.config.json" "$APP/craft.config.json"

# Ad-hoc signature. The identity entitlements live in the __entitlements
# section above; signing them in instead makes the launch be denied.
codesign --force --sign - "$APP"


echo "==> booting a simulator"
UDID="$(xcrun simctl list devices available -j \
    | python3 -c 'import json,sys;d=json.load(sys.stdin)["devices"];print(next(x["udid"] for k in d for x in d[k] if "iPhone" in x["name"]))')"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b

echo "==> installing and launching"
xcrun simctl uninstall "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"

# Pre-grant the microphone. Unlike notifications — which simctl has no service
# for — audio recording *can* be authorised without a human, which is the whole
# reason this pair is verifiable end to end and scheduleNotification is not.
# Granted before launch, because simctl terminates a running app on a
# permission change.
xcrun simctl privacy "$UDID" grant microphone "$BUNDLE_ID"
xcrun simctl privacy "$UDID" grant location "$BUNDLE_ID"
xcrun simctl location "$UDID" set 37.3317,-122.0307

# And speech recognition, which needs the raw TCC identifier.
#
# `simctl privacy` documents nine services and none of them is speech, but the
# service argument is not validated against that list — it is passed through,
# so the kTCCService* name Apple uses internally is accepted where the friendly
# name is not. Verified rather than assumed: with only `microphone` granted,
# startListening reached SFSpeechRecognizer and stopped dead at a
# "would like to access Speech Recognition" alert that no script can answer,
# and the fixture timed out with no event at all. With this line, the same
# build emits craftSpeechStart.
#
# These grants are prerequisites. Preserve an unsupported service or simulator
# failure here instead of launching an app that cannot complete its assertions.
xcrun simctl privacy "$UDID" grant kTCCServiceSpeechRecognition "$BUNDLE_ID"

# The app's stdout and stderr, each to a file, gathered into $LOG as it runs.
#
# Not `simctl launch --console-pty`, for the reason scripts/mobile-e2e/ios.ts
# gives: the first pty launch after a cold boot took about 200 seconds to start
# the app, against 10 for a plain launch, and that wait came out of this
# script's budget. `NSUnbufferedIO=YES` is what lets a file see the output
# while the app runs; without it nothing arrives. And no pty means no CRLF, so
# the lines grepped below end where they appear to.
STDOUT_LOG="$OUT/app-stdout.log"
STDERR_LOG="$OUT/app-stderr.log"
LOG="$OUT/console.log"
: > "$LOG"
SIMCTL_CHILD_NSUnbufferedIO=YES xcrun simctl launch --terminate-running-process \
    --stdout="$STDOUT_LOG" --stderr="$STDERR_LOG" "$UDID" "$BUNDLE_ID"

gather_log() { cat "$STDOUT_LOG" "$STDERR_LOG" > "$LOG" 2>/dev/null || true; }

collect_failure_diagnostics() {
    # Read-only evidence from this simulator, bounded independently of the
    # unchanged assertion deadline. Never dismiss alerts or change permissions.
    python3 - "$UDID" "$OUT" <<'PY'
import pathlib, subprocess, sys
device, output = sys.argv[1], pathlib.Path(sys.argv[2])
commands = [
    ("failure-screenshot.log", ["xcrun", "simctl", "io", device, "screenshot", str(output / "failure.png")]),
    ("failure-location.log", ["xcrun", "simctl", "spawn", device, "log", "show", "--style", "compact", "--last", "20m", "--predicate", 'process == "locationd" OR process == "tccd"']),
]
for name, command in commands:
    with (output / name).open("w") as evidence:
        try:
            result = subprocess.run(command, stdout=evidence, stderr=subprocess.STDOUT, timeout=10)
            evidence.write(f"\nDiagnostic exit: {result.returncode}\n")
        except (OSError, subprocess.TimeoutExpired) as error:
            evidence.write(f"\nDiagnostic unavailable: {error}\n")
PY
}

# The round trip is fast, but a cold simulator is not. Poll rather than sleep a
# fixed amount, so a slow boot does not read as a failure.
#
# The budget is wall-clock, not iterations. It used to be `seq 1 60` around a
# body that runs fourteen greps, which on this laptop is about a minute and on
# a loaded CI runner is nearer three — and when it ran out the loop simply fell
# through to the assertions below, which then failed on whichever late marker
# had not arrived yet. That is a timeout wearing the costume of a wrong result:
# the first CI run of this fixture reported "the deletion completion never
# fired, or its reply was lost" when the truth was that the app was still
# working through the ids before it.
#
# So: a deadline, and an explicit failure that names what is missing. The two
# situations look nothing alike now.
SLICE_TIMEOUT="${CRAFT_SLICE_TIMEOUT:-600}"
# `38|84|86` is one wait: the Siri removal settles as its completion, its
# deadline, or something else, and the assertions below tell them apart. 54
# is awaited because openSettings now waits for that removal.
AWAITED_IDS="20 22 24 26 28 32 34 38|84|86 44 46 54 72 76 78 82"
DEADLINE=$(( $(date +%s) + SLICE_TIMEOUT ))

missing_ids() {
    local missing=""
    gather_log
    for id in $AWAITED_IDS; do
        # ERE with an explicit boundary rather than \b, which is a GNU
        # extension this script cannot count on, and rather than a bare
        # "i=$id", which matches i=260 when it is looking for i=26.
        # Grouped, so an alternation cannot match a bare "84" elsewhere.
        grep -qE "i=($id)(\$|[^0-9])" "$LOG" 2>/dev/null || missing="$missing i=$id"
    done
    echo "$missing"
}

while :; do
    MISSING="$(missing_ids)"
    [ -z "$MISSING" ] && { sleep 1; break; }
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
        echo "==> console"
        cat "$LOG" || true
        echo "FAIL: timed out after ${SLICE_TIMEOUT}s waiting for:$MISSING"
        echo "      The app never got that far — this is a timeout, not a wrong answer."
        collect_failure_diagnostics
        xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
        exit 1
    fi
    sleep 1
done

# A removal its deadline answered can still be completed later, and when it is,
# Zig logs how late. Give that line a little while before judging i=84 below,
# so the report says which it was.
LATE_PATTERN='a deletion completion arrived [0-9]+ ms after the call'
if grep -qE "i=84(\$|[^0-9])" "$LOG" 2>/dev/null; then
    for _ in $(seq 1 15); do
        gather_log
        grep -qE "$LATE_PATTERN" "$LOG" 2>/dev/null && break
        sleep 1
    done
fi
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
gather_log

echo "==> console"
cat "$LOG" || true


# Every id this file asserts on must be posted by exactly one action in
# page.m. `count` matches `a=<anything> i=<n>`, so an id shared between a
# marker and a real call makes the assertion pass on the wrong dispatch — which
# is how i=30 briefly "proved" detectObjects answered while it was really
# seeing secureSet. Checked here rather than trusted, because the failure is
# silent and looks like a pass.
echo "==> marker ids"
python3 - "$FIXTURE/page.m" "${BASH_SOURCE[0]}" <<'COLLIDE'
import re, sys, collections
page, harness = open(sys.argv[1]).read(), open(sys.argv[2]).read()
uses = collections.defaultdict(set)
for line in page.split("\n"):
    if "postMessage" not in line: continue
    a, i = re.search(r"a:'(\w+)'", line), re.search(r"i:(\d+)", line)
    if a and i: uses[int(i.group(1))].add(a.group(1))
bad = [(i, sorted(uses[i])) for i in set(int(x) for x in re.findall(r'count (\d+)', harness))
       if len(uses.get(i, ())) > 1]
for i, acts in bad:
    print(f"FAIL: asserted id {i} is posted by {len(acts)} actions: {' '.join(acts)}")
sys.exit(1 if bad else 0)
COLLIDE
echo "ok: every asserted id belongs to exactly one action"

echo "==> assertions"

# Strip the log colouring before matching, so a grep failure means the line is
# absent rather than differently decorated.
PLAIN="$OUT/console.plain"
sed -e $'s/\x1b\[[0-9;]*m//g' -e 's/\r$//' "$LOG" > "$PLAIN"

# The same boundary missing_ids waits on. This used to demand the id end the
# line, while the wait accepted any non-digit after it, so a line the loop had
# already counted as arrived could fail its assertion here: on main, run
# 35094828558 waited for i=76, found it, and then reported that
# getCurrentPosition "did not return the simulated coordinate".
count() { grep -cE "craft-bridge dispatch t=mobile a=[A-Za-z]+ i=$1(\$|[^0-9])" "$PLAIN" || true; }

C1="$(count 1)"; C2="$(count 2)"; C3="$(count 3)"

[ "$C1" -ge 1 ] || { echo "FAIL: the page's call never reached the dispatcher"; exit 1; }
echo "ok: page -> native (i=1 seen ${C1}x)"

[ "$C2" -ge 1 ] || { echo "FAIL: the page never got a usable reply back"; exit 1; }
echo "ok: native -> page, round trip closed (i=2 seen ${C2}x)"

# The round-trip confirmation is sent once, from a guarded branch. More than one
# means the reply re-entered the handler that sent it — which would make the
# assertion above pass on its first iteration no matter what followed.
[ "$C2" -eq 1 ] || { echo "FAIL: round-trip confirmation fired $C2 times; the fixture is looping"; exit 1; }
echo "ok: no feedback loop"

[ "$C3" -ge 1 ] || { echo "FAIL: the user script had not run when the page executed"; exit 1; }
echo "ok: user script ran at document start"

C4="$(count 4)"; C5="$(count 5)"

[ "$C4" -ge 1 ] || { echo "FAIL: the host-only action never reached the dispatcher"; exit 1; }
echo "ok: unserved action reached the dispatcher (i=4 seen ${C4}x)"

# servedBy is a string only the shim writes, and it came back through Zig's own
# reply path. Neither side could have produced this alone.
[ "$C5" -ge 1 ] || { echo "FAIL: the host shim never answered, or its answer never reached the page"; exit 1; }
echo "ok: hand-off to host shim closed (i=5 seen ${C5}x)"

C6="$(count 6)"; C7="$(count 7)"

[ "$C6" -ge 1 ] || { echo "FAIL: the rejecting action never reached the dispatcher"; exit 1; }
echo "ok: rejecting action reached the dispatcher (i=6 seen ${C6}x)"

# i=7 requires the page's __craftBridgeError handler to have seen error:true,
# the HOST_DECLINED code, id 6, and a message whose backslash, quote and
# newline survived Zig's escaping. Any of those wrong and this never fires.
[ "$C7" -ge 1 ] || { echo "FAIL: the shim's rejection never reached the page intact"; exit 1; }
echo "ok: error route closed with escaping intact (i=7 seen ${C7}x)"

C8="$(count 8)"
[ "$C8" -ge 1 ] || { echo "FAIL: the Tier-0 action's reply never carried a real app state"; exit 1; }
echo "ok: Tier-0 action served by Zig with a live UIKit value (i=8 seen ${C8}x)"

C10="$(count 10)"
[ "$C10" -ge 1 ] || { echo "FAIL: the Keychain round trip never completed byte-identical"; exit 1; }
echo "ok: secureSet/secureGet round-tripped a secret through the Keychain (i=10 seen ${C10}x)"

C12="$(count 12)"
[ "$C12" -ge 1 ] || { echo "FAIL: the SQLite round trip never returned the bound value"; exit 1; }
echo "ok: dbExecute/dbQuery round-tripped through in-process SQLite (i=12 seen ${C12}x)"

C14="$(count 14)"
[ "$C14" -ge 1 ] || { echo "FAIL: the async array reply never reached the page"; exit 1; }
echo "ok: async NSArray completion delivered via ios_async (i=14 seen ${C14}x)"

C16="$(count 16)"
# The simulator has no device motion. A module that fabricated a stream would
# fire craftMotionUpdate and trip i=16; an honest one refuses and never does.
[ "$C16" -eq 0 ] || { echo "FAIL: motion emitted on a simulator that has no motion sensor"; exit 1; }
echo "ok: unavailable sensor refused rather than faking a stream (i=16 absent)"

C60="$(count 60)"
[ "$C60" -ge 1 ] || { echo "FAIL: startMotionUpdates never reached the dispatcher"; exit 1; }
echo "ok: event-driven action dispatched to Zig (i=60 seen ${C60}x)"

C18="$(count 18)"
# The fixture has no NSCameraUsageDescription, and presenting a camera picker
# without one TERMINATES the process — so the module refuses before it ever
# asks whether hardware exists, with PERMISSION_DENIED. What is asserted
# is that the code is specific: the generic NATIVE_CALL_FAILED would send
# whoever reads it looking for a bug that is not there.
[ "$C18" -ge 1 ] || { echo "FAIL: the refusal did not name its own cause"; exit 1; }
echo "ok: unavailable hardware refused with a specific code (i=18 seen ${C18}x)"

C80="$(count 80)"
[ "$C80" -ge 1 ] || { echo "FAIL: the disabled-capability call never reached the dispatcher"; exit 1; }
echo "ok: gated action reached the dispatcher (i=80 seen ${C80}x)"

C20="$(count 20)"
# The whole point of the capability gate. clipboardRead is served by Zig and
# gated on enableClipboard, which this fixture's config sets to false. The
# Swift spec drops the callback on 60 of its 65 gated cases, so the page would
# wait out its timeout with nothing to show for it; here an answer comes back,
# and its code names the configuration rather than a permission a user could
# grant by answering a prompt.
[ "$C20" -ge 1 ] || { echo "FAIL: a disabled capability hung instead of replying CAPABILITY_DISABLED"; exit 1; }
echo "ok: disabled capability refused with CAPABILITY_DISABLED (i=20 seen ${C20}x)"

# And the gate is not simply refusing everything: the Keychain, SQLite and
# notification assertions above all ran through actions the same config
# *enables*, so i=10, i=12 and i=14 passing is the other half of this check.
echo "ok: enabled capabilities still served (i=10, i=12, i=14 above)"

C22="$(count 22)"
# i=22 requires the reply to have been a bare JSON string, carried the data URL
# prefix, base64-decoded to the PNG signature, and exceeded a size floor. Only
# a real render of the window layer satisfies all four.
[ "$C22" -ge 1 ] || { echo "FAIL: takeScreenshot did not return a decodable PNG data URL"; exit 1; }
echo "ok: screenshot rendered the live window to a real PNG (i=22 seen ${C22}x)"

C24="$(count 24)"
[ "$C24" -ge 1 ] || { echo "FAIL: the deep-link handshake did not reply Swift's bare true"; exit 1; }
echo "ok: deep-link handshake replied true behind its own gate (i=24 seen ${C24}x)"

C26="$(count 26)"
# The strongest assertion in this file. Vision read back the exact word the
# page drew, through base64 -> NSData -> UIImage -> CGImage -> Vision, off the
# main queue, with the request id carried across the hop by an ios_async
# ticket. Nothing short of the whole path produces 'CRAFT'.
[ "$C26" -ge 1 ] || { echo "FAIL: recognizeText did not read back the word the page drew"; exit 1; }
echo "ok: OCR round-tripped a page-drawn word off the main queue (i=26 seen ${C26}x)"

# classifyImage and detectObjects are Core ML backed. The simulator cannot
# create an inference context for either ("Failed to create espresso context"),
# while Vision's text recogniser above uses a different path and works. So what
# is asserted here is the property this phase actually establishes: the call is
# ANSWERED. Both were gated in Swift with no else, which left the page's
# promise pending until its timeout; a real result and a named failure both
# settle it, and the page accepts either.
C28="$(count 28)"
[ "$C28" -ge 1 ] || { echo "FAIL: classifyImage neither answered nor failed — it hung"; exit 1; }
echo "ok: classifyImage answered rather than hanging (i=28 seen ${C28}x)"

C32="$(count 32)"
[ "$C32" -ge 1 ] || { echo "FAIL: detectObjects neither answered nor failed — it hung"; exit 1; }
echo "ok: detectObjects answered rather than hanging (i=32 seen ${C32}x)"

C34="$(count 34)"
[ "$C34" -ge 1 ] || { echo "FAIL: authenticate did not refuse with a specific code"; exit 1; }
echo "ok: biometrics refused by the framework, not by a missing class (i=34 seen ${C34}x)"

C36="$(count 36)"
[ "$C36" -ge 1 ] || { echo "FAIL: registerSiriShortcut did not echo the donated shortcut"; exit 1; }
echo "ok: NSUserActivity donated and echoed back (i=36 seen ${C36}x)"

C38="$(count 38)"; C84="$(count 84)"; C86="$(count 86)"
# removeSiriShortcut answers from a void(^)(void) completion that carries no
# arguments at all, so this reply arriving proves Foundation fired the block
# and the parked payload was delivered under the right request id.
#
# The completion comes from a system daemon (#211), and whether it comes is
# the simulator's business. Locally it lands in tens of milliseconds. On CI's
# macOS runners, three runs of this fixture saw none at all: not within 75 s in
# the foreground, and not within 30 s after the app was backgrounded. Before
# the deadline, the runs that passed did so because openSettings happened to
# background the app while the call was still waiting.
#
# So this asserts what #211 is about, which the app controls: the call
# settles. i=38 is the completion; i=84 is the 15 s deadline answering TIMEOUT
# instead of the page waiting for ever, which passes with a warning that the
# completion path went unexercised on this run. What that path needs from Zig
# (a global block per call, and exactly one answer when it races the deadline)
# is covered by bridge_mobile_siri.zig's host tests, and any run where the
# simulator does call it, as it does locally, still goes through i=38.
#
# Settling twice is caught here only when both answers land before the app is
# backgrounded, which is rare by construction: the Zig host tests in
# bridge_mobile_siri.zig are what guard "exactly one answer". This is a cheap
# extra look, not that guarantee.
SIRI_KINDS=$(( (C38 > 0) + (C84 > 0) + (C86 > 0) ))
if [ "$SIRI_KINDS" -ge 2 ]; then
    echo "FAIL: removeSiriShortcut settled more than one way (i=38 ${C38}x, i=84 ${C84}x, i=86 ${C86}x)"
    exit 1
elif [ "$C38" -ge 1 ]; then
    echo "ok: argument-free completion block delivered its parked reply (i=38 seen ${C38}x)"
elif [ "$C84" -ge 1 ]; then
    LATE="$(grep -oE "$LATE_PATTERN" "$PLAIN" | head -1 || true)"
    echo "ok: removeSiriShortcut settled with TIMEOUT from its native deadline instead of hanging (i=84 seen ${C84}x)"
    NOTE="the simulator never called the NSUserActivity deletion completion, so this run did not exercise that path"
    [ -n "$LATE" ] && NOTE="the simulator called the NSUserActivity deletion completion only after the deadline (${LATE}), and it was ignored"
    echo "note: $NOTE"
    # A GitHub annotation, so an unexercised path shows on the run page rather
    # than only in the log.
    if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::warning title=removeSiriShortcut completion::$NOTE"; fi
else
    echo "FAIL: removeSiriShortcut settled with neither {removed: true} nor TIMEOUT (i=86 seen ${C86}x)"
    exit 1
fi

C46="$(count 46)"
# pageCount is PDFKit's answer for the bytes the page sent, so it cannot be
# produced without actually loading the document — and openPDF only replies
# after presenting, so a viewer is on screen at this point.
[ "$C46" -ge 1 ] || { echo "FAIL: openPDF did not load and present the document"; exit 1; }
echo "ok: PDF parsed and presented full screen (i=46 seen ${C46}x)"

C44="$(count 44)"
# The half that cannot be split from the other: closePDF dismisses the
# controller openPDF stored, so this passing is what proves both halves live
# in the same language.
[ "$C44" -ge 1 ] || { echo "FAIL: closePDF did not dismiss the viewer"; exit 1; }
echo "ok: the same module that presented the viewer dismissed it (i=44 seen ${C44}x)"

C48="$(count 48)"
[ "$C48" -ge 1 ] || { echo "FAIL: downloadFile did not land a file in Documents"; exit 1; }
echo "ok: URL fetched and moved into the app container (i=48 seen ${C48}x)"

C52="$(count 52)"
# NOT_FOUND rather than PLATFORM_NOT_SUPPORTED: WatchConnectivity is linked, so
# WCSession itself reported no reachable watch. Before this phase the action
# reached the shim instead, because ios_async had no way to deliver an error —
# which is the common branch here, not the exotic one.
[ "$C52" -ge 1 ] || { echo "FAIL: sendToWatch did not refuse through the error path"; exit 1; }
echo "ok: watch refusal delivered through the async error path (i=52 seen ${C52}x)"

# The speech pair. Neither action replies, so every assertion here is on the
# event channel: the ids below are marker dispatches the page posts from inside
# a `craftSpeech*` listener, and reaching one means the event arrived with a
# detail the page could index into.
C68="$(count 68)"; C74="$(count 74)"
if [ "$C74" -ge 1 ]; then
    # Not a pass, but the most useful thing to print before failing: the page
    # only posts i=74 when the detail carried one of Swift's four messages, so
    # the refusal names its own cause and the module clearly ran.
    echo "note: startListening refused rather than started (i=74 seen ${C74}x)"
fi
# The strongest assertion this pair has. craftSpeechStart is emitted on the far
# side of the whole chain: the plist guard, requestAuthorization:'s block on an
# arbitrary queue, the hop to the main queue, the audio session, a live
# SFSpeechRecognizer, a non-zero input format, the recognition task, the tap
# installed on the audio I/O thread, and AVAudioEngine actually starting. Any
# link short of the last one emits craftSpeechError instead.
[ "$C68" -ge 1 ] || {
    echo "FAIL: startListening never started the engine"
    echo "       If i=74 is absent too, the authorization block never fired —"
    echo "       check that the kTCCServiceSpeechRecognition grant above still"
    echo "       takes, because an unanswerable system alert looks exactly"
    echo "       like this."
    exit 1
}
echo "ok: the audio engine started and craftSpeechStart reached the page (i=68 seen ${C68}x)"

C72="$(count 72)"
# The load-bearing one, and it holds whichever way the start went. Swift's
# stopSpeechRecognition() has no early return, so a stop that stops nothing
# still emits craftSpeechEnd — which is what a page's listening indicator
# binds to. This is also the only assertion that proves the teardown ran
# without taking the process down: the tap handoff, the bounded drain and the
# release all happen on the way to this event.
[ "$C72" -ge 1 ] || { echo "FAIL: stopListening did not emit craftSpeechEnd"; exit 1; }
echo "ok: stopListening emitted craftSpeechEnd through the teardown (i=72 seen ${C72}x)"

C54="$(count 54)"
# The exact trap this action was held back for: ios_async's pooled block would
# have replied the STRING "denied", and "denied" is truthy — so a page's
# `if (await openSettings())` would take the success branch on failure. The
# page asserts `typeof payload === 'boolean'`, which only the module's own
# block can satisfy. Posted last, because it navigates to Settings — and
# "last" means from inside the craftSpeechEnd listener, so this assertion
# depends on the speech pair above. That is why the speech block sits ahead of
# it: a broken teardown would otherwise surface here, blaming openSettings for
# an event that never arrived.
[ "$C54" -ge 1 ] || { echo "FAIL: openSettings did not reply with a boolean"; exit 1; }
echo "ok: openSettings replied a real boolean, not \"granted\"/\"denied\" (i=54 seen ${C54}x)"

C56="$(count 56)"
# The refusal comes from centralManagerDidUpdateState, not from the handler:
# startBluetoothScan returns having done nothing but create a manager, and the
# radio answers later. So this passing proves the ticket survived the gap
# between the call and the callback.
[ "$C56" -ge 1 ] || { echo "FAIL: startBluetoothScan did not refuse from the state callback"; exit 1; }
echo "ok: scan refused by the radio's own state, via a deferred ticket (i=56 seen ${C56}x)"

C58="$(count 58)"
[ "$C58" -ge 1 ] || { echo "FAIL: stopBluetoothScan did not resolve"; exit 1; }
echo "ok: stopping with nothing running still answers true (i=58 seen ${C58}x)"

C62="$(count 62)"
[ "$C62" -ge 1 ] || { echo "FAIL: startAudioRecording never started the recorder"; exit 1; }
echo "ok: microphone granted and AVAudioRecorder running (i=62 seen ${C62}x)"

C64="$(count 64)"
# The reply base64-decodes to a file whose bytes 4..8 are 'ftyp' — the ISO base
# media signature every M4A carries. AVAudioRecorder wrote those bytes from a
# live capture; nothing short of the whole path produces them.
[ "$C64" -ge 1 ] || { echo "FAIL: stopAudioRecording did not return a real M4A"; exit 1; }
echo "ok: recording came back as a decodable M4A data URL (i=64 seen ${C64}x)"

C66="$(count 66)"
# HealthKit is linked and the store exists on an iPhone simulator, so this is
# HKStatisticsQuery's own answer. What is asserted is that it ANSWERS: the
# spec's arm has no else, so before this the promise simply stayed pending.
# requestHealthAuthorization is not exercised — it presents a sheet, and
# simctl has no HealthKit privacy service to pre-grant.
[ "$C66" -ge 1 ] || { echo "FAIL: getHealthData neither answered nor failed — it hung"; exit 1; }
echo "ok: health query answered rather than hanging (i=66 seen ${C66}x)"

C76="$(count 76)"
[ "$C76" -ge 1 ] || { echo "FAIL: getCurrentPosition did not return the simulated coordinate"; exit 1; }
echo "ok: Core Location returned the simulator coordinate (i=76 seen ${C76}x)"

C78="$(count 78)"
[ "$C78" -ge 1 ] || { echo "FAIL: maximumAge did not reuse the fresh cached coordinate"; exit 1; }
echo "ok: maximumAge reused the fresh native coordinate (i=78 seen ${C78}x)"

C82="$(count 82)"
[ "$C82" -ge 1 ] || { echo "FAIL: a zero-timeout location request neither timed out nor released its slot"; exit 1; }
echo "ok: zero-timeout location request rejected with TIMEOUT (i=82 seen ${C82}x)"

echo "PASS"
