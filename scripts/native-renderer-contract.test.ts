import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { runInNewContext } from 'node:vm'
import { describe, expect, it } from 'bun:test'
import { androidMapHost } from '../packages/android/src/native-map'
import { isSnapshotName } from '../packages/typescript/src/api/mobile'

const root = join(import.meta.dir, '..')
const ios = readFileSync(join(root, 'packages/ios/templates/CraftNativeScreen.swift'), 'utf8')
const iosHybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
const iosActions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')
const iosHealth = readFileSync(join(root, 'packages/ios/templates/CraftHealth.swift'), 'utf8')
const iosWebAudio = readFileSync(join(root, 'packages/ios/templates/CraftWebAudio.swift'), 'utf8')
const iosFlatList = readFileSync(join(root, 'packages/ios/templates/CraftNativeFlatList.swift'), 'utf8')
const iosFiles = readFileSync(join(root, 'packages/ios/templates/CraftNativeFiles.swift'), 'utf8')
const iosLiveActivities = readFileSync(join(root, 'packages/ios/templates/CraftLiveActivities.swift'), 'utf8')
const iosHeartRate = readFileSync(join(root, 'packages/ios/templates/CraftHeartRate.swift'), 'utf8')
const android = readFileSync(join(root, 'packages/android/templates/MainActivityNative.kt.template'), 'utf8')
  .replace('{{NATIVE_MAP_HOST}}', () => readFileSync(join(root, 'packages/android/templates', androidMapHost('google').template), 'utf8'))
  .replace('{{NATIVE_MAP_IMPORTS}}', () => androidMapHost('google').imports)
const androidMapLibre = readFileSync(join(root, 'packages/android/templates/CraftNativeMapLibre.kt.template'), 'utf8')
const androidMutation = readFileSync(join(root, 'packages/android/templates/CraftNativeMutation.kt.template'), 'utf8')
const androidBuild = readFileSync(join(root, 'packages/android/templates/build.gradle.kts.app.template'), 'utf8')
const androidBuilder = readFileSync(join(root, 'packages/android/src/index.ts'), 'utf8')
const androidManifest = readFileSync(join(root, 'packages/android/templates/AndroidManifest.xml.template'), 'utf8')
const androidChrome = readFileSync(join(root, 'packages/android/templates/CraftNativeShell.kt.template'), 'utf8')
const androidCapabilities = readFileSync(join(root, 'packages/android/templates/CraftNativeCapabilities.kt.template'), 'utf8')
const androidBackground = readFileSync(join(root, 'packages/android/templates/CraftNativeBackground.kt.template'), 'utf8')
const androidNative = readFileSync(join(root, 'packages/android/templates/CraftNative.kt.template'), 'utf8')
const androidDispatch = readFileSync(join(root, 'packages/zig/src/android_dispatch.zig'), 'utf8')
const androidAudioPrelude = (() => {
  const opening = '        val audioPrelude = """\n'
  const start = android.indexOf(opening)
  const end = android.indexOf('\n        """.trimIndent()', start)
  if (start < 0 || end < 0) throw new Error('Android audio prelude is missing')
  return android.slice(start + opening.length, end).replace(/^ {12}/gm, '')
})()
const androidFlatList = readFileSync(join(root, 'packages/android/templates/CraftNativeFlatList.kt.template'), 'utf8')
const androidRefreshableFlatList = readFileSync(join(root, 'packages/android/templates/CraftNativeRefreshableFlatList.kt.template'), 'utf8')
const iosNotifCancel = readFileSync(join(root, 'packages/zig/src/bridge_mobile_notifcancel.zig'), 'utf8')
const androidNavigationTest = readFileSync(join(root, 'packages/android/fixtures/native-navigation/NativeNavigationTest.kt'), 'utf8')
const androidMapTest = readFileSync(join(root, 'packages/android/fixtures/native-navigation/NativeMapTest.kt'), 'utf8')
const androidShell = readFileSync(join(root, 'packages/android/templates/CraftNativeShell.kt.template'), 'utf8')
const androidCapabilityTest = readFileSync(join(root, 'packages/android/fixtures/native-navigation/NativeCapabilityUiTest.kt'), 'utf8')
const androidMutationTest = readFileSync(join(root, 'packages/android/fixtures/native-navigation/NativeMutationTest.kt'), 'utf8')
const androidBuilderTest = readFileSync(join(root, 'packages/android/src/index.test.ts'), 'utf8')
const androidRetainedIdentity = readFileSync(join(root, 'packages/android/src/retained-identity.test.ts'), 'utf8')
const androidFlatListTest = readFileSync(join(root, 'packages/android/fixtures/native-navigation/NativeFlatListTest.kt'), 'utf8')
const iosNavigationTest = readFileSync(join(root, 'packages/ios/fixtures/native-navigation/NativeNavigationUITests.swift'), 'utf8')
const iosNavigationUnitTests = readFileSync(join(root, 'packages/ios/fixtures/native-navigation/NativeNavigationUnitTests.swift'), 'utf8')
const navigationHome = readFileSync(join(root, 'packages/ios/fixtures/native-navigation/Home.stx'), 'utf8')
const navigationDetails = readFileSync(join(root, 'packages/ios/fixtures/native-navigation/Details.stx'), 'utf8')
const iosNavigationScript = readFileSync(join(root, 'packages/ios/scripts/test-native-navigation.ts'), 'utf8')
const hybridNavigationScript = readFileSync(join(root, 'packages/ios/scripts/test-hybrid-navigation.ts'), 'utf8')
const hybridNavigationTest = readFileSync(join(root, 'packages/ios/fixtures/hybrid-navigation/HybridNavigationUITests.swift'), 'utf8')
const hybridNavigationUnitTest = readFileSync(join(root, 'packages/ios/fixtures/hybrid-navigation/HybridNavigationUnitTests.swift'), 'utf8')
const androidNavigationScript = readFileSync(join(root, 'packages/android/scripts/test-native-navigation.ts'), 'utf8')
const iosNativeUnitTests = readFileSync(join(root, 'packages/ios/fixtures/native-screen/NativeRenderUnitTests.swift'), 'utf8')
const iosNativeScreenUITests = readFileSync(join(root, 'packages/ios/fixtures/native-screen/NativeRenderUITests.swift'), 'utf8')
const iosMutation = readFileSync(join(root, 'packages/ios/templates/CraftNativeMutation.swift'), 'utf8')
const iosLayoutUnitTests = readFileSync(join(root, 'packages/ios/fixtures/native-screen/NativeLayoutUnitTests.swift'), 'utf8')
const guide = readFileSync(join(root, 'docs/guides/native-stx.md'), 'utf8')
const migrationGuide = readFileSync(join(root, 'docs/guides/migration/react-native.md'), 'utf8')
const runtimeCompatibility = readFileSync(join(root, 'docs/api/mobile/runtime-compatibility.md'), 'utf8')
const iosValidationConformance = readFileSync(join(root, 'docs/api/mobile/ios-validation-conformance.md'), 'utf8')
const nativeLayout = readFileSync(join(root, 'packages/zig/src/native_layout.zig'), 'utf8')
const iosConfig = readFileSync(join(root, 'packages/zig/src/ios_config.zig'), 'utf8')
const zigMain = readFileSync(join(root, 'packages/zig/src/main.zig'), 'utf8')
const componentTypes = readFileSync(join(root, 'packages/typescript/src/components/index.ts'), 'utf8')
const craftTypes = readFileSync(join(root, 'packages/typescript/types/craft.d.ts'), 'utf8')
const iosReadme = readFileSync(join(root, 'packages/ios/README.md'), 'utf8')
const androidReadme = readFileSync(join(root, 'packages/android/README.md'), 'utf8')
const macosReadme = readFileSync(join(root, 'packages/macos/README.md'), 'utf8')
const troubleshootingGuide = readFileSync(join(root, 'docs/guides/troubleshooting.md'), 'utf8')
const iosNavigationReadme = readFileSync(join(root, 'packages/ios/fixtures/native-navigation/README.md'), 'utf8')
const hybridNavigationReadme = readFileSync(join(root, 'packages/ios/fixtures/hybrid-navigation/README.md'), 'utf8')
const androidNavigationReadme = readFileSync(join(root, 'packages/android/fixtures/native-navigation/README.md'), 'utf8')
const iosScreenReadme = readFileSync(join(root, 'packages/ios/fixtures/native-screen/README.md'), 'utf8')
const mobileE2EWorkflow = readFileSync(join(root, '.github/workflows/mobile-e2e.yml'), 'utf8')
const mobileApi = readFileSync(join(root, 'packages/typescript/src/api/mobile.ts'), 'utf8')
/** Every host template, so a capability reached through a generic dispatcher still counts. */
const hostTemplates = (glob: string) => [...new Bun.Glob(glob).scanSync({ cwd: root })].sort().map(file => readFileSync(join(root, file), 'utf8')).join('\n')
const iosHostTemplates = hostTemplates('packages/ios/templates/*')
const androidHostTemplates = hostTemplates('packages/android/templates/*')

/** One host-neutral vocabulary, asserted against every generated renderer. */
const COMPONENTS: Array<[string, string, string]> = [
  ['SafeAreaView', 'case "SafeAreaView":', '"View", "SafeAreaView" ->'],
  ['KeyboardAvoidingView', 'case "KeyboardAvoidingView":', '"KeyboardAvoidingView" ->'],
  ['Text', 'case "Text":', '"Text" ->'],
  ['Button', 'case "Button", "Link":', '"Button" ->'],
  ['Link', 'case "Button", "Link":', '"Link" ->'],
  ['Checkbox', 'case "Checkbox":', '"Checkbox" ->'],
  ['TouchableOpacity', 'case "TouchableOpacity", "TouchableHighlight", "Pressable":', '"TouchableOpacity", "TouchableHighlight", "Pressable" ->'],
  ['TouchableHighlight', 'case "TouchableOpacity", "TouchableHighlight", "Pressable":', '"TouchableOpacity", "TouchableHighlight", "Pressable" ->'],
  ['Pressable', 'case "TouchableOpacity", "TouchableHighlight", "Pressable":', '"TouchableOpacity", "TouchableHighlight", "Pressable" ->'],
  ['Switch', 'case "Switch":', '"Switch" ->'],
  ['Slider', 'case "Slider":', '"Slider" ->'],
  ['TextInput', 'case "TextInput":', '"TextInput" ->'],
  ['Picker', 'case "Picker":', '"Picker" ->'],
  ['SegmentedControl', 'case "SegmentedControl":', '"SegmentedControl" ->'],
  ['DatePicker', 'case "DatePicker":', '"DatePicker" ->'],
  ['Modal', 'case "Modal":', '"Modal" ->'],
  ['ActivityIndicator', 'case "ActivityIndicator":', '"ActivityIndicator" ->'],
  ['Icon', 'case "Icon":', '"Icon" ->'],
  ['Image', 'case "Image":', '"Image" ->'],
  ['ImageBackground', 'case "ImageBackground":', '"ImageBackground" ->'],
  ['Video', 'case "Video":', '"Video" ->'],
  ['Map', 'case "Map":', '"Map" ->'],
  ['ScrollView', 'case "ScrollView"', '"ScrollView"'],
  ['SectionList', 'case "ScrollView", "SectionList":', '"ScrollView", "SectionList" ->'],
  ['FlatList', 'case "FlatList":', '"FlatList" ->'],
]

describe('native renderer component contract', () => {
  /**
   * A member of the injected `craft` global that only one host implements must
   * say so, in the `**iOS only.**` / `**Android only.**` form `craft.d.ts`
   * already uses eleven times — including a whole `Siri (iOS only)` section.
   *
   * Silence is worse than absence here. Every one of these groups is declared
   * optional, so `craft.chrome?.setKeyboardAccessory(false)` type-checks and
   * then does nothing on Android, with the declaration giving no hint that it
   * was never going to work there.
   *
   * The oracle is deliberately the host templates rather than the SDK: an SDK
   * helper can be host-neutral by listening for a `window` event, and one is —
   * hence the exemption below, which is checked against the declaration so it
   * cannot outlive the member it excuses.
   */
  const hostNeutralDeclarations = new Map([
    // `background.onSilentPush` is `onCraftEvent('craftSilentPush', …)`: a plain
    // window listener. Android dispatches that event from
    // `CraftNativeMessagingService` and `CraftNativeBackground`, so the SDK
    // import works on both hosts even though only the iOS global installs the
    // method. Declaring it iOS-only would be wrong.
    ['background.onSilentPush', 'craftSilentPush'],
  ])

  /**
   * `requestAnimationFrame` hands its callback a `DOMHighResTimeStamp`:
   * milliseconds from the context's own origin, so the first one is near zero.
   * Nothing pinned that across the hosts, and they disagreed — UIKit sent
   * `(displayTimestamp - frameTimeOrigin) * 1000` while Android sent
   * Choreographer's `frameTimeNanos / 1_000_000`, which counts from boot. On a
   * device up for a month that is nine digits of offset for the same shared
   * animation code, and the shell's `|| Date.now()` fallback added a third
   * epoch twelve orders of magnitude away.
   */
  /**
   * A scroll event's geometry is density-independent on both hosts.
   *
   * UIKit reports `contentOffset`, `contentSize` and `layoutMeasurement` in
   * points. Android shipped raw View pixels for all three, so the same handler
   * saw values three times larger on a 3x screen — and larger than the
   * `onLayout` bounds the same screen reports, which `emitLayoutEvent` has
   * always divided by density. Infinite-scroll code compares exactly those two.
   */
  /**
   * A checkpoint key valid on one host must be valid on the other.
   *
   * `CraftSnapshots.isValidName` accepts ASCII alphanumerics and `-_.:` up to
   * 128 characters, rejecting only a leading dot, and its comment calls the
   * `:` the account namespace. Android's regex left the colon out, so a key
   * like `account:slot` wrote on iOS and returned `false` on Android — a
   * failure path that disagreed with the other host rather than with the
   * platform.
   */
  it('lets a read find a checkpoint that is not on disk yet, on both hosts', () => {
    // UIKit reads through `pending`; Android seeds each new isolate, so the
    // seed and the single read both go through the same overlay (#507). The
    // behaviour is run in packages/android's snapshot-read-your-writes test.
    expect(iosActions).toContain('if let waiting = pending[name] { return waiting }')
    expect(androidShell).toContain('section("snapshots", currentSnapshots())')
    expect(androidShell, 'a new screen must not be seeded from the settled cache alone').not.toContain('section("snapshots", snapshotCache)')
    // A clear is a delete of every name on UIKit, so it is pending there too.
    const iosClear = iosActions.slice(iosActions.indexOf('static func clear(keeping keep: Set<String>'), iosActions.indexOf('enum CraftHaptics'))
    expect(iosClear).toContain('write(name, json: nil)')
    const androidClear = androidShell.slice(androidShell.indexOf('fun clearSnapshots('), androidShell.indexOf('fun changed(store: String'))
    expect(androidClear).toContain('doomed.forEach { pendingSnapshots[it] = mine to null }')
    // Admission and queueing are one step on both, so requests reach the disk in the order readers were given them.
    expect(androidShell.match(/synchronized\(pendingSnapshots\) \{[\s\S]{0,400}?writer\.execute \{/g)?.length).toBe(2)
  })

  /**
   * A failed checkpoint write must not leave the optimistic value on screen.
   *
   * A screen displays its own write before the host confirms it. Android says
   * so and restores the confirmed value on failure. UIKit posted its change
   * notification only when the write succeeded, so a failed checkpoint stayed
   * displayed as though it had been kept — the visible result disagreeing with
   * the platform state on exactly the failure path #396 asks about.
   */
  it('tells readers to re-read after a failed checkpoint write on both hosts', () => {
    // Android tells every isolate what a read gives once the write settles,
    // in the same post as the rejection: the confirmed value after a failure,
    // or a newer checkpoint still on its way. The value is taken after this
    // write's own pending entry is dropped, or a failure would re-send itself.
    const settle = androidShell.slice(androidShell.indexOf('fun setSnapshot('), androidShell.indexOf('fun clearSnapshots('))
    expect(settle.length).toBeGreaterThan(400)
    expect(settle).toContain('changed("snapshots", name, current, null)')
    expect(settle.indexOf('if (pendingSnapshots[name]?.first == mine) pendingSnapshots.remove(name)')).toBeGreaterThan(0)
    expect(settle.indexOf('if (pendingSnapshots[name]?.first == mine) pendingSnapshots.remove(name)'))
      .toBeLessThan(settle.indexOf('snapshot(name)\n                }'))

    // UIKit posts regardless of the outcome; the notification carries only the
    // name, so the reader's own `read` supplies the value.
    const write = iosActions.slice(iosActions.indexOf('static func write(_ name: String, json: String?'), iosActions.indexOf('static func names()'))
    expect(write.length).toBeGreaterThan(400)
    expect(write).toContain('NotificationCenter.default.post(name: changed, object: nil, userInfo: ["name": name])')
    expect(write, 'a failed write must still tell readers to re-read').not.toContain('if ok { NotificationCenter.default.post')
    // And the failure path must leave nothing newer in front of the file: the
    // pending value is dropped and the cache is only refilled on success.
    expect(write).toContain('pending.removeValue(forKey: name)')
    expect(write).toContain('if ok, let json {')
  })

  it('accepts the same snapshot names on both hosts', () => {
    expect(iosActions).toContain('name.count <= 128 && !name.hasPrefix(".")')
    expect(iosActions).toContain('CharacterSet.alphanumerics.contains($0) || "-_.:".unicodeScalars.contains($0)')
    expect(androidShell).toContain('Regex("[A-Za-z0-9_:-][A-Za-z0-9_.:-]{0,127}")')

    // Four implementations gate this one key, and widening only the Kotlin host
    // rule left two of them refusing a name the hosts keep. All four are
    // compared, so the next one cannot drift on its own.
    const iosValid = (name: string) => name.length > 0 && name.length <= 128 && !name.startsWith('.')
      && [...name].every(character => /[A-Za-z0-9]/.test(character) || '-_.:'.includes(character))
    const kotlin = /Regex\("(\[[^"]+)"\)/.exec(androidShell.slice(androidShell.indexOf('private fun isSnapshotName')))?.[1]
    const shimJs = /return (\/\^\[[^/]+\$\/)\.test\(name\)/.exec(androidShell.slice(androidShell.indexOf('function validSnapshotName')))?.[1]
    const browserStorage = readFileSync(join(root, 'packages/typescript/src/browser/storage.ts'), 'utf8')
    const browserJs = /(\/\^\[[^/]+\$\/)\.test\(value\)/.exec(browserStorage.slice(browserStorage.indexOf('const validSnapshotName')))?.[1]
    expect(kotlin, 'the Kotlin rule must be a single extractable Regex literal').toBeTruthy()
    expect(shimJs, 'the isolate gate must be a single extractable regex literal').toBeTruthy()
    expect(browserJs, 'the browser storage gate must be a single extractable regex literal').toBeTruthy()
    const rules: Array<[string, (name: string) => boolean]> = [
      ['UIKit host', iosValid],
      ['Android host (Kotlin)', name => new RegExp(`^${kotlin}$`).test(name)],
      // eslint-disable-next-line no-eval
      ['Android isolate gate', name => (eval(shimJs!) as RegExp).test(name)],
      // eslint-disable-next-line no-eval
      ['Browser storage gate', name => (eval(browserJs!) as RegExp).test(name)],
      ['SDK isSnapshotName', isSnapshotName],
    ]
    for (const name of ['a', 'account:slot', ':lead', '-lead', '_lead', '.lead', '1', 'a.b', 'a-b_c.d:e', 'a'.repeat(127), 'a'.repeat(128), 'a'.repeat(129), '', 'has space', 'has/slash', 'h\u00e9llo', ':', ':'.repeat(128)]) {
      const verdicts = rules.map(([label, rule]) => [label, rule(name)] as const)
      const disagreeing = verdicts.filter(([, verdict]) => verdict !== verdicts[0]![1]).map(([label]) => label)
      expect(disagreeing, `these disagree with ${verdicts[0]![0]} on ${JSON.stringify(name.slice(0, 32))}`).toEqual([])
    }
    // And the messages must not tell a caller the colon is invalid.
    expect(androidShell).toContain('Snapshot names are letters, digits, ".", "_", "-" and ":"')
    expect(mobileApi).toContain('Snapshot names are letters, digits, ".", "_", "-" and ":"')

    // The colon must never reach the filesystem on either host.
    expect(androidShell).toContain('URLEncoder.encode(name, "UTF-8") + ".json"')
  })

  it('reports scroll geometry in density-independent units on both hosts', () => {
    expect(ios).toContain('"contentOffset": ["x": scrollView.contentOffset.x, "y": scrollView.contentOffset.y]')
    expect(ios).toContain('"layoutMeasurement": ["width": scrollView.bounds.width, "height": scrollView.bounds.height]')

    // One builder for both Android scroll sources, dividing by the display density.
    expect(android).toContain('private fun craftNativeScrollMetrics(')
    expect(android).toContain('.put("contentOffset", JSONObject().put("x", offsetX / scale).put("y", offsetY / scale))')
    expect(android).toContain('.put("layoutMeasurement", JSONObject().put("width", viewportWidth / scale).put("height", viewportHeight / scale))')
    for (const source of ['send(screen, "EVENT", JSONObject().put("handlerName", current).put("nativeEvent", craftNativeScrollMetrics(', 'private fun flatListScrollEvent(list: CraftNativeFlatList): JSONObject = craftNativeScrollMetrics(']) {
      expect(android, 'both Android scroll sources must use the shared builder').toContain(source)
    }
    // The raw-pixel payloads must not return, in either scroll source.
    expect(android).not.toContain('.put("contentOffset", JSONObject().put("x", scrollX).put("y", scrollY))')
    expect(android).not.toContain('.put("x", list.computeHorizontalScrollOffset())')
    // A broken DisplayMetrics reports pixels rather than NaN, which JSON
    // cannot carry and a handler cannot compare.
    expect(android).toContain('val scale = if (density.isFinite() && density > 0.0) density else 1.0')
  })

  it('gives requestAnimationFrame the same origin-relative milliseconds on both hosts', () => {
    // UIKit: origin subtracted, converted to milliseconds, monotonic.
    expect(ios).toContain('let timestamp = (displayTimestamp - frameTimeOrigin) * 1000')
    expect(ios).toContain('private let frameTimeOrigin = CACurrentMediaTime()')
    expect(ios).toContain('timestamp > lastFrameTimestamp')

    // Android: the same, from Choreographer's nanoseconds. Subtracting before
    // dividing keeps the resolution the division would otherwise discard.
    expect(android).toContain('var frameTimeOrigin: Long? = null')
    expect(android).toContain('val origin = screen.frameTimeOrigin ?: frameTime.also { screen.frameTimeOrigin = it }')
    expect(android).toContain('JSONObject().put("time", (frameTime - origin) / 1_000_000.0)')
    // Boot-relative delivery must not come back.
    expect(android).not.toContain('JSONObject().put("time", frameTime / 1_000_000.0)')

    // The app script started with no activity is the same API on the same
    // device, and counted from boot until it was given its own origin.
    expect(androidBackground).toContain('val origin = frameTimeOrigin ?: now.also { frameTimeOrigin = it }')
    expect(androidBackground).toContain('JSONObject().put("time", frameTime(System.nanoTime()))')
    expect(androidBackground).not.toContain('uptimeMillis()')

    // Neither host may substitute wall-clock time for a frame time, and a
    // legitimate first frame of 0 must survive the fallback.
    expect(androidShell).toContain('typeof reported === \'number\' && isFinite(reported) ? reported : 0')
    expect(androidShell).not.toContain('message.payload.time || Date.now()')
  })

  it('hides the tab bar on push at the same depth on both hosts', () => {
    // #493: Android had honoured `tabBarHiddenWhenPushed` since it was written
    // and UIKit had never read the key, so an app that set it got the
    // behaviour on one host and silence on the other — not a platform
    // difference a caller can see, because hiding the bar on push is the
    // ordinary iOS idiom (`hidesBottomBarWhenPushed`).
    //
    // Both now read the key and both gate it on the screen's own depth in its
    // stack: zero keeps the bar, anything deeper takes it away.
    expect(androidChrome).toContain('options.optBoolean("tabBarHidden", false) || depth > 0 && options.optBoolean("tabBarHiddenWhenPushed", false)')
    expect(ios).toContain('if let hiddenWhenPushed = options["tabBarHiddenWhenPushed"] as? Bool {')
    expect(ios).toContain('guard tabBarHiddenWhenPushed, let stack = navigationController?.viewControllers else { return false }')
    expect(ios).toContain('guard let depth = stack.firstIndex(where: { $0 === self }) else { return false }')
    expect(ios).toContain('return depth > 0')

    // UIKit's teardown restores a bar this screen took away, and it must read
    // what was applied rather than recompute it: a popped screen is already
    // out of `viewControllers` by viewWillDisappear, so a depth-hidden bar
    // would read as never hidden and stay off for whatever shows next.
    expect(ios).toContain('tabBarHiddenApplied = wantsTabBarHidden')
    expect(ios).toContain('if tabBarHiddenApplied, isMovingFromParent || isBeingDismissed')
    // The leaving screen brought the bar back even when the screen its pop
    // reveals puts it away too (an inbox with tabBarHiddenWhenPushed under a
    // conversation with tabBarHidden): the bar and the floating actions slid
    // in for the length of the pop and out again (#530). It now asks first.
    expect(ios).toContain('let revealed = stackGoes ? nil : navigationController?.topViewController as? CraftNativeScreenController')
    expect(ios).toContain('if revealed === self || revealed?.wantsTabBarHidden != true {')
    expect(iosNavigationUnitTests).toContain('func testPoppingBetweenTwoScreensThatHideTheBarNeverShowsIt() async throws {')
    expect(ios).not.toContain('if tabBarHidden, isMovingFromParent')
  })

  it('refuses a snapshot payload that is not JSON on both hosts', () => {
    // UIKit fails the write before touching the disk when
    // JSONSerialization cannot parse the payload. Android had no such check,
    // so a checkpoint iOS refused was kept here and the hosts disagreed about
    // whether it had been saved (#396).
    const iosCode = iosActions.replace(/^\s*\/\/[^\n]*$/gm, '')
    const androidCode = androidChrome.replace(/^\s*\/\/[^\n]*$/gm, '')
    expect(iosCode).toContain('JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])')
    expect(androidCode, 'Android must refuse the same payloads').toContain('craftNativeIsJsonText(json)')
    // Foundation's grammar is not RFC 8259 — it allows one trailing comma —
    // so the Kotlin side is held to Foundation itself by
    // packages/android/src/snapshot-json-contract.test.ts rather than to a
    // restatement of the standard. Pinned here so the pair stays findable.
    expect(androidCode).toContain('private class CraftNativeJsonScanner(')
  })

  it('cancels a screen\'s outstanding native work when the screen closes', () => {
    // #495 was filed claiming Android cancelled only audio at screen close.
    // It does not: `Screen.close()` drains the audio cancellers, and the
    // `closeScreen` that calls it walks every outstanding capability token
    // and removes every posted timeout, on both the path before close and
    // the one in its completion. The issue was read off `close()` alone, and
    // a search for `capabilities.cancel(` missed the two method-reference
    // call sites that do the work.
    //
    // Pinned here so the next reader does not have to derive it again, and
    // so removing it is a failing test rather than a silent leak.
    expect(android).toContain('screen.capabilityTimeouts.values.forEach(capabilityHandler::removeCallbacks)')
    expect(android).toContain('screen.pendingCapabilities.forEach(capabilities::cancel)')
    expect(android).toContain('screen.pendingCapabilities.clear()')
    // Both halves: the screen is drained before the isolate teardown starts,
    // and again when it finishes, because a request can be issued in between.
    expect(android.split('screen.pendingCapabilities.forEach(capabilities::cancel)').length - 1).toBe(2)
    expect(android).toContain('soundRequestCancellers.values.toList().forEach { it() }')

    // UIKit keeps one canceller per outstanding request and drains them all.
    expect(ios).toContain('screenRequestCancellers.values.forEach { $0() }')
    expect(ios).toContain('screenRequestCancellers.removeAll()')

    // The ordered channel barrier stays: completions are still admitted while
    // closing, so the responses onDestroy's final writes carry still arrive.
    expect(android).toContain('if ((!screen.active && !screen.closing) || !screen.pendingCapabilities.remove(token)) return@perform')
  })

  it('resolves the auth gate before either host builds its first screen', () => {
    // #499: the app script that would gate a signed-out launch cannot. UIKit
    // starts it from the first frame's CATransaction completion block, so it
    // loses by construction; Android's `openScreen` returns as soon as it has
    // an isolate and evaluates later, so it races. Both paint the previous
    // session's kept snapshot when they lose.
    //
    // Order is the whole fix on both hosts, so it is asserted as order.
    const iosConfigure = iosHybrid.slice(iosHybrid.indexOf('    func configure(_ config: CraftConfig) {'))
    const iosBody = iosConfigure.slice(0, iosConfigure.indexOf('\n    }'))
    expect(iosBody.indexOf('applyGate(config)')).toBeGreaterThan(0)
    expect(iosBody.indexOf('applyGate(config)'), 'UIKit must gate before the start path is final')
      .toBeLessThan(iosBody.indexOf('startsNative = isEnabled'))

    const androidStart = android.slice(android.indexOf('    private fun startApp() {'))
    const androidBody = androidStart.slice(0, androidStart.indexOf('\n    }'))
    expect(androidBody.indexOf('gatedStartPath(routes.initialPath)')).toBeGreaterThan(0)
    expect(androidBody.indexOf('gatedStartPath(routes.initialPath)'), 'Android must gate before a tab is chosen')
      .toBeLessThan(androidBody.indexOf('selectTab('))

    // The same three config keys, read the same way, or an app is gated on
    // one host and not the other from one `nativeGate` block.
    for (const key of ['redirect', 'token', 'publicPaths']) {
      expect(iosHybrid, `UIKit must read nativeGate.${key}`).toContain(`gate.${key === 'publicPaths' ? 'publicPaths ?? []' : key}`)
      expect(android, `Android must read nativeGate.${key}`).toContain(`"${key}"`)
    }
    // Both fall back to the item craft.session already follows.
    expect(iosHybrid).toContain('gate.token ?? config.sessionTokenKey ?? "auth.token"')
    expect(androidChrome).toContain('fun sessionTokenKey(config: JSONObject): String')
    expect(android).toContain('CraftNativePrelude.sessionTokenKey(config)')
    // Neither may trade a private screen for a blank one.
    expect(iosHybrid).toContain('has no native screen; the gate did not run')
    expect(android).toContain('has no native screen; the gate did not run')
  })

  it('both builders refuse the same nativeGate blocks', () => {
    // One `nativeGate` block configures both hosts, so a rule enforced by one
    // builder and not the other means a config accepted on one platform and
    // refused on the other — the same split the gate exists to prevent, moved
    // up into generation.
    //
    // The two validators cannot be run against one table from here: the iOS
    // one is an exported pure function and the Android one is module-private
    // and reachable only by generating a project. So the comparison is of the
    // rules themselves, taken from each builder's own source.
    const rulesIn = (source: string, path: string) => {
      const from = source.indexOf('const gate = config.nativeGate')
      expect(from, `${path} must validate nativeGate`).toBeGreaterThan(0)
      const to = source.indexOf('config.nativeApp !== undefined', from)
      expect(to).toBeGreaterThan(from)
      // Comments go first. The Android block's own comment says "one
      // `nativeGate` block", and backticked prose reads as a message — this
      // test failed on its own explanation before it ever compared anything.
      const block = source.slice(from, to).replace(/^\s*\/\/[^\n]*$/gm, '')
      // Message skeletons: interpolations collapse, so the two builders'
      // different variable names do not read as different rules.
      const found = [...block.matchAll(/[`']([^`']*nativeGate[^`']*)[`']/g)]
        .map(match => match[1]!.replace(/\$\{[^}]*\}/g, '…').replace(/\s+/g, ' ').trim())
      return [...new Set(found)].sort()
    }

    const iosRules = rulesIn(readFileSync(join(root, 'packages/ios/src/index.ts'), 'utf8'), 'the iOS builder')
    const androidRules = rulesIn(readFileSync(join(root, 'packages/android/src/index.ts'), 'utf8'), 'the Android builder')

    expect(iosRules.length, 'the gate must have rules to compare').toBeGreaterThan(3)
    expect(androidRules, 'the two builders enforce different nativeGate rules').toEqual(iosRules)
  })

  it('a declared member only one host implements says which', () => {
    const declared = new Map<string, string[]>()
    {
      let group: string | null = null, depth = 0
      for (const line of craftTypes.split('\n')) {
        const open = /^  ([a-zA-Z][A-Za-z]*)\??:\s*\{\s*$/.exec(line)
        if (group === null) { if (open) { group = open[1]!; depth = 1; declared.set(group, []) } continue }
        depth += (line.match(/\{/g) ?? []).length - (line.match(/\}/g) ?? []).length
        const member = /^    ([a-zA-Z][A-Za-z]*)\??(?:\(|\s*:\s*\()/.exec(line)
        if (member) declared.get(group)!.push(member[1]!)
        if (depth <= 0) group = null
      }
    }
    const members = [...declared].flatMap(([group, names]) => names.map(name => [group, name] as const))
    expect(members.length).toBeGreaterThan(80)

    // The doc comment above a declaration, member or group.
    const docAbove = (opening: string) => {
      const at = craftTypes.indexOf(opening)
      return at < 0 ? '' : craftTypes.slice(Math.max(0, craftTypes.lastIndexOf('/**', at)), at)
    }
    const noteFor = (name: string) => docAbove(`    ${name}(`) || docAbove(`    ${name}?(`)
    // A group a host does not install at all says so once, above the group,
    // rather than on each of its members: `craft.app` is three lines of UIKit
    // appearance and no Android shell installs it.
    const groupNoteFor = (group: string) => docAbove(`  ${group}?: {`) || docAbove(`  ${group}: {`)
    const saysWhichHost = (text: string) => /\*\*(iOS|Android) only\.\*\*/.test(text)
    // A mobile helper such as captureScreenshot does not expose captureScreen.
    const declaresMember = (source: string, name: string) => new RegExp(`\\b${name}\\b`).test(source)
    const undeclaredAsymmetries = members.filter(([group, name]) => {
      const key = `${group}.${name}`
      const onIos = declaresMember(iosHostTemplates, name), onAndroid = declaresMember(androidHostTemplates, name)
      if (onIos === onAndroid) return false
      if (hostNeutralDeclarations.has(key)) return false
      return !saysWhichHost(noteFor(name)) && !saysWhichHost(groupNoteFor(group))
    }).map(([group, name]) => `craft.${group}.${name}`)
    expect(undeclaredAsymmetries, 'these members exist on one host and the declaration does not say so').toEqual([])

    // An exemption must still name a real host-neutral mechanism, or it is just
    // a member nobody got round to documenting.
    for (const [key, event] of hostNeutralDeclarations) {
      const method = key.split('.')[1]!
      // The dispatch and the listener, not a mention of the name: both files
      // discuss this event in prose, and `toContain(event)` alone passed with
      // the listener rewired to a different event.
      expect(androidHostTemplates, `${key} is exempt but Android never dispatches ${event}`).toContain(`runOnce(applicationContext, "${event}")`)
      expect(mobileApi, `${key} is exempt but its SDK helper does not listen for ${event}`).toContain(`onCraftEvent('${event}'`)
      expect(declaresMember(iosHostTemplates, method) !== declaresMember(androidHostTemplates, method),
        `${key} is no longer asymmetric, so its exemption is dead`).toBe(true)
    }
  })

  it('runs checkpoint interruption coverage without adding fault hooks to shipped hosts', () => {
    const runner = readFileSync(join(root, 'packages/ios/scripts/test-native-render.ts'), 'utf8')
    expect(runner).toContain("['CheckpointInterruption.swift', 'CheckpointInterruption.c']")
    expect(runner).toContain("join(output, 'UITests', 'NativeRenderUITests.swift')")
    expect(mobileE2EWorkflow).toContain('bun packages/ios/scripts/test-native-render.ts')
    expect(iosNativeScreenUITests).toContain('func testCheckpointInterruptedBeforeAtomicReplacementPreservesPreviousAndCanRetry()')
    expect(iosActions).toContain('try Data(json.utf8).write(to: url, options: [.atomic])')
    expect(iosActions).not.toContain('craft_checkpoint_')
    expect(ios).not.toContain('CheckpointInterruption')
    expect(guide).toContain('neither the interposer nor its')
  })

  it('documents the macOS WebView pointer-lock limitation and fallback', () => {
    expect(macosReadme).toContain('does not support `Element.requestPointerLock()`')
    expect(macosReadme).toContain('public `WKUIDelegate` has no pointer-lock permission callback')
    expect(macosReadme).toMatch(/drag or\nfullscreen control fallback/)
    expect(troubleshootingGuide).toContain('### Pointer lock fails on macOS')
    expect(troubleshootingGuide).toContain('listen for `pointerlockerror`')
  })

  it('remeasures Android absolute aspect-ratio children from anchored width', () => {
    expect(android).toContain('private fun absoluteSize(entry: Entry, contentWidth: Int, contentHeight: Int): Pair<Int, Int>')
    expect(android).toContain('anchoredWidth && style.aspectRatio != null && style.aspectRatio > 0')
    expect(androidNavigationTest).toContain('absolute aspect ratio should remeasure from anchored width')
    expect(androidNavigationTest).toContain('absolute aspect ratio should derive width from authored height')
    expect(navigationHome).toContain('testID="layout-absolute-ratio"')
    expect(navigationHome).toContain('testID="layout-absolute-height-ratio"')
    expect(iosNavigationTest).toContain('absolute aspect ratio was not resolved from anchored width')
    expect(iosNavigationTest).toContain('absolute aspect ratio did not derive width from authored height')
  })

  it('keeps the iOS wallet configuration gate mirrored in Zig', () => {
    expect(iosConfig).toContain('wallet,')
    expect(iosConfig).toContain('.wallet => "enableWallet"')
    expect(iosConfig).toContain('Feature.wallet.jsonKey()')
    expect(iosReadme).toContain('"enableWallet": true')
  })

  it('keeps browser-safe capability bridges reachable in DOM-free hosts', () => {
    expect(ios).toContain('if (typeof globalThis.window === "undefined") { globalThis.window = globalThis; }')
    expect(androidChrome).toContain("if (typeof globalThis.window === 'undefined') globalThis.window = globalThis;")
    expect(iosLayoutUnitTests).toContain('XCTAssertTrue(controller.evaluateScript("window === globalThis")?.toBool() == true)')
  })

  it('documents the DOM-free window alias and preserves the WebView boundary', () => {
    for (const document of [guide, iosReadme, androidReadme]) {
      expect(document).toMatch(/alias(?:es)?\s+`globalThis\.window`\s+to\s+`globalThis`/)
      expect(document).toMatch(/does not add `document` or DOM\s+rendering/)
      expect(document).toMatch(/continue using the WebView\s+renderer/)
    }
  })

  it('exposes the implemented grid layout controls in the public style type', () => {
    expect(componentTypes).toContain("display?: 'flex' | 'none' | 'grid'")
    expect(componentTypes).toContain('gridTemplateColumns?: number | string')
    expect(componentTypes).toContain('gridColumns?: number')
    expect(componentTypes).toContain('gridAutoRows?: number | string')
    expect(componentTypes).toContain('gridTemplateRows?: number | string')
    expect(ios).toContain('craftNativeGridRowCount(style["gridTemplateRows"])')
    expect(android).toContain('craftNativeGridRowCount(style.opt("gridTemplateRows"))')
  })

  it('keeps grid-auto-rows on the shared ABI when a grid is nested', () => {
    expect(nativeLayout).toContain('test "v4 tree layout carries auto rows through nested grids"')
    expect(nativeLayout).toContain('test "v5 tree layout carries explicit equal grid rows through the shared ABI"')
    expect(nativeLayout).toContain('craft_native_layout_tree_v5')
    expect(iosLayoutUnitTests).toContain('testNestedGridAutoRowsStayOnTheSharedTreePath')
    expect(iosLayoutUnitTests).toContain('testExplicitGridRowsStayOnTheSharedTreePath')
    expect(ios).toContain('if containsGridAutoRows(root)')
    expect(ios).toContain('if containsGridRows(root)')
    expect(ios).toContain('treeFramesV5(root: root, width: width, height: height, function: functionV5)')
    expect(ios).toContain('self.textContainer.lineFragmentPadding = 0')
    expect(android).toContain('val autoRowsAware = nodes.any { it.gridAutoRows != null }')
    expect(android).toContain('val explicitRowsAware = nodes.any { it.gridRows != null }')
    expect(android).toContain('CraftNative.layoutTreeV5(width.toFloat(), height.toFloat(), nodeData, treeMeta)')
    expect(androidDispatch).toContain('nativeLayoutTreeV5')
  })

  it('exposes the implemented native gradient style controls', () => {
    expect(componentTypes).toContain("gradientDirection?: 'to-t' | 'to-tr' | 'to-r' | 'to-br' | 'to-b' | 'to-bl' | 'to-l' | 'to-tl'")
    expect(componentTypes).toContain('gradientFrom?: string')
    expect(componentTypes).toContain('gradientVia?: string')
    expect(componentTypes).toContain('gradientTo?: string')
  })

  it('exposes the implemented utility-node prop contracts', () => {
    expect(componentTypes).toContain("barStyle?: 'default' | 'light-content' | 'dark-content'")
    expect(componentTypes).toContain('hidden?: boolean')
    const refreshProps = componentTypes.match(/export interface RefreshControlProps extends BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(refreshProps).toContain('refreshing?: boolean')
    expect(refreshProps).toContain('tintColor?: string')
    expect(refreshProps).not.toContain('title?:')
    expect(refreshProps).not.toContain('titleColor?:')
    expect(refreshProps).not.toContain('progressBackgroundColor?:')
    expect(refreshProps).not.toContain('progressViewOffset?:')
    expect(ios).toContain('let hidden = props["hidden"] as? Bool')
    expect(android).toContain('val offset = props.optDouble("progressViewOffset", Double.NaN)')
  })

  it('exposes the implemented native SVG prop contracts', () => {
    expect(componentTypes).toContain('export interface SvgProps extends SvgPaintProps')
    expect(componentTypes).toContain('viewBox?: [number, number, number, number] | string')
    expect(componentTypes).toContain("strokeLinecap?: 'butt' | 'round' | 'square'")
    expect(componentTypes).toContain('export interface SvgShapeProps extends SvgPaintProps')
    expect(componentTypes).toContain('export interface SvgTextProps extends SvgPaintProps')
    expect(componentTypes).toContain('fontWeight?: string | number')
    expect(componentTypes).toContain("textAnchor?: 'start' | 'middle' | 'end' | string")
    expect(ios).toContain('let box = props["viewBox"] as? [Any]')
    expect(ios).toContain('let n = box.compactMap(number)')
    expect(iosNativeUnitTests).toContain('func testSvgIgnoresBooleanNumericGeometry()')
    expect(android).toContain('drawing.optJSONObject("props")?.optJSONArray("viewBox")')
  })

  it('keeps grouped SVG text exercised by the native fixture and both hosts', () => {
    expect(navigationHome).toContain('<g stroke="#2563eb">')
    expect(navigationHome).toContain('<text x="12" y="21"')
    expect(navigationHome).toContain('<g font-weight="500">')
    expect(ios).toContain('case "G":')
    expect(ios).toContain('case "SvgText":')
    expect(android).toContain('"G" -> drawNodes')
    expect(android).toContain('"SvgText" -> drawText')
    expect(iosNativeUnitTests).toContain('func testSvgGroupsAndTextDrawIntoTheNativeView()')
    expect(androidNavigationTest).toContain('val svgBitmap = Bitmap.createBitmap(svg.width, svg.height, Bitmap.Config.ARGB_8888)')
    expect(androidNavigationTest).toContain('SVG text did not draw its authored dark fill')
  })

  it('types ordinary native text weights the hosts accept', () => {
    expect(componentTypes).toContain("fontWeight?: number | 'normal' | 'bold'")
    expect(guide).toContain('`fontWeight` accepts `normal`, `bold`, and numeric `100`–`900` values')
    expect(ios).toContain('switch craftNativeFontWeight(style["fontWeight"])')
    expect(android).toContain('val fontWeight = craftNativeFontWeight(style.opt("fontWeight"))')
  })

  it('types the native button styles both hosts already apply', () => {
    expect(componentTypes).toContain('export interface ButtonProps extends BaseProps')
    expect(componentTypes).toContain('style?: StyleValue<TextStyle>')
    expect(navigationHome).toContain('testID="toggle-button-padding"')
  })

  it('types styles for native controls mounted by both hosts', () => {
    for (const name of ['IconProps', 'VideoProps', 'MapProps', 'SwitchProps', 'CheckboxProps', 'SliderProps', 'PickerProps', 'DatePickerProps', 'ActivityIndicatorProps', 'ModalProps']) {
      expect(componentTypes).toContain(`export interface ${name} extends`)
    }
    expect(componentTypes).toContain('style?: StyleValue<TextStyle>')
    expect(componentTypes).toContain('style?: StyleValue<ViewStyle>')
    expect(componentTypes).toContain('style?: StyleValue<ImageStyle>')
    expect(navigationHome).toContain('<Icon testID="native-icon"')
    expect(navigationHome).toContain('<Video testID="native-video"')
    expect(navigationHome).toContain('testID="native-modal"')
    expect(navigationHome).toContain('testID="native-popup" visible={popupVisible} nonModal dismissOnOutsideTap')
    expect(navigationHome).toContain('testID="toggle-nested-popup"')
    expect(navigationHome).toContain('testID="nested-popup" visible={nestedPopupVisible} nonModal dismissOnOutsideTap')
    expect(iosNavigationTest).toContain('testNonModalPopupDismissesOnOutsideTap')
    expect(iosNavigationTest).toContain('testNestedNonModalPopupDismissesAboveModal')
    expect(navigationDetails).toContain('testID="toggle-details-modal"')
    expect(navigationDetails).toContain('testID="details-modal" visible={detailsModalVisible}')
    expect(iosNavigationTest).toContain('testNavigationBackDismissesDetailsModalBeforePoppingRoute')
    expect(androidNavigationTest).toContain('systemBackDismissesPushedDetailsModalBeforeRoutePop')
    expect(androidReadme).toContain('System Back dismisses')
    expect(androidNavigationTest).toContain('dismissed non-modal popup should be removed')
    expect(androidNavigationTest).toContain('dismissed nested popup should be removed')
    expect(navigationHome).toContain('<ActivityIndicator testID="scaled-indicator"')
  })

  it('keeps the solid switch opt-in and retains simulator regression coverage', () => {
    expect(componentTypes).toContain('ios_solid?: boolean')
    expect(ios).toContain('if props["ios_solid"] as? Bool == true')
    expect(ios).toContain('let toggle = CraftNativeSwitch()')
    expect(guide).toContain('Android ignores this iOS-only option')
    expect(iosNativeUnitTests).toContain('testOptInIsStrictAndStyleChangesPreserveControlledValue')
    expect(iosNativeUnitTests).toContain('testThumbIsOpaqueThroughoutDragAndCancellingRestoresStateInBothDirections')
    expect(iosNativeScreenUITests).toContain('testSolidSwitchTapsDragsAndControlledEchoAvoidUIKitTracking')
  })

  it('keeps Switch checked compatibility aligned with both hosts', () => {
    expect(componentTypes).toContain('checked?: boolean')
    expect(ios).toContain('if let value = props["value"] as? Bool ?? props["checked"] as? Bool')
    expect(android).toContain('else if (requestedChecked is Boolean)')
    expect(guide).toContain('`checked` is a compatibility alias')
    expect(guide).toContain('`value` is null, and `value` takes precedence')
    expect(navigationHome).toContain('<Switch testID="switch-value-precedence" :value="false" :checked="true" @value-change="togglePrecedenceSwitch($event)" />')
    expect(navigationHome).toContain('testID="switch-precedence-status"')
    expect(navigationHome).toContain('<Switch testID="uncontrolled-switch" />')
    expect(androidNavigationTest).toContain('non-null switch value should take precedence over checked')
    expect(androidNavigationTest).toContain('uncontrolled switch should keep its native toggle')
    expect(iosNavigationTest).toContain('app.switches["switch-value-precedence"].value as? String, "0"')
  })

  it('keeps Checkbox checked precedence aligned with both hosts', () => {
    expect(componentTypes).toContain('checked?: boolean')
    expect(ios).toContain('props["checked"] as? Bool) ?? (props["value"] as? Bool) ?? false')
    expect(android).toContain('checkboxChecked is Boolean -> checkboxChecked')
    expect(navigationHome).toContain('<Checkbox testID="checkbox-checked-precedence" :checked="false" :value="true" @value-change="choosePrecedenceCheckbox($event)" />')
    expect(navigationHome).toContain('testID="checkbox-precedence-status"')
    expect(androidNavigationTest).toContain('checked should take precedence over value')
    expect(iosNavigationTest).toContain('let uncheckedCheckbox = app.buttons["checkbox-checked-precedence"]')
    expect(iosNavigationTest).toContain('XCTAssertFalse(uncheckedCheckbox.isSelected)')
    expect(iosNavigationTest).toContain('uncheckedCheckbox.value as? String, "unchecked"')
    expect(guide).toContain('controlled values are present,')
    expect(guide).toContain('`checked` takes precedence. It delivers')
  })

  it('keeps Picker value compatibility aligned with both hosts', () => {
    expect(componentTypes).toContain('value?: string | number')
    expect(ios).toContain('craftNativePickerValue(props["selectedValue"]) ?? craftNativePickerValue(props["value"])')
    expect(android).toContain('craftNativePickerValue(props.opt("selectedValue"))')
    expect(android).toContain('craftNativePickerValue(props.opt("value"))')
    expect(guide).toContain('accepts an `items` array or child options plus `value`/`selectedValue`')
    expect(navigationHome).toContain(':selectedValue="itemsPickerValue" :value="\'two\'"')
    expect(androidNavigationTest).toContain('selectedValue should take precedence over value')
    expect(iosNavigationTest).toContain('let itemsPicker = app.buttons["native-items-picker"]')
    expect(iosNavigationTest).toContain('XCTAssertLessThan(compactPicker.frame.height, 80)')
    expect(iosNavigationTest).toContain('itemsPicker.value as? String, "One item"')
  })

  it('keeps composed native styles recursively flattenable', () => {
    expect(componentTypes).toContain('export type StyleValue<T> =')
    expect(componentTypes).toContain('in any component\'s `style` prop')
    expect(componentTypes).toContain('style?: StyleValue<ViewStyle>')
    expect(componentTypes).toContain('const merge = (value: unknown): void =>')
    expect(componentTypes).toContain('value.forEach(merge)')
    expect(componentTypes).toContain('if (!value) return')
    expect(guide).toContain("flexWrap: 'wrap' | 'wrap-reverse'")
    expect(guide).toContain('Every native component\'s `style` accepts a nested')
  })

  it('exposes the semantic accessibility roles handled by both hosts', () => {
    expect(componentTypes).toContain("| 'adjustable'")
    expect(componentTypes).toContain("| 'checkbox'")
    expect(componentTypes).toContain("| 'progressbar'")
    expect(componentTypes).toContain("| 'tab'")
    expect(componentTypes).toContain("| 'tablist'")
    expect(componentTypes).toContain("| 'radiogroup'")
    expect(componentTypes).toContain("| 'menubar'")
    expect(componentTypes).toContain("| 'toolbar'")
    expect(componentTypes).toContain("| 'scrollbar'")
    expect(ios).toContain('["tablist", "radiogroup", "list", "menu", "menubar", "toolbar"]')
    expect(android).toContain('"scrollbar" -> ScrollView::class.java.name')
    expect(ios).toContain('["FlatList", "SectionList"].contains(type) ? "list"')
    expect(android).toContain('type in setOf("FlatList", "SectionList") -> "list"')
    expect(iosNativeUnitTests).toContain('testListsExposeSharedListAccessibilityRoleWithoutOverridingAuthoredRoles')
  })

  it('types ScrollView refresh controls instead of falling back to any', () => {
    expect(componentTypes).toContain('refreshControl?: RefreshControlProps')
    expect(ios).toContain('let propRefresh = props["refreshControl"] as? [String: Any] ?? [:]')
    expect(android).toContain('val propRefresh = props.optJSONObject("refreshControl")')
    expect(android).toContain('setRefreshHandler(refreshHandler, craftNativeBoolean(refreshProps.opt("refreshing"), craftNativeBoolean(props.opt("refreshing"))))')
  })

  it('types the implemented native scroll targeting controls', () => {
    expect(componentTypes).toContain('stickyHeaderIndices?: number[]')
    expect(componentTypes).toContain('scrollTarget?: string | { id: string; animated?: boolean; key?: string } | null')
    const scrollViewProps = componentTypes.match(/export interface ScrollViewProps extends ScrollViewBaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    const flatListProps = componentTypes.match(/export interface FlatListProps<T> extends ScrollViewBaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(scrollViewProps).not.toContain('inverted?: boolean')
    expect(scrollViewProps).toContain('stickyHeaderIndices?: number[]')
    expect(flatListProps).toContain('inverted?: boolean')
    expect(flatListProps).not.toContain('stickyHeaderIndices?: number[]')
    expect(ios).toContain('scroll.setStickyHeaderIndices(props["stickyHeaderIndices"])')
    expect(ios).toContain('scroll.setScrollTarget(props["scrollTarget"])')
    expect(android).toContain('setStickyHeaderIndices(props.optJSONArray("stickyHeaderIndices"))')
    expect(android).toContain('setScrollTarget(props.opt("scrollTarget"))')
    expect(android).toContain('private fun updateStickyHeaders()')
    expect(android).toContain('private fun scrollToPendingTarget(attempt: Int)')
    expect(android).toContain('inverted = craftNativeBoolean(props.opt("inverted"))')
  })

  it('keeps SectionList on the maintained child-based fallback', () => {
    expect(componentTypes).toContain('@deprecated Grouped SectionList data is deferred')
    const sectionListProps = componentTypes.match(/export interface SectionListProps<T> extends ScrollViewProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(sectionListProps).not.toContain('sections?:')
    expect(sectionListProps).not.toContain('renderItem?:')
    expect(sectionListProps).not.toContain('keyExtractor?:')
    expect(componentTypes).not.toContain('renderSectionHeader?:')
    expect(guide).toContain('`SectionList` currently follows the same native scroll host')
  })

  it('keeps FlatList chrome and virtualization on the native child protocol', () => {
    expect(componentTypes).toContain("listRole?: 'header' | 'item' | 'separator' | 'empty' | 'footer'")
    const flatListProps = componentTypes.match(/export interface FlatListProps<T> extends ScrollViewBaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(flatListProps).toContain('numColumns?: number')
    expect(flatListProps).not.toContain('data: T[]')
    expect(flatListProps).not.toContain('renderItem:')
    expect(flatListProps).not.toContain('keyExtractor?:')
    expect(flatListProps).not.toContain('ItemSeparatorComponent?:')
    expect(flatListProps).not.toContain('ListHeaderComponent?:')
    expect(flatListProps).not.toContain('ListFooterComponent?:')
    expect(flatListProps).not.toContain('ListEmptyComponent?:')
    expect(flatListProps).not.toContain('initialNumToRender?:')
    expect(flatListProps).not.toContain('maxToRenderPerBatch?:')
    expect(flatListProps).not.toContain('windowSize?:')
    expect(flatListProps).not.toContain('getItemLayout?:')
    expect(guide).toContain('listRole="header"')
    expect(guide).toContain('keyed child rows')
    expect(guide).toContain('`data`/`renderItem` callback pair')
    expect(guide).not.toContain('keyExtractor={item.id}')
    expect(iosReadme).toContain('keyed `:for` child rows')
    expect(iosReadme).toContain('does not serialize `data`/`renderItem` callbacks')
    expect(androidReadme).toContain('keyed `:for` child-row')
    expect(androidReadme).toContain('does not serialize `data`/`renderItem`')
  })

  it('verifies Android inverted FlatList order through mounted identities', () => {
    expect(androidFlatList).toContain('val visibleItemIdentities: List<String>')
    expect(androidFlatList).toContain('val child = getChildAt(index)')
    expect(androidFlatListTest).toContain('assertEquals("row-7", invertedIdentities.first())')
    expect(androidFlatListTest).toContain('mounted identities must stay in adapter order')
    expect(iosNativeUnitTests).toContain('testFlatListRetainsAHorizontalViewportAcrossInvertedMoves')
  })

  it('keeps Android non-scrolling list measurements observable after async layout', () => {
    expect(androidFlatList).toContain('private var lastReportedContentHeight = Int.MIN_VALUE')
    expect(androidFlatList).toContain('if (!scrollEnabled && !horizontal) reportContentSizeChanged()')
    expect(androidFlatList).toContain('post { onContentSizeChanged?.invoke() }')
    expect(androidFlatListTest).toContain('nonScrollingListMeasuresItsFullContentHeight')
  })

  it('lets a DatePicker write its dates in a locale it is given, on both hosts', () => {
    // Nothing could tell the picker the app's language: a German account
    // on an English phone read "Nov 16, 2026" (#546).
    const datePickerProps = componentTypes.match(/export interface DatePickerProps extends BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(datePickerProps).toContain('locale?: string')
    expect(ios).toContain('(picker as? CraftNativeDatePickerView)?.localeTag = localeTag?.isEmpty == false ? localeTag : nil')
    expect(ios).toContain('let chosen = Locale(identifier: localeTag)')
    // The week's first day and the calendar go with the language.
    expect(ios).toContain('counted.locale = chosen')
    // Android's widget takes its language when it is made, and its header
    // from the default locale until it is told of a configuration.
    expect(android).toContain('private class CraftNativeLocalizedDatePicker(context: Context, private val locale: Locale?) : DatePicker(context) {')
    expect(android).toContain('super.onConfigurationChanged(locale?.let { Configuration(newConfig).apply { setLocale(it) } } ?: newConfig)')
    expect(android).toContain('if (pickerMode != requestedMode || pickerLocale != requestedLocale) {')
    expect(android).toContain('picker.dispatchConfigurationChanged(localized)')
    expect(android).toContain('return Locale.forLanguageTag(tag).takeIf { it.language.isNotEmpty() }')
    expect(iosNativeUnitTests).toContain('func testADatePickerWritesItsDatesInTheLocaleItIsGiven(')
    expect(androidNavigationTest).toContain('fun aDatePickerWritesItsDatesInTheLocaleItIsGiven()')
    expect(guide).toContain('`locale` is a BCP 47 tag such as `de-DE`')
  })

  it('keeps DatePicker presentation platform-neutral', () => {
    const datePickerProps = componentTypes.match(/export interface DatePickerProps extends BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(datePickerProps).toContain("mode?: 'date' | 'time' | 'datetime' | 'datetime-local' | 'countdown'")
    expect(ios).toContain('case "datetime", "dateAndTime", "datetime-local": return .dateAndTime')
    expect(android).toContain('"datetime", "dateAndTime", "datetime-local" -> PickerMode.DATE_TIME')
    expect(datePickerProps).not.toContain('display?:')
    expect(android).not.toContain('props.optString("display")')
    expect(guide).toContain('platform-default')
  })

  it('exposes the shared transition identity used by both hosts', () => {
    expect(componentTypes).toContain('transitionID?: string')
    expect(ios).toContain('if let transitionID = props["transitionID"] as? String')
    expect(android).toContain('control.transitionName = craftNativeOptionalString(props.opt("transitionID"))')
  })

  it('types the event aliases already accepted by native controls', () => {
    expect(componentTypes).toContain('onClick?: () => void')
    expect(componentTypes).toContain('onChange?: (text: string) => void')
    expect(componentTypes).toContain('onChange?: (value: boolean) => void')
    expect(componentTypes).toContain('onChange?: (value: number) => void')
    expect(ios).toContain('nonEmptyHandler(events["onPress"]) ?? nonEmptyHandler(events["onClick"])')
    expect(ios).toContain('nonEmptyHandler(events["onChange"]) ?? nonEmptyHandler(events["onChangeText"])')
    expect(android).toContain('craftNativeEventName(events, "onPress", "onClick")')
    expect(android).toContain('craftNativeEventName(events, "onValueChange", "onChange")')
  })

  it('keeps workout discard separate from saving in the iOS service', () => {
    expect(iosHealth).toContain('case "discardWorkout":')
    expect(iosHealth).toContain('func discardWorkout(completion rawCompletion: @escaping Completion)')
    expect(iosHealth).toContain('code: "WORKOUT_ENDING"')
    expect(iosHealth).toContain('guard self.liveWorkoutID == id else {')
    expect(iosHealth).toContain('self?.onMain { [weak self] in\n                    guard let self, self.liveWorkoutID == id else { return }')
    expect(iosHealth).toContain('guard let id = liveWorkoutID, builder === liveWorkoutBuilder else { return }')
    const discard = iosHealth.slice(iosHealth.indexOf('private func discardLiveWorkout('), iosHealth.indexOf('private func clearLiveWorkout()'))
    expect(discard).toContain('builder.discardWorkout()')
    expect(discard).not.toContain('finishWorkout')
  })

  it('types the Text press alias exercised by the native fixture', () => {
    const textProps = componentTypes.match(/export interface TextProps extends BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(textProps).toContain('onPress?: () => void')
    expect(textProps).toContain('onClick?: () => void')
    expect(navigationHome).toContain('@click="setStatus(\'link pressed\')"')
  })

  it('delivers HealthKit completions on the main queue for native screens', () => {
    expect(iosHealth).toContain('private func completeOnMain(_ completion: @escaping Completion) -> Completion')
    expect(iosHealth).toContain('DispatchQueue.main.async { completion(result) }')
    expect(iosHealth.match(/let completion = completeOnMain\(rawCompletion\)/g)?.length).toBe(19)
  })

  it('types the live HealthKit workout event emitted by the iOS host', () => {
    expect(craftTypes).toContain('export interface CraftHealthWorkoutEvent extends CustomEvent')
    expect(craftTypes).toContain('detail: CraftHealthLiveWorkoutEvent;')
    expect(craftTypes).toContain('craftHealthWorkout: CraftHealthWorkoutEvent;')
    expect(iosHealth).toContain('private final class CraftHealthWorkoutBuilderDelegate: NSObject, HKLiveWorkoutBuilderDelegate')
    expect(iosHealth).toContain('detail["heartRateBpm"] = value')
    expect(iosHealth).toContain('detail["activeEnergyCalories"] = value')
    expect(iosHealth).toContain('detail["distanceMeters"] = value')
    expect(iosHealth).toContain('onMain { [weak self] in\n            guard let self, self.liveWorkoutID == id else { return }\n            self.sendWorkout(detail)')
    expect(iosReadme).toContain('Live workout sessions (iOS 26+, requires enableHealthKit: true)')
    expect(iosReadme).toContain('const live = await health.startWorkout({ type: \'running\', location: \'outdoor\' })')
    expect(iosReadme).toContain('const saved = await health.endWorkout()')
    expect(iosReadme).toContain('existing post-hoc `saveWorkout` API remains separate')
  })

  it('lets every container both hosts draw take children in a mutation', () => {
    // An `:if` around an <svg> inserts its shapes after the first paint. iOS
    // took children only into View, SafeAreaView and ScrollView, refused
    // them as INVALID_PARENT, and every such screen was drawn again whole.
    const iosMutation = readFileSync(join(root, 'packages/ios/templates/CraftNativeMutation.swift'), 'utf8')
    const androidMutation = readFileSync(join(root, 'packages/android/templates/CraftNativeMutation.kt.template'), 'utf8')
    const listed = (source: string, pattern: RegExp) => [...(pattern.exec(source)?.[1] ?? '').matchAll(/"([A-Za-z]+)"/g)].map(match => match[1]).sort()
    const iosContainers = listed(iosMutation, /static let containerTypes: Set<String> = \[([\s\S]*?)\]/)
    const androidContainers = listed(androidMutation, /CONTAINER_TYPES = setOf\(([\s\S]*?)\)/)
    expect(iosContainers).toEqual(androidContainers)
    expect(iosContainers).toEqual(expect.arrayContaining(['View', 'SafeAreaView', 'ScrollView', 'Svg', 'G', 'Map', 'Pressable', 'Modal']))
    expect(iosMutation).toContain('Self.containerTypeKeys.contains(type.lowercased())')
    // A node the batch created is drawn by its nearest drawn ancestor, not by
    // reconciling the whole screen again.
    expect(iosMutation).toContain('func parentId(of id: String) -> String?')
    expect(iosMutation).toContain('case "reparentChild":')
    expect(iosMutation).toContain('throw CraftNativeMutationFailure("SAME_PARENT"')
    expect(iosMutation).toContain('case "replaceChildren":')
    expect(iosMutation).toContain('DUPLICATE_CHILD')
    expect(androidMutation).toContain('"replaceChildren" -> {')
    expect(androidMutation).toContain('DUPLICATE_CHILD')
    expect(ios).toContain('private var previousNodesByProtocolID: [String: RenderedNode] = [:]')
    expect(ios).toContain('indexPreviousNodes(previous)')
    expect(ios).toContain('protocolId.flatMap { id in')
    expect(ios).toContain('adoptedPreviousProtocolIDs.insert(protocolId)')
    expect(iosActions).toContain('"viewReparent"')
    expect(android).toContain('put("viewReparent")')
    expect(ios).toContain('guard let target = drawnTarget(id) else { return false }')
    expect(iosNativeUnitTests).toContain('func testADrawingRevealedAfterTheFirstPaintTakesItsShapesInPlace()')
    expect(iosNativeUnitTests).toContain('func testEveryContainerTheRendererDrawsTakesChildrenAndALeafDoesNot()')
    expect(iosNativeUnitTests).toContain('func testMapOverlayMutationStaysAddressableToItsMap()')
    expect(iosNativeUnitTests).toContain('func testReparentChildMovesAcrossParentsAtomically()')
    expect(iosNativeUnitTests).toContain('func testReplaceChildrenReconcilesKeyedRowsAtomically()')
    expect(iosNativeUnitTests).toContain('func testReparentedInputKeepsNativeIdentityAndSelection()')
    expect(androidMutationTest).toContain('fun keepsMapOverlayParentsAddressableForTargetedUpdates()')
    expect(androidMutationTest).toContain('fun reparentsChildAcrossParentsAtomically()')
    expect(androidMutationTest).toContain('fun replacesKeyedListChildrenAtomically()')
    expect(iosMutation).toContain('"Fragment", "Svg", "G", "Map"')
    expect(androidMutation).toContain('"Fragment", "Svg", "G", "Map"')
    expect(iosMutation).toContain('"Path", "Line", "Rect", "Circle", "Ellipse", "Polyline", "Polygon",')
    expect(androidMutation).toContain('"Path", "Line", "Rect", "Circle", "Ellipse", "Polyline", "Polygon",')
    expect(androidMutation).toContain('"reparentChild" -> {')
    expect(android).toContain('val previous = protocolId?.let { previousControls["id:$it"] } ?: keyedPrevious')
    expect(android).toContain('next["id:$it"] = control')
    expect(android).toContain('!screen.mutations.containsNode(previousId)')
    expect(androidRetainedIdentity).toContain('Reparenting lost the protocol alias')
  })

  it('exports the flat flex ABI for mobile hosts', () => {
    expect(nativeLayout).toContain('pub const FlexItem = extern struct')
    expect(nativeLayout).toContain('pub const JustifyContent = enum')
    expect(nativeLayout).toContain('pub const AlignItems = enum')
    expect(nativeLayout).toContain('pub const AlignContent = enum')
    expect(nativeLayout).toContain('justify_content: JustifyContent')
    expect(nativeLayout).toContain('align_items: AlignItems')
    expect(nativeLayout).toContain('align_self: ?AlignItems')
    expect(nativeLayout).toContain('flex_wrap: bool')
    expect(nativeLayout).toContain('align_content: AlignContent')
    expect(nativeLayout).toContain('const vertical_offset = switch (alignment)')
    expect(nativeLayout).toContain('test "aligns wrapped children using align self"')
    expect(nativeLayout).toContain('test "sanitizes non-finite tree dimensions"')
    expect(nativeLayout).toContain('finiteNonNegative(node.style.width orelse available.width)')
    expect(nativeLayout).toContain('.space_evenly =>')
    expect(nativeLayout).toContain('pub const FlexLineItem = extern struct')
    expect(nativeLayout).toContain('pub export fn craft_native_flex_row(')
    expect(nativeLayout).toContain('pub export fn craft_native_flex_line_breaks(')
    expect(nativeLayout).toContain('pub export fn craft_native_flex_line_distribution(')
    expect(nativeLayout).toContain('pub const GridItem = extern struct')
    expect(nativeLayout).toContain('pub const Frame = extern struct')
    expect(nativeLayout).toContain('pub export fn craft_native_grid(')
    expect(nativeLayout).toContain('pub export fn craft_native_grid_aligned(')
    expect(nativeLayout).toContain('pub export fn craft_native_grid_auto_rows(')
    expect(nativeLayout).toContain('pub export fn craft_native_grid_auto_rows_aligned(')
    expect(nativeLayout).toContain('pub export fn craft_native_cross_axis_position(')
    expect(nativeLayout).toContain('margin_start: f32')
    expect(nativeLayout).toContain('shrink_total')
    expect(nativeLayout).toContain('clampBounds')
    expect(ios).toContain('import Darwin')
    expect(ios).toContain('craft_native_flex_row')
    expect(ios).toContain('CraftNativeFlexBridge.widths')
    expect(ios).toContain('CraftNativeFlexLineBridge.lines')
    expect(ios).toContain('CraftNativeFlexLineDistributionBridge.distribute')
    expect(ios).toContain('craft_native_grid')
    expect(ios).toContain('craft_native_grid_auto_rows')
    expect(ios).toContain('CraftNativeGridBridge.frames')
    expect(ios).toContain('CraftNativeCrossAxisBridge.position')
    expect(androidNative).toContain('crossAxisPosition(')
    expect(androidNative).toContain('flexLines(')
    expect(androidNative).toContain('flexLineDistribution(')
    expect(android).toContain('CraftNative.crossAxisPosition(')
    expect(android).toContain('CraftNative.flexLines(')
    expect(android).toContain('CraftNative.flexLineDistribution(')
    expect(androidDispatch).toContain('nativeCrossAxisPosition')
    expect(androidDispatch).toContain('nativeFlexLineBreaks')
    expect(androidDispatch).toContain('nativeFlexLineDistribution')
    expect(androidDispatch).toContain('nativeGridAutoRows')
    expect(androidDispatch).toContain('signature = "(FFIFFF[F[F[F[F[F[F[F[F[F[F)[F"')
    expect(ios).toContain('UnsafeMutableRawPointer')
    expect(android).toContain('CraftNative.flexRow(')
    expect(android).toContain('sharedPrimary?.get(index)')
    expect(android).toContain('sharedPrimary?.takeIf { it.size == line.entries.size * 2 }')
    expect(androidDispatch).toContain('@memcpy(flattened[count..], positions)')
    expect(ios).toContain('sharedLine?[offset].position')
    expect(ios).toContain('let useSharedPositions = !reverse && sharedLine != nil')
    expect(android).toContain('Shared positions cover every non-reverse justification')
    expect(androidNative).toContain('?.takeIf { it.size >= basis.size && it.all { value -> value.isFinite() } }')
    expect(androidNative).toContain('?.takeIf { it.size >= intrinsicWidth.size * 4 && it.all { value -> value.isFinite() } }')
    expect(androidNative).toContain('nativeGridAutoRows(')
    expect(android).toContain('Float.NaN')
    expect(android).toContain('CraftNative.grid(')
    expect(android).toContain('sharedFrames[offset + 3]')
  })

  it('keeps the host-neutral tree layout spike public and platform-free', () => {
    expect(zigMain).toContain('pub const native_layout = @import("native_layout.zig")')
    expect(nativeLayout).toContain('pub const Style = struct')
    expect(nativeLayout).toContain('intrinsic_width: ?f32 = null')
    expect(nativeLayout).toContain('intrinsic_height: ?f32 = null')
    expect(nativeLayout).toContain('baseline: ?f32 = null')
    expect(nativeLayout).toContain('baselineForChildren(')
    expect(nativeLayout).toContain('pub const Node = struct')
    expect(nativeLayout).toContain('pub fn layout(root: Node, viewport: Size, frames: []Frame)')
    expect(nativeLayout).toContain('pub const LayoutNodeInput = extern struct')
    expect(nativeLayout).toContain('pub export fn craft_native_layout_tree(')
    expect(nativeLayout).toContain('pub const LayoutStyleInputV2 = extern struct')
    expect(nativeLayout).toContain('reverse: u32')
    expect(nativeLayout).toContain('pub export fn craft_native_layout_tree_v2(')
    expect(nativeLayout).toContain('pub export fn craft_native_layout_tree_v3(')
    expect(nativeLayout).toContain('test "v2 tree layout mirrors reverse main-axis children"')
    expect(nativeLayout).toContain('test "v3 tree layout mirrors wrapped cross-axis lines"')
    expect(nativeLayout).toContain('layoutTreeEntry(LayoutNodeInput, validateLayoutTree, layoutStyle,')
    expect(nativeLayout).toContain('if (!validateFn(input, 0, visited)) return -1')
    expect(nativeLayout).toContain('test "recurses across row and column axes without host concepts"')
    expect(nativeLayout).toContain('test "uses host-measured intrinsic dimensions in flex, wrap, and grid trees"')
    expect(nativeLayout).toContain('test "aligns baseline children from host measurements"')
    expect(nativeLayout).toContain('Text and other intrinsic measurements are intentionally absent')
    expect(nativeLayout).not.toContain('@import("UIKit")')
    expect(nativeLayout).not.toContain('@import("Android")')
    expect(guide).toContain('The same module exposes the #334 tree-layout ABI')
    expect(guide).toContain('craft_native_layout_tree')
    expect(guide).toContain('craft_native_layout_tree_v2')
    expect(guide).toContain('craft_native_layout_tree_v3')
    expect(guide).toContain('wrap-reverse\nflows use v3')
    expect(guide).toContain('measurement remain callbacks at the boundary')
    expect(guide).toContain('Baseline alignment follows the same\nboundary')
  })

  it('keeps device navigation tests independent of global field order and viewport position', () => {
    expect(iosNavigationTest).toContain('private func reveal(\n        _ element: XCUIElement,\n        in scroll: XCUIElement,')
    // A nested scroll view is brought into its root first: XCUITest moves the
    // root by itself whenever a tap needs it, and only for taps.
    expect(iosNavigationTest).toContain('within root: XCUIElement? = nil')
    expect(iosNavigationTest).toContain('reveal(sectionList, in: rootScroll)')
    expect(iosNavigationTest).toContain('app.textFields["navigation-input-b"]')
    expect(iosNavigationTest).not.toContain('app.textFields.element(boundBy: 1)')
    expect(iosNavigationTest).toContain('["native-svg"]')
    expect(iosNavigationTest).toContain('XCTAssertEqual(svg.label, "Native vector"')
    expect(iosNavigationTest).toContain('svg.waitForExistence(timeout: 5)')
    expect(iosNavigationTest).toContain('let link = app.staticTexts["native-link"]')
    expect(androidNavigationTest).toContain('assertEquals("CraftNativeSvgView", svg.javaClass.simpleName)')
  })

  it('infers link semantics for href-bearing native pressables on both hosts', () => {
    expect(android).toContain('val linkedControl = type in setOf("Link", "TouchableOpacity", "TouchableHighlight", "Pressable") && hasLinkTarget')
    expect(iosNavigationUnitTests).toContain('XCTAssertTrue(link.accessibilityTraits.contains(.link)')
    expect(androidNavigationTest).toContain('getCharSequence("AccessibilityNodeInfo.roleDescription")')
    expect(navigationHome).toContain('<Pressable testID="native-linked-pressable" href="/linked-details" style=')
  })

  it('refreshes native map utility chrome when iOS traits change', () => {
    expect(ios).toContain('func refreshThemeDefaults()')
    expect(ios).toContain('tileAttribution.textColor = .secondaryLabel')
    expect(ios).toContain('UIColor.secondarySystemBackground.withAlphaComponent(0.85)')
    expect(ios).toContain('Self.markerImages.removeAllObjects()')
    expect(ios).toContain('for (id, annotation) in annotationsByID')
    expect(ios).toContain('configureMarkerView(view, id: id)')
    expect(ios).toContain('(node.view as? CraftNativeMapView)?.refreshThemeDefaults()')
    expect(iosNativeUnitTests).toContain('func testMapAttributionFollowsLightAndDarkTraits()')
    expect(iosNativeUnitTests).toContain('retained map markers must remain configured after a changed color trait')
  })

  it('waits for asynchronous capability text before asserting it', () => {
    expect(androidCapabilityTest).toContain('awaitText(activity, "capabilities-platform", "Platform: android")')
    expect(androidCapabilityTest).not.toContain('assertEquals("Platform: android", (await(activity, "capabilities-platform") as TextView).text.toString())')
  })

  it('keeps the same host-neutral controls on iOS and Android', () => {
    for (const [name, iosMarker, androidMarker] of COMPONENTS) {
      expect(ios, `${name} missing from iOS renderer`).toContain(iosMarker)
      expect(android, `${name} missing from Android renderer`).toContain(androidMarker)
    }
  })

  it('canonicalizes date picker aliases identically on both hosts', () => {
    const aliases = 'case "datepicker", "date-picker", "date": return "DatePicker"'
    expect(ios).toContain(aliases)
    expect(android).toContain('"datepicker", "date-picker", "date" -> "DatePicker"')
  })

  it('canonicalizes container and SVG aliases identically on both hosts', () => {
    expect(ios.match(/case "keyboardavoidingview": return "KeyboardAvoidingView"/g)?.length).toBe(1)
    expect(android.match(/"keyboardavoidingview" -> "KeyboardAvoidingView"/g)?.length).toBe(1)
    expect(ios).toContain('case "g": return "G"')
    expect(android).toContain('"g" -> "G"')
    expect(ios).toContain('case "svgtext", "svg-text": return "SvgText"')
    expect(android).toContain('"svgtext", "svg-text" -> "SvgText"')
  })

  it('keeps utility native nodes out of layout and binds their host traits', () => {
    expect(ios).toContain('case "StatusBar", "RefreshControl":')
    expect(ios).toContain('statusBarStyleOverride')
    expect(ios).toContain('let refreshNode = children.compactMap')
    expect(ios).toContain('return canonicalType(child["type"] as? String ?? "") != "RefreshControl"')
    expect(android).toContain('"statusbar" -> "StatusBar"')
    expect(android).toContain('"refreshcontrol" -> "RefreshControl"')
    expect(android).toContain('val style = craftNativeOptionalString(props.opt("barStyle"))')
    expect(android).toContain('val hidden = if (props.has("hidden") && !props.isNull("hidden")) craftNativeBoolean(props.opt("hidden")) else null')
    expect(android).toContain('val tint = craftNativeOptionalString(props.opt("tintColor"))')
    expect(android).toContain('val background = craftNativeOptionalString(props.opt("progressBackgroundColor"))')
    expect(android).toContain('val contentChildren = JSONArray()')
    expect(android).toContain('canonicalType(child.optString("type")) != "RefreshControl"')
    expect(guide).toContain('| `StatusBar` | screen status-bar style/visibility | screen status-bar style/visibility |')
    expect(guide).toContain('`RefreshControl` is a native utility node rather than a visible child')
  })

  it('keeps SVG drawing primitives available on both native hosts', () => {
    for (const [name, iosMarker, androidMarker] of [
      ['Svg', 'case "Svg":', '"Svg" ->'],
      ['G', 'case "G":', '"G" ->'],
      ['SvgText', 'case "SvgText":', '"SvgText" ->'],
    ] as const) {
      expect(ios, `${name} missing from iOS renderer`).toContain(iosMarker)
      expect(android, `${name} missing from Android renderer`).toContain(androidMarker)
    }
    expect(navigationHome).toContain('<g stroke="#2563eb">')
    expect(navigationHome).toContain('<text x="12" y="21"')
    const idleVideo = navigationHome.match(/<Video\b[^>]*\btestID="native-video"[^>]*>/)?.[0]
    expect(idleVideo).toBeDefined()
    expect(idleVideo!).not.toMatch(/\b(?:src|source)\s*=/)
    expect(iosNavigationTest).toContain('SVG accessibility metadata did not survive native mounting')
    expect(androidNavigationTest).toContain('SVG accessibility metadata did not survive native mounting')
    expect(iosNavigationTest).toContain('Video fixture did not mount as a native view')
    expect(androidNavigationTest).toContain('CraftNativeVideoView')
    expect(navigationHome).toContain('<Icon testID="native-icon" symbol="sun.max"')
    expect(iosNavigationTest).toContain('let icon = app.images["native-icon"]')
    expect(androidNavigationTest).toContain('CraftNativeIconView')
  })

  it('keeps the native trail map contract host-neutral', () => {
    expect(componentTypes).toContain('initialRegion?: MapRegion')
    expect(componentTypes).toContain('polylines?: MapPolylineOverlay[]')
    expect(componentTypes).toContain('markers?: MapMarkerOverlay[]')
    expect(componentTypes).toContain('export interface MapPolylineOverlay')
    expect(componentTypes).toContain('export interface MapMarkerOverlay')
    expect(componentTypes).toContain('export interface MapPolygonProps extends BaseProps')
    expect(componentTypes).toContain("mapType?: 'standard' | 'satellite' | 'hybrid'")
    expect(componentTypes).toContain('pitchEnabled?: boolean')
    expect(componentTypes).toContain('pinColor?: string')
    expect(componentTypes).toContain('`label` and `secondaryLabel` follow the current system appearance')
    expect(componentTypes).not.toContain("mapType?: 'standard' | 'satellite' | 'hybrid' | 'terrain'")
    expect(componentTypes).toContain("resizeMode?: 'cover' | 'contain' | 'stretch' | 'center'")
    const imageProps = componentTypes.match(/export interface ImageProps extends BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(imageProps).toContain("resizeMode?: 'cover' | 'contain' | 'stretch' | 'center'")
    expect(imageProps).not.toContain("'repeat'")
    expect(componentTypes).toContain('export type ImageSource =')
    expect(componentTypes).toContain('export type ImageSource =\n  | string')
    expect(componentTypes).toContain('onError?: (event: ImageErrorEvent) => void')
    expect(componentTypes).toContain('nativeEvent: {\n    error: {\n      message: string')
    expect(componentTypes).not.toContain('{ uri: string; width?: number; height?: number;')
    expect(componentTypes).not.toContain('| number // For bundled images')
    expect(imageProps).not.toContain('blurRadius?: number')
    expect(imageProps).not.toContain('fadeDuration?: number')
    expect(ios).toContain('import MapKit')
    expect(ios).toContain('private final class CraftNativeMapView: MKMapView, MKMapViewDelegate')
    expect(ios).toContain('let points = Self.coordinates(childProps["geometry"])')
    expect(ios).toContain('self.send(type: "EVENT", payload: [')
    expect(ios).toContain('"nativeEvent": ["id": markerID]')
    expect(ios).toContain('let mapMarkerHandler = nonEmptyHandler(events["onMarkerPress"])')
    expect(ios).toContain('map.markerHandlers[markerID] ?? mapMarkerHandler')
    expect(ios).toContain('fitToOverlays()')
    expect(ios).toContain('overlayWidths[ObjectIdentifier(overlay)] = value.width')
    expect(ios).toContain('private var polygonsByID: [String: MKPolygon] = [:]')
    expect(ios).toContain('MKPolygonRenderer(polygon: polygon)')
    expect(ios).toContain('type == "mappolygon" || type == "polygon"')
    expect(ios).toContain('renderer.lineWidth = overlayWidths[ObjectIdentifier(overlay)] ?? 3')
    expect(ios).toContain('return UIColor(css: value) ?? UIColor(hex: value) ?? .systemBlue')
    expect(ios).toContain('let staleOverlays = overlaysByID.keys.filter { nextPolylines[$0] == nil }')
    expect(ios).toContain('Self.coordinatesEqual(coordinates, value.coordinates)')
    expect(ios).toContain('overlayCoordinatesByID[id] = value.coordinates')
    expect(ios).toContain('guard authoredWidth.isFinite, width.isFinite, width > 0 else { continue }')
    expect(ios).toContain('(-90...90).contains(latitude), (-180...180).contains(longitude)')
    expect(ios).toContain('latitudeDelta > 0, latitudeDelta <= 180, longitudeDelta > 0, longitudeDelta <= 360')
    expect(ios).toContain('latitude - latitudeDelta / 2 >= -90, latitude + latitudeDelta / 2 <= 90')
    expect(ios).toContain('private static func numeric(_ value: Any?) -> Double?')
    expect(ios).toContain('let authoredWidth = Self.numeric(childProps["strokeWidth"]) ?? 3')
    expect(ios).toContain('if let polylines = props["polylines"] as? [[String: Any]]')
    expect(ios).toContain('if let markers = props["markers"] as? [[String: Any]]')
    expect(iosNativeUnitTests).toContain('func testMapIgnoresBooleanNumericCoordinates()')
    expect(android).toContain('val latitude = finiteNumber(geometry.opt(index))')
    expect(ios).toContain('showsUserLocation = props["showsUserLocation"] as? Bool == true && Self.locationPermissionGranted()')
    expect(ios).toContain('private static func locationPermissionGranted() -> Bool')
    expect(android).toContain('private class CraftNativeMapView(context: Context) : FrameLayout(context), OnMapReadyCallback')
    expect(android).toContain('onMarkerTap?.invoke(id)\n            // The native contract dispatches the marker event itself.')
    expect(android).toContain('nextMarkers[id] = point to (props.opt("title") as? String)')
    expect(android).toContain('            true\n        }')
    expect(android).toContain('val points = coordinates(props.optJSONArray("geometry"))')
    expect(android).toContain('val nextMarkers = mutableMapOf<String, Pair<LatLng, String?>>()')
    expect(android).toContain('pendingProps.optJSONArray("markers")')
    expect(android).toContain('pendingProps.optJSONArray("polylines")')
    expect(android).toContain('nativeEvent", JSONObject().put("id", markerId)')
    expect(android).toContain('val mapMarkerHandler = craftNativeOptionalString(events.opt("onMarkerPress"))')
    expect(android).toContain('(markerHandler(markerId) ?: mapMarkerHandler)?.let')
    expect(android).toContain('mutableMapOf<String, Triple<List<LatLng>, Int, Float>>()')
    expect(android).toContain('private fun color(value: String): Int {')
    expect(android).toContain('private data class PolygonValue')
    expect(android).toContain('PolygonOptions().addAll(value.points)')
    expect(android).toContain('PolylineOptions().addAll(value.first).color(value.second).width(value.third)')
    expect(android).toContain('polylines.keys.filter { nextPolylines[it] == null }.forEach')
    expect(android).toContain('polyline.points = value.first')
    expect(android).toContain('polyline.color = value.second')
    expect(android).toContain('polyline.width = value.third')
    expect(android).toContain('val rawWidth = props.opt("strokeWidth")')
    expect(android).toContain('null, JSONObject.NULL -> 3.0')
    expect(android).toContain('authoredWidth * resources.displayMetrics.density')
    expect(androidMapLibre).toContain('val logicalWidth = if (authoredWidth == null || authoredWidth == JSONObject.NULL) 3.0 else finiteNumber(authoredWidth) ?: continue')
    expect(androidMapLibre).toContain('logicalWidth * resources.displayMetrics.density')
    expect(androidMapLibre).toContain('FillLayer("craft-map-polygons"')
    expect(androidMapLibre).toContain('geometry.put("type", "Polygon")')
    expect(android).toContain('if (!authoredWidth.isFinite() || !width.isFinite() || width <= 0f) continue')
    expect(android).toContain('latitude >= -90.0 && latitude <= 90.0')
    expect(android).toContain('longitude >= -180.0 && longitude <= 180.0')
    expect(android).toContain('latitudeDelta <= 0.0 || latitudeDelta > 180.0')
    expect(android).toContain('longitudeDelta <= 0.0 || longitudeDelta > 360.0')
    expect(android).toContain('latitude - latitudeDelta / 2.0 < -90.0 || latitude + latitudeDelta / 2.0 > 90.0')
    expect(android).toContain('val latitude = finiteNumber(geometry.opt(index))')
    expect(android).toContain('val latitude = finiteNumber(center.opt("latitude"))')
    expect(android).toContain('private fun finiteNumber(value: Any?): Double?')
    expect(android).toContain('val showUserLocation = craftNativeBoolean(pendingProps.opt("showsUserLocation")) && hasLocationPermission()')
    expect(android).toContain('mapView.onStart()')
    expect(android).toContain('mapView.onStop()')
    expect(android).toContain('private var lifecycleStarted = false')
    expect(android).toContain('fun destroy()')
    expect(android).toContain('mapView.onDestroy()')
    expect(android).toContain('if (destroyed) return\n        googleMap = map')
    expect(android).toContain('fun lowMemory()')
    expect(android).toContain('override fun onLowMemory()')
    expect(android).toContain('mapViews().forEach { it.lowMemory() }')
    expect(android).toContain('released.filterIsInstance<CraftNativeMapView>().forEach { it.destroy() }')
    expect(androidBuild).toContain('{{NATIVE_MAP_DEPENDENCY}}')
    expect(androidBuilder).toContain('mapsApiKey?: string')
    expect(androidBuilder).toContain('.replace(/\\{\\{NATIVE_MAP_DEPENDENCY\\}\\}/g, hasNativeMaps')
    expect(androidBuilder).toContain('com.google.android.geo.API_KEY')
    expect(androidManifest).toContain('{{GOOGLE_MAPS_API_KEY}}')
    expect(guide).toContain('| `Map` | `CraftNativeMapView` (`MKMapView`) |')
    expect(guide).toContain('flat latitude,\nlongitude `geometry` array')
    expect(guide).toContain('`label` and `secondaryLabel` follow light/dark appearance changes')
    expect(guide).toContain('Coordinates must be finite and within latitude [-90, 90]')
    expect(iosReadme).toContain('Map coordinates are finite and range-checked at the native boundary')
    expect(androidReadme).toContain('Coordinates must be JSON numbers (numeric strings are not coerced)')
    expect(iosReadme).toContain('one-time `initialRegion`')
    expect(androidReadme).toContain('one-time `initialRegion`')
    expect(iosReadme).toContain('`strokeWidth` is expressed in logical points')
    expect(androidReadme).toContain('`strokeWidth` is expressed in logical')
    expect(iosReadme).toContain('`Map`')
    expect(androidReadme).toContain('`Map`')
    expect(androidMapTest).toContain('nativeMapStrokeWidthsStayInLogicalPointsAcrossDensities')
    expect(mobileE2EWorkflow).toContain('NativeMapTest#nativeMapStrokeWidthsStayInLogicalPointsAcrossDensities')
  })

  it('refreshes Android map utility chrome for night mode', () => {
    expect(android).toContain('fun refreshThemeDefaults()')
    expect(android).toContain('mapViews().forEach { it.refreshThemeDefaults() }')
    expect(androidMapLibre).toContain('fun refreshThemeDefaults()')
    expect(androidMapLibre).toContain('readyStyle?.let { updateOverlays(it) }')
    expect(androidMapLibre).toContain('"label" -> if (dark) Color.WHITE else Color.BLACK')
    expect(android).toContain('applyPending(refreshCamera = false)')
    expect(android).toContain('"label" -> if (dark) Color.WHITE else Color.BLACK')
    expect(androidMapTest).toContain('fun mapUtilityChromeRefreshesForNightMode()')
    expect(androidMapTest).toContain('fun dynamicMapOverlayColorsRefreshForNightMode()')
  })

  it('marshals Android MapLibre reconciliation onto the UI thread', () => {
    expect(androidMapLibre).toContain('if (Looper.myLooper() != Looper.getMainLooper())')
    expect(androidMapLibre).toContain('post { applyPending() }')
    expect(androidMapTest).toContain('nativeMapWorkerThreadConfigurationIsMarshalledToTheUiThread')
  })

  it('retries iOS map fitting after the native viewport is measured', () => {
    expect(ios).toContain('private var pendingFitKey: String?')
    expect(ios).toContain('override func layoutSubviews()')
    expect(ios).toContain('guard bounds.width > 0, bounds.height > 0 else { return false }')
    expect(iosNativeUnitTests).toContain('testMapFitRetriesAfterItsViewportIsMeasured')
    expect(android).toContain('override fun onSizeChanged(width: Int, height: Int, oldWidth: Int, oldHeight: Int)')
  })

  it('forwards native image source headers on both hosts', () => {
    expect(ios).toContain('var request = URLRequest(url: url)')
    expect(ios).toContain('request.setValue(value, forHTTPHeaderField: name)')
    expect(ios).toContain('self.imageSources[ObjectIdentifier(view)] == requestKey')
    expect(android).toContain('private fun imageHeaders(source: Any?): Map<String, String>')
    expect(android).toContain('setRequestProperty(name, value)')
    expect(android).toContain('imageSources[view] == requestKey')
  })

  it('keeps ImageBackground styling on the shared container style', () => {
    const backgroundProps = componentTypes.match(/export interface ImageBackgroundProps extends ImageProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(backgroundProps).not.toContain('imageStyle?:')
    expect(ios).toContain('configureStack(background.contentStack, style: style)')
    expect(android).toContain('configureContainer(content, style)')
  })

  it('keeps image URL policy aligned with the local development fallback', () => {
    expect(ios).toContain('if scheme == "https" { return true }')
    expect(ios).toContain('"localhost", "127.0.0.1", "::1"')
    expect(android).toContain('if (scheme == "https") return true')
    expect(android).toContain('host == "localhost" || host == "127.0.0.1" || host == "10.0.2.2"')
    expect(guide).toContain('public HTTP, file')
  })

  it('resolves absolute image paths against the configured native app URL', () => {
    expect(ios).toContain('private func imageURL(for uri: String) -> URL?')
    expect(ios).toContain('URL(string: uri, relativeTo: base)?.absoluteURL')
    expect(ios).toContain('if uri.hasPrefix("/") {')
    expect(android).toContain('private fun imageURI(uri: String): String')
    expect(android).toContain('URI(base).resolve(uri).toString()')
    expect(android).toContain('val requestUri = imageURI(uri)')
    expect(android).toContain('if (!uri.startsWith("/") && !uri.contains(\':\'))')
  })

  it('normalizes numeric picker values identically on both hosts', () => {
    expect(ios).toContain('private func craftNativePickerValue(_ value: Any?) -> String?')
    expect(ios).toContain('craftNativePickerValue(optionProps["value"])')
    expect(android).toContain('private fun craftNativePickerValue(value: Any?): String?')
    expect(android).toContain('craftNativePickerValue(optionProps?.opt("value"))')
    expect(android).toContain('craftNativePickerValue(props.opt("selectedValue"))')
    expect(android).toContain('is String -> value')
    expect(android).toContain('is Number -> value.toDouble().takeIf { it.isFinite() }?.let { value.toString() }')
    expect(android).not.toContain('else -> craftNativeOptionalString(value)')
  })

  it('supports typed picker items as well as child options on both hosts', () => {
    expect(componentTypes).toContain('items?: PickerOption[]')
    expect(ios).toContain('let rawItems = props["items"] as? [[String: Any]]')
    expect(ios).toContain('let options: [CraftNativePickerView.Option] = rawItems.map')
    expect(android).toContain('val itemOptions = props.optJSONArray("items")')
    expect(android).toContain('val options = if (itemOptions.isNotEmpty()) itemOptions else')
  })

  it('lets a long multiline input scroll inside itself and keeps its caret in view', () => {
    expect(ios).toContain('let overflows = isEditable && bounds.height > 0 && needed > bounds.height + 1')
    expect(ios).toContain('private func keepCaretVisible(in textView: UITextView)')
    expect(ios).toContain('func textViewDidChangeSelection(_ textView: UITextView)')
    expect(iosNativeUnitTests).toContain('func testAMultilineInputScrollsInsideItselfPastItsMaxHeight()')
    expect(iosNativeUnitTests).toContain('func testTheCaretStaysInViewAsAnInputGrows()')
    expect(ios).toContain('if rect.height > visible.height, let caret = caretRect(of: input, in: scroll) { rect = caret }')
    expect(iosNativeUnitTests).toContain('func testALongInputWithoutAMaxHeightKeepsItsCaretAboveTheKeyboard()')
    // A layout that moves a scroll view while the keyboard is up measures
    // its keyboard inset again, and the caret is measured against that.
    expect(ios).toContain('craftScreenController?.scheduleKeyboardInsets()')
    expect(ios).toContain('fileprivate func scheduleKeyboardInsets()')
    expect(ios).toContain('if self.keyboardScreenFrame != nil { self.insetScrollViewsForKeyboard() }')
    expect(iosNativeUnitTests).toContain('func testAScrollViewKeepsItsKeyboardInsetAsALayoutMovesIt()')
    // A text view showing all its text keeps no scroll offset inside it.
    expect(ios).toContain('if !isScrollEnabled, contentOffset != .zero { contentOffset = .zero }')
  })

  it('puts a bar a screen asks for before it appears in place without sliding it in', () => {
    expect(ios).toContain('var animatesNavigationBarChanges: Bool { hasAppeared && view.window != nil }')
    expect(ios).not.toContain('setNavigationBarHidden(false, animated: view.window != nil)')
    expect(iosNativeUnitTests).toContain('func testABarAskedForBeforeTheScreenAppearsDoesNotSlideIn()')
  })

  it('keeps a tab picture once loaded and never animates its arrival', () => {
    const app = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    expect(app).toContain('private struct CraftTabPicture: View')
    expect(app).toContain('.transaction { $0.animation = nil }')
    expect(app).not.toContain('AsyncImage(url: url)')
  })

  it('makes a tab not prepared yet before the bar selection moves', () => {
    const app = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    const hybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
    expect(app).toContain('CraftHybrid.shared.mountTabBeforeSelecting(tab.id)')
    expect(hybrid).toContain('func mountTabBeforeSelecting(_ id: String)')
  })

  it('keeps SVG stroke semantics aligned across hosts', () => {
    expect(ios).toContain('line.lineCapStyle')
    expect(ios).toContain('line.lineJoinStyle')
    expect(ios).toContain('line.setLineDash')
    expect(android).toContain('strokeCap = when (style.strokeLinecap)')
    expect(android).toContain('strokeJoin = when (style.strokeLinejoin)')
    expect(android).toContain('val strokeDasharray: List<Float> = emptyList()')
    expect(ios).toContain('return value.isFinite ? value : nil')
    expect(ios).toContain('next.dashes = dashes.compactMap(finite).filter { $0 >= 0 }')
    expect(android).toContain('value("opacity")?.toFloatOrNull()?.takeIf { it.isFinite() } ?: 1f')
    expect(android).toContain('value("strokeWidth")?.toFloatOrNull()?.takeIf { it.isFinite() } ?: strokeWidth')
    expect(android).toContain('value.isFinite() && value >= 0')
    expect(android).toContain('DashPathEffect(pattern, style.strokeDashoffset)')
    expect(android).toContain('val pattern: FloatArray')
    expect(ios).toContain('func value(_ key: String) -> Any? { style[key] ?? props[key] }')
    expect(android).toContain('fun value(name: String): String? = craftNativeOptionalString(style.opt(name))')
    expect(ios).toContain('if let cap = value("strokeLinecap") as? String')
    expect(ios).toContain('if let dashes = value("strokeDasharray") as? [Any]')
    expect(ios).toContain('var vectorEffect: String?')
    expect(ios).toContain('let nonScaling = own.vectorEffect == "non-scaling-stroke"')
    expect(android).toContain('val strokeLinecap: String? = null')
    expect(android).toContain('strokeDasharray = dashes(raw("strokeDasharray")) ?: strokeDasharray')
    expect(android).toContain('strokeCap = when (style.strokeLinecap)')
    expect(android).toContain('if (style.vectorEffect == "non-scaling-stroke")')
    expect(ios).toContain('next.strokeDashoffset = offset')
    expect(ios).toContain('line.setLineDash(dashes, count: dashes.count, phase: own.strokeDashoffset)')
    expect(ios).toContain('line.miterLimit = own.strokeMiterlimit')
    expect(ios).toContain('path.usesEvenOddFillRule = own.fillRule == "evenodd"')
    expect(android).toContain('strokeDashoffset = number("strokeDashoffset") ?: strokeDashoffset')
    expect(android).toContain('path.fillType = if (style.fillRule == "evenodd") Path.FillType.EVEN_ODD else Path.FillType.WINDING')
    expect(android).toContain('strokeMiter = style.strokeMiterlimit')
    expect(android).toContain('DashPathEffect(pattern, style.strokeDashoffset)')
    expect(android).toContain('SvgPaint().merge(drawing)')
    expect(guide).toContain('`Svg` is DOM-free in native mode')
    expect(guide).toContain('line caps, joins, miter limits, dash patterns, and')
    expect(ios).toContain('n.allSatisfy(\\.isFinite)')
    expect(android).toContain('if (geometry.any { !it.isFinite() }) return')
    expect(android).toContain('craftNativeNumber(values.opt(0))?.toFloat() ?: Float.NaN')
    expect(android).toContain('val command = geometry[index].toInt()')
    expect(ios).toContain('guard n.count == 4, n.allSatisfy(\\.isFinite), n[2] > 0, n[3] > 0 else { return nil }')
    expect(android).toContain('!x.isFinite() || !y.isFinite() || !width.isFinite() || !height.isFinite() || width <= 0f || height <= 0f')
  })

  it('gives computed SVG opacity precedence over the raw prop on both hosts', () => {
    expect(ios).toContain('if let opacity = finite(style["opacity"] ?? props["opacity"])')
    expect(android).toContain('val ownOpacity = value("opacity")?.toFloatOrNull()?.takeIf { it.isFinite() } ?: 1f')
    expect(android).toContain('opacity = ownOpacity * opacity')
    expect(ios).toContain('next.fillOpacity = opacity')
    expect(ios).toContain('next.strokeOpacity = opacity')
    expect(ios).toContain('paint.opacity * paint.fillOpacity')
    expect(android).toContain('fillOpacity = number("fillOpacity") ?: fillOpacity')
    expect(android).toContain('strokeOpacity = number("strokeOpacity") ?: strokeOpacity')
    expect(android).toContain('style.opacity * style.fillOpacity')
  })

  it('keeps SVG text baselines aligned across native hosts', () => {
    expect(componentTypes).toContain('dominantBaseline?: string')
    expect(ios).toContain('dominantBaseline = baseline')
    expect(ios).toContain('case "middle", "central", "mathematical"')
    expect(android).toContain('dominantBaseline = value("dominantBaseline") ?: dominantBaseline')
    expect(android).toContain('"hanging", "text-before-edge", "before-edge"')
    expect(navigationHome).toContain('fill-rule="evenodd"')
    expect(navigationHome).toContain('stroke-dashoffset="0.5"')
    expect(navigationHome).toContain('dominant-baseline="middle"')
  })

  it('inherits SVG text weights through groups and maps the shared weight range', () => {
    expect(ios).toContain('var fontWeight: String?')
    expect(ios).toContain('if let fontWeight = string(value("fontWeight")) { next.fontWeight = fontWeight }')
    expect(android).toContain('val fontWeight = craftNativeFontWeight(style.opt("fontWeight"))')
    expect(ios).toContain('case "bold", "700", "800", "900": return .bold')
    expect(android).toContain('typeface = svgTypeface(weight, typeface)')
    expect(android).toContain('"500" -> Typeface.create("sans-serif-medium", Typeface.NORMAL)')
    expect(android).toContain('"normal", "100", "200", "300", "400" -> Typeface.DEFAULT')
    expect(navigationHome).toContain('<g font-weight="500">')
  })

  it('keeps Android SVG text sizes as Kotlin floats in both prop branches', () => {
    expect(android).toContain('craftNativeNumber(props.opt("fontSize"))')
    expect(android).toContain('textSize = size')
    expect(ios).toContain('let size = number(props["fontSize"]) ?? styleNumber(style["fontSize"]) ?? 12')
    expect(ios).toContain('var x = number(props["x"]) ?? 0')
    expect(android).toContain('.takeIf { it.isFinite() }')
    expect(android).toContain('var x = craftNativeNumber(props.opt("x"))?.toFloat()?.takeIf { it.isFinite() } ?: 0f')
  })

  it('keeps native video playback available on both hosts', () => {
    expect(componentTypes).toContain('currentTime?: number')
    expect(componentTypes).toContain('onLoadStart?: () => void')
    expect(componentTypes).toContain('onLoadEnd?: () => void')
    expect(ios).toContain('CraftNativeVideoView')
    expect(ios).toContain('fire("onLoadStart")')
    expect(ios).toContain('fire("onLoadEnd"')
    expect(ios).toContain('case "video": return "Video"')
    expect(android).toContain('"video" -> "Video"')
    expect(ios).toContain('AVPlayerViewController')
    expect(ios).toContain('host.addChild(playerController)')
    expect(ios).toContain('playerController.removeFromParent()')
    expect(ios).toContain('"Video", "TextInput"')
    expect(ios).toContain('AVPlayerItemDidPlayToEndTime')
    expect(android).toContain('CraftNativeVideoView')
    expect(android).toContain('fire("onLoadStart")')
    expect(android).toContain('fire("onLoadEnd"')
    expect(android).toContain('VideoView')
    expect(android).toContain('fire("onProgress", JSONObject()')
    expect(android).toContain('progressHandler.postDelayed(this, 500L)')
    expect(android).toContain('progressHandler.removeCallbacks(progressTick)')
    expect(android).toContain('if (runCatching { isPlaying }.getOrDefault(false)) setPlaying(true)')
    expect(android).toContain('private var playIntent: Boolean? = null')
    expect(android).toContain('private var userPaused = false')
    expect(android).toContain('private var ended = false')
    expect(android).toContain('currentTime = props.opt("currentTime")')
    expect(android).toContain('private fun applyPendingSeek()')
    expect(android).toContain('!userPaused && !ended')
    expect(android).toContain('ended = true')
    expect(ios).toContain('private var playIntent: Bool?')
    expect(ios).toContain('private var userPaused = false')
    expect(ios).toContain('private var ended = false')
    expect(ios).toContain('currentTime: props["currentTime"]')
    expect(ios).toContain('private func applyPendingSeek()')
    expect(ios).toContain('if !userPaused && !ended { player.play() }')
    expect(ios).toContain('self.ended = !self.loops')
    expect(android).toContain('notifyPictureInPicture(active: Boolean)')
    expect(android).toContain('fire(if (active) "onPictureInPictureStart" else "onPictureInPictureStop")')
    expect(android).toContain('pictureInPictureVideo?.notifyPictureInPicture(false)')
    expect(android).toContain('mediaPlayer.isLooping = shouldLoop')
    expect(android).toContain('private var preparedPlayer: MediaPlayer? = null')
    expect(android).toContain('this.resizeMode = resizeMode?.lowercase()?.takeIf { it in setOf("cover", "contain", "stretch", "center") } ?: "contain"')
    expect(android).toContain('MediaPlayer.VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING')
    expect(android).toContain('private fun craftNativeResizeMode(style: JSONObject, props: JSONObject): String')
    expect(android).toContain('internal fun craftNativeOptionalString(value: Any?): String?')
    expect(android).toContain('private fun craftNativeEventName(events: JSONObject, vararg names: String): String')
    expect(android).toContain('?.takeUnless { it == "null" || it == "undefined" }')
    expect(android).toContain('return craftNativeOptionalString(style.opt("resizeMode"))')
    expect(android).toContain('resizeMode = craftNativeResizeMode(style, props)')
    expect(android).toContain('is JSONObject -> craftNativeOptionalString(source.opt("uri")).orEmpty()')
    expect(android).toContain('val id = craftNativeOptionalString(props.opt("id"))')
    expect(android).toContain('?: craftNativeOptionalString(child.opt("id"))')
    expect(android).toContain('color(craftNativeOptionalString(props.opt("strokeColor")).orEmpty())')
    expect(android).toContain('listOf(events.opt("onPress"), events.opt("onMarkerPress"))')
    expect(ios).toContain('nonEmptyHandler(childEvents["onPress"])')
    expect(ios).toContain('?? nonEmptyHandler(childEvents["onMarkerPress"])')
    expect(guide).toContain('`Video` uses the platform player')
  })

  it('keeps Icon host fallbacks explicit and DOM-free', () => {
    expect(guide).toContain('`Icon` is a native leaf with the shared `symbol`/`name` contract')
    expect(guide).toContain('| `Icon` | `CraftNativeIconView` (`UIImageView`) | `CraftNativeIconView` (`TextView`) |')
    expect(guide).toContain('Android uses the maintained dependency-free\nglyph map')
    expect(iosNavigationReadme).toContain('Icon/Video/SVG accessibility survives native mounting')
    expect(androidNavigationReadme).toContain('`CraftNativeIconView`')
    expect(android).toContain('"500" -> 500')
    expect(android).toContain('Typeface.create(Typeface.create("sans-serif", Typeface.NORMAL), weight, false)')
    expect(android).toContain('if (horizontalMode != true) updateStickyHeaders()')
    expect(android).toContain('when (craftNativeFontWeight(style.opt("fontWeight")))')
    expect(ios).toContain('private func craftNativeFontWeight(_ value: Any?) -> String?')
    expect(ios).toContain('switch craftNativeFontWeight(style["fontWeight"])')
    expect(ios).toContain('case "500": weight = .medium')
  })

  it('keeps Web Audio wired to both hosts', () => {
    // iOS renders the whole Web Audio graph (CraftWebAudio.swift).
    expect(iosWebAudio).toContain('final class CraftWebAudio')
    expect(iosWebAudio).toContain('let source = AVAudioSourceNode(format: format)')
    expect(iosWebAudio).toContain('globalThis.AudioContext = AudioContext;')
    expect(iosWebAudio).toContain("BaseAudioContext.prototype.createConvolver = function()")
    expect(ios).toContain('audio.install(in: jsContext)')
    expect(ios).toContain('audio.close()')
    // Android accepts the same native graph shape; unsupported file decoding
    // still remains an explicit WebView/craft.audio boundary.
    expect(android).toContain('private class CraftNativeAudio')
    expect(android).toContain('"frequencyAtTime", "frequencyRampToTime"')
    expect(android).toContain('"gainAtTime", "gainRampToTime"')
    expect(android).toContain('"createBufferSource", "createBiquadFilter"')
    expect(android).toContain('"createDelay", "createDynamicsCompressor", "createConvolver"')
    expect(android).toContain('AudioContext.prototype.createBufferSource')
    expect(android).toContain('AudioContext.prototype.createDynamicsCompressor')
    expect(android).toContain('AudioContext.prototype.createConvolver')
    expect(android).toContain('function uploadBuffer(contextId, buffer)')
    expect(android).toContain("action: 'bufferData'")
    expect(android).toContain('"bufferData" ->')
    expect(android).toContain('buffer.channels.firstOrNull()')
    expect(android).toContain('buffer.channels.getOrNull(channel)')
    expect(android).toContain('buffer[frame * 2 + 1]')
    expect(android).not.toContain('val seed = (sampleIndex * 1103515245L')
    expect(android).toContain("param.linearRampToValueAtTime = function(value, when)")
    expect(android).toContain("param.exponentialRampToValueAtTime = function(value, when)")
    expect(android).toContain('AudioTrack')
    expect(() => new Function(androidAudioPrelude)).not.toThrow()
    expect(android).toContain('globalThis.AudioContext = AudioContext')
    expect(android).toContain('"AUDIO" -> screen.audio.handle(payload)')
    expect(android).toContain('audio.close()')
    expect(guide).toContain('Native screens have Web Audio')
    expect(guide).toContain('Android renders the\nsame native graph shape')
  })

  it('uploads Android AudioBuffer samples before a buffer source starts', () => {
    const messages: any[] = []
    const sandbox: any = {
      __stxNativeBridge: { postMessage: (message: any) => messages.push(message) },
    }
    new Function('globalThis', androidAudioPrelude)(sandbox)
    const context = new sandbox.AudioContext()
    const buffer = context.createBuffer(1, 3, 44_100)
    buffer.getChannelData(0).set([0.25, -0.5, 0])
    const source = context.createBufferSource()
    source.buffer = buffer
    source.start()
    const upload = messages.find(message => message.payload?.action === 'bufferData')
    expect(upload?.payload.channels[0]).toEqual([0.25, -0.5, 0])
  })

  it('keeps the shared layout core explicit', () => {
    expect(nativeLayout).toContain('pub const Axis = enum')
    expect(nativeLayout).toContain('flex_shrink: f32')
    expect(nativeLayout).toContain('min_width: ?f32')
    expect(nativeLayout).toContain('max_height: ?f32')
    expect(nativeLayout).toContain('gap: f32')
    expect(nativeLayout).toContain('margin_left: f32')
    expect(nativeLayout).toContain('margin_bottom: f32')
    expect(nativeLayout).toContain('grid_columns: u32')
    expect(nativeLayout).toContain('column_gap: f32')
    expect(nativeLayout).toContain('padding_left: f32')
    expect(nativeLayout).toContain('padding_bottom: f32')
    expect(nativeLayout).toContain('const content_width = @max(0, width - padding_left - padding_right)')
    expect(nativeLayout).toContain('fn layoutGrid(')
    expect(guide).toContain('host-neutral layout contract')
    expect(guide).toContain('platform-specific measurement')
    expect(guide).toContain('must not fork the distribution rules')
    expect(guide).toContain('craft_native_flex_line_breaks')
    expect(guide).toContain('craft_native_flex_line_distribution')
    expect(guide).toContain('non-finite widths, positions, and frames')
    expect(guide).toContain('Flex and grid siblings also accept numeric `order`; lower values are laid out')
  })

  it('keeps flex/grid order typed and stable across maintained hosts', () => {
    expect(componentTypes).toContain('order?: number')
    expect(ios).toContain('let order: Int')
    expect(ios).toContain('craftLayoutStyle.order < $1.element.craftLayoutStyle.order')
    expect(android).toContain('val order: Int = 0')
    expect(android).toContain('styles[getChildAt(it)]?.order ?: 0')
    expect(android).toContain('desired.sortWith(compareBy { desiredOrder[it] ?: 0 })')
  })

  it('rejects non-finite authored lengths before host measurement', () => {
    expect(ios).toContain('guard points.isFinite else { return nil }')
    expect(ios).toContain('fraction.isFinite')
    expect(ios).toContain('return value.isFinite ? value : nil')
    expect(ios).toContain('case .points(let value): return max(0, value)')
    expect(android).toContain('points.takeIf { it.isFinite() }')
    expect(android).toContain('toDoubleOrNull()?.takeIf { it.isFinite() }')
    expect(android).toContain('(points * density).takeIf { it.isFinite() }?.roundToInt()')
    expect(android).toContain('points?.coerceAtLeast(0)')
  })

  it('keeps Android flex justification aligned across the Kotlin and JNI seams', () => {
    expect(androidNative).toContain('private external fun nativeFlexRow(\n        available: Float,\n        gap: Float,\n        justify: Int,')
    expect(androidDispatch).toContain('.signature = "(FFI[F[F[F[F[F[F)[F"')
    expect(androidNative).toContain('it.all { value -> value.isFinite() }')
    expect(ios).toContain('output.allSatisfy({ $0.isFinite })')
    expect(androidNative).toContain('it.size >= intrinsicWidth.size * 4 && it.all { value -> value.isFinite() }')
    expect(ios).toContain('frame.x.isFinite && frame.y.isFinite && frame.width.isFinite && frame.height.isFinite')
  })

  it('routes eligible Android trees through the shared layout ABI with a Kotlin fallback', () => {
    expect(androidNative).toContain('private external fun nativeLayoutTree(')
    expect(androidNative).toContain('fun layoutTree(width: Float, height: Float, nodeData: FloatArray, treeMeta: FloatArray)')
    expect(android).toContain('private fun sharedDirectFrames(entries: List<Entry>, width: Int, height: Int)')
    expect(android).toContain('Float.fromBits(value)')
    expect(android).toContain('if (absolute.isEmpty() && lines.isNotEmpty() && (lines.size == 1 || wrap))')
    expect(androidDispatch).toContain('fn nativeLayoutTree(')
    expect(androidDispatch).toContain('.name = "nativeLayoutTree"')
    expect(androidDispatch).toContain('.signature = "(FF[F[F)[F"')
    expect(androidDispatch).toContain('native_layout.craft_native_layout_tree')
    expect(androidDispatch).toContain('nativeLayoutIndex')
  })

  it('keeps the Android flex bridge fallback typed as a JNI object', () => {
    expect(androidDispatch).toContain('fellThrough("flexRow", err, @as(jni.jobject, null))')
    expect(androidDispatch).not.toContain('fellThrough("flexRow", err, null)')
  })

  it('reads Android shared flex positions from the result position half', () => {
    expect(android).toContain('sharedPositions?.get(line.entries.size + index)')
    expect(android).toContain('The shared result stores widths in the first half')
  })

  it('keeps platform README primitive inventories complete', () => {
    for (const component of COMPONENTS.map(([name]) => `\`${name}\``)) {
      expect(iosReadme, `${component} missing from iOS README`).toContain(component)
      expect(androidReadme, `${component} missing from Android README`).toContain(component)
    }
  })

  it('documents the shared utility nodes on both native hosts', () => {
    for (const readme of [iosReadme, androidReadme]) {
      expect(readme).toContain('`KeyboardAvoidingView`')
      expect(readme).toContain('`StatusBar`')
      expect(readme).toContain('`RefreshControl`')
    }
    expect(iosReadme).toContain('screen/scroll utility nodes rather than visible children')
    expect(androidReadme).toContain('Native mode maps STX `View`, `SafeAreaView`, `KeyboardAvoidingView`, `StatusBar`,')
  })

  it('documents the non-modal popup dismissal contract on both native hosts', () => {
    for (const readme of [iosReadme, androidReadme]) {
      expect(readme).toContain('`nonModal`')
      expect(readme).toContain('`dismissOnOutsideTap`')
      expect(readme).toContain('pass-through')
    }
  })

  it('documents the DOM-free SVG primitives on both native hosts', () => {
    for (const readme of [iosReadme, androidReadme]) {
      expect(readme).toContain('`Svg`')
      expect(readme).toContain('`G`')
      expect(readme).toContain('`SvgText`')
      expect(readme).toContain('DOM-free drawing')
    }
    expect(ios).toContain('case "G":')
    expect(ios).toContain('case "SvgText":')
    expect(android).toContain('"G" -> drawNodes')
    expect(android).toContain('"SvgText" -> drawText')
  })

  it('documents native support as part of the shared stx package', () => {
    for (const readme of [iosNavigationReadme, androidNavigationReadme, iosScreenReadme]) {
      expect(readme).toContain('@stacksjs/stx')
      expect(readme).toContain('historical `stx-native` package')
      expect(readme).toContain('compiler')
    }
  })

  it('keeps the iOS Zig/Swift validation conformance table keyed and evidenced', () => {
    expect(runtimeCompatibility).toMatch(/\[iOS Zig\/Swift validation\s+conformance table\]\(\.\/ios-validation-conformance\.md\)/)
    expect(iosValidationConformance).toContain('| Platform exercise |')
    for (const action of [
      '`notifications.cancel`',
      '`background.schedule` / `background.cancel`',
      '`files.saveFile`',
      '`files.pickFile`',
    ]) {
      expect(iosValidationConformance, `${action} missing from iOS conformance table`).toContain(`| ${action} |`)
    }
    expect(iosValidationConformance).toContain('`packages/zig/src/bridge_mobile_notifcancel.zig`')
    expect(iosValidationConformance).toContain('`packages/zig/src/bridge_mobile_bgtasks.zig`')
    expect(iosValidationConformance).toContain('`packages/zig/src/bridge_mobile_filepicker.zig`')
    expect(iosNotifCancel).toContain('current Swift')
    expect(iosNotifCancel).toContain('dispatcher rejects a missing or non-string `id`')
    expect(iosNotifCancel).toContain("Swift's length-aware `String` path accepts the value")
    const rows = iosValidationConformance.split('\n').filter(line => /^\| `[^|]+`/.test(line))
    expect(rows).toHaveLength(6)
    expect(new Set(rows.map(row => row.split('|').slice(1, 3).map(cell => cell.trim()).join('|'))).size).toBe(rows.length)
    for (const row of rows) {
      expect(row.split('|')).toHaveLength(8)
      expect(row).toMatch(/\| (?:No|Type validation is host-neutral)/)
    }
  })

  it('documents the native keyboard fallback alongside the WebView path', () => {
    expect(migrationGuide).toContain('<KeyboardAvoidingView behavior="padding"')
    expect(migrationGuide).toContain('The WebView fallback remains CSS-driven.')
  })

  it('pins one released @stacksjs/stx compiler version across mobile E2E hosts', () => {
    const pin = mobileE2EWorkflow.match(/STX_COMPILER_VERSION:\s*v\d+\.\d+\.\d+/)
    const refs = [...mobileE2EWorkflow.matchAll(/repository: stacksjs\/stx\s+ref: (\$\{\{ env\.STX_COMPILER_VERSION \}\})/g)].map(match => match[1])
    expect(pin).not.toBeNull()
    expect(refs).toHaveLength(4)
    expect(new Set(refs).size).toBe(1)
    expect(mobileE2EWorkflow).toContain('stx native compile')
    expect(mobileE2EWorkflow).not.toContain('stx-native')
  })

  it('keeps the native STX guide aligned with the mobile compiler pin', () => {
    expect(mobileE2EWorkflow).toContain('STX_COMPILER_VERSION:')
    expect(guide).toContain('The workflow-level `STX_COMPILER_VERSION` is the')
    expect(guide).toContain('Native `View`, `Text`, `Button`, and `Link` props also accept `onClick`')
    expect(guide).toContain('Maps accept `standard`, `satellite`, or `hybrid` styles')
    expect(guide).toContain('and `markers` arrays on both maintained hosts')
    expect(guide.split('\n').filter(line => line.startsWith('| \`View\`, \`SafeAreaView\` |'))).toHaveLength(1)
  })

  it('keeps mobile fixture route names aligned with the STX bundle manifest', () => {
    for (const script of [iosNavigationScript, androidNavigationScript]) {
      expect(script).toContain("'/': 'home'")
      expect(script).toContain("'/details': 'details'")
      expect(script).toContain("'/summary': 'summary'")
      expect(script).toContain("'/capabilities': 'capabilities'")
    }
  })

  it('uses image alt text as the native accessibility fallback', () => {
    expect(ios).toContain('((type == "Image" || type == "ImageBackground") ? props["alt"] as? String : nil)')
    expect(android).toContain('craftNativeOptionalString(props.opt("alt"))?.takeIf { type == "Image" || type == "ImageBackground" }')
    expect(guide).toContain('`Image.alt` supplies the native accessibility label')
  })

  it('renders ImageBackground as an image-backed native container', () => {
    expect(ios).toContain('private final class CraftNativeImageBackgroundView: CraftNativePositionedImageView')
    expect(ios).toContain('configureStack(background.contentStack, style: style)')
    expect(android).toContain('private class CraftNativeImageBackgroundView(context: Context) : FrameLayout(context)')
    expect(android).toContain('configureContainer(content, style)')
    expect(android).toContain('imageViews(views)')
    expect(guide).toContain('`ImageBackground` uses the shared image source')
    expect(navigationHome).toContain('<ImageBackground')
    expect(navigationHome).toContain('resizeMode="cover"')
    expect(ios).toContain('style["resizeMode"] as? String ?? props["resizeMode"] as? String')
    expect(android).toContain('craftNativeResizeMode(style, props)')
    expect(navigationHome).toContain('testID="native-image-background-label"')
    expect(navigationHome).toContain('testID="unsupported-image-background"')
    expect(navigationHome).toContain('testID="image-background-error-status"')
    expect(iosNavigationTest).toContain('ImageBackground error did not reach accessibilityValue')
    expect(androidNavigationTest).toContain('ImageBackground error did not reach accessibility metadata')
    expect(iosNavigationTest).toContain('native-image-background')
    expect(androidNavigationTest).toContain('CraftNativeImageBackgroundView')
  })

  it('keeps KeyboardAvoidingView behavior and IME propagation aligned', () => {
    expect(ios).toContain('private final class CraftNativeKeyboardAvoidingView: CraftNativeFlowView')
    expect(ios).toContain('UIResponder.keyboardWillChangeFrameNotification')
    expect(ios).toContain('keyboard.setKeyboardInset(keyboardSafeAreaInset)')
    expect(ios).toContain('let globalInset = containsKeyboardAvoidingView() ? 0 : inset')
    expect(ios).toContain('private func syncGlobalKeyboardSafeArea()')
    expect(android).toContain('private class CraftNativeKeyboardAvoidingView(context: Context) : FrameLayout(context)')
    expect(android).toContain('WindowInsetsCompat.Type.ime()')
    expect(android).toContain('keyboardInset = max(0, ime.bottom - safe.bottom)')
    expect(android).toContain('behavior == "height"')
    expect(navigationHome).toContain('<KeyboardAvoidingView')
    expect(navigationHome).toContain('testID="native-keyboard-avoiding-input"')
    expect(iosNavigationTest).toContain('native-keyboard-avoiding')
    expect(androidNavigationTest).toContain('CraftNativeKeyboardAvoidingView')
  })

  it('applies text transforms to native action labels on both hosts', () => {
    expect(ios).toContain('let transformedTitle = transformedText(title, style: style)')
    expect(ios).toContain('private func transformedText(_ text: String, style: [String: Any])')
    expect(ios).toContain('buttonTitleAttributes(style, color: titleColor, font: font, forceUnderline: type == "Link")')
    expect(ios).toContain('let titleColor = color(props["color"]) ?? color(style["color"]) ?? .systemBlue')
    expect(ios).toContain('button.contentHorizontalAlignment = buttonAlignment(style["textAlign"])')
    expect(android).toContain('configureText(this, title, style)')
    expect(android).toContain('val buttonColor = craftNativeOptionalString(props.opt("color"))')
    expect(android).toContain('setTextColor(buttonColor?.let { color(it, defaultTextColor) } ?: defaultTextColor)')
    expect(android).toContain('val linkColor = craftNativeOptionalString(props.opt("color")) ?: craftNativeOptionalString(style.opt("color"))')
    expect(android).toContain('setTextColor(color(linkColor.orEmpty(), Color.rgb(33, 150, 243)))')
    expect(android).toContain('(previous as? TextView)?.takeUnless { it is Button } ?: CraftNativePointerTextView(this)')
  })

  it('keeps capitalize semantics aligned across hosts', () => {
    expect(ios).toContain('text.split(separator: " ", omittingEmptySubsequences: false)')
    expect(ios).toContain('String(first).uppercased() + String(word.dropFirst())')
    expect(android).toContain('value.split(\' \').joinToString(" ")')
  })

  it('keeps native text truncation props aligned across hosts', () => {
    expect(ios).toContain('label.numberOfLines = max(0, craftNativeInt(number(props["numberOfLines"]) ?? 0))')
    expect(ios).toContain('label.lineBreakMode = textLineBreakMode(props["ellipsizeMode"])')
    expect(ios).toContain('case "middle": return .byTruncatingMiddle')
    expect(android).toContain('maxLines = craftNativeInt(props.opt("numberOfLines"), 0).takeIf { it > 0 } ?: Int.MAX_VALUE')
    expect(android).toContain('"middle" -> TextUtils.TruncateAt.MIDDLE')
    expect(android).toContain('"tail" -> TextUtils.TruncateAt.END')
    expect(guide).toContain('`Text` supports positive `numberOfLines` values')
    expect(navigationHome).toContain('testID="boolean-number-lines"')
    expect(iosNavigationTest).toContain('boolean numberOfLines was treated as numeric')
    expect(androidNavigationTest).toContain('boolean numberOfLines was treated as numeric')
  })

  it('preserves authored button label casing across hosts', () => {
    expect(ios).toContain('buttonTitleAttributes(style, color: titleColor, font: font, forceUnderline: type == "Link")')
    expect(android).toContain('isAllCaps = false')
  })

  it('keeps native text intrinsic height free of Android font padding', () => {
    expect(ios).toContain('case let label as UILabel:')
    expect(android).toContain('includeFontPadding = false')
    expect(android).toContain('is String -> TextView(this).apply {')
  })

  it('measures shrink-to-fit text from max-content before wrapping on both hosts', () => {
    expect(android).toContain('val intrinsicSpec = if (child is TextView && child !is EditText) 1_000_000 else base')
    expect(android).toContain('longest-word (min-content) width')
    expect(ios).toContain('let maxContent = label.sizeThatFits(CGSize(width: unbounded, height: unbounded))')
    expect(ios).toContain('let resolvedWidth = width ?? min(ceil(maxContent.width), limit)')
    expect(navigationHome).toContain('testID="max-content-bubble"')
    expect(navigationHome).toContain('testID="max-content-bubble-text"')
    expect(iosNavigationTest).toContain('text took min-content width and wrapped unexpectedly')
    expect(androidNavigationTest).toContain('text took min-content width and wrapped unexpectedly')
  })

  it('keeps justified text alignment active across hosts', () => {
    expect(ios).toContain('case "justify": return .justified')
    expect(android).toContain('import android.text.Layout')
    expect(android).toContain('Layout.JUSTIFICATION_MODE_INTER_WORD')
    expect(android).toContain('Layout.JUSTIFICATION_MODE_NONE')
    expect(navigationHome).toContain('testID="justified-text"')
  })

  it('keeps native slider controls and completion events aligned', () => {
    expect(ios).toContain('slider.value = snappedSliderValue(value, for: slider)')
    expect(ios).toContain('let minimum = Float(number(props["minimumValue"]) ?? 0)')
    expect(ios).toContain('slider.minimumValue = minimum.isFinite ? minimum : 0')
    expect(ios).toContain('step.isFinite, step > 0')
    expect(navigationHome).toContain('testID="boolean-slider"')
    expect(iosNavigationTest).toContain('Boolean slider minimum was treated as numeric')
    expect(androidNavigationTest).toContain('Boolean slider minimum was treated as numeric')
    expect(ios).toContain('events["onSlidingComplete"]')
    expect(android).toContain('val minimum = craftNativeFiniteNumber(props, "minimumValue", 0.0)')
    expect(android).toContain('val maximumCandidate = craftNativeFiniteNumber(props, "maximumValue", 1.0)')
    expect(android).toContain('val step = craftNativeFiniteNumber(props, "step", 0.0).takeIf { it > 0 }')
    expect(android).toContain('val requested = craftNativeFiniteNumber(props, "value", minimum)')
    expect(android).toContain('val value = (props?.opt(name) as? Number)?.toDouble() ?: Double.NaN')
    expect(android).toContain('val progressMax = step?.let {')
    expect(android).toContain('onSlidingComplete')
    expect(android).toContain('craftNativeOptionalString(props.opt("minimumTrackTintColor"))')
    expect(android).toContain('progressTintList = craftNativeOptionalString(props.opt("minimumTrackTintColor"))')
    expect(android).toContain('progressBackgroundTintList = craftNativeOptionalString(props.opt("maximumTrackTintColor"))')
    expect(android).toContain('thumbTintList = craftNativeOptionalString(props.opt("thumbTintColor"))')
    expect(androidNavigationTest).toContain('slider minimum tint was not applied')
    expect(android).toContain('craftNativeOptionalString(props.opt("color"))')
    expect(android).toContain('indeterminateTintList = (craftNativeOptionalString(props.opt("color")) ?: craftNativeOptionalString(style.opt("color")))')
    expect(guide).toContain('`Slider` accepts `minimumTrackTintColor`')
  })

  it('applies native switch thumb colors on Android', () => {
    expect(android).toContain('craftNativeOptionalString(props.opt("thumbColor"))')
    expect(android).toContain('?.let { runCatching { craftNativeColor(it) }.getOrNull() }')
    expect(androidNavigationTest).toContain('native switch should apply thumb tint')
  })

  it('keeps Picker option selection aligned across hosts and fixtures', () => {
    expect(ios).toContain('final class CraftNativePickerView: UIButton')
    expect(ios).toContain('showsMenuAsPrimaryAction = true')
    expect(ios).toContain('"nativeEvent": ["value": value, "index": index]')
    expect(ios).toContain('if let value = craftNativeNumber(value), value.doubleValue.isFinite { return value.stringValue }')
    expect(iosNativeUnitTests).toContain('testPickerBooleanValuesFallBackToTheirLabels')
    expect(android).toContain('"Picker" -> (previous as? Spinner ?: CraftNativePointerSpinner(this)).apply')
    expect(android).toContain('setSelection(selected, false)')
    expect(android).toContain('onItemSelectedListener = null')
    expect(android).toContain('Both operations can synchronously dispatch an Android selection')
    expect(android).not.toContain('if (type == "Modal" && !props.optBoolean("visible", false)) control.visibility = View.GONE')
    expect(android).toContain('style.has("display") && craftNativeOptionalString(style.opt("display")) != "none"')
    expect(android).toContain('if (view !is CraftNativeModalView)')
    expect(android).toContain('var suppressInitialSelection = optionsChanged || selectedItemPosition != selected')
    expect(android).toContain('if (suppressInitialSelection) return')
    expect(android).toContain('post { suppressInitialSelection = false }')
    expect(android).toContain('.put("value", option.first).put("index", position)')
    expect(navigationHome).toContain('<select testID="native-picker"')
    expect(navigationHome).toContain('<option value="one">One</option>')
    expect(navigationHome).toContain('<select testID="native-items-picker" :items="pickerItems"')
    expect(navigationHome).toContain('const pickerItems = [{ label: \'One item\', value: \'one\' }, { label: \'Two item\', value: 2 }, { label: \'No item\', value: \'\' }]')
    expect(iosNavigationTest).toContain('itemsPicker.waitForExistence(timeout: 5)')
    expect(androidNavigationTest).toContain('items picker should be an Android Spinner')
    expect(androidNavigationTest).toContain('awaitText(activity, "items-picker-value", "2")')
    expect(navigationHome).toContain('@request-close="modalRequested($event)"')
    expect(navigationHome).toContain('@show="modalShown()"')
    expect(navigationHome).toContain('testID="clear-image-source"')
    expect(navigationHome).toContain('testID="image-error-count"')
    expect(navigationHome).toContain('testID="native-audio-context"')
    expect(navigationHome).toContain('const context = new AudioContext()')
    expect(navigationHome).toContain('context.createBufferSource()')
    expect(navigationHome).toContain('context.createBuffer(2, 32, context.sampleRate)')
    expect(navigationHome).toContain('buffer.getChannelData(1).set([-0.125, 0.125, -0.0625, 0])')
    expect(navigationHome).toContain('context.createBiquadFilter()')
    expect(navigationHome).toContain('context.createDynamicsCompressor()')
    expect(navigationHome).toContain('context.createConvolver()')
    expect(navigationHome).toContain('oscillator.frequency.linearRampToValueAtTime')
    expect(navigationHome).toContain('gain.gain.setValueAtTime')
    expect(iosNavigationTest).toContain('app.buttons["native-audio-context"].tap()')
    expect(androidNavigationTest).toContain('click(activity, "native-audio-context")')
    expect(navigationHome).toContain('<svg\n        testID="native-svg"')
    expect(navigationHome).toContain('<g stroke="#2563eb">')
    expect(navigationHome).toContain('<text x="12" y="21" text-anchor="middle"')
    expect(navigationHome).toContain('testID="hidden-indicator"')
    expect(navigationHome).toContain('testID="display-none-indicator"')
    expect(androidNavigationTest).toContain('hidesWhenStopped should hide a stopped indicator')
    expect(androidNavigationTest).toContain('display:none should hide an activity indicator')
    expect(iosNavigationTest).toContain('app.activityIndicators["hidden-indicator"].isHittable')
    expect(iosNavigationTest).toContain('XCTAssertFalse(app.activityIndicators["display-none-indicator"].exists)')
    expect(androidNavigationTest).toContain('missing image errors should be deduplicated')
    expect(iosNavigationTest).toContain('app.staticTexts["image-error-count"].label, "2"')
    expect(navigationHome).toContain('style={{"opacity": modalOpacity}}')
    expect(navigationHome).toContain('testID="toggle-modal-opacity"')
    expect(androidNavigationTest).toContain('awaitText(activity, "modal-opacity", "1")')
    expect(androidNavigationTest).toContain('visible modal opacity should update in place')
    expect(iosNavigationTest).toContain('waitForLabel(app.staticTexts["modal-opacity"], "0.45")')
    expect(iosNavigationTest).toContain('app.staticTexts["modal-opacity"].label, "1"')
    expect(guide).toContain('| `Picker` | `UIButton` / `UIMenu` | `Spinner` |')
  })

  it('covers native button style removal after keyed reconciliation', () => {
    expect(androidNavigationTest).toContain('removing the authored button color did not restore the theme color')
    expect(androidNavigationTest).toContain('clearing the selected state was not exposed')
    expect(iosNavigationTest).toContain('app.staticTexts["button style default"]')
    expect(iosNavigationTest).toContain('XCTAssertFalse(styleToggle.isSelected)')
    expect(guide).toContain('`Button.color` and `Link.color` set the native action-label color')
  })

  it('resets a removed direct Android Button color on retained controls', () => {
    expect(android).toContain('val buttonColor = craftNativeOptionalString(props.opt("color"))')
    expect(android).toContain('?: craftNativeOptionalString(style.opt("color"))')
    expect(android).toContain('setTextColor(buttonColor?.let { color(it, defaultTextColor) } ?: defaultTextColor)')
    expect(navigationHome).toContain('testID="toggle-button-prop-color"')
    expect(androidNavigationTest).toContain('removing the direct button color did not restore the baseline')
  })

  it('keeps native Checkbox state and change events aligned across hosts', () => {
    expect(ios).toContain('private final class CraftNativeCheckboxButton: UIButton')
    expect(ios).toContain('let uncheckedImage = UIImage(systemName: indeterminate ? "minus.square" : "square")')
    expect(ios).toContain('UIImage(systemName: indeterminate ? "minus.square" : "checkmark.square.fill")')
    expect(ios).toContain('nativeEvent": ["value": sender.isSelected]')
    expect(android).toContain('"Checkbox" -> (previous as? CheckBox ?: CraftNativePointerCheckBox(this)).apply')
    expect(android).toContain('val indeterminate = (props.opt("indeterminate") as? Boolean) == true')
    expect(android).toContain('isActivated = indeterminate')
    expect(android).toContain('val checkboxColor = craftNativeOptionalString(props.opt("color"))\n                    ?: craftNativeOptionalString(style.opt("color"))')
    expect(android).toContain('buttonTintList = checkboxColor\n                    ?.let { runCatching { craftNativeColor(it) }.getOrNull() }')
    expect(android).toContain('ViewCompat.setStateDescription(')
    expect(android).toContain('type == "Checkbox" && (props.opt("indeterminate") as? Boolean) == true -> "mixed"')
    expect(android).toContain('nativeEvent", JSONObject().put("value", value)')
    expect(guide).toContain('| `Checkbox` |')
  })

  it('preserves UIKit interaction traits for native controls without authored roles', () => {
    expect(ios).toContain('case "Slider": traits.insert(.adjustable)')
    expect(ios).toContain('"SegmentedControl", "DatePicker", "Modal"')
    expect(ios).toContain('if view is UITextView || view is UISwitch || view is UIDatePicker { return }')
    expect(iosNativeUnitTests).toContain('testDatePickerAccessibilityPreservesWheelsCompactAndInlineAcrossUpdates')
    expect(iosNativeScreenUITests).toContain('testCountdownDatePickerExposesAdjustableHourAndMinuteWheelsAndPreservesGroupLabel')
    expect(iosNativeUnitTests).toContain('XCTAssertTrue(picker.isAccessibilityElement)')
    expect(iosNativeUnitTests).toContain('XCTAssertTrue(picker.accessibilityTraits.contains(.button))')
    expect(iosNativeUnitTests).toContain('testSwitchReceivesNativeTouchesWhenMountedInAFlowView')
    expect(iosNativeUnitTests).toContain('testUncontrolledSwitchKeepsItsNativeValueAcrossReconciliation')
    expect(iosNativeUnitTests).toContain('testControlledSwitchDoesNotInterruptTheNativeTapAnimation')
    expect(iosNativeUnitTests).toContain('testSwitchAccessibilityMatchesUIKitAcrossValueAndEnabledChanges')
    expect(iosNativeUnitTests).toContain('testNativeControlAccessibilityKeepsInteractionTraitsWithoutAuthoredRoles')
    expect(iosNativeScreenUITests).toContain('testSwitchTapChangesUIKitStateAndDeliversValueChange')
    expect(iosNativeScreenUITests).toContain('testSwitchInsideScrollViewTakesOneTap')
    expect(readFileSync(join(root, 'packages/ios/fixtures/native-screen/Screen.stx'), 'utf8')).toContain('<Switch testID="native-switch" onValueChange={changeSwitch} />')
    expect(readFileSync(join(root, 'packages/ios/fixtures/native-screen/render-test.js'), 'utf8')).toContain("events: { onValueChange: 'changeSwitch' }")
    expect(readFileSync(join(root, 'packages/ios/fixtures/native-screen/render-test.js'), 'utf8')).toContain("id: 'scroll-switch'")
    expect(ios).toContain('delaysContentTouches = false')
    expect(ios).toContain('override func touchesShouldCancel(in view: UIView) -> Bool')
    expect(ios).toContain('if view is UIControl { return false }')
  })

  it('keeps DatePicker values and change events aligned across hosts', () => {
    expect(ios).toContain('case "DatePicker":')
    expect(ios).toContain('UIDatePicker.Mode')
    expect(ios).toContain('"SegmentedControl", "DatePicker", "Modal"')
    expect(ios).toContain('"Picker", "Switch", "Slider"')
    expect(ios).toContain('"timestamp": (date.timeIntervalSince1970 * 1000).rounded()')
    expect(android).toContain('private class CraftNativeDatePickerView(context: Context) : FrameLayout(context)')
    expect(android).toContain('private var defaultDateBounds: Pair<Long, Long>? = null')
    expect(android).toContain('defaultDateBounds = picker.minDate to picker.maxDate')
    expect(android).toContain('"yyyy-MM-dd\'T\'HH:mm:ss.SSS"')
    expect(android).toContain('datePicker?.minDate = pickerDate(props.opt("minimumDate"))?.timeInMillis ?: defaults?.first')
    expect(android).toContain('datePicker?.maxDate = pickerDate(props.opt("maximumDate"))?.timeInMillis ?: defaults?.second')
    expect(android).toContain('PickerMode.DATE_TIME')
    expect(android).toContain('"timestamp", current.timeInMillis')
    expect(android).toContain('craftNativeEventName(events, "onValueChange", "onChange")')
    expect(guide).toContain('| `DatePicker` | `UIDatePicker` | `DatePicker` / `TimePicker` |')
    expect(navigationHome).toContain('<DatePicker testID="native-date-picker"')
    expect(navigationHome).toContain('<DatePicker testID="native-time-picker" mode="time"')
    expect(navigationHome).toContain('<DatePicker testID="native-countdown" mode="countdown"')
    expect(androidNavigationTest).toContain('date picker minimum bound')
    expect(androidNavigationTest).toContain('time picker should contain an Android TimePicker')
    expect(androidNavigationTest).toContain('native countdown should contain an Android TimePicker')
    expect(iosNavigationTest).toContain('countdown DatePicker did not mount natively')
    expect(ios).toContain('if picker.datePickerMode == .countDownTimer { return countdownEvent(picker.countDownDuration) }')
    expect(ios).toContain('static func countdownDuration(_ value: Any?) -> TimeInterval?')
    expect(android).toContain('if (pickerMode == PickerMode.COUNTDOWN)')
    expect(android).toContain('private var countdownSecond = 0')
    expect(android).toContain('countdownSecond = seconds % 60')
    expect(android).toContain('+ countdownSecond')
    expect(android).toContain('"iso", "PT${seconds}S"')
    expect(androidNavigationTest).toContain('"01:31:45"')
    expect(android).toContain('val hours = parts[0].toDoubleOrNull() ?: return null')
    expect(ios).toContain('let parts = text.split(separator: ":")')
    expect(ios).toContain('let seconds = parts.count == 3 ? (Double(parts[2]) ?? -1) : 0')
    expect(ios).toContain('guard seconds.isFinite else { return nil }')
    expect(ios).toContain('guard hours.isFinite, minutes.isFinite, seconds.isFinite,')
    expect(ios).toContain('guard milliseconds.isFinite else { return nil }')
    expect(android).toContain('if (!seconds.isFinite()) return null')
    expect(android).toContain('if (!hours.isFinite() || !minutes.isFinite() || !seconds.isFinite() ||')
    expect(android).toContain('if (!milliseconds.isFinite()) return null')
    expect(android).toContain('runCatching { Calendar.getInstance().apply { timeInMillis = milliseconds.toLong() } }.getOrNull()')
    expect(guide).toContain('Countdown values are durations')
  })

  it('keeps Modal visibility and parent blocking aligned across hosts', () => {
    expect(ios).toContain('private final class CraftNativeModalView: UIView')
    expect(ios).toContain('let changed = renderedVisible != visible')
    expect(ios).toMatch(/guard changed else \{\s+if visible, alpha != opacity \{ alpha = opacity \}\s+return\s+\}/)
    expect(ios).toContain('func resetForTeardown()')
    expect(ios).toContain('onRequestClose = nil')
    expect(ios).toContain('modal.setVisible(visible, opacity: styleNumber(style["opacity"]) ?? 1, animationType: props["animationType"] as? String)')
    expect(ios).toContain('if let propVisible = props["visible"] as? Bool')
    expect(ios).toContain('visible = display != nil && display != "none"')
    expect(ios).toContain('modal.transparent = props["transparent"] as? Bool == true')
    expect(ios).toContain('modal.blocksBackground = props["nonModal"] as? Bool != true')
    expect(ios).toContain('modal.dismissOnOutsideTap = props["dismissOnOutsideTap"] as? Bool == true')
    expect(ios).toContain('if dismissOnOutsideTap { return self }')
    expect(ios).toContain('guard renderedVisible, !closeRequested, blocksBackground || dismissOnOutsideTap,')
    expect(ios).toContain('if !blocksBackground {')
    expect(ios).toContain('self.transform = CGAffineTransform(translationX: 0, y: distance)')
    expect(ios).toContain('UIView.animate(withDuration: 0.24) { self.transform = .identity }')
    expect(ios).toContain('let lifecycleHandler = visible ? events["onShow"] : events["onDismiss"]')
    expect(ios).toContain('modal.onRequestClose =')
    expect(ios).toContain('func requestClose(reason: String = "backdrop")')
    expect(ios).toContain('["reason": reason]')
    expect(ios).not.toContain('dismissSuppressedByRequest')
    expect(ios).toContain('isUserInteractionEnabled = false')
    expect(ios).toContain('let onRequestClose else { return }')
    expect(ios).toContain('if let lifecycleHandler = nonEmptyHandler(lifecycleHandler) {')
    expect(ios).toContain('let flowChildren = next.filter { $0.type != "Modal" }')
    // A modal covers the screen it is declared on, not its parent's box.
    expect(ios).toContain('view.bringSubviewToFront(modal)')
    expect(ios).toContain('if modal.frame != view.bounds { modal.frame = view.bounds }')
    expect(ios).toContain('let viewport = view.bounds')
    expect(ios).toContain('guard !modal.blocksBackground else')
    expect(ios).toContain('modal.contentInsets = .zero')
    expect(ios).toContain('hasBlockingModalBelow')
    expect(ios).toContain('return craftScreenController?.hasBlockingModalBelow(self) == true ? self : nil')
    expect(ios).toContain('private final class CraftNativeScreenRootView: UIView')
    expect(ios).toContain('if !modal.bounds.contains(local) && (modal.dismissOnOutsideTap || controller.hasBlockingModalBelow(modal)) { return modal }')
    expect(ios).toContain('!($0.element is CraftNativeModalView)')
    expect(android).toContain('internal class CraftNativeModalView(context: Context) : FrameLayout(context)')
    expect(android).toMatch(/if \(renderedVisible == visible\) \{\s+if \(visible && alpha != opacity\) alpha = opacity\s+if \(visible && sheet\?\.isHidden == true\) sheet\?\.resetDetent\(\)\s+return\s+\}/)
    expect(android).toContain('fun resetForTeardown()')
    expect(android).toContain('released.filterIsInstance<CraftNativeModalView>().forEach { it.resetForTeardown() }')
    expect(android).toContain('setVisible(visible, craftNativeFiniteFloat(style, "opacity", 1f), craftNativeOptionalString(props.opt("animationType")))')
    expect(android).toContain('val requestClose = craftNativeOptionalString(events.opt("onRequestClose")).orEmpty()')
    expect(android).toContain('craftNativeOptionalString(events.opt("onShow"))')
    expect(android).toContain('craftNativeOptionalString(events.opt("onDismiss"))')
    expect(android).toContain('val visible = if (props.has("visible") && !props.isNull("visible"))')
    expect(android).toContain('craftNativeBoolean(props.opt("visible"))')
    expect(android).toContain('props.has("visible")')
    expect(android).toContain('if (screen.active && screen.modalVisibility[this] == visible)')
    expect(android).toContain('layer.animate().translationY(0f).setDuration(240L).start()')
    expect(android).toContain('layer.animate().translationY(distance).setDuration(240L).start()')
    expect(android).toMatch(/animate\(\)\.alpha\(0f\)\.setDuration\(240L\)\.withEndAction \{\s+completeDismissal\(generation\)/)
    expect(android).toContain('if (event.action == MotionEvent.ACTION_UP) requestClose(reason = "backdrop")')
    expect(android).toContain('JSONObject().put("reason", reason)')
    expect(android).not.toContain('dismissSuppressedByRequest')
    expect(android).toMatch(/var blocksBackground: Boolean = true\s+set\(value\) \{\s+field = value\s+isClickable = value\s+blocker.isClickable = value\s+blocker.isEnabled = value/)
    expect(android).toContain('blocksBackground = !craftNativeBoolean(props.opt("nonModal"))')
    expect(android).toContain('dismissOnOutsideTap = craftNativeBoolean(props.opt("dismissOnOutsideTap"))')
    expect(android).toContain('private var dismissibleModalTouch: CraftNativeModalView? = null')
    expect(android).toContain('modal.requestClose(reason = "backdrop")')
    expect(android).toContain('if (!renderedVisible || closeRequested || (!blocksBackground && !dismissOnOutsideTap && reason != "back")) return')
    expect(android).toContain('isClickable = blocksBackground')
    expect(android).toContain('if (!blocksBackground) {')
    expect(android).toContain('val handler = onRequestClose ?: return')
    expect(android).toContain('if (!lifecycleHandler.isNullOrBlank()) {')
    expect(android).toMatch(/screen\.view\.presentedModalsFrontToBack\(\)\.firstOrNull \{ it\.blocksBackground \|\| it\.onRequestClose != null \}\s+if \(modal != null\) \{\s+modal\.requestClose\(reason = "back"\)\s+return/)
    expect(android).toContain('onRequestClose = if (requestClose.isNotBlank())')
    expect(android).toContain('craftNativeOptionalString(events.opt("onShow"))')
    expect(android).toContain('if (child is CraftNativeModalView)')
    expect(android).toContain('if (child.blocksBackground)')
    expect(android).toContain('screen.view.setChildStyle(this, style, resources.displayMetrics.density)')
    expect(android).toContain('private fun promoteModalOverlays(screen: Screen)')
    expect(android).toContain('promoteModalOverlays(screen)')
    expect(android).toContain('fun hasBlockingModalBelow(): Boolean')
    expect(android).toContain('override fun dispatchTouchEvent(event: MotionEvent): Boolean')
    expect(android).toContain('private var shieldedModalTouch = false')
    expect(android).toContain('for (child in presentedModalsFrontToBack())')
    expect(android).toContain('ordered.forEach { it.bringToFront() }')
    expect(android).toContain('if (modal.z != z) modal.z = z')
  })

  it('completes Modal dismissal only after the current native layer is released', () => {
    const iosModal = ios.slice(ios.indexOf('private final class CraftNativeModalView:'), ios.indexOf('final class CraftMapTapDelegate:'))
    const androidModal = android.slice(android.indexOf('internal class CraftNativeModalView('), android.indexOf('private data class LayoutBounds('))

    expect(iosModal).toMatch(/self\.restoreSheetContent\(controller\)\s+if self\.renderedVisible \{[\s\S]+?\} else \{\s+self\.completeDismissal\(self\.animationGeneration\)/)
    expect(iosModal).toMatch(/self\.isHidden = true\s+self\.transform = \.identity\s+self\.completeDismissal\(generation\)/)
    expect(iosModal).toMatch(/accessibilityViewIsModal = false\s+DispatchQueue\.main\.async \{ \[weak self\] in\s+guard let self, self\.animationGeneration == generation, !self\.renderedVisible,\s+self\.superview != nil else \{ return \}\s+self\.onDismissComplete\?\(\)/)
    expect(androidModal).toMatch(/private fun completeDismissal\(generation: Int\) \{\s+if \(animationGeneration != generation \|\| renderedVisible\) return\s+visibility = View.GONE[\s\S]+?if \(animationGeneration == generation && !renderedVisible && parent != null\) onDismissComplete\?\.invoke\(\)/)
    expect(iosModal).toContain('onDismissComplete = nil')
    expect(androidModal).toContain('onDismissComplete = null')
    expect(ios).toContain('let dismissed = nonEmptyHandler(events["onDismissComplete"])')
    expect(ios).toContain('self.send(type: "EVENT", payload: ["handlerName": dismissed, "nativeEvent": [:]])')
    expect(android).toContain('val dismissed = craftNativeOptionalString(events.opt("onDismissComplete"))')
    expect(android).toContain('send(screen, "EVENT", JSONObject().put("handlerName", dismissed).put("nativeEvent", JSONObject()))')
    expect(iosNativeUnitTests).toContain('func testModalDismissCompleteFollowsLayerReleaseAndSkipsStaleClosures()')
    expect(androidNavigationTest).toContain('fun backAndDismissalUseTheRenderedOverlayOrder()')
  })

  it('keeps pressable container disabled behavior aligned across hosts', () => {
    expect(ios).toContain('let disabled = props["disabled"] as? Bool == true')
    expect(ios).toContain('pressable.pressBaseOpacity = styleNumber(style["opacity"]) ?? 1')
    expect(ios).toContain('let alpha = pressable.pressBaseOpacity * (on ? pressable.pressActiveOpacity ?? 1 : 1)')
    expect(ios).toContain('pressable.pressActiveOpacity = disabled ? nil : (number(props["activeOpacity"]) ?? (type == "TouchableOpacity" ? 0.5 : nil))')
    expect(ios).toContain('pressable.pressUnderlayColor = type == "TouchableHighlight" && !disabled ? color(props["underlayColor"]) : nil')
    expect(ios).toContain('underlayShowHandlers[id]')
    expect(ios).toContain('underlayHideHandlers[id]')
    expect(android).toContain('screen.pressActiveOpacities[this] = craftNativeFiniteFloat(props, "activeOpacity", 0.5f)')
    expect(android).toContain('view.alpha = base * active')
    expect(android).toContain('screen.pressUnderlayColors[this]')
    expect(android).toContain('screen.pressUnderlayShowHandlers[view]')
    expect(android).toContain('screen.pressUnderlayHideHandlers[view]')
    expect(android).toContain('ColorDrawable(underlay)')
    expect(android).toContain('if ((handler.isNotBlank() || target != null || (type in setOf("TouchableOpacity", "TouchableHighlight", "Pressable") && hasPressLifecycle)) && !disabled)')
    expect(guide).toContain('`Pressable`')
  })

  it('does not advertise unsupported Pressable touch options', () => {
    const pressableProps = componentTypes.match(/export interface PressableProps extends ViewProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(pressableProps).toContain('onPressIn?: () => void')
    expect(pressableProps).toContain('onPressOut?: () => void')
    expect(pressableProps).not.toContain('hitSlop?:')
    expect(pressableProps).not.toContain('pressRetentionOffset?:')
    expect(pressableProps).not.toContain('android_ripple?:')
    expect(pressableProps).not.toContain('delayLongPress?:')
    expect(ios).not.toContain('hitSlop')
    expect(android).not.toContain('android_ripple')
  })

  it('wires pointer targeting into semantic boundaries and native regression tests', () => {
    const viewProps = componentTypes.match(/export interface ViewProps extends BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(viewProps).toContain('onLayout?: (event: LayoutEvent) => void')
    const baseProps = componentTypes.match(/export interface BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(baseProps).toContain('pointerEvents?: PointerEvents | null')
    expect(componentTypes).toContain("export type PointerEvents = 'auto' | 'none' | 'box-none' | 'box-only'")
    expect(ios).toContain('result.craftPointerEvents = CraftNativePointerEvents.resolve(props: props, style: style)')
    expect(iosFlatList).toContain('craftPointerHitTest(point, with: event)')
    expect(iosNativeUnitTests).toContain('testOverlayModesTargetSiblingsChildrenAndOwnBoxAndDispatchTheChosenAction')
    expect(iosNativeUnitTests).toContain('testModalShieldRemainsUnlessTheAuthorExplicitlyPassesThrough')
    expect(android).toContain('CraftNativePointers.configure(control, props, style,')
    expect(android).toContain('cancel.action = MotionEvent.ACTION_CANCEL')
  })

  it('keeps native Text selection aligned across hosts', () => {
    const textProps = componentTypes.match(/export interface TextProps extends BaseProps \{[\s\S]*?\n\}/)?.[0] ?? ''
    expect(textProps).toContain('numberOfLines?: number')
    expect(textProps).toContain('selectable?: boolean')
    expect(ios).toContain('CraftNativeSelectableTextView')
    expect(ios).toContain('isSelectable = true')
    expect(android).toContain('setTextIsSelectable(selectable)')
    expect(android).toContain('isFocusableInTouchMode = selectable')
    expect(navigationHome).toContain('testID="selectable-native-text" selectable')
    expect(iosNavigationUnitTests).toContain('testSelectableTextUsesNativeSelectionControl')
    expect(androidNavigationTest).toContain('selectableTextUsesNativeTextSelection')
    expect(guide).toContain('Native `Text` accepts `selectable`')
  })

  it('delivers Pressable press-in and press-out callbacks on both hosts', () => {
    expect(ios).toContain('events["onPressIn"]')
    expect(ios).toContain('events["onPressOut"]')
    expect(ios).toContain('private func updatePressFeedback')
    expect(ios).toContain('viewPressFeedback')
    expect(android).toContain('val pressInHandler = craftNativeEventName(events, "onPressIn")')
    expect(android).toContain('val pressOutHandler = craftNativeEventName(events, "onPressOut")')
    expect(android).toContain('screen.pressInHandlers[view]')
    expect(android).toContain('screen.pressOutHandlers[view]')
  })

  it('shows a press under the finger for anything that can be pressed, on both hosts', () => {
    // A press handler alone got nothing: a tappable row was silent when
    // touched. On UIKit a Pressable dimmed only in viewPressed, after the
    // finger had lifted; the zero-delay recognizer was installed only for
    // onPressIn/onPressOut or an underlay. Android gave a plain view with
    // onPress a click listener and nothing else (#538).
    expect(ios).toContain('private func updatePressFeedback(_ pressIn: String?, _ pressOut: String?, shown: Bool, for view: UIView) {')
    expect(ios).toContain('guard watched || (shown && pressable) else {')
    expect(ios).toContain('shown: !disabled && feedback as? Bool != false && feedback as? String != "none",')
    expect(ios).toContain('case .began: pressFeedbackBegan(on: view, at: sender.location(in: view))')
    // A row is covered, not dimmed: the label colour at 12%, in its corners.
    expect(ios).toContain('highlight.backgroundColor = UIColor.label.withAlphaComponent(0.12).resolvedColor(with: view.traitCollection).cgColor')
    expect(ios).toContain('highlight.cornerRadius = view.layer.cornerRadius')
    // In something that scrolls it waits, and a flick never shows it.
    expect(ios).toContain('static let pressFeedbackScrollDelay: TimeInterval = 0.1')
    expect(ios).toContain('guard pressed else { return }')
    // A control or a pressable view inside it shows the touch instead.
    expect(ios).toContain('if current is UIControl || pressFeedbackViews.contains(ObjectIdentifier(current)) { return false }')
    // And nothing is flashed after the fact any more.
    expect(ios).not.toContain('UIView.animate(withDuration: 0.1, animations: { pressable.alpha = pressable.pressBaseOpacity * activeOpacity }) { _ in')
    // Android: the platform's own pressed state draws it, which already
    // holds back inside a scrolling container.
    expect(android).toContain('internal class CraftNativePressHighlight(val color: Int, val radius: Float) : android.graphics.drawable.RippleDrawable(')
    expect(android).toContain('applyPressHighlight(control, style, craftNativePressFeedback(props))')
    expect(android).toContain('val color = Color.argb(31, Color.red(label), Color.green(label), Color.blue(label))')
    expect(android).toContain('if (current?.color == color && current.radius == radius) return')
    expect(android).toContain('screen.pressActiveOpacities[this] = craftNativeFiniteFloat(props, "activeOpacity", 0.5f)')
    for (const name of [
      'testAPressableViewIsHighlightedWhileItIsTouched',
      'testATouchInsideAScrollViewWaitsToSeeWhetherItIsAScroll',
      'testOnlyWhatIsUnderTheFingerShowsTheTouch',
    ]) expect(iosLayoutUnitTests).toContain(`func ${name}(`)
    expect(androidNavigationTest).toContain('fun aViewThatCanBePressedShowsThePlatformsHighlightUnderTheFinger()')
    expect(guide).toContain('`pressFeedback={false}` turns it off for a view')
  })

  it('pads a TextInput placeholder once, scales a Picker default font once and names a presented sheet on iOS', () => {
    // UIKit's placeholderRect asks textRect, which has taken the padding:
    // insetting the bounds as well began the hint a second padding in (#540).
    expect(ios).not.toContain('super.placeholderRect(forBounds: bounds.inset(by: padding))')
    expect(ios).toContain('override func placeholderRect(forBounds bounds: CGRect) -> CGRect {\n        textRect(forBounds: bounds)')
    // textFont scales its default for the text size. The system's body
    // font is scaled already: handed in as the default it was scaled twice,
    // 149 pt at the largest accessibility size (#537). No default is one.
    expect(ios).toContain('handler: handler, font: textFont(style, default: .systemFont(ofSize: 17)),')
    expect(ios).not.toMatch(/textFont\([^\n]*default: \.preferredFont\(/)
    // The Modal's own view is hidden while its content is a sheet (#535).
    expect(ios).toContain('override var accessibilityLabel: String? {\n        didSet { nameSheet() }')
    expect(ios).toContain('view.accessibilityContainerType = accessibilityLabel == nil ? .none : .semanticGroup')
    for (const name of [
      'testATextInputsPlaceholderStartsWhereItsTextWill',
      'testAPickersTitleIsScaledForTextSizeOnce',
      'testAPresentedSheetCarriesItsModalsName',
    ]) expect(iosNativeUnitTests).toContain(`func ${name}(`)
  })

  it('makes a labelled view that holds controls a named group on iOS', () => {
    // One element whatever it held, and UIKit does not look inside an
    // element: a button in a labelled pager could not be reached (#536).
    expect(ios).toContain('private func holdsControls(_ view: UIView) -> Bool {')
    expect(ios).toContain('let group = role == "group"')
    expect(ios).toContain('&& view.accessibilityLabel != nil && !pressed && holdsControls(view))')
    expect(ios).toContain('|| controlledVideo || group')
    expect(iosNativeUnitTests).toContain('func testALabelledViewThatHoldsControlsIsANamedGroup(')
    expect(guide).toContain('labelled `View` that holds a control is a named group')
    expect(componentTypes).toContain("    | 'group'")
  })

  it('keeps TextInput text styles aligned across hosts', () => {
    expect(ios).toContain('field.defaultTextAttributes = inputTextAttributes(')
    expect(ios).toContain('textView.typingAttributes = attributes')
    expect(ios).toContain('updateAuxiliaryHandler(events["onSubmitEditing"], in: &submitHandlers, for: textView)')
    expect(ios).toContain('if text == "\\n", let handler = submitHandlers[ObjectIdentifier(textView)]')
    expect(ios).toContain('let nextKeyboard = keyboardType(props["keyboardType"])')
    expect(ios).toContain('if textView.keyboardType != nextKeyboard { textView.keyboardType = nextKeyboard }')
    expect(ios).toContain('case "numeric", "number-pad": return .numberPad')
    expect(ios).toContain('case "web-search": return .webSearch')
    expect(ios).toContain('case "visible-password": return .asciiCapable')
    expect(ios).toContain('let nextReturn = returnKeyType(props["returnKeyType"])')
    expect(ios).toContain('if textView.returnKeyType != nextReturn { textView.returnKeyType = nextReturn }')
    expect(ios).toContain('let nextSecure = props["secureTextEntry"] as? Bool == true')
    expect(ios).toContain('if textView.isSecureTextEntry != nextSecure { textView.isSecureTextEntry = nextSecure }')
    expect(android).toContain('configureTextStyle(this, style)')
    expect(android).toContain('"numeric", "number-pad" -> InputType.TYPE_CLASS_NUMBER')
    expect(android).toContain('"web-search" -> base or InputType.TYPE_TEXT_VARIATION_WEB_EDIT_TEXT')
    expect(android).toContain('"visible-password" -> base or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD')
    expect(android).toContain('if (autoFocusTurnedOn(craftNativeBoolean(props.opt("autoFocus"))) && !isFocused) post')
    expect(android).toContain('if (!isFocused) {\n                        requestFocus()')
    expect(android).toContain('reusableInput ?: CraftNativeTextField(this)')
    expect(android).toContain('setTextPreservingSelection(this, controlledValue)')
    expect(android).toContain('val controlledValue = props.opt("value") as? String')
    expect(android).toContain('(props.opt("defaultValue") as? String)?.let(::setText)')
    expect(android).toContain('(0 until text.length()).mapNotNull { text.opt(it) as? String }.joinToString("")')
    expect(android).toContain('(item.opt("label") as? String)?.takeIf { it.isNotEmpty() }')
    expect(android).toContain('(props.opt("title") as? String) ?: childText(children)')
    expect(android).toContain('mapNotNull { it as? String }')
    expect(android).toContain('when (props.opt("mode") as? String)')
    expect(android).toContain('hint = (props.opt("placeholder") as? String).orEmpty()')
    expect(android).toContain('(props.opt("placeholderTextColor") as? String)')
    expect(android).toContain('(props.opt("selectionColor") as? String)')
    expect(android).toContain('when (props.opt("keyboardType") as? String)')
    expect(android).toContain('when (props.opt("autoCapitalize") as? String)')
    expect(android).toContain('when (props.opt("returnKeyType") as? String)')
    expect(android).toContain('(props.opt("textContentType") as? String)?.takeIf { it.isNotBlank() }')
    expect(android).toContain('text = (props.opt("label") as? String) ?: childText(children)')
    expect(android).toContain('!props.isNull("defaultValue")')
    expect(android).toContain('screen.suppressedTextChanges.add(this)')
    expect(android).toContain('if (screen.suppressedTextChanges.remove(this@apply)) return')
    expect(android).toContain('screen.suppressedTextChanges.remove(it)')
    expect(android).toContain('val requestedValue = props.opt("value")')
    expect(android).toContain('else if (requestedChecked is Boolean)')
    expect(android).toContain('val tint = style.opt("tintColor") as? String')
    expect(android).toContain('craftNativeFiniteDouble(style, "lineHeight", Double.NaN)')
    expect(android).toContain('.takeIf { it.isFinite() }')
    expect(android).toContain('dp(it).toFloat() / view.textSize else 0f')
    expect(android).toContain('craftNativeFiniteDouble(style, "lineHeight", Double.NaN).takeIf { it.isFinite() }')
    expect(android).toContain('craftNativeFiniteDouble(style, "textShadowRadius", 0.0)')
    expect(android).toContain('craftNativeFiniteDouble(offset, "width", 0.0)')
    expect(android).toContain('craftNativeFiniteDouble(offset, "height", 0.0)')
    expect(android).toContain('field.setSelection(minOf(boundedStart, boundedEnd), maxOf(boundedStart, boundedEnd))')
    expect(ios).toContain('private var inputDrafts: [String: String] = [:]')
    expect(ios).toContain('inputDrafts[current.identity] ?? props["defaultValue"] as? String')
    expect(ios).toContain('inputIdentities[id].map { inputDrafts[$0] = textView.text ?? "" }')
  })

  it('normalizes numeric font weights for ordinary native text controls', () => {
    expect(ios).toContain('switch craftNativeFontWeight(style["fontWeight"])')
    expect(android).toContain('val fontWeight = craftNativeFontWeight(style.opt("fontWeight"))')
    expect(android).not.toContain('val fontWeight = style.opt("fontWeight") as? String')
  })

  it('restores UIKit TextInput accessibility values when authored metadata is removed', () => {
    expect(ios).toContain('private var authoredAccessibilityValues = Set<ObjectIdentifier>()')
    expect(ios).toContain('else if authoredAccessibilityValues.remove(id) != nil')
    expect(iosNativeUnitTests).toContain('XCTAssertNotEqual(field.accessibilityValue, "Custom value")')
    expect(iosNativeUnitTests).toContain('XCTAssertEqual(field.accessibilityValue, native.accessibilityValue)')
    expect(guide).toContain('removing that prop')
  })

  it('uses the shared 16-point default text size across hosts', () => {
    expect(ios).toContain('textFont(style, default: .systemFont(ofSize: 16))')
    expect(ios).toContain('field.font = textFont(style, default: .systemFont(ofSize: 16))')
    expect(ios).toContain('textView.font = textFont(style, default: .systemFont(ofSize: 16))')
    expect(android).toContain('craftNativeFiniteFloat(style, "fontSize", 16f)')
    expect(android).toContain('craftNativeFiniteFloat(style, "fontSize", 20f).coerceAtLeast(1f)')
  })

  it('keeps TextInput keyboard traits aligned across hosts', () => {
    expect(componentTypes).toContain('textContentType?: string')
    expect(componentTypes).toContain('autoComplete?: string')
    expect(componentTypes).not.toContain('passwordRules?: string')
    expect(componentTypes).not.toContain("| 'ascii-capable'")
    expect(componentTypes).not.toContain("| 'numbers-and-punctuation'")
    expect(componentTypes).not.toContain("| 'name-phone-pad'")
    expect(componentTypes).not.toContain("| 'twitter'")
    expect(ios).toContain('case "email-address": return .emailAddress')
    expect(ios).toContain('case "decimal-pad": return .decimalPad')
    expect(ios).toContain('case "done": return .done')
    expect(ios).toContain('case "join": return .join')
    expect(ios).toContain('case "route": return .route')
    expect(ios).toContain('case "continue": return .continue')
    expect(ios).toContain('case "emergency-call": return .emergencyCall')
    expect(ios).toContain('case "characters": return .allCharacters')
    expect(android).toContain('"email-address" -> base or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS')
    expect(android).toContain('"decimal-pad" -> InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL')
    expect(android).toContain('"done" -> EditorInfo.IME_ACTION_DONE')
    expect(android).toContain('"join", "route", "emergency-call" -> EditorInfo.IME_ACTION_GO')
    expect(android).toContain('"continue" -> EditorInfo.IME_ACTION_NEXT')
    expect(android).toContain('"givenname", "firstname" -> "personGivenName"')
    expect(android).toContain('"addresscity", "addresslevel2" -> "addressLocality"')
    expect(android).toContain('"creditcardnumber", "ccnumber" -> "creditCardNumber"')
    expect(android).toContain('if (autofillHint == null) setAutofillHints(*emptyArray()) else setAutofillHints(autofillHint)')
    expect(android).toContain('"characters" -> InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS')
    expect(ios).toContain('props["passwordRules"] as? String')
    expect(android).toContain('(props.opt("textContentType") as? String)?.takeIf { it.isNotBlank() }')
  })

  it('keeps blur and end-editing callbacks independent across hosts', () => {
    expect(ios).toContain('"nativeEvent": ["text": textView.text ?? ""]')
    expect(ios).toContain('"nativeEvent": ["text": sender.text ?? ""]')
    expect(android).toContain('val nativeEvent = JSONObject().put("text", text.toString())')
    expect(ios).toContain('updateAuxiliaryHandler(events["onBlur"], in: &blurHandlers, for: field)')
    expect(ios).toContain('updateAuxiliaryHandler(events["onEndEditing"], in: &endEditingHandlers, for: field)')
    expect(ios).toContain('if let handler = endEditingHandlers[id]')
    expect(android).toContain('val onBlur = craftNativeEventName(events, "onBlur")')
    expect(android).toContain('val onEndEditing = craftNativeEventName(events, "onEndEditing")')
    expect(android).toContain('screen.endEditingHandlers[view]?.let')
  })

  it('initializes uncontrolled text inputs from defaultValue only once', () => {
    expect(ios).toContain('defaultValue: previous?.view === textView')
    expect(ios).toContain('updateTextView(textView, value: (props["value"] as? String) ?? defaultValue, acknowledged: (props["mostRecentEventCount"] as? NSNumber)?.intValue)')
    expect(ios).toContain('else if previous?.view !== field {\n                updateField(field, value: inputDrafts[current.identity] ?? props["defaultValue"] as? String)')
    expect(android).toContain('(props.opt("defaultValue") as? String)?.let(::setText)')
    expect(guide).toContain('`defaultValue` initializes an uncontrolled')
  })

  it('keeps native capability and WebView fallback gates intact', () => {
    expect(ios).toContain('mutationProtocolVersion: 1')
    expect(android).toContain('mutationProtocolVersion: 1')
    expect(ios).toContain('Missing dist/native-screen.js')
    expect(android).toContain('Missing native-screen.js')
  })

  it('exposes mounted-view focus and viewport measurement without DOM access', () => {
    for (const host of [ios, android]) {
      expect(host).toContain('View')
      expect(host).toContain('VIEW_NOT_FOUND')
      expect(host).toContain('VIEW_NOT_MOUNTED')
      expect(host).toContain('UNSUPPORTED_TARGET')
      expect(host).toContain('coordinateSpace')
      expect(host).toContain('screenViewport')
    }
    expect(iosActions).toContain('"viewFocus", "viewMeasure"')
    expect(iosActions).toContain('"viewNonModalPresentation"')
    expect(android).toContain('viewFocus')
    expect(android).toContain('viewMeasure')
    expect(android).toContain('put("viewNonModalPresentation")')
    expect(ios).toContain('UIAccessibility.post(notification: .layoutChanged, argument: node.view)')
    expect(ios).toContain('"unit": "points"')
    expect(android).toContain('TYPE_VIEW_FOCUSED')
    expect(android).toContain('"unit", "dp"')
  })

  it('keeps non-modal placement in the measured screen viewport', () => {
    expect(ios).toContain('let viewport = view.bounds')
    expect(ios).toContain('same full screenViewport')
    expect(iosReadme).toContain('non-modal `left`/`top` placement use the same `screenViewport`')
    expect(android).toContain('same screenViewport origin')
    expect(androidReadme).toContain('non-modal absolute `left`/`top` placement use the same')
    expect(iosNavigationTest).toContain('screenViewport coordinates, not an implicit safe-area offset')
    expect(androidNavigationTest).toContain('screenViewport origin, not a second safe-area offset')
    expect(iosNativeUnitTests).toContain('testPopupMovedOutOfScrollViewKeepsLiveInputIdentityAndSelection')
    expect(iosNativeUnitTests).toContain('testPopupReparentingAcrossOpenCloseCyclesRetainsInputIdentity')
    expect(guide).toContain('Anchored overlays should remeasure their anchor after every `onLayout` callback')
    expect(guide).toContain('each ancestor `onScroll` event as placement invalidations')
    expect(iosReadme).toContain('host-neutral invalidation signals for')
    expect(androidReadme).toContain('host-neutral invalidation signals for')
    expect(androidReadme).toContain('enableHealthServices: true')
    expect(androidReadme).toContain('foreground service')
    expect(guide).toContain('Craft retains `ExerciseClient` in a foreground')
  })

  it('exposes screen-owned scrolling for mounted native scroll views', () => {
    expect(ios).toContain('case ("View", "scrollTo"):')
    expect(ios).toContain('scrollView.setContentOffset(target, animated: options?["animated"] as? Bool ?? false)')
    expect(android).toContain('"scrollTo" -> {')
    expect(android).toContain('scroll.scrollTo(')
    expect(iosActions).toContain('values.append("viewScroll")')
    expect(android).toContain('put("viewScroll")')
    expect(guide).toContain("nativeCall('View', 'scrollTo'")
    expect(guide).toContain('viewScroll')
  })

  it('restores a modal opener only while it remains mounted', () => {
    const iosCompletion = ios.slice(ios.indexOf('modal.onDismissComplete = {'), ios.indexOf('if visible, wasVisible != true { positionModals() }'))
    const androidCompletion = android.slice(android.indexOf('onDismissComplete = {'), android.indexOf('if (wasVisible != visible && (visible || wasVisible == true))'))

    expect(iosCompletion).toContain('!self.isLeavingScreen')
    expect(iosCompletion).toMatch(/if let \(restore, identity\) = self\.modalFocusRestore\.removeValue\(forKey: modalID\),\s+restore\.window != nil, self\.inputIdentities\[ObjectIdentifier\(restore\)\] == identity,\s+self\.firstResponder\(in: self\.view\) == nil \{\s+self\.lastFocusedInput = restore\s+self\.restoreFocus\(restore\)/)
    expect(androidCompletion).toMatch(/val target = focusToRestore\s+focusToRestore = null\s+if \(screen\.active\) \{\s+if \(visibleScreen === screen\)/)
    expect(androidCompletion).toMatch(/if \(restore\.isAttachedToWindow && restore\.isShown && screen\.protocolIds\[restore\] == identity && screen\.view\.findFocus\(\) == null\) \{\s+restore\.requestFocus\(\)/)
  })

  it('detaches Android picker callbacks without calling AdapterView click APIs', () => {
    expect(android).toContain('if (it !is android.widget.AdapterView<*>) it.setOnClickListener(null)')
    expect(android).toContain('released.filterIsInstance<Spinner>().forEach { it.onItemSelectedListener = null }')
    expect(androidNavigationTest).toContain('nativePickerCanBeDisposedWithoutAdapterViewClickCrash')
  })

  it('lets native dialog capabilities replace a preinstalled DOM fallback', () => {
    expect(ios).toContain("bridge.capabilities.indexOf('dialog') >= 0) {")
    expect(ios).not.toContain("bridge.capabilities.indexOf('dialog') >= 0 && !craft.dialog")
    expect(ios).toContain('__craftInstallNativeDialog = installNativeDialog')
    expect(androidShell).toContain("__stxNativeBridge.capabilities.indexOf('dialog') >= 0) {")
    expect(androidShell).not.toContain("__stxNativeBridge.capabilities.indexOf('dialog') >= 0 && !craft.dialog")
    expect(androidShell).toContain('__craftInstallNativeDialog = installNativeDialog')
    expect(android).toContain('__craftInstallNativeDialog === \'function\'')
  })

  function shortcutHost(capabilities = ['shortcuts', 'dialog']) {
    const anchor = ios.indexOf('var bridge = globalThis.__stxNativeBridge;')
    const start = ios.lastIndexOf('(function()', anchor)
    const end = ios.indexOf('        """)', anchor)
    expect(start).toBeGreaterThan(-1)
    expect(end).toBeGreaterThan(start)
    const messages: { type: string, id: string, payload: { module: string, method: string, args: unknown[], untimed: boolean } }[] = []
    const context = runInNewContext('globalThis', {
      __stxNativeBridge: {
        capabilities,
        capabilityProtocolVersion: 1,
        postMessage(raw: string) { messages.push(JSON.parse(raw)) },
      },
    })
    runInNewContext(ios.slice(start, end), context)
    return { context, messages }
  }

  it('executes native shortcut set and clear through timed capability requests', async () => {
    const { context, messages } = shortcutHost()
    const items = [{ type: 'saved', title: 'Saved' }]
    const set = context.craft.shortcuts.set(items)
    expect(messages[0]?.payload).toEqual({ version: 1, module: 'Shortcuts', method: 'set', args: [items], untimed: false })
    context.__stxNativeCallback(JSON.stringify({ type: 'API_RESPONSE', payload: { requestId: messages[0]!.id, data: { count: 1 } } }))
    expect(await set).toEqual({ count: 1 })
    const clear = context.craft.shortcuts.clear()
    expect(messages[1]?.payload.method).toBe('clear')
    expect(messages[1]?.payload.args).toEqual([])
    expect(messages[1]?.id).not.toBe(messages[0]?.id)
    context.__stxNativeCallback(JSON.stringify({ type: 'API_RESPONSE', payload: { requestId: messages[1]!.id, data: true } }))
    expect(await clear).toBe(true)
    expect(iosActions).toContain('values.append("shortcuts")')
  })

  it('keeps native shortcuts when older bundles install browser fallbacks and propagates errors', async () => {
    const { context, messages } = shortcutHost()
    context.craft.shortcuts = { extra: 42, set() { throw new Error('DOM fallback') }, clear() { return false } }
    const request = context.craft.shortcuts.set(null)
    // An unrelated event must not consume the one-shot response listener.
    context.__stxNativeCallback(JSON.stringify({ type: 'CRAFT_EVENT', payload: { requestId: messages[0]!.id } }))
    context.__stxNativeCallback(JSON.stringify({ type: 'API_ERROR', payload: { requestId: messages[0]!.id, code: 'INVALID_ARGUMENT', message: 'Invalid shortcuts' } }))
    await expect(request).rejects.toMatchObject({ code: 'INVALID_ARGUMENT', message: 'Invalid shortcuts' })
    expect(context.craft.shortcuts.extra).toBe(42)
    const circular: unknown[] = []
    circular.push(circular)
    await expect(context.craft.shortcuts.set(circular)).rejects.toThrow()
    expect(messages).toHaveLength(1)
  })

  it('keeps dialogs untimed and does not invent shortcuts support on other hosts', async () => {
    const { context, messages } = shortcutHost(['dialog'])
    expect(context.craft.shortcuts).toBeUndefined()
    const request = context.craft.dialog.confirm({ title: 'Continue?' })
    expect(messages[0]?.payload.module).toBe('Dialog')
    expect(messages[0]?.payload.untimed).toBe(true)
    context.__stxNativeCallback(JSON.stringify({ type: 'API_RESPONSE', payload: { requestId: messages[0]!.id, data: true } }))
    expect(await request).toBe(true)
    expect(guide).toContain('iOS home-screen quick actions')
    const app = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    const launch = app.slice(app.indexOf('if let shortcut = launchOptions?'), app.indexOf('func application(_ application: UIApplication, performActionFor'))
    expect(launch).toContain('CraftEventManager.shared.handleShortcut(shortcut)')
    expect(launch).toContain('return false')
  })

  it('keeps missing browser globals actionable on both native hosts', () => {
    for (const host of [ios, androidShell]) {
      expect(host).toContain("unavailable('URL'")
      expect(host).toContain("unavailable('URLSearchParams'")
      expect(host).toContain("unavailable('TextEncoder'")
      expect(host).toContain('is not available on a native screen')
    }
    expect(guide).toContain('URLSearchParams')
    expect(guide).toContain('TextEncoder')
    expect(guide).toContain('encodeURIComponent')
  })

  it('preserves Android native launch query parameters like iOS', () => {
    expect(androidShell).toContain('val path = uri.encodedPath?.takeIf { it.isNotBlank() } ?: "/"')
    expect(androidShell).toContain('val query = uri.encodedQuery?.takeIf { it.isNotBlank() }?.let { "?$it" } ?: ""')
    expect(androidShell).toContain('(path + query).takeIf { match(it) != null }')
  })

  it('keeps native deep links inside the exact configured site origin', () => {
    expect(iosHybrid).toContain('let siteScheme = site?.scheme?.lowercased(), scheme == siteScheme')
    expect(iosHybrid).toContain('url.port == site?.port')
    expect(androidShell).toContain('"${uri.scheme?.lowercase()}://${uri.host?.lowercase()}$port"')
    expect(androidShell).toContain('"${scheme}://${uri.host?.lowercase()}$port" != origin')
  })

  it('refreshes Android navigation button tints when appearance changes', () => {
    expect(androidShell).toContain('private val navButtonSpecs = mutableMapOf<TextView, JSONObject>()')
    expect(androidShell).toContain('navButtonSpecs.forEach { (view, spec) -> applyNavButtonTint(view, spec, dark) }')
    expect(androidShell).toContain('private fun navButtonTint(button: JSONObject, dark: Boolean): Int')
    expect(androidShell).toContain('navButtonSpecs[view] = button')
  })

  it('validates Android native route tables before generation', () => {
    expect(androidBuilder).toContain('function validateNativeRouteConfig(config: CraftAndroidConfig): void')
    expect(androidBuilder).toContain('validateNativeRouteConfig(config)')
    expect(androidBuilder).toContain('every tab must be a native screen')
    expect(androidBuilder).toContain('the app must start on a native screen')
  })

  it('preserves plus signs in Android native path parameters', () => {
    expect(androidShell).toContain('params.put(expected.removePrefix(":"), Uri.decode(parts[index]))')
    expect(androidShell).toContain('decode(pair.substringAfter(\'=\', "").replace(\'+\', \' \'))')
  })

  it('preserves plus signs in Android native query keys', () => {
    expect(androidShell).toContain('val key = Uri.decode(pair.substringBefore(\'=\'))')
    expect(androidShell).toContain('decode(pair.substringAfter(\'=\', "").replace(\'+\', \' \'))')
  })

  it('keeps per-screen navigation backgrounds aligned across native hosts', () => {
    expect(ios).toContain('screenBackgroundColor = color(options["backgroundColor"])')
    expect(android).toContain('private fun applyScreenBackground(screen: Screen)')
    expect(android).toContain('screen.options.opt("backgroundColor")')
    expect(android).toContain('ContextCompat.getColor(this, R.color.background)')
    expect(androidChrome).toContain('private var screenBackgroundColor: Int? = null')
    expect(androidChrome).toContain('screenBackgroundColor = options.opt("backgroundColor")')
    expect(androidChrome).toContain('val background = screenBackgroundColor ?: ContextCompat.getColor(context, R.color.background)')
    expect(androidChrome).toContain('largeTitleView.setBackgroundColor(background)')
    expect(androidReadme).toContain('each screen may also set `backgroundColor`')
    expect(guide).toContain('Both native hosts also accept `backgroundColor`')
    expect(iosReadme).toContain('The `backgroundColor` navigation option is shared with the Android native host')
  })

  it('requests local notification permission on Android without requiring Firebase push', () => {
    expect(androidCapabilities).toContain('pendingNotificationPermission')
    expect(androidCapabilities).toContain('ActivityCompat.requestPermissions(host, arrayOf(Manifest.permission.POST_NOTIFICATIONS), CRAFT_NATIVE_NOTIFICATION_PERMISSION_REQUEST)')
    expect(androidCapabilities).toContain('if (granted) schedule(notification)')
    expect(android).toContain('capabilities.onNotificationPermissions(requestCode)')
  })

  it('does not recenter native maps on every reconciliation', () => {
    expect(ios).toContain('private var initialCameraKey: String?')
    expect(ios).toContain('if let region = Self.region(props["region"])')
    expect(ios).toContain('else if let initial = Self.region(props["initialRegion"])')
    expect(ios).toContain('Self.overlayKey(markers: nextMarkers.mapValues { $0.coordinate }, polylines: nextPolylines.mapValues { $0.coordinates }, polygons: nextPolygons.mapValues { $0.coordinates })')
    expect(ios).toContain('let polygonKey = polygons.keys.sorted().compactMap')
    expect(ios).toContain('return "m[\\(markerKey)]p[\\(polylineKey)]g[\\(polygonKey)]"')
    expect(android).toContain('private var initialCameraKey: String? = null')
    expect(android).toContain('val explicitRegion = region(pendingProps.optJSONObject("region"))')
    expect(android).toContain('val initialRegion = region(pendingProps.optJSONObject("initialRegion"))')
    expect(android).toContain('val key = "fit:${overlayKey(nextMarkers, nextPolylines, nextPolygons)}:${pendingProps.optJSONObject("edgePadding")}"')
    expect(android).toContain('if (fitToBounds(animated)) initialCameraKey = key')
    expect(android).toContain('override fun onSizeChanged(width: Int, height: Int, oldWidth: Int, oldHeight: Int)')
    expect(guide).toContain('an `initialRegion` applied once')
  })

  it('keeps explicit map regions distinct from padded fit-to-bounds framing', () => {
    expect(android).toContain('moveCamera(explicitRegion, padding = 0)')
    expect(android).toContain('moveCamera(initialRegion, padding = 0)')
    expect(android).toContain('private fun moveCamera(bounds: LatLngBounds, padding: Int = 24)')
    expect(android).toContain('CameraUpdateFactory.newLatLngBounds(bounds, padding)')
    expect(guide).toContain('Explicit regions use the')
    expect(guide).toContain('only `fitToBounds` adds framing padding')
  })

  it('keeps native teardown isolated from the WebView fallback', () => {
    // Native routes own their timers, image requests, capability requests, and
    // observers. A route must release those resources when it disappears, but
    // the fallback path remains a separate WebView host in the app shell.
    for (const marker of [
      'imageTasks.values.forEach { $0.cancel() }',
      'pendingCapabilityDeadlines.values.forEach { $0.cancel() }',
      'CraftNativeScriptThread.run { timers.pending.values.forEach { $0.cancel() } }',
      'pendingCapabilityRequests.forEach { CraftNativeActions.cancel(requestToken: $0) }',
      'lifecycleObservers.forEach(NotificationCenter.default.removeObserver)',
      'CraftNativeScriptThread.run(label: "unmount \\(route)") {',
      'storageLifetime.unmount { context.objectForKeyedSubscript("__stxNativeUnmount")?.call(withArguments: []) }',
      'let inStack = navigationController?.viewControllers.contains(where: { $0 === self }) ?? false',
      'if !inStack {',
    ]) expect(ios, `${marker} missing from iOS teardown`).toContain(marker)
    expect(ios).toMatch(/self\.disposeRuntime\(\)\s+navigation\.setViewControllers/)

    for (const marker of [
      'screen.capabilityTimeouts.values.forEach(capabilityHandler::removeCallbacks)',
      'screen.pendingCapabilities.forEach(capabilities::cancel)',
      'screen.close {',
      'imageJobs.values.forEach { it.cancel(true) }',
      'imageExecutor.shutdownNow()',
      'capabilities.close()',
      'globalThis.__stxNativeUnmount && globalThis.__stxNativeUnmount()',
      'teardown.addListener',
    ]) expect(android, `${marker} missing from Android teardown`).toContain(marker)

    expect(ios).toContain('showError("Missing dist/native-screen.js. Compile a .stx screen with `stx native compile` first.")')
    expect(android).toContain('showError("Missing native-screen.js. Build with --native-bundle after compiling STX.")')
    expect(ios).not.toContain('WKWebView')
    expect(android).not.toContain('WebView(')
    expect(android).toContain('closeScreen(removed) {\n                            if (screens === stack && stack.lastOrNull() === previous) openScreen(route, payload.optJSONObject("params") ?: JSONObject())')
    expect(iosNavigationScript).toContain("source.includes('__stxNativeUnmount') || source.includes('mutationProtocolVersion')")
    expect(androidNavigationScript).toContain("source.includes('__stxNativeUnmount') || source.includes('mutationProtocolVersion')")
  })

  it('releases iOS UIKit delegates and targets on permanent node disposal', () => {
    expect(ios).toContain('if !preservingInputDrafts {')
    expect(ios).toContain('if let textView = node.view as? UITextView { textView.delegate = nil }')
    expect(ios).toContain('(node.view as? CraftNativePickerView)?.detach()')
    expect(ios).toContain('if let scroll = node.view as? UIScrollView { scroll.delegate = nil }')
    expect(ios).toContain('(node.view as? UIControl)?.removeTarget(self, action: nil, for: .allEvents)')
  })

  it('keeps iOS FlatList recycle cleanup separate from permanent teardown', () => {
    expect(iosFlatList).toContain('func resetForTeardown()')
    expect(iosFlatList).toContain('onFittingHeightChanged = nil')
    expect(iosFlatList).toContain('delegate = nil')
    expect(iosFlatList).toContain('nativeRefreshControl.removeTarget(self, action: nil, for: .allEvents)')
    expect(ios).toContain('if !preservingInputDrafts { list.resetForTeardown() }')
    expect(ios).toContain('flatListRecycled.removeValue(forKey: listKey)?.values.forEach { forgetHandlers($0) }')
    expect(ios).toContain('private func disposeRenderedTree()')
    expect(ios).toContain('disposeRenderedTree()')
  })

  it('keeps responsive layout events aligned across hosts', () => {
    expect(ios).toContain('events["onLayout"]')
    expect(ios).toContain('lastLayoutFrames[id] != frame')
    expect(ios).toContain('private func layoutFrame(of view: UIView) -> CGRect')
    expect(ios).toContain('view.craftLayoutStyle = .empty\n        // Detaching a retained child must invalidate')
    expect(ios).toContain('invalidateMeasurements()\n    }\n\n    /// Forgets measured sizes')
    expect(ios).toContain('guard !CATransform3DIsIdentity(view.layer.transform) else { return view.frame }')
    expect(ios).toContain('let frame = layoutFrame(of: node.view)')
    expect(ios).toContain('if !applied.isEmpty {')
    expect(ios).toContain('scheduleLayoutEvents()')
    expect(ios).toContain('isEffectivelyVisible(node.view)')
    expect(ios).toContain('if current.isHidden { return false }')
    // A key is a node's own, or a lone wrapped child's: never a sibling-
    // dependent descendant's, which rebuilt whole subtrees when it toggled.
    expect(ios).toContain('guard children.count == 1, let only = children.first as? [String: Any] else { return nil }')
    expect(ios).not.toContain('if let nested = explicitKey(child, props: childProps) { return nested }')
    expect(android).toContain('private fun authoredKey(node: JSONObject, props: JSONObject): String?')
    expect(android).not.toContain('authoredKey(child, childProps)')
    expect(android).toContain('craftNativeEventName(events, "onLayout")')
    expect(android).toContain('lastLayoutBounds[view] != bounds')
    expect(android).toContain('ViewTreeObserver.OnPreDrawListener')
    expect(android).toContain('observer.removeOnPreDrawListener(this)')
    expect(android).toContain('observer.addOnPreDrawListener(listener)')
    expect(android).toContain('screen.view.postOnAnimation { if (screen.active) emitLayoutEvents(screen) }')
    expect(android).toContain('screen.view.forceLayout()')
    expect(android).toContain('parent.forceLayout()')
    expect(android).toContain('is CraftNativeScrollView')
    expect(android).toContain('View.OnLayoutChangeListener')
    expect(android).toContain('view.addOnLayoutChangeListener(listener)')
    expect(android).toContain('view.removeOnLayoutChangeListener(listener)')
    expect(android).toContain('control.onLayoutChanged = { if (screen.active) emitLayoutEvents(screen) }')
    expect(android).toContain('private fun invalidateMeasurements()')
    expect(android).toContain('memos.clear()')
    expect(android).toContain('lastProbe.clear()')
    expect(android).toContain('fun invalidateMeasurementAncestors(start: ViewParent?)')
    expect(android).toContain('is CraftNativeKeyboardAvoidingView -> ancestor.content.invalidateMeasurements()')
    expect(android).toContain('is CraftNativeScrollView -> ancestor.invalidateContentLayout()')
    expect(android).toContain('invalidateMeasurementAncestors(parent)')
    expect(android).toContain('override fun onViewAdded(child: View)')
    expect(android).toContain('val parentBeforeRemoval = parent')
    expect(android).toContain('released.filterIsInstance<CraftNativeFlexLayout>().forEach { it.onLayoutChanged = null }')
    expect(ios).toContain('"nativeEvent": ["layout": [')
    expect(android).toContain('.put("layout", JSONObject()')
    expect(navigationHome).toContain('testID="hidden-layout-child" @layout="captureHiddenLayout()"')
    expect(navigationHome).toContain('testID="layout-transform" @layout="captureTransformedLayout($event)"')
    expect(iosNavigationTest).toContain('Hidden layout events: 0')
    expect(iosNavigationTest).toContain('Transformed layout width: 100')
    expect(androidNavigationTest).toContain('hidden-layout-status", "Hidden layout events: 0"')
    expect(androidNavigationTest).toContain('layout-transform-status", 100.0')
  })

  it('rebinds Android targeted style mutations to the parent layout', () => {
    expect(android).toContain('val nodeViews = mutableMapOf<String, View>()')
    expect(android).toContain('val nodePaths = mutableMapOf<String, String>()')
    expect(android).toContain('private fun drawnTarget(screen: Screen, id: String): String?')
    expect(android).toContain('current = screen.mutations.parentId(current)')
    expect(androidMutation).toContain('fun parentId(id: String): String? = nodes[id]?.parent')
    expect(android).toContain('val path = screen.nodePaths[target] ?: return false')
    expect(android).toContain('makeView(screen, document, path, screen.controls, inheritedFontFamily = screen.inheritedFontFamilies[target])')
    expect(android).toContain('val updated = screen.nodeViews[target] ?: return false')
    expect(android).toContain('updateParentLayoutStyle(updated, craftNativeComponentLayoutStyle(document))')
    expect(android).toContain('view.forceLayout()\n        view.requestLayout()\n        while (parent != null)')
    expect(android).toContain('parent.setChildStyle(view, style, resources.displayMetrics.density)')
    expect(android).toContain('parent.requestLayout()')
    expect(android).toContain('(parent as? View)?.let')
    expect(android).toContain('screen.view.setChildStyle(tree, craftNativeComponentLayoutStyle(document), resources.displayMetrics.density)')
    expect(android).toContain('A reused View may still carry a')
    expect(android).toContain('val requestedChecked = props.opt("checked")')
    expect(android).toContain('else if (requestedChecked is Boolean)')
    expect(android).not.toContain('(child.layoutParams?.width ?: ViewGroup.LayoutParams.WRAP_CONTENT).takeIf { it >= 0 }')
    expect(android).not.toContain('(child.layoutParams?.height ?: ViewGroup.LayoutParams.WRAP_CONTENT).takeIf { it >= 0 }')
  })

  it('rejects non-finite Android view dimensions before pixel conversion', () => {
    expect(android).toContain('val width = craftNativeFiniteDouble(style, "width", Double.NaN)')
    expect(android).toContain('val height = craftNativeFiniteDouble(style, "height", Double.NaN)')
    expect(android).toContain('val margin = craftNativeFiniteDouble(style, "margin", 0.0)')
    expect(android).toContain('dp(craftNativeFiniteDouble(style, "marginLeft", horizontal))')
    expect(android).toContain('dp(craftNativeFiniteDouble(style, "marginBottom", vertical))')
  })

  it('keeps the native root inside each host safe area', () => {
    expect(ios).toContain('view.safeAreaLayoutGuide.topAnchor')
    expect(ios).toContain('view.safeAreaLayoutGuide.bottomAnchor')
    expect(ios).toContain('if rootStyle["flex"] == nil, rootStyle["height"] == nil { rootStyle["flex"] = 1 }')
    expect(android).toContain('setOnApplyWindowInsetsListener(root)')
    expect(android).toContain('import android.graphics.Bitmap')
    expect(android).toContain('import androidx.core.view.WindowCompat')
    expect(android).toContain('WindowInsetsCompat.Type.systemBars()')
    expect(ios).toContain('private final class CraftNativeSafeAreaView: CraftNativeFlowView')
    expect(ios).toContain('private func layoutFlex(')
    expect(ios).toContain('private func layoutGrid(')
    expect(ios).toContain('let contentPadding = effectivePadding')
    expect(ios).toContain('safeArea.setSafeAreaEdges(props["edges"])')
    expect(ios).toContain('let bottomEdgeToEdge = fullEdgeToEdge || tabbedScroll')
    expect(ios).toContain('tabBar.window === window')
    expect(ios).toContain('abs(viewport.maxY - rootStack.bounds.maxY) < 0.5')
    expect(iosLayoutUnitTests).toContain('testTabbedScrollExtendsBehindTheBarAndInsetsItsLastRowOnce')
    expect(iosLayoutUnitTests).toContain('testSheetOverTabsKeepsItsOwnHomeIndicatorSafeArea')
    expect(android).toContain('fun setWindowSafeInsets(left: Int, top: Int, right: Int, bottom: Int)')
    expect(android).toContain('// Appearance/configuration changes can arrive while this screen is')
    expect(android).toContain('updateSafeAreaInsets(screen)\n        updateSafeAreaViews()')
    expect(android).toContain('updateSafeAreaViews()')
    expect(android).toContain('if (safeRoot) 0 else windowSafeInsets[0]')
    expect(android).toContain('if (type == "SafeAreaView") setSafeAreaEdges(props.optJSONArray("edges"))')
    expect(android).toContain('else setWindowSafeInsets(0, 0, 0, 0)')
    expect(android).toContain('view.requestLayout()')
    expect(android).toContain('view.post { screens.lastOrNull()?.takeIf { it.active }?.let(::emitLayoutEvents) }')
    expect(ios).toContain('UIResponder.keyboardWillChangeFrameNotification')
    expect(ios).toContain('self.additionalSafeAreaInsets.bottom = globalInset')
    expect(iosLayoutUnitTests).toContain('testKeyboardFrameUpdatesAndRestoresTheAdditionalSafeArea')
    expect(iosReadme).toContain("Keyboard frame changes update the native controller's additional safe area")
    expect(navigationHome).toContain('<SafeAreaView testID="root" :edges="safeAreaBottomOnly() ? [\'bottom\'] : [\'top\', \'bottom\']"')
    expect(iosNavigationTest).toContain('testSafeAreaEdgesUpdateTheNativeRootWithoutRecreatingItsScrollView')
    expect(androidNavigationTest).toContain('safeAreaInsetsPreserveAuthoredPaddingWhenRetained')
    expect(androidNavigationTest).toContain('Removing the top edge did not remove the window inset')
  })

  it('lets both hosts use the shared tree ABI for definite simple containers and fall back otherwise', () => {
    expect(ios).toContain('craft_native_layout_tree')
    expect(ios).toContain('private func sharedDirectFrames(')
    expect(ios).toContain('private func sharedTreeFrames(')
    expect(ios).toContain('fileprivate func sharedTreeNode(')
    expect(ios).toContain('input.grid = node.grid ? 1 : 0')
    expect(ios).toContain('input.gridColumns = UInt32(max(1, node.gridColumns))')
    expect(ios).toContain('!grid, !reverse, !wrapReverse')
    expect(ios).toContain('flexWrap: wrap ? 1 : 0')
    expect(ios).toContain('let mainGap = direction == .horizontal ? (columnGap ?? gap) : (rowGap ?? gap)')
    expect(ios).toContain('root.rowGap = Float(max(0, rowGap ?? 0))')
    expect(ios).toContain('root.columnGap = Float(max(0, columnGap ?? 0))')
    expect(ios).toContain('width: length(style.width, base: contentWidth)')
    expect(ios).toContain('if place, flow.count == children.count, let shared = sharedDirectFrames(flow, width: width, height: height)')
    expect(ios).toContain('frames = shared')
    expect(ios).toContain('sharedTree.nodes.count > flow.count + 1')
    expect(ios).toContain('|| reverse || wrapReverse || gridAutoRows != nil || gridRows != nil')
    expect(ios).toContain('offset.x - parentFrame.x')
    expect(ios).toContain('CraftNativeTreeLayoutBridge.treeFrames(root: root, width: width, height: height)')
    expect(ios).toContain('craft_native_layout_tree_v2')
    expect(ios).toContain('craft_native_layout_tree_v3')
    expect(ios).toContain('craft_native_layout_tree_v4')
    expect(ios).toContain('private static func treeFramesV2(')
    expect(ios).toContain('private static func treeFramesV4(')
    expect(ios).toContain('input.reverse = (node.reverse ? 1 : 0) | (node.wrapReverse ? 2 : 0)')
    expect(ios).toContain('containsWrapReverse')
    expect(ios).toContain('containsGridAutoRows')
    expect(ios).toContain('input.gridAutoRows = node.gridAutoRows.map')
    expect(ios).toContain('let frameCount = output.count')
    expect(ios).toContain('childFrames.allSatisfy')
    expect(ios).toContain('function(\n                        Float(width), Float(height)')
    // Older runtimes and unsupported styles must retain the host algorithm.
    expect(ios).toContain('guard let function')
    expect(ios).toContain('return nil')
    expect(android).toContain('private fun sharedDirectFrames(')
    expect(android).toContain('private fun sharedTreeFrames(entries: List<Entry>, width: Int, height: Int): SharedTreeResult?')
    expect(android).toContain('private data class SharedTreeResult(')
    expect(android).toContain('grid = nested?.grid ?: false')
    expect(android).toContain('putEnum(base, 28, if (node.grid) 1 else 0)')
    expect(android).toContain('putEnum(base, 29, node.gridColumns)')
    expect(android).toContain('if (explicitRowsAware) putEnum(base, 34, node.gridRows ?: 0)')
    expect(android).toContain('CraftNative.layoutTree(width.toFloat(), height.toFloat(), nodeData, treeMeta)')
    expect(android).toContain('CraftNative.layoutTreeV2(width.toFloat(), height.toFloat(), nodeData, treeMeta)')
    expect(android).toContain('CraftNative.layoutTreeV3(width.toFloat(), height.toFloat(), nodeData, treeMeta)')
    expect(android).toContain('CraftNative.layoutTreeV4(width.toFloat(), height.toFloat(), nodeData, treeMeta)')
    expect(android).toContain('}) ?: return null')
    expect(android).toContain('return lines.flatMap { it.entries }')
    expect(android).toContain('val fields = when {')
    expect(android).toContain('autoRowsAware -> 34')
    expect(android).toContain('if (fields >= 33) putEnum(base, 32, (if (node.reverse) 1 else 0) or (if (node.wrapReverse) 2 else 0))')
    expect(android).toContain('put(base, 33, sharedLength(node.gridAutoRows, contentHeight))')
    expect(android).toContain('if (sharedTree != null && (sharedTree.nodes.size > sharedEntries.size + 1 || grid || reverse || wrapReverse || gridAutoRows != null || gridRows != null))')
    expect(android).toContain('val parentOffset = sharedTree.parents[index] * 4')
    expect(android).toContain('if (sharedFrames != null)')
    expect(android).toContain('return null')
    expect(android).toContain('independent row and column gaps')
    expect(android).not.toContain('if (wrap && abs(rowGap - columnGap) > 0.0001f) return null')
    expect(android).toContain('putEnum(base, 18, if (root && wrap) 1 else 0)')
    expect(android).toContain('val sharedEntries = if (wrap) lines.flatMap { it.entries } else lines[0].entries')
    expect(android).toContain('if (grid) {')
    expect(nativeLayout).toContain('test "lays out nested flat trees with absolute descendant frames"')
    expect(nativeLayout).toContain('try std.testing.expectEqual(@as(f32, 14), frames[3].x)')
    expect(nativeLayout).toContain('test "keeps independent row and column gaps in wrapped flex"')
    expect(navigationHome).toContain('testID="independent-gap-wrap"')
    expect(iosNavigationTest).toContain('column gap was not shared through the native layout ABI')
    expect(androidNavigationTest).toContain('row gap was not shared through the native layout ABI')
    expect(androidNavigationTest).toContain('val started = chrome.onTabSwipeStart?.invoke(deltaX, startX, y) == true')
    expect(androidNavigationTest).toContain('chrome.onTabSwipeMove?.invoke(deltaX * fraction)')
    expect(androidNavigationTest).toContain('chrome.onTabSwipeEnd?.invoke(deltaX, false)')
    expect(androidNavigationTest).toContain('val rootScroll = findType(rootHost, ScrollView::class.java)')
    expect(androidNavigationReadme).toContain('resolves the underlying `ScrollView` through')
    expect(androidNavigationTest).toContain('22.0 * density')
    expect(androidNavigationTest).toContain('18.0 * density')
    expect(androidNavigationTest).toContain('36.0 * density')
    expect(androidNavigationTest).toContain('26.0 * density')
    expect(androidNavigationTest).toContain('52.0 * density')
    expect(androidNavigationTest).toContain('110.0 * density')
    expect(androidNavigationReadme).toContain('fractional Android densities')
    expect(navigationHome).toContain('testID="nested-shared-column"')
    expect(navigationHome).toContain('testID="nested-percent-child"')
    expect(navigationHome).toContain('testID="nested-grid"')
    expect(navigationHome).toContain('testID="nested-grid-third"')
    expect(navigationHome).toContain('testID="nested-reverse-parent"')
    expect(navigationHome).toContain('flexDirection":"column-reverse"')
    expect(navigationHome).toContain('testID="nested-wrap-reverse-parent"')
    expect(navigationHome).toContain('flexWrap":"wrap-reverse"')
    expect(iosNavigationTest).toContain('nested percentage width used the outer parent')
    expect(androidNavigationTest).toContain('nested percentage height used the outer parent')
    expect(iosNavigationTest).toContain('nested column gap was not preserved')
    expect(androidNavigationTest).toContain('nested row gap was not preserved')
    expect(iosNavigationTest).toContain('nested grid columns were not shared through the tree ABI')
    expect(androidNavigationTest).toContain('nested grid rows were not shared through the tree ABI')
    expect(iosNavigationTest).toContain('nested reverse flow did not use the shared v2 tree ABI')
    expect(androidNavigationTest).toContain('nested reverse flow did not use the shared v2 tree ABI')
    expect(iosNavigationTest).toContain('nested wrap-reverse flow did not use the shared v3 tree ABI')
    expect(androidNavigationTest).toContain('nested wrap-reverse flow did not use the shared v3 tree ABI')
  })

  it('resolves omitted nested flex-shrink from the containing axis on both hosts', () => {
    expect(ios).toContain('parentDirection == .horizontal')
    expect(android).toContain('defaultFlexShrink(it, parentDirection == 0)')
    expect(navigationHome).toContain('testID="nested-shrink-row-text"')
    expect(navigationHome).toContain('testID="nested-shrink-column-text"')
    expect(iosNavigationTest).toContain('nested horizontal text did not use its parent flex-shrink default')
    expect(androidNavigationTest).toContain('nested vertical text incorrectly used a horizontal flex-shrink default')
  })

  it('ignores boolean values in numeric native layout styles on both hosts', () => {
    expect(ios).toContain('guard let number = craftNativeNumber(value) else { return nil }')
    expect(android).toContain('if (value is Number)')
    expect(navigationHome).toContain('testID="boolean-width-text"')
    expect(navigationHome).toContain('testID="boolean-font-size-text"')
    expect(iosNavigationTest).toContain('boolean width was treated as a numeric layout length')
    expect(androidNavigationTest).toContain('boolean width was treated as a numeric layout length')
    expect(iosNavigationTest).toContain('boolean font size was treated as a numeric style')
    expect(androidNavigationTest).toContain('boolean font size was treated as a numeric style')
    expect(iosNativeUnitTests).toContain('testScreenNumericStylesRejectBooleanNumbers')
  })

  it('sanitizes keyboard avoidance offsets before applying host geometry', () => {
    expect(ios).toContain('keyboardVerticalOffset = number(props["keyboardVerticalOffset"]) ?? 0')
    expect(android).toContain('val authoredOffset = craftNativeFiniteDouble(props, "keyboardVerticalOffset", 0.0)')
    expect(android).toContain('val pixelOffset = (authoredOffset * density.toDouble()).takeIf { it.isFinite() } ?: 0.0')
    expect(android).toContain('keyboardVerticalOffset = pixelOffset.roundToInt()')
  })

  it('rejects boolean and non-finite iOS presenter anchor geometry', () => {
    expect(ios).toContain('import CoreFoundation')
    expect(readFileSync(join(root, 'packages/ios/templates/CraftNativeUI.swift'), 'utf8')).toContain('CFGetTypeID(number) != CFBooleanGetTypeID()')
    expect(iosNativeUnitTests).toContain('testPresenterRectRejectsBooleanCoordinatesAndNonFiniteNumbers')
  })

  it('keeps iOS native service numbers strict at the bridge boundary', () => {
    expect(iosActions).toContain('guard let level = craftNativeNumber(args.first)?.doubleValue, level.isFinite')
    expect(iosActions).toContain('guard let value = craftNativeNumber(args.first),')
    expect(iosActions).toContain('if let badge = craftNativeNumber(value["badge"])')
    expect(iosActions).toContain('let delay = craftNativeNumber(value["delay"]).map { $0.doubleValue }')
    expect(readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')).toContain('craftNativeNumber(options["volume"]).map { $0.doubleValue }')
    expect(readFileSync(join(root, 'packages/ios/templates/CraftNativeUI.swift'), 'utf8')).toContain('craftNativeNumber(options["pointSize"])')
  })

  it('answers a kept download with ok on every host, so a screen can tell it from a refusal', () => {
    // A refused download resolves `{ ok: false, status, body }` rather than
    // rejecting, so `result.ok` is the only way a screen tells the two apart.
    // Android answered a kept file with no `ok` at all, which reads as a
    // refusal. The behaviour is run in packages/android's file-download test;
    // this holds the three hosts to one shape.
    const browser = readFileSync(join(root, 'packages/typescript/src/browser.ts'), 'utf8')
    const kept: Record<string, [string, string]> = {
      UIKit: [iosFiles, 'extra: ["ok": true, "status": response.statusCode]'],
      Android: [androidCapabilities, '.put("ok", true).put("status", status)'],
      browser: [browser, '{ ok: true, status: response.status }'],
    }
    const refused: Record<string, [string, string]> = {
      UIKit: [iosFiles, '["ok": false, "status": response.statusCode, "body": text]'],
      Android: [androidCapabilities, '.put("ok", false).put("status", status).put("body"'],
      browser: [browser, '{ ok: false, status: response.status, body:'],
    }
    for (const [host, [source, shape]] of Object.entries(kept)) expect(source, `${host} must answer a kept download with ok and its status`).toContain(shape)
    for (const [host, [source, shape]] of Object.entries(refused)) expect(source, `${host} must answer a refused download with ok false`).toContain(shape)

    // The server's name for the file before the address's, on both native hosts.
    expect(iosFiles).toContain('response.suggestedFilename')
    expect(androidCapabilities).toContain('downloadName(connection.getHeaderField("Content-Disposition"), connection.url.path)')
    // And a body that stopped part-way is not kept: UIKit moves only a
    // finished download into place, Android removes what it had written.
    expect(iosFiles).toContain('try FileManager.default.moveItem(at: location, to: url)')
    expect(androidCapabilities).toContain('if (!kept) removePartial(file)')
  })

  it('reads files.write base64 itself on both native hosts instead of trusting the platform decoder', () => {
    // The platform decoders disagree with `atob` in opposite directions:
    // Foundation refuses unpadded text, Android's skips characters it does
    // not know. Each host reads the text to one grammar first; the behaviour
    // is run against `atob` in each package's base64-contract test.
    expect(iosFiles).toContain('guard let decoded = decodeBase64(text) else {')
    expect(iosFiles).not.toContain('Data(base64Encoded: text')
    expect(androidCapabilities).toContain('"base64" -> decodeBase64(data) ?: return failure("INVALID_ARGUMENT", "files.write base64 is invalid")')
    // Exactly one call to each platform decoder for file contents, inside the reader.
    expect(androidCapabilities.match(/Base64\.decode\(data\.toString\(\), Base64\.DEFAULT\)/g)?.length).toBe(1)
    expect(androidCapabilities).not.toContain('Base64.decode(data, Base64.DEFAULT)')
  })

  it('does not press what a scroll began on, and does not reopen a leaving screen\'s keyboard', () => {
    // Both are UIKit's own rules, which the host had switched off for itself.
    //
    // A tap fails when a drag begins on the scroll view around it. The scroll
    // view told every gesture to run with its pan, so a flick pressed the row
    // it began on. Run in the navigation UI case
    // testAShortScrollFromAPressableDoesNotPressIt.
    expect(ios).toContain('if other is UITapGestureRecognizer, other.delegate is CraftPressGestureDelegate { return false }')
    expect(iosFlatList).toContain('craftScrollGesture(gestureRecognizer, runsWith: otherGestureRecognizer)')
    // A screen ends editing as it leaves. Its last render, or an input's
    // delayed acknowledgement, put focus back while the view was still in the
    // window, and the keyboard stayed over the next screen. Run in the unit
    // case testALeavingScreenDoesNotTakeTheKeyboardBack.
    expect(ios).toContain('isLeavingScreen = true\n        view.endEditing(true)')
    const restore = ios.slice(ios.indexOf('    private func restoreFocus(_ focused: UIView?) {'))
    expect(restore.split('\n')[1]).toBe('        guard !isLeavingScreen else { return }')
    // Every place the screen takes focus on its own asks first. The two
    // `autoFocus` inputs share one function since #511, and so one check.
    expect(ios.match(/isLeavingScreen/g)?.length).toBeGreaterThanOrEqual(7)
    const autoFocus = ios.slice(ios.indexOf('    private func applyAutoFocus('))
    expect(autoFocus.slice(0, autoFocus.indexOf('\n    }\n'))).toContain('guard self?.isLeavingScreen == false else { return }')
  })

  it('focuses an autoFocus input when it mounts or is turned on, not on every render', () => {
    // Both hosts asked `autoFocus && !focused` each time the input was
    // reconciled, so a field took the keyboard back whenever anything else on
    // the screen changed (#511). Off to on is still a request for focus: an
    // "Edit" button that sets it and clears it a moment later keeps working.
    // Run on iOS in testAutoFocusFocusesOnMountAndWhenTurnedOnButNotOnEveryRender
    // and on a JVM in packages/android/src/auto-focus-on-mount.test.ts.
    expect(ios).toContain('let turnedOn = wanted && !node.autoFocus\n        node.autoFocus = wanted\n        guard turnedOn, !input.isFirstResponder else { return }')
    expect(ios).toContain('applyAutoFocus(props["autoFocus"], to: field, node: current)')
    expect(ios).toContain('applyAutoFocus(props["autoFocus"], to: textView, node: current)')
    expect(ios).not.toContain('if props["autoFocus"] as? Bool == true')
    expect(android).toContain('val turnedOn = wanted && !autoFocus\n        autoFocus = wanted\n        return turnedOn')
    expect(android).not.toContain('if (craftNativeBoolean(props.opt("autoFocus")) && !isFocused)')
    expect(iosNativeUnitTests).toContain('func testAutoFocusFocusesOnMountAndWhenTurnedOnButNotOnEveryRender()')
    expect(guide).toContain('`autoFocus` focuses the input when it mounts with it or when it is turned on')
    expect(componentTypes).toContain('Focus the input when it mounts, or when this turns on; not on each render.')
  })

  it('clamps a prop number no integer holds instead of trapping on it', () => {
    // Swift's `Int(_:)` traps on a floating-point value outside its range,
    // and a prop is whatever the script said: `maxLength={Number.MAX_VALUE}`
    // ended the process on iOS, where Android's `toInt()` carries on (#510).
    // Run on a simulator in testNumbersTooLargeForAnIntAreClampedAndDoNotEndTheProcess,
    // and against Foundation in packages/ios/src/prop-integer-range.test.ts,
    // which also checks that no prop conversion is left in the trapping form.
    expect(ios).toContain('return Int(max(Double(Int32.min), min(Double(Int32.max), value.rounded(.towardZero))))')
    expect(ios).toContain('let maxLength = craftNativeInt(number(props["maxLength"]) ?? 0)')
    expect(iosFlatList).toContain('craftNativeInt(ceil(Double(dataItemCount) * endReachedThreshold))')
    expect(android).toContain('private fun craftNativeInt(value: Any?, fallback: Int): Int = (value as? Number)?.toInt() ?: fallback')
    expect(iosNativeUnitTests).toContain('func testNumbersTooLargeForAnIntAreClampedAndDoNotEndTheProcess()')
    expect(guide).toContain('takes the nearest end of\nthat range on both hosts')
  })

  it('answers for a system picker that went without telling its delegate', () => {
    // UIKit tells a picker's delegate about a choice and a cancel, and
    // nothing when the picker goes with the sheet it was presented on or is
    // never presented at all. The request then held the one picker slot and
    // every later pick was refused as BUSY until the app restarted. Run in
    // the unit cases testAPickerThatLeavesWithItsSheetAnswersAndFreesTheSlot,
    // testAPickWhoseSheetClosesBeforeThePickerIsUpOpensOrAnswers and
    // testAPickAskedForWhileASheetClosesOpensOrAnswers.
    expect(iosFiles.match(/guard pickerSlotIsFree\(\) else \{/g)?.length).toBe(3)
    expect(iosFiles).not.toContain('guard activePicker == nil else {')
    // Every picker that takes the slot is followed.
    expect(iosFiles.match(/activePicker = delegate\n\s+watch\(picker, for: delegate\)/g)?.length).toBe(5)
    expect(iosFiles.match(/activePicker = delegate\n/g)?.length).toBe(5)
    expect(iosFiles.match(/guard lostItsPicker else \{ return \}/g)?.length).toBe(3)
    expect(iosFiles).toContain('if shown { return picker.viewIfLoaded?.window == nil }')
    expect(iosFiles).toContain('return presenter.viewIfLoaded?.window == nil')
    expect(guide).toContain('one that could not be shown at\n// all rejects with PICKER_ERROR')
  })

  it('gives every list row an identity of its own, whatever its key', () => {
    // Rows that repeat a key were suffixed `#1`, `#2`; a row whose own key
    // was `run#1` then had the second `run`'s identity. UIKit's list built
    // its table with a constructor that traps on a repeat and ended the
    // process; Android's gave two rows one stable id. Both run the same rule
    // on one table: packages/android/src/list-row-identity-cases.json.
    expect(iosFlatList).toContain('let identity = Self.uniqueIdentity(base, seen: &seen, taken: &taken)')
    expect(iosFlatList).toContain('while !taken.insert(identity).inserted {')
    expect(iosFlatList).not.toContain('uniqueKeysWithValues')
    expect(androidFlatList).toContain('val unique = uniqueIdentity(base, seen, taken)')
    expect(androidFlatList).toContain('while (!taken.add(identity)) {')
    expect(iosNativeUnitTests).toContain('func testListRowsWhoseKeysCollideWithTheSuffixOfARepeatAreAllDrawn()')
    expect(androidFlatListTest).toContain('fun rowsWhoseKeysCollideWithTheSuffixOfARepeatKeepIdentitiesOfTheirOwn()')
    expect(guide).toContain('counted on past any row whose own key is that text')
  })

  it('plays a buffer source at a rate the engine can hold, whatever its params say', () => {
    // playbackRate times 2^(detune / 1200), and a buffer source bounds
    // neither. An infinite rate on a looping source became a position that is
    // not a number, and the render thread trapped converting it: the process
    // ended. WebKit's rule: clamp to 1024 either side of zero, and play a rate
    // that is not a number at 1. Run on a simulator in
    // testABufferSourceWhoseRateOverflowsPlaysOnInsteadOfEndingTheProcess and
    // against Foundation in packages/ios/src/web-audio-rate.test.ts.
    expect(iosWebAudio).toContain('static let maximumRate = 1024.0')
    expect(iosWebAudio).toContain('guard !rate.isNaN else { return 1 }\n        return max(-maximumRate, min(maximumRate, rate))')
    expect(iosWebAudio).toContain('let rate = Self.rate(ratio: buffer.sampleRate / render.sampleRate,')
    expect(guide).toContain('is limited to 1024 either side\nof zero, and one that is not a number plays at 1, as in WebKit')
  })

  it('holds every style number on iOS to what layout can use', () => {
    // `flex: Number.MAX_VALUE` is finite and became an infinite frame, then
    // UIKit's "NSLayoutConstraint constant is not finite! That's illegal";
    // a padding of it on a button came back as "CALayer position contains
    // NaN". Either is an exception nothing catches. Found, and now kept from
    // coming back, by HostileNumbersUnitTests, whose lists of props and
    // styles packages/ios/src/hostile-numbers.test.ts holds equal to the keys
    // the templates read.
    expect(ios).toContain('let craftNativeLayoutLimit: CGFloat = 33_554_432')
    expect(ios).toContain('value.isNaN ? 0 : max(-craftNativeLayoutLimit, min(craftNativeLayoutLimit, value))')
    expect(ios).not.toContain('number(style[')
    expect(readFileSync(join(root, 'packages/ios/scripts/test-native-render.ts'), 'utf8')).toContain("join(output, 'UnitTests', 'HostileNumbersUnitTests.swift')")
    expect(guide).toContain('is held to 33,554,432 either\nside of zero')
  })

  it('counts a grid no more tracks than a screen could show, on both hosts, and draws Android with hostile numbers too', () => {
    // A track count is whatever the script said. UIKit appended to an array
    // of row heights up to it: `gridTemplateRows: 1e30` froze the app for
    // minutes and then ended it, and past 2^32 the count trapped as a
    // UInt32. Android made a list of rows and an array of columns that
    // long and ran out of memory in measure. Neither host's hostile-number
    // case reached a grid, because a number is not `display: "grid"` (#528).
    expect(ios).toContain('let craftNativeGridTrackLimit = 1024')
    expect(ios).toContain('return min(craftNativeGridTrackLimit, max(1, craftNativeInt(number.doubleValue)))')
    expect(ios).toContain('if !digits.isEmpty { return min(craftNativeGridTrackLimit, max(1, Int(digits) ?? craftNativeGridTrackLimit)) }')
    expect(ios).not.toContain('return max(1, number.intValue)')
    expect(android).toContain('internal const val CRAFT_NATIVE_GRID_TRACK_LIMIT = 1024')
    expect(android).toContain('if (value is Number) return value.toInt().coerceIn(1, CRAFT_NATIVE_GRID_TRACK_LIMIT)')
    expect(androidFlatList).toContain('val nextColumns = columns.coerceIn(1, CRAFT_NATIVE_FLAT_LIST_MAX_COLUMNS)')
    const iosHostile = readFileSync(join(root, 'packages/ios/fixtures/native-screen/HostileNumbersUnitTests.swift'), 'utf8')
    const androidHostile = readFileSync(join(root, 'packages/android/fixtures/native-navigation/NativeHostileNumbersTest.kt'), 'utf8')
    expect(iosHostile).toContain('func testGridsOfAHostileNumberOfColumnsAndRows() throws {')
    expect(androidHostile).toContain('fun gridsOfAHostileNumberOfColumnsAndRows() = drawing { draw ->')
    // The same numbers on both hosts.
    const numbers = (text: string, open: string) => text.slice(text.indexOf(open), text.indexOf('\n', text.indexOf('1e15', text.indexOf(open)))).replace(/\s+/g, ' ')
    expect(numbers(iosHostile, 'static let numbers: [Double] = [')).toContain('1e30, -1e30, .greatestFiniteMagnitude, -.greatestFiniteMagnitude, 4_294_967_296.5, -4_294_967_296.5, 1e15, -1, 0, 0.5,')
    expect(numbers(androidHostile, 'val numbers = listOf(')).toContain('1e30, -1e30, Double.MAX_VALUE, -Double.MAX_VALUE, 4_294_967_296.5, -4_294_967_296.5, 1e15, -1.0, 0.0, 0.5,')
    // And the Android case is in the device suite.
    expect(readFileSync(join(root, 'packages/android/scripts/test-native-navigation.ts'), 'utf8')).toContain("join(testDirectory, 'NativeHostileNumbersTest.kt')")
    expect(guide).toContain('grid at most 1,024 column or row tracks')
  })

  it('lets a position place an image without choosing its fit, on both hosts', () => {
    // In CSS object-position does not change object-fit. STX compiles
    // `object-cover` to `resizeMode: "cover"` and sets no objectFit, and both
    // hosts read "a position and no fit" as fit "fill": a cover photo given
    // `objectPosition: 'center 30%'` was stretched to its box (#532).
    expect(ios).toContain('let requested = rawFit as? String ?? Self.objectFit(resizeMode: style["resizeMode"] as? String ?? props["resizeMode"] as? String)')
    expect(ios).toContain('static func objectFit(resizeMode: String?) -> String {')
    expect(ios).not.toContain('let requested = rawFit as? String ?? "fill"')
    expect(android).toContain('val requested = if (fit != null) fit as? String else when (')
    expect(android).toContain('craftNativeOptionalString(style.opt("resizeMode")) ?: craftNativeOptionalString(props.opt("resizeMode"))')
    expect(android).not.toContain('objectFit = if (fit != null || position != null) (fit as? String)')
    // The same mapping on both: what each resize mode already draws.
    for (const [mode, fit] of [['cover', 'cover'], ['contain', 'contain'], ['center', 'none']]) {
      expect(ios).toContain(`case "${mode}": return "${fit}"`)
      expect(android).toContain(`"${mode}" -> "${fit}"`)
    }
    expect(readFileSync(join(root, 'packages/ios/fixtures/native-screen/NativeRenderUnitTests.swift'), 'utf8'))
      .toContain('func testAPositionAloneKeepsTheFitTheResizeModeAskedFor() throws {')
    expect(androidNavigationTest).toContain('@Test fun aPositionAloneKeepsTheFitTheResizeModeAskedFor() {')
    expect(guide).toContain('A\nposition does not choose a fit')
  })

  it('lets a screen draw its Back as its own symbol, on both hosts', () => {
    // `leftButtons` sit beside Back on both hosts, so a screen that closes
    // rather than goes back could not put an X where the chevron is (#527).
    // `backButton` replaces the picture and nothing else: the same place,
    // the same depths, the same action, and the back-swipe is untouched.
    expect(ios).toContain('if options.keys.contains("backButton") {')
    expect(ios).toContain('let isRoot = navigationController?.viewControllers.first === self')
    expect(ios).toContain('let item = UIBarButtonItem(image: image, style: .plain, target: self, action: #selector(backButtonTapped))')
    expect(ios).toContain('navigationItem.hidesBackButton = back != nil')
    expect(ios).toContain('if backButtonSpec != nil || navigationController is CraftNativeCoverNavigationController { applyLeadingBarItems() }')
    // The shell decides the back-swipe itself, so hiding the chevron does
    // not take the swipe with it.
    expect(iosHybrid).toContain('guard let nav = frontStack, isPopRecognizer(gestureRecognizer),')
    expect(androidChrome).toContain('backButtonSpec = options.optJSONObject("backButton")')
    expect(androidChrome).toContain('?: if (symbol.startsWith("xmark")) {')
    expect(androidChrome).toContain('androidx.appcompat.R.drawable.abc_ic_clear_material')
    expect(androidChrome).toContain('backButton.contentDescription = label.ifBlank { if (symbol.startsWith("xmark")) "Close" else "Back" }')
    // A symbol the host has nothing for leaves Back as it was.
    expect(androidChrome).toContain('backButton.setImageResource(androidx.appcompat.R.drawable.abc_ic_ab_back_material)\n            backButton.contentDescription = "Back"')
    expect(iosLayoutUnitTests).toContain('func testAScreenCanDrawItsBackAsACloseButton() throws {')
    expect(androidNavigationTest).toContain('fun aScreenCanDrawItsBackAsACloseButton()')
    expect(readFileSync(join(root, 'packages/typescript/types/craft.d.ts'), 'utf8'))
      .toContain('backButton?: {\n    symbol: string;\n    accessibilityLabel?: string;')
    expect(guide).toContain("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close' } })")
  })

  it('describes a link whatever its sender wrote, without closing the app', () => {
    // A link is outside input. UIKit built its parameters with unique keys
    // and trapped on one named twice, while the iOS page bridge kept the last
    // value or omitted queryParams; Android asked an opaque link
    // (`myapp:open?x=1`) for its parameters and threw, and returned a decoded
    // `query` where iOS kept percent-encoding (#395).
    const iosApp = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    const androidAppLinks = readFileSync(join(root, 'packages/android/templates/CraftAppLinks.kt.template'), 'utf8')
    const androidBridge = readFileSync(join(root, 'packages/android/templates/CraftBridge.kt.template'), 'utf8')
    const zigAndroidDeepLink = readFileSync(join(root, 'packages/zig/src/bridge_android_deeplink.zig'), 'utf8')
    // One describer on iOS, used by native screens and all page-bridge sites.
    expect(iosApp).toContain('uniquingKeysWith: { first, _ in first }),')
    expect(iosApp.match(/DeepLinkManager\.describe\(url\)/g)?.length).toBe(3)
    expect(iosActions).toContain('static func deepLinkData(_ url: URL) -> [String: Any] {\n        DeepLinkManager.describe(url)\n    }')
    expect(iosActions).not.toContain('Dictionary(uniqueKeysWithValues: (components?.queryItems')
    // One describer on Android Kotlin + parity in Zig JNI: opaque links do not
    // throw, empty queries produce no empty parameter, and `query` stays raw.
    expect(androidAppLinks).toContain('val rest = if (uri.isOpaque) uri.encodedSchemeSpecificPart.orEmpty() else null')
    expect(androidAppLinks).toContain('.put("query", asked.encodedQuery ?: "")')
    expect(androidAppLinks).not.toContain('.put("query", asked.query ?: "")')
    expect(android).toContain('internal fun deepLinkData(uri: android.net.Uri): JSONObject = CraftAppLinks.describe(uri)')
    expect(androidBridge.match(/CraftAppLinks\.describe\(Uri\.parse\(/g)?.length).toBe(2)
    for (const host of [android, androidBridge]) expect(host).not.toContain('queryParameterNames')
    expect(zigAndroidDeepLink).toContain('"isOpaque"')
    expect(zigAndroidDeepLink).toContain('"getEncodedSchemeSpecificPart"')
    expect(zigAndroidDeepLink).toContain('"getEncodedQuery"')
    expect(zigAndroidDeepLink).not.toContain('"getQuery"')
  })

  it('does not call a notification scheduled, or cancelled, when the write behind it failed', () => {
    // UIKit answers NOTIFICATION_ERROR when the system refuses the request.
    // Android stores what its receiver will show and set the alarm whether or
    // not that was saved, and cancelled the alarm whether or not it was
    // removed. Run in packages/android/src/notification-storage-failure.test.ts.
    expect(iosActions).toContain('complete(requestToken, failure("NOTIFICATION_ERROR", addError.localizedDescription), completion)')
    expect(androidCapabilities).toContain('if (!CraftNativeStorage.commit(notificationStorage) { it.putString(id, stored.toString()) }) {')
    expect(androidCapabilities).toContain('return failure("NOTIFICATION_ERROR", "The notification could not be saved")')
    expect(androidCapabilities).toContain('if (!CraftNativeStorage.commit(notificationStorage) { it.remove(id) }) return false')
    expect(androidCapabilities).not.toMatch(/notificationStorage\.edit\(\)/)
  })

  it('answers a stored value it cannot read as corrupt, and keeps listing and clearing beside it', () => {
    // STORAGE_CORRUPT is what an app catches to start a value again;
    // STORAGE_ERROR is a disk that failed. UIKit gave the second for a file
    // that did not parse, and one such file failed keys() and clear() for
    // everything else. Android gave the second from compareAndSet. Both are
    // run in their package's corrupt-storage test.
    const iosStorage = readFileSync(join(root, 'packages/ios/templates/CraftPersistentStorage.swift'), 'utf8')
    expect(iosStorage).toContain('return (try? JSONSerialization.jsonObject(with: contents)) as? [String: Any]')
    expect(iosStorage).toContain('guard let saved = try entry(at: source), saved["key"] as? String == key else {')
    expect(iosStorage).toContain('guard let entry = try entry(at: source), let key = entry["key"] as? String else { continue }')
    // No parse of a stored file may throw the disk's error again.
    expect(iosStorage).not.toContain('try JSONSerialization.jsonObject(with: Data(contentsOf: source))')
    expect(androidCapabilities).toContain('.getOrElse { return failure("STORAGE_CORRUPT", "Stored value is not valid JSON") }')
    expect(androidCapabilities).not.toContain('CraftNativeStorage.jsonEqual(JSONTokener(current).nextValue(), args.opt(1))')
  })

  it('stops a sound whatever fade it was given, on every host', () => {
    // Android answered false to a negative fadeOut, the answer for a sound
    // that does not exist, and left it playing. UIKit and the browser host
    // stop at once. The behaviour is run in the Android sound-stop-fade test
    // and the browser audio test.
    const browser = readFileSync(join(root, 'packages/typescript/src/browser.ts'), 'utf8')
    const iosServices = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
    const androidSounds = readFileSync(join(root, 'packages/android/templates/CraftNativeSounds.kt.template'), 'utf8')
    expect(iosServices).toContain('guard fadeOut > 0, !sound.paused else { remove(id); return true }')
    expect(androidSounds).toContain('if (fadeOut.isFinite() && fadeOut > 0 && !sound.paused) {')
    expect(androidSounds).not.toContain('if (!fadeOut.isFinite() || fadeOut < 0) return false')
    // And a fade is read as a number only where it is one.
    expect(ios).toContain('reply(.success(sounds.stop(id: id, fadeOut: number(1, "fadeOut") / 1000)))')
    expect(androidSounds).toContain('val asked = (options?.opt("fadeOut") as? Number)?.toDouble() ?: return 0.0')
    expect(browser).toContain('typeof options.fadeOut === \'number\' ? options.fadeOut : 0')
  })

  it('pauses mid-fade cleanly and answers false from resume when already playing, on every host', () => {
    // UIKit and Android keep the asked-for volume separate from an in-flight
    // fade so pause -> resume lands on the asked-for volume and resume answers
    // false when the sound is already playing; the browser host now matches
    // both invariants and trims blank audio ids across hosts (#397).
    const browser = readFileSync(join(root, 'packages/typescript/src/browser.ts'), 'utf8')
    const iosServices = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
    const androidSounds = readFileSync(join(root, 'packages/android/templates/CraftNativeSounds.kt.template'), 'utf8')
    expect(ios).toContain('!id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty')
    expect(iosServices).toContain('guard !Self.sessionInterrupted, let sound = sounds[id], sound.paused else { return false }')
    expect(androidSounds).toContain('if (!sound.paused) return false')
    expect(browser).toContain('if (method === \'pause\') { cancelFade(sound); sound.pause(); return true }')
    expect(browser).toContain('if (!sound.paused) return false')
    expect(browser).toContain('sound.volume = soundVolumes.get(sound) ?? sound.volume')
    expect(browser).toContain('await fade(sound, target, sound.paused ? 0 : milliseconds)')
  })

  it('refuses a files.write whose name or contents are not strings, on every host', () => {
    // Reading an argument as "whatever it is, as text" wrote the digits of a
    // number, the word null, and the JSON of a byte array as files and called
    // each a success. The behaviour is run against one shared table of cases
    // in each package's files-write-contract test and the browser files test.
    const browser = readFileSync(join(root, 'packages/typescript/src/browser.ts'), 'utf8')
    expect(iosFiles).toContain('guard let text = data as? String else {')
    expect(androidCapabilities).toContain('val data = args.opt(1) as? String ?: return failure("INVALID_ARGUMENT", "files.write needs its contents as a string")')
    expect(browser).toContain('if (typeof data !== \'string\') throw refuse(\'files.write needs its contents as a string\')')
    // The coercions must not come back.
    expect(androidCapabilities).not.toContain('args.optString(1, "")')
    // The clipboard has a `write` too; this is the files one.
    const filesWrite = browser.indexOf('const settings = object(args[2]); const [name, data] = args')
    const browserWrite = browser.slice(filesWrite, browser.indexOf('if (method === \'remove\')', filesWrite))
    expect(browserWrite.length, 'the browser host must still have a files.write to check').toBeGreaterThan(200)
    expect(browserWrite).not.toContain('String(args[')
    expect(browserWrite).not.toContain('String(data)')
    // And the table all three are held to is the one file.
    for (const reader of ['packages/android/src/files-write-contract.test.ts', 'packages/ios/src/files-write-contract.test.ts', 'packages/typescript/src/__tests__/browser-files.test.ts'])
      expect(readFileSync(join(root, reader), 'utf8'), reader).toContain('files-write-cases.json')
  })

  it('enforces files.download maxBytes and media.usage shape consistently across iOS, Android, and browser', () => {
    const browser = readFileSync(join(root, 'packages/typescript/src/browser.ts'), 'utf8')
    const androidShell = readFileSync(join(root, 'packages/android/templates/CraftNativeShell.kt.template'), 'utf8')
    expect(iosActions).toContain('files.download maxBytes must be a positive integer')
    expect(iosActions).toContain('CraftNativeFiles.downloadExceedsLimit(at: location, response: http, maxBytes: maxBytes)')
    expect(iosFiles).toContain('static let defaultDownloadMaxBytes: Int64 = 100 * 1024 * 1024')
    expect(androidCapabilities).toContain('files.download maxBytes must be a positive integer')
    expect(browser).toContain('files.download maxBytes must be a positive integer')
    expect(browser).toContain('\'RESPONSE_TOO_LARGE\'')
    expect(iosFiles).toContain('return ["files": kept.count, "bytes": bytes]')
    expect(androidShell).toContain('return JSONObject().put("files", kept.size).put("bytes", kept.sumOf { it.length() })')
    expect(browser).toContain('return { files: entries.length, bytes, count: entries.length }')
    expect(browser).toContain('if (!response.ok) return { ok: false, url, status: response.status }')
  })

  it('rejects malformed Clipboard, Linking, Browser.open, and Speech.speak arguments across hosts', () => {
    const browser = readFileSync(join(root, 'packages/typescript/src/browser.ts'), 'utf8')
    const iosUI = readFileSync(join(root, 'packages/ios/templates/CraftNativeUI.swift'), 'utf8')
    const androidServices = readFileSync(join(root, 'packages/android/templates/CraftNativeServices.kt.template'), 'utf8')
    expect(iosActions).toContain('guard let text = body["text"] as? String else {')
    expect(android).toContain('else if (args.opt(0) !is String) {')
    expect(browser).toContain('if (typeof args[0] !== \'string\') throw invalid(\'Clipboard.write needs text\')')
    expect(iosUI).toContain('let scheme = url.scheme?.lowercased()\n        guard scheme == "https" || scheme == "http" else {')
    expect(androidServices).toContain('if (uri == null || uri.scheme?.lowercase() !in setOf("http", "https"))')
    expect(browser).toContain('if (url.protocol !== \'https:\' && url.protocol !== \'http:\') throw invalid(\'Browser.open needs an http or https URL\')')
    expect(androidServices).toContain('val text = args.opt(0) as? String ?: return done(failure("INVALID_ARGUMENT", "speech.speak needs some text to say"))')
    expect(browser).toContain('if (!text.trim()) throw invalid(\'speech.speak needs some text to say\')')
    const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')
    expect(macRuntime).toContain('guard args.count == 1, let text = args[0] as? String else {')
    expect(macRuntime).toContain('guard Self.isValidJSONValue(args[1]),')
    expect(macRuntime).toContain('if method == "clear" {')
    expect(macRuntime).toContain('guard method == "alert" || method == "confirm" else {')
    expect(macRuntime).toContain('guard method == "canOpenURL" || method == "openURL" else {')
    expect(macRuntime).toContain('guard method == "open" else {')
    expect(macRuntime).toContain('if previousURL?.scheme?.lowercased() == "https", scheme == "http" {')
    expect(macRuntime).toContain('redirected.setValue(nil, forHTTPHeaderField: "Proxy-Authorization")')
    expect(macRuntime).toContain('static func isValidHTTPHeader(name: String, value: String) -> Bool')
  })

  it('enforces WebSocket TLS hostname verification, RFC 6455 accept checks, subprotocol tokens, and close reason bounds', () => {
    const iosServices = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
    expect(androidCapabilities).toContain('params.endpointIdentificationAlgorithm = "HTTPS"')
    expect(androidCapabilities).toContain('HttpsURLConnection.getDefaultHostnameVerifier().verify(host, ssl.session)')
    expect(androidCapabilities).toContain('258EAFA5-E914-47DA-95CA-C5AB0DC85B11')
    expect(androidCapabilities).toContain('acceptHeader != expectedAccept(wsKey)')
    expect(androidCapabilities).toContain('WebSocket subprotocols must be unique valid HTTP tokens')
    expect(androidCapabilities).toContain('fun boundedCloseReason(reason: String): ByteArray')
    expect(iosServices).toContain('private static func isValidSubprotocol(_ value: String) -> Bool')
    expect(iosServices).toContain('WebSocket subprotocols must be unique valid HTTP tokens')
    expect(iosServices).toContain('private static func boundedCloseReason(_ reason: String) -> Data?')
  })

  it('rolls back a transaction whose screen closed, on both hosts', () => {
    // One connection is shared by every screen, so a transaction left open
    // by a screen that is gone swallows every later write until the process
    // exits. Each host reads who owns the open transaction off the database
    // around every call and ends it when that screen does. The behaviour is
    // run in each package's database-transaction-owner test.
    expect(iosActions).toContain('static func endScope(_ scope: String)')
    expect(iosActions).toContain('let before = database.map { sqlite3_get_autocommit($0) == 0 } ?? false')
    expect(iosActions).toContain('databaseQueue.async { complete(requestToken, database(requestToken: requestToken, method: method, args: args), completion) }')
    expect(ios.match(/CraftNativeActions\.endScope\(capabilityScope\)/g)?.length, 'the disposal and the deinit both end the scope').toBe(2)

    expect(androidCapabilities).toContain('fun endScope(scope: String)')
    expect(androidCapabilities).toContain('complete(requestToken, database(requestToken, method, args), completion)')
    expect(android.match(/capabilities\.endScope\(screen\.capabilityScope\)/g)?.length, 'before the isolate closes and after').toBe(2)
    // Both hosts make a request token the same way, which is what the scope is read from.
    expect(ios).toContain('let requestToken = "\\(capabilityScope)/\\(id)"')
    expect(android).toContain('val token = "${screen.capabilityScope}/$id"')
    // And Android answers a second begin as SQLite answers it on UIKit.
    expect(androidCapabilities).toContain('"beginTransaction" -> if (db.inTransaction()) failure("DATABASE_ERROR", "cannot start a transaction within a transaction")')
  })

  it('refuses a secure-storage removal that did not reach the store, on both hosts', () => {
    // UIKit refuses a Keychain delete that failed. Android answered with
    // whatever commit() returned and told every isolate the value was gone
    // either way, so a failed sign-out looked like one until the next launch.
    // The behaviour is run in packages/android's secure-storage-failure test.
    const iosSecure = iosActions.slice(iosActions.indexOf('private static func secureStorage(method: String'), iosActions.indexOf('private static func', iosActions.indexOf('private static func secureStorage(method: String') + 40))
    expect(iosSecure.length).toBeGreaterThan(800)
    expect(iosSecure).toContain('failure("SECURE_STORAGE_ERROR", "Secure storage could not be removed")')
    expect(iosSecure).toContain('failure("SECURE_STORAGE_ERROR", "Secure storage could not be cleared")')

    const androidSecure = androidCapabilities.slice(androidCapabilities.indexOf('private fun secureStorage(method: String'), androidCapabilities.indexOf('private fun biometrics('))
    expect(androidSecure.length).toBeGreaterThan(800)
    expect(androidSecure).toContain('failure("SECURE_STORAGE_ERROR", "Secure storage could not be removed")')
    expect(androidSecure).toContain('failure("SECURE_STORAGE_ERROR", "Secure storage could not be cleared")')
    // Every write goes through the commit that puts memory back on failure,
    // and none answers with the bare result of a commit or announces before it.
    // set, setIfAbsent (#612), remove and clear.
    expect(androidSecure.match(/CraftNativeStorage\.commit\(encryptedSecureStorage\)/g)?.length).toBe(4)
    expect(androidSecure).not.toContain('.commit().also')
    expect(androidSecure).not.toMatch(/encryptedSecureStorage\.edit\(\)/)
    // And only a kept write is announced: each observer call follows its commit.
    for (const call of androidSecure.matchAll(/storeObserver\?\.invoke\("secure"/g)) {
      const before = androidSecure.slice(0, call.index)
      expect(before.lastIndexOf('CraftNativeStorage.commit(encryptedSecureStorage)'), 'a secure change is announced before it is committed').toBeGreaterThan(before.lastIndexOf('storeObserver?.invoke("secure"'))
    }
  })

  it('refuses a malformed audio.setVolume on both hosts instead of muting on one', () => {
    const androidSounds = readFileSync(join(root, 'packages/android/templates/CraftNativeSounds.kt.template'), 'utf8')
    // Android has always refused it and left the sound alone.
    expect(androidSounds).toContain('if (!volume.isFinite() || !fade.isFinite() || fade < 0) return false')
    // A volume is a JSON number: read with optDouble, "0.5" was one too,
    // where UIKit answers false for text.
    expect(android).toContain('(args.opt(1) as? Number)?.toDouble() ?: Double.NaN,')
    expect(android).not.toContain('args.optDouble(1, Double.NaN)')
    // UIKit read a missing volume as 0, silenced the sound and answered true.
    const setVolume = ios.slice(ios.indexOf('case ("Audio", "setVolume"):'), ios.indexOf('case ("Audio", "stop"):'))
    expect(setVolume).toContain('let volume = craftNativeNumber(args[1])?.doubleValue')
    expect(setVolume).toContain('volume.isFinite, fade.isFinite, fade >= 0')
    expect(setVolume).toContain('reply(.success(false))')
    // And never through the helper whose fallback is the 0 that muted it.
    expect(setVolume.replace(/^\s*\/\/[^\n]*$/gm, '')).not.toContain('volume: number(1)')
  })

  it('resumes a sound at the volume that was asked for on both hosts', () => {
    const androidSounds = readFileSync(join(root, 'packages/android/templates/CraftNativeSounds.kt.template'), 'utf8')
    const iosServices = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
    // UIKit keeps the asked-for volume apart from the fade and restores it.
    expect(iosServices).toContain('/// The volume asked for; a fade in or out moves toward or away from it.')
    expect(iosServices).toContain('sound.player.volume = sound.volume')
    // Android wrote the fade into the only number it had; it has two now.
    expect(androidSounds).toContain('var asked: Float,')
    expect(androidSounds).toContain('sound.volume = sound.asked')
    // Both answer false for a sound that is not paused.
    expect(iosServices).toContain('guard !Self.sessionInterrupted, let sound = sounds[id], sound.paused else { return false }')
    expect(androidSounds).toContain('if (!sound.paused) return false')
  })

  it('tells the script when the media server takes a sound away on both hosts', () => {
    // Android has always had this: MediaPlayer raises MEDIA_ERROR_SERVER_DIED
    // through the error listener, which removes the sound and emits `error`.
    const androidSounds = readFileSync(join(root, 'packages/android/templates/CraftNativeSounds.kt.template'), 'utf8')
    expect(androidSounds).toContain('player.setOnErrorListener { _, what, extra ->')
    expect(androidSounds).toContain('failed("The sound could not be played ($what, $extra)")')
    // iOS gets the equivalent signal from the session, not from the player:
    // an orphaned AVQueuePlayer reports nothing at all, so without this a
    // reset left the script a handle that was silent forever.
    const iosServices = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
    expect(iosServices).toContain('forName: AVAudioSession.mediaServicesWereResetNotification')
    expect(iosServices).toContain('_ = Self.mediaResetObserver')
    expect(iosServices).toContain('service.emit?(["id": id, "event": "error", "message": mediaResetMessage]')
    // Both hosts drop the handle rather than keeping a dead one.
    expect(androidSounds).toContain('AudioManager.AUDIOFOCUS_LOSS -> {')
    expect(iosServices).toContain('service.remove(id, result: .failure(CraftNativeActionError(code: "AUDIO_ERROR"')
    // Web Audio is recovered instead, because its graph survives.
    expect(iosWebAudio).toContain('private func rebuildEngine()')
    expect(iosWebAudio).toContain('attachSource(context, format: format, to: engine)')
    // Native <Video> rebuilds its AVPlayer and preserves playback state (#503).
    expect(ios).toContain('private func handleMediaServicesReset()')
    expect(ios).toContain('forName: AVAudioSession.mediaServicesWereResetNotification')
    expect(ios).toContain('if let observer = mediaResetObserver { NotificationCenter.default.removeObserver(observer) }')
  })

  it('keeps iOS native media limits strict and finite', () => {
    expect(iosFiles).toContain('craftNativeNumber(options["maxPixels"])')
    expect(iosFiles).toContain('Double(largestMaxPixels)')
    expect(iosFiles).toContain('craftNativeNumber(options["quality"])')
    expect(iosFiles).toContain('craftNativeNumber(options["maxBytes"])')
  })

  it('keeps iOS Live Activity numeric state strict', () => {
    expect(iosLiveActivities).toContain('guard let number = craftNativeNumber(body[key]), number.doubleValue.isFinite else { return nil }')
  })

  it('keeps iOS heart-rate numeric filters strict', () => {
    expect(iosHeartRate).toContain('craftNativeNumber(options["timeout"]).map { $0.doubleValue }')
    expect(iosHeartRate).toContain('craftNativeNumber(options["since"]).map { $0.doubleValue }')
  })

  it('keeps native iOS passkeys capability-gated and domain-bound', () => {
    expect(iosActions).toContain('case ("Passkeys", "isAvailable"):')
    expect(iosActions).toContain('case ("Passkeys", "create"), ("Passkeys", "get"):')
    expect(iosActions).toContain('CraftNativePasskeys.domains(in: config)')
    expect(iosActions).toContain('ASAuthorizationPlatformPublicKeyCredentialProvider')
    expect(iosActions).toContain('guard let candidate, domains.contains(candidate)')
    expect(guide).toContain('craft.passkeys.get({')
    expect(iosReadme).toContain('enablePasskeys: true')
  })

  it('exposes network paths and forwards changes to native screens on both mobile hosts', () => {
    expect(iosActions).toContain('values.append("network")')
    expect(iosActions).toContain('case ("Network", "getStatus"):')
    expect(iosActions).toContain('CraftWebServices.perform(action: "getNetworkStatus", body: [:])')
    expect(readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')).toContain('static let forwardedEvents: Set<String> = ["craftNetworkChange"')
    expect(androidCapabilities).toContain('put("network")')
    expect(androidCapabilities).toContain('method == "getStatus"')
    expect(androidCapabilities).toContain('registerDefaultNetworkCallback(networkWatch)')
    expect(androidCapabilities).toContain('unregisterNetworkCallback(networkWatch)')
  })

  it('keeps native iOS badges permission-free and capability-advertised', () => {
    expect(iosActions).toContain('var values = ["device", "clipboard", "haptics", "storage", "lifecycle", "fetch", "dialog", "speech", "audio", "eventStream", "linking", "badge", "splash", "animation", "viewFocus", "viewMeasure", "viewReparent", "viewNonModalPresentation", "nativePlatformControls"]')
    expect(iosActions).toContain('case ("Badge", "set"):')
    expect(iosActions).toContain('case ("Badge", "clear"):')
    expect(iosActions).toContain('without requesting notification authorization')
    expect(iosReadme).toContain('Native screens also expose the iOS-only `craft.badge` capability')
  })

  it('keeps reverse row scroll containers horizontal on both hosts', () => {
    expect(ios).toContain('|| flexDirection == "row-reverse"')
    expect(android).toContain('in setOf("row", "row-reverse")')
  })

  it('applies ScrollView content container styles on both hosts', () => {
    expect(ios).toContain('var contentStyle = style')
    expect(ios).toContain('props["contentContainerStyle"] as? [String: Any]')
    expect(ios).toContain('reconcileChildren(children.filter {')
    expect(android).toContain('val contentStyle = JSONObject(style.toString()).apply')
    expect(android).toContain('props.optJSONObject("contentContainerStyle")')
    expect(android).toContain('reconcileChildren(screen, content, contentChildren, identity, next, contentStyle, previousControls)')
  })

  it('keeps ScrollView pull-to-refresh controlled on both hosts', () => {
    expect(ios).toContain('scroll.setRefreshHandler(refreshHandlerName.map')
    expect(ios).toContain('let propRefresh = props["refreshControl"] as? [String: Any] ?? [:]')
    expect(ios).toContain('let refreshing = (refreshProps["refreshing"] ?? props["refreshing"]) as? Bool == true')
    expect(ios).toContain('func setRefreshAppearance(_ props: [String: Any])')
    expect(ios).toContain('scroll.setRefreshAppearance(refreshProps)')
    expect(android).toContain('internal class CraftNativeScrollView(context: Context) : SwipeRefreshLayout(context)')
    expect(android).toContain('fun setRefreshHandler(handler: (() -> Unit)?, refreshing: Boolean)')
    expect(android).toContain('fun setRefreshAppearance(props: JSONObject, density: Float, fallback: Int)')
    expect(android).toContain('setRefreshAppearance(craftNativeRefreshProps(refreshProps, craftNativeHasRefreshIndicator(children)), resources.displayMetrics.density, refreshTintFallback(screen))')
    expect(android).toContain('background?.let { runCatching { craftNativeColor(it) }.getOrNull() } ?: Color.TRANSPARENT')
    expect(android).toContain('setRefreshHandler(refreshHandler, craftNativeBoolean(refreshProps.opt("refreshing"), craftNativeBoolean(props.opt("refreshing"))))')
    expect(android).toContain('released.filterIsInstance<CraftNativeScrollView>().forEach {\n            it.setRefreshHandler(null, false)')
    const scrollStart = android.indexOf('internal class CraftNativeScrollView')
    const scrollEnd = android.indexOf('private class CraftNativeFlexSpacer', scrollStart)
    const scroll = android.slice(scrollStart, scrollEnd)
    expect(scroll).toContain('override fun onInterceptTouchEvent(event: MotionEvent): Boolean')
    expect(scroll).toContain('if (refreshHandler == null || !CraftNativePointers.ownsTouch(this)) return false')
    expect(scroll).toContain('isEnabled = true')
    expect(scroll).not.toContain('isEnabled = false')
  })

  it('applies FlatList content container padding on both hosts', () => {
    expect(iosFlatList).toContain('func setContentContainerStyle(_ raw: [String: Any]?)')
    expect(iosFlatList).toContain('func nonNegative(_ value: Any?) -> CGFloat?')
    expect(iosFlatList).toContain('let padding = nonNegative(raw?["padding"]) ?? 0')
    expect(ios).toContain('list.setContentContainerStyle(props["contentContainerStyle"] as? [String: Any])')
    expect(androidFlatList).toContain('fun setContentContainerStyle(style: JSONObject?, density: Float)')
    expect(androidFlatList).toContain('craftNativePadding(style, "padding", 0, density)')
    expect(android).toContain('setContentContainerStyle(props.optJSONObject("contentContainerStyle"), resources.displayMetrics.density)')
  })

  it('applies the shared gap fallback on both flex axes', () => {
    expect(ios).toContain('let gap = max(0, styleNumber(style["gap"]) ?? 0)')
    expect(ios).toContain('stack.rowGap = max(0, styleNumber(style["rowGap"]) ?? gap)')
    expect(ios).toContain('stack.columnGap = max(0, styleNumber(style["columnGap"]) ?? gap)')
    expect(android).toContain('private var rowGap = 0f')
    expect(android).toContain('fun spacing(name: String, fallback: Float): Float')
    expect(android).toContain('value.isFinite() && value >= 0 && pixels.isFinite() && narrowed.isFinite()')
    expect(android).toContain('rowGap = spacing("rowGap", gap)')
    expect(android).toContain('val crossGap = if (orientation == HORIZONTAL) rowGap else columnGap')
    expect(android).toContain('val crossFree = max(0f, availableCross.toFloat() - totalCross)')
    expect(android).toContain('var crossLeading = 0f')
    expect(android).toContain('crossFree / (lines.size + 1).toFloat()')
    expect(android).toContain('val stretchExtra = if (sharedCross == null && wrap && lines.size > 1 && alignContent == "stretch")')
    expect(android).toContain('else line.cross.toFloat() + stretchExtra')
    // A single-line container's one line spans its cross size, as in CSS.
    expect(android).toContain('val lineCross = if (!wrap) max(line.cross.toFloat(), availableCross.toFloat())')
    expect(android).toContain('crossOffset += lineCross + crossBetween')
  })

  it('normalizes authored container padding before layout on both hosts', () => {
    expect(ios).toContain('func nonNegative(_ value: Any?) -> CGFloat?')
    expect(ios).toContain('let padding = nonNegative(style["padding"]) ?? 0')
    expect(ios).toContain('right: nonNegative(style["paddingRight"]) ?? horizontal')
    expect(android).toContain('internal fun craftNativePadding(style: JSONObject?, name: String, fallback: Int, density: Float): Int')
    expect(android).toContain('value.isFinite() && value >= 0 && pixels.isFinite()')
    expect(android).toContain('craftNativePadding(style, "paddingLeft", horizontal, density)')
    expect(nativeLayout).toContain('const padding_left = finiteNonNegative(node.style.padding_left)')
    expect(nativeLayout).toContain('const content_x = x + padding_left')
    expect(nativeLayout).toContain('test "sanitizes non-finite and negative tree padding"')
    expect(nativeLayout).toContain('fn flexAxisGap(style: Style, direction: Axis) f32')
    expect(nativeLayout).toContain('const column_gap = axisGap(node.style.column_gap, node.style.gap)')
    expect(nativeLayout).toContain('test "sanitizes non-finite tree flex and grid gaps"')
  })

  it('rejects non-finite Android visual floats before touching native views', () => {
    expect(android).toContain('internal fun craftNativeFiniteFloat(style: JSONObject?, name: String, fallback: Float): Float')
    expect(android).toContain('value.isFinite() && narrowed.isFinite()')
    expect(android).toContain('craftNativeFiniteFloat(style, "opacity", 1f)')
    expect(android).not.toContain('style.optDouble("opacity", 1.0).toFloat()')
  })

  it('normalizes Android visual dimensions before applying drawables', () => {
    expect(android).toContain('internal fun craftNativeNonNegativeDouble(style: JSONObject?, name: String, fallback: Double): Double')
    expect(android).toContain('view.elevation = dp(craftNativeNonNegativeDouble(style, "elevation", 0.0)).toFloat()')
    expect(android).toContain('val border = craftNativeNonNegativeDouble(style, "borderWidth", 0.0)')
    expect(android).toContain('val radius = craftNativeNonNegativeDouble(style, "borderRadius", 0.0)')
    expect(android).not.toContain('val border = style.optDouble("borderWidth", 0.0)')
  })

  it('keeps intrinsic grid tracks equal across hosts', () => {
    expect(ios).toContain('let width = innerWidth ?? (CGFloat(columns) * cellWidth + gaps)')
    expect(ios).toContain('gridAutoRows = CraftNativeLength(raw["gridAutoRows"])')
    expect(ios).toContain('private enum CraftNativeLength: Equatable')
    expect(ios).toContain('var gridAutoRows: CraftNativeLength?')
    expect(ios).toContain('autoRowHeight: gridAutoRows.map { $0.resolve(innerHeight) ?? 0 }')
    expect(android).toContain('val cellWidth = max(0f, (availableWidth.toFloat() - max(0, gridColumns - 1) * gap) / max(1, gridColumns).toFloat())')
    expect(android).toContain('private data class GridLayout(val rows: List<List<Entry>>, val absolute: List<Entry>, val cellWidth: Float, val rowHeights: List<Float>)')
    expect(android).toContain('cellWidth * columns')
    expect(android).toContain('gridAutoRows = CraftNativeLength.from(style.opt("gridAutoRows"), density)')
    expect(android).toContain('gridAutoRows?.resolve(contentHeight)?.toFloat()')
    expect(android).toContain('gridAutoRows?.resolve(height - paddingTop - paddingBottom)')
  })

  it('derives ratio-constrained flex dimensions on both hosts', () => {
    expect(ios).toContain('let aspectRatio: CGFloat?')
    expect(ios).toContain('authoredCross.map { horizontal ? $0 * ratio : $0 / ratio }')
    expect(android).toContain('val aspectRatio: Double? = null')
    expect(android).toContain('val ratioWidth = style.width?.points?.coerceAtLeast(0) ?: width.takeIf { it > 0 }')
    expect(android).toContain('style.aspectRatio?.let { ratio -> style.height?.points?.coerceAtLeast(0)?.times(ratio)')
    expect(nativeLayout).toContain('aspect_ratio: ?f32 = null')
    expect(nativeLayout).toContain('test "derives aspect ratio dimensions in flex and grid trees"')
    expect(guide).toContain('`aspectRatio` derives a missing width or height')
  })

  it('registers exactly the Kotlin native methods with matching JNI descriptors', () => {
    const descriptors: Record<string, string> = {
      Activity: 'Landroid/app/Activity;',
      IntentSender: 'Landroid/content/IntentSender;',
      WebView: 'Landroid/webkit/WebView;',
      SharedPreferences: 'Landroid/content/SharedPreferences;',
      SQLiteDatabase: 'Landroid/database/sqlite/SQLiteDatabase;',
      String: 'Ljava/lang/String;',
      Boolean: 'Z', Int: 'I', Long: 'J', Float: 'F', Double: 'D',
      FloatArray: '[F', ByteArray: '[B', Unit: 'V',
    }
    const descriptor = (type: string): string => {
      const value = descriptors[type.replace(/\?$/, '')]
      if (!value) throw new Error(`Unhandled Kotlin JNI type: ${type}`)
      return value
    }
    const kotlinMethods = [...androidNative.matchAll(/private external fun (\w+)\(([\s\S]*?)\)(?:\s*:\s*(\w+\??))?/g)]
    const registeredTable = androidDispatch.slice(androidDispatch.indexOf('const natives ='), androidDispatch.indexOf('\n};', androidDispatch.indexOf('const natives =')))
    const registrations = [...registeredTable.matchAll(/\.name = "([^"]+)",\s*\.signature = "([^"]+)"/g)]
    expect(kotlinMethods.length).toBeGreaterThan(0)
    const expected = kotlinMethods.map(([, name, params, returns]) => {
      const argumentsDescriptor = params!.split(',').map(param => param.trim()).filter(Boolean).map((param) => {
        const type = /^\w+\s*:\s*(\w+\??)$/.exec(param)?.[1]
        if (!type) throw new Error(`Unhandled Kotlin native parameter: ${param}`)
        return descriptor(type)
      }).join('')
      return [name!, `(${argumentsDescriptor})${descriptor(returns || 'Unit')}`]
    })
    const actual = registrations.map(([, name, signature]) => [name!, signature!])
    expect(new Set(expected.map(([name]) => name)).size).toBe(expected.length)
    expect(new Set(actual.map(([name]) => name)).size).toBe(actual.length)
    expect(actual.sort(([a], [b]) => a!.localeCompare(b!))).toEqual(expected.sort(([a], [b]) => a!.localeCompare(b!)))
  })

  it('keeps grid alignContent in the shared layout core', () => {
    expect(nativeLayout).toContain('test "distributes leftover grid rows with align content"')
    expect(nativeLayout).toContain('test "distributes grid rows evenly with align content"')
    expect(nativeLayout).toContain('test "distributes auto rows with grid align content"')
    expect(nativeLayout).toContain('switch (align_content)')
    expect(nativeLayout).toContain('row_extra = free_rows')
    expect(ios).toContain('craft_native_grid_aligned')
    expect(ios).toContain('alignContent: craftNativeAlignContentCode(alignContent)')
    expect(ios).toContain('case "space-evenly":\n                rowLeading = gridFree / CGFloat(rowHeights.count + 1)')
    expect(android).toContain('alignContentCode(),')
    expect(androidNative).toContain('nativeGridAutoRowsAligned(')
    expect(androidNative).toContain('nativeGridAligned(')
    expect(androidDispatch).toContain('.name = "nativeGridAligned"')
    expect(androidDispatch).toContain('.name = "nativeGridAutoRowsAligned"')
    expect(ios).toContain('var rowExtra: CGFloat = 0')
    expect(android).toContain('var rowLeading = 0f')
    expect(android).toContain('rowBetween += freeRows / (rowCount + 1).toFloat()')
    expect(android).toContain('var rowTop = paddingTop.toFloat() + rowLeading')
    expect(android).toContain('val freeRows = max(0f, contentHeight.toFloat() - totalRows - rowGaps)')
    expect(android).toContain('private fun distribution(free: Float, count: Int): Pair<Float, Float>')
    expect(android).toContain('available / (count + 1).toFloat()')
  })

  it('keeps per-edge margins in native flex and grid layout', () => {
    expect(ios).toContain('marginTop: CGFloat')
    expect(ios).toContain('let horizontalMargin = number(raw["marginHorizontal"]) ?? margin')
    expect(ios).toContain('let mainLeading = horizontal ? style.marginLeft : style.marginTop')
    expect(ios).toContain('let crossTrailing = horizontal ? style.marginBottom : style.marginRight')
    expect(ios).toContain('var mainMargins: CGFloat { mainLeading + mainTrailing }')
    expect(android).toContain('craftNativeFiniteDouble(style, "marginLeft", horizontal)')
    expect(android).toContain('setMargins(')
    expect(android).toContain('entry.height + (lp?.topMargin ?: 0) + (lp?.bottomMargin ?: 0)')
    expect(android).toContain('val availableWidth = max(0f, layout.cellWidth - marginLeft - marginRight)')
    expect(android).toContain('val crossLeading = (if (orientation == HORIZONTAL)')
  })

  it('keeps flex distribution inside declared min and max bounds', () => {
    expect(nativeLayout).toContain('fn flexLambda(')
    expect(nativeLayout).toContain('fn nodeFlexUsed(')
    expect(nativeLayout).toContain('water-fill')
    expect(ios).toContain('let minMain = (horizontal ? style.minWidth : style.minHeight)?.resolve(definiteMain)')
    expect(ios).toContain('let maxMain = (horizontal ? style.maxWidth : style.maxHeight)?.resolve(definiteMain)')
    expect(ios).toContain('func fallbackWidths(for line: Range<Int>, available: CGFloat, gap: CGFloat)')
    expect(ios).toContain('frozen.insert(offset)')
    expect(ios).toContain('items[index].cross = clamp(measured.cross, item.minCross, item.maxCross)')
    expect(android).toContain('private fun fallbackFlexWidths(line: Line, available: Int, gap: Float): IntArray')
    expect(android).toContain('var bounded = raw')
    expect(android).toContain('val distributedPrimary = sharedPrimary?.get(index)?.roundToInt() ?: fallbackWidths[index]')
    expect(navigationHome).toContain('testID="flex-bound-first"')
    expect(navigationHome).toContain('"maxWidth":64')
    expect(iosNavigationTest).toContain('remaining flex space was not redistributed')
    expect(androidNavigationTest).toContain('remaining flex space was not redistributed')
  })

  it('inherits parent alignment when alignSelf is auto on both hosts', () => {
    expect(ios).toContain('alignSelf = align == "auto" ? nil : align')
    expect(android).toContain('alignSelf = craftNativeOptionalString(raw.opt("alignSelf"))?.takeUnless { it == "auto" }')
    expect(android).toContain('entry.style.alignSelf ?: alignItems')
  })

  it('uses a zero basis for positive flex shorthand on both hosts', () => {
    expect(ios).toContain('flexBasis = CraftNativeLength(raw["flexBasis"]) ?? flex.flatMap { $0 > 0 ? .points(0) : nil }')
    expect(android).toContain('flex?.takeIf { it > 0.0 }?.let { CraftNativeLength(points = 0) }')
  })

  it('clamps negative flex growth to zero on both hosts', () => {
    expect(ios).toContain('flexGrow = number(raw["flexGrow"]) ?? flex.map { max(0, $0) } ?? 0')
    expect(android).toContain('flex?.coerceAtLeast(0.0) ?: 0.0')
  })

  it('aligns omitted flex-shrink defaults for labels and scroll hosts', () => {
    expect(ios).toContain('defaultShrink = horizontal ? 1 : 0')
    expect(android).toContain('val flexShrink: Double? = null')
    expect(android).toContain('it.style.flexShrink ?: defaultFlexShrink(it.view)')
    expect(android).toContain('view is TextView && view !is Button && view !is EditText && horizontal')
  })

  it('distributes wrapped flex lines with alignContent on both hosts', () => {
    expect(ios).toContain('var alignContent = "flex-start"')
    expect(ios).toContain('case "space-between": crossBetween = free / CGFloat(lineCrosses.count - 1) + crossGap')
    expect(ios).toContain('case "space-evenly":')
    expect(ios).toContain('case "space-evenly": 6')
    expect(ios).toContain('crossBetween = free / CGFloat(lineCrosses.count + 1) + crossGap')
    expect(android).toContain('private var alignContent = "flex-start"')
    expect(android).toContain('"space-between" -> crossBetween = crossFree / (lines.size - 1).toFloat() + crossGap')
    expect(android).toContain('"space-evenly" -> {')
    expect(android).toContain('crossBetween = crossFree / (lines.size + 1).toFloat() + crossGap')
    expect(nativeLayout).toContain('6=space-evenly')
    expect(nativeLayout).toContain('test "exports evenly distributed wrapped flex lines"')
    expect(componentTypes).toContain("'space-evenly'")
    expect(android).toContain('alignContent == "stretch"')
    expect(android).toContain('ids.indices.drop(1).all { index -> ids[index] >= ids[index - 1] }')
    expect(navigationHome).toContain('testID="align-content-wrap"')
    expect(navigationHome).toContain('testID="align-content-stretch-wrap"')
    expect(navigationHome).toContain('testID="align-content-evenly-wrap"')
    expect(iosNavigationTest).toContain('alignContent did not distribute wrapped lines')
    expect(navigationHome).toContain('testID="grid-align-wrap"')
    expect(navigationHome).toContain('testID="grid-aspect-ratio-box" style={{"width":80,"aspectRatio":2')
    expect(navigationHome).toContain('testID="grid-align-evenly-wrap"')
    expect(navigationHome).toContain('testID="aspect-ratio-box"')
    expect(iosNavigationTest).toContain('grid aspectRatio did not derive height from width')
    expect(iosNavigationTest).toContain('aspectRatio did not derive height from width')
    expect(androidNavigationTest).toContain('gridAspect.height')
    expect(iosNavigationTest).toContain('grid space-evenly missed the inter-row slot')
    expect(androidNavigationTest).toContain('grid space-evenly missed the inter-row slot')
    expect(androidNavigationTest).toContain('aspectRatioBox.height')
    expect(iosNavigationTest).toContain('grid alignContent did not center its rows')
    expect(androidNavigationTest).toContain('grid alignContent did not center its rows')
    expect(androidNavigationTest).toContain('alignContent did not distribute wrapped lines')
    expect(iosNavigationTest).toContain('alignContent space-evenly missed the leading slot')
    expect(androidNavigationTest).toContain('alignContent space-evenly missed the inter-line slot')
    expect(iosNavigationTest).toContain('alignContent stretch did not expand the first line')
    expect(androidNavigationTest).toContain('alignContent stretch did not expand the first line')
    expect(ios).toContain('items[index].cross = clamp(lineCrosses[lineIndex] - item.crossMargins, item.minCross, item.maxCross)')
    expect(iosLayoutUnitTests).toContain('testAlignContentStretchExpandsAutoCrossSizes')
    expect(ios).toContain('if reverse && wrap && lines.count > 1 { lines.reverse() }')
    expect(android).toContain('if (reverse && wrap && lines.size > 1) lines.reverse()')
    expect(ios).toContain('let physicalLineOffset = crossReversed ? contentCross - lineOffset - lineCross : lineOffset')
    expect(android).toContain('val physicalLineOffset = if (wrapReverse && wrap)')
    expect(ios).toContain('stack.wrapReverse = flexWrap == "wrap-reverse"')
    expect(android).toContain('wrapReverse = flexWrap == "wrap-reverse"')
    expect(iosNavigationTest).toContain('row-reverse reversed wrapped line order')
    expect(androidNavigationTest).toContain('row-reverse reversed wrapped line order')
  })

  it('resolves percentage lengths against the native parent on both hosts', () => {
    expect(navigationHome).toContain('style={{"width":"50%","height":20}}')
    expect(navigationHome).toContain('testID="percent-basis-first"')
    expect(iosNavigationTest).toContain('percentage flex-basis was not resolved on the first child')
    expect(androidNavigationTest).toContain('percentBasisFirst.width')
    expect(ios).toContain('private static func length(_ value: CraftNativeLength?, base: CGFloat?) -> Float')
    expect(ios).toContain('width: length(style.width, base: contentWidth)')
    expect(android).toContain('val fraction: Double? = null')
    expect(android).toContain('private fun sharedLength(value: CraftNativeLength?, base: Int?): Float')
    expect(android).toContain('sharedLength(style.width, contentWidth)')
  })

  it('treats null layout values as unset on both hosts', () => {
    expect(ios).toContain('func number(_ value: Any?) -> CGFloat?')
    expect(android).toContain('private fun craftNativeNumber(value: Any?): Double?')
    expect(android).toContain('craftNativeNumber(style?.opt(name))')
    expect(android).toContain('if (value == null || value == JSONObject.NULL) return null')
    expect(android).toContain('fun number(name: String): Int?')
    expect(android).toContain('(raw.opt(name) as? Number)?.toDouble()')
    expect(android).not.toContain('raw.optDouble(name, Double.NaN)')
    expect(android).toContain('style.has("backgroundColor") && !style.isNull("backgroundColor")')
    expect(android).toContain('style.width?.resolve(base)')
    expect(android).toContain('ViewGroup.LayoutParams.WRAP_CONTENT')
    expect(android).toContain('gridAutoRows = CraftNativeLength.from(style.opt("gridAutoRows"), density)')
    expect(android).toContain('raw.opt("alignSelf")')
    expect(android).toContain('raw.opt("position")')
    expect(navigationHome).toContain('style={{"width":textWidthUnset ? null : 160')
    expect(navigationHome).toContain('testID="toggle-null-width"')
  })

  it('keeps elevation visible on both native hosts', () => {
    expect(ios).toContain('let elevation = max(0, styleNumber(style["elevation"]) ?? 0)')
    expect(ios).toContain('styleNumber(style["shadowOpacity"]) ?? (elevation > 0')
    expect(android).toContain('view.elevation = dp(craftNativeNonNegativeDouble(style, "elevation", 0.0)).toFloat()')
  })

  it('applies the public zIndex style on both native hosts', () => {
    expect(ios).toContain('view.layer.zPosition = styleNumber(style["zIndex"]) ?? 0')
    expect(android).toContain('view.z = craftNativeFiniteFloat(style, "zIndex", 0f)')
  })

  it('applies and clears text shadows on both native hosts', () => {
    expect(ios).toContain('if let shadow = textShadow(style) { attributes[.shadow] = shadow }')
    expect(ios).toContain('shadow.shadowBlurRadius = max(0, styleNumber(style["textShadowRadius"]) ?? 0)')
    expect(android).toContain('view.paint.clearShadowLayer()')
    expect(android).toContain('view.setShadowLayer(')
    expect(android).toContain('craftNativeOptionalString(style.opt("textShadowColor"))')
  })

  it('maps text decoration style and color on both native hosts', () => {
    expect(ios).toContain('addTextDecorationAttributes(style, to: &attributes)')
    expect(ios).toContain('attributes[.underlineColor] = decorationColor')
    expect(ios).toContain('case "dotted": return [.single, .patternDot]')
    expect(android).toContain('CraftTextDecorationSpan(')
    expect(android).toContain('craftNativeOptionalString(style.opt("textDecorationStyle")).orEmpty().ifBlank { "solid" }')
    expect(android).toContain('craftNativeOptionalString(style.opt("textDecorationColor"))')
    expect(android).toContain('when (craftNativeOptionalString(style.opt("textTransform")))')
    expect(android).toContain('val textAlign = craftNativeOptionalString(style.opt("textAlign"))')
    expect(navigationHome).toContain('"textDecorationStyle":"dotted"')
    expect(navigationHome).toContain('testID="name-input"')
    expect(navigationHome).toContain('"textDecorationStyle":"dashed"')
    expect(androidNavigationTest).toContain('text decoration span was not applied')
    expect(androidNavigationTest).toContain('TextInput decoration span was not applied')
  })

  it('maps dashed and dotted border styles on both native hosts', () => {
    expect(ios).toContain('fileprivate func craftApplyBorderStyle(_ style: String?, width: CGFloat, color: UIColor)')
    expect(ios).toContain('border.lineDashPattern = style == "dotted"')
    expect(ios).toContain('shape.lineDashPattern = style == "dotted"')
    expect(android).toContain('"dashed" -> setStroke(dp(border), borderColor, dp(border * 3).toFloat(), dp(border * 2).toFloat())')
    expect(android).toContain('"dotted" -> setStroke(dp(border), borderColor, dp(border).toFloat(), dp(border * 1.5).toFloat())')
    expect(android).toContain('private val borderStyle: String?')
    expect(android).toContain('DashPathEffect(floatArrayOf(width.toFloat(), width * 1.5f), 0f)')
    expect(navigationHome).toContain('"borderStyle":"dashed"')
  })

  it('maps explicit view shadows while retaining elevation fallback', () => {
    expect(ios).toContain('let shadowColor = color(style["shadowColor"]) ?? .black')
    expect(ios).toContain('view.layer.shadowOffset = CGSize(')
    expect(android).toContain('view.outlineAmbientShadowColor = alphaShadow')
    expect(android).toContain('val shadowRadius = craftNativeNonNegativeDouble(style, "shadowRadius", 0.0)')
    expect(android).toContain('val offsetX = if (view.clipToOutline) 0 else dp(craftNativeFiniteDouble(offset, "width", 0.0))')
    expect(android).toContain('outline.setRoundRect(offsetX, offsetY, target.width + offsetX, target.height + offsetY, clampedRadius)')
    expect(navigationHome).toContain('"shadowOpacity":0.35')
    expect(guide).toContain('View shadows use `shadowColor`, `shadowOpacity`,')
  })

  it('maps per-edge border widths and colors on both native hosts', () => {
    expect(ios).toContain('fileprivate func craftApplySideBorders(_ hasSideBorders: Bool')
    expect(ios).toContain('sideWidthKeys.map { styleNumber(style[$0]) ?? borderWidth }')
    expect(android).toContain('CraftNativeSideBorderDrawable(')
    expect(android).toContain('craftNativeOptionalString(style.opt("borderStyle"))?.takeIf { it == "dashed" || it == "dotted" }')
    expect(android).toContain('val overflow = craftNativeOptionalString(style.opt("overflow"))')
    expect(android).toContain('craftNativeOptionalString(style.opt("shadowColor")).orEmpty()')
    expect(android).toContain('borderTopWidth", "borderRightWidth", "borderBottomWidth", "borderLeftWidth"')
    expect(navigationHome).toContain('testID="side-border"')
    expect(navigationHome).toContain('testID="side-border" style={{"width":120,"height":24,"borderTopWidth":3')
    expect(navigationHome).toContain('"borderStyle":"dotted"')
  })

  it('maps native linear gradients with the same direction and stops', () => {
    expect(ios).toContain('private final class CraftNativeGradientLayer: CAGradientLayer')
    expect(ios).toContain('case "to-br": points = (CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1))')
    expect(android).toContain('private fun craftNativeGradientOrientation(direction: String?): GradientDrawable.Orientation')
    expect(android).toContain('"to-br" -> GradientDrawable.Orientation.TL_BR')
    expect(android).toContain('private val gradientColors: IntArray?')
    expect(android).toContain('LinearGradient(')
    expect(android).toContain('gradientVia?.let { color(it, Color.TRANSPARENT) }')
    expect(guide).toContain('gradientDirection')
    expect(guide).toContain('per-edge `borderTop*`/`borderRight*`/`borderBottom*`/`borderLeft*` values')
    expect(iosReadme).toContain('per-edge border styles')
    expect(androidReadme).toContain('per-edge border')
    expect(navigationHome).toContain('testID="gradient-box"')
    expect(navigationHome).toContain('"gradientDirection":"to-br"')
  })

  it('maps per-corner radii on both native hosts', () => {
    expect(ios).toContain('private func craftRoundedPath(_ rect: CGRect, _ rawRadii: [CGFloat]) -> CGPath')
    expect(ios).toContain('view.craftRequestedCornerRadii = hasCornerRadii')
    expect(android).toContain('setCornerRadii(cornerRadii)')
    expect(android).toContain('addRoundRect(bounds, radii, Path.Direction.CW)')
    expect(navigationHome).toContain('testID="corner-radii"')
  })

  it('applies shared view transforms on both native hosts', () => {
    expect(ios).toContain('applyTransform(style["transform"], to: view)')
    expect(ios).toContain('return Double(text).map { CGFloat($0) }')
    expect(ios).not.toContain('return Double(text).map(CGFloat.init)')
    expect(ios).toContain('affine = affine.translatedBy(x: value, y: 0)')
    expect(ios).toContain('CATransform3DRotate(threeDimensional, value, 1, 0, 0)')
    expect(android).toContain('applyTransform(view, style.optJSONArray("transform"))')
    expect(android).toContain('"translateX" -> translationX += dp(craftNativeFiniteDouble(transform, key, 0.0)).toFloat()')
    expect(android).toContain('"scaleX" -> scaleX *= craftNativeFiniteDouble(transform, key, 1.0).toFloat()')
    // Summed and multiplied first, then set once, bounded: a view throws on
    // a scale or an offset that is infinite or not a number (#528).
    expect(android).toContain('view.translationX = craftNativeLayoutNumber(translationX)')
    expect(android).toContain('view.scaleX = craftNativeLayoutNumber(scaleX)')
    expect(android).toContain('takeIf { it.isFinite() } ?: 0f')
    expect(android).toContain('private fun dp(value: Double): Int')
    expect(android).toContain('"rotateY" -> rotationY += angleDegrees(transform.opt(key))')
    expect(android).toContain('view.rotationY = craftNativeLayoutNumber(rotationY)')
    expect(android).toContain('"skewX" -> skewX += skewFactor(transform.opt(key))')
    expect(android).toContain('override fun drawChild(canvas: Canvas, child: View, drawingTime: Long)')
    expect(android).toContain('CraftNativeSkewTransforms.matrix(child)')
    expect(navigationHome).toContain('"transform":[{"translateX":4},{"scaleX":0.9},{"rotate":"2deg"},{"skewX":"6deg"},{"skewY":"-3deg"}]')
    expect(androidNavigationTest).toContain('transform translateX was not applied')
    expect(guide).toContain('View transforms\n(`translateX/Y`, `scale`, `rotate`, and `skew`)')
  })

  it('keeps horizontal list rows intrinsically sized across hosts', () => {
    expect(iosFlatList).toContain('flowLayout.scrollDirection = horizontal ? .horizontal : .vertical')
    expect(iosFlatList).toContain('maxWidth: CraftNativeFlexLayout.unbounded,')
    expect(iosFlatList).toContain('attributes.size = CGSize(width: max(1, ceil(measured.width + margins.left + margins.right)), height: max(1, height))')
    expect(iosFlatList).not.toContain('bounds.width * 0.8')
    expect(androidFlatList).toContain('if (horizontal) LayoutParams.WRAP_CONTENT else LayoutParams.MATCH_PARENT')
    expect(androidFlatList).toContain('updateVisibleHolderLayoutParams()')
    expect(androidFlatList).toContain('holder.host.layoutParams = holderLayoutParams()')
  })

  it('keeps vertical list rows intrinsically sized across hosts', () => {
    expect(iosFlatList).toContain('let width = fittingExtent ?? layoutAttributes.size.width')
    expect(iosFlatList).toContain('maxHeight: CraftNativeFlexLayout.unbounded')
    expect(iosFlatList).toContain('attributes.size = CGSize(width: max(1, width), height: max(1, ceil(measured.height + margins.top + margins.bottom)))')
    expect(androidFlatList).toContain('renderedLayout?.height ?: LayoutParams.WRAP_CONTENT')
    expect(androidFlatList).toContain('holder.host.addView(view, hostedLayout)')
  })

  it('keeps iOS FlatList fixtures aligned with the removal callback contract', () => {
    expect(iosFlatList).toContain('removeItem: @escaping (String) -> Void')
    expect((iosNativeUnitTests.match(/recycleItem:/g) ?? []).length).toBe((iosNativeUnitTests.match(/removeItem:/g) ?? []).length)
  })

  it('keeps image source lifecycles and resize modes aligned', () => {
    expect(ios).toContain('imageTasks.removeValue(forKey: id)?.cancel()')
    expect(ios).toContain('guard self.imageSources[ObjectIdentifier(view)] == requestKey else { return }')
    expect(ios).toContain('image.withRenderingMode(tintedImages.contains(ObjectIdentifier(view)) ? .alwaysTemplate : .alwaysOriginal)')
    expect(ios).toContain('private func imageDidChange(_ view: CraftNativePositionedImageView)')
    expect(ios).toContain('view.invalidateIntrinsicContentSize()')
    expect(ios).toContain('CraftNativeFlexLayout.invalidateAncestors(of: view)')
    expect(ios).toContain('case "cover": return .scaleAspectFill')
    expect(android).toContain('imageJobs.remove(view)?.cancel(true)')
    expect(android).toContain('if (imageSources[view] != requestKey) return@runOnUiThread')
    expect(android).toContain('private fun imageDidChange(view: ImageView)')
    expect(android).toContain('invalidateMeasurementAncestors(view.parent)')
    expect(android).toContain('private fun loadsImage(uri: Uri): Boolean')
    expect(android).toContain('host == "10.0.2.2"')
    expect(android).toContain('host.endsWith(".localhost")')
    expect(android).toContain('if (!loadsImage(Uri.parse(requestUri)))')
    expect(android).toContain('"cover" -> ImageView.ScaleType.CENTER_CROP')
    expect(android).toContain('val tint = style.opt("tintColor") as? String')
    expect(android).toContain('it.isBlank() || it == "null" || it == "undefined"')
    expect(android).toContain('val resolvedTint = tint')
    expect(android).toContain('runCatching { craftNativeColor(it) }.getOrNull()')
    expect(android).toContain('view.clearColorFilter()')
    expect(ios).toContain('nativeEvent: ["error": ["message": message]]')
    expect(android).toContain('JSONObject().put("error", JSONObject().put("message", message))')
  })

  it('re-measures intrinsic images after a drawable swap on both hosts', () => {
    expect(navigationHome).toContain('testID="intrinsic-image"')
    expect(navigationHome).toContain('@layout="captureIntrinsicImageLayout($event)"')
    expect(navigationHome).toContain('testID="toggle-intrinsic-image"')
    expect(iosNavigationTest).toContain('intrinsic image source change did not invalidate its parent measurement')
    expect(androidNavigationTest).toContain('awaitText(activity, "intrinsic-image-status", "intrinsic image resized")')
  })

  it('lets stopped Android activity indicators leave the indeterminate-only spinner style', () => {
    expect(android).toContain('private class CraftNativeActivityIndicator(context: Context)')
    expect(android).toContain('android.R.attr.progressBarStyleHorizontal')
    expect(android).toContain('progressDrawable = spinner?.constantState?.newDrawable()?.mutate() ?: spinner')
    expect(android).toContain('previous as? CraftNativeActivityIndicator ?: CraftNativeActivityIndicator(this)')
    expect(android).toContain('isIndeterminate = animating')
    expect(ios).toContain('scale = value.isFinite ? max(0.5, value) : 1')
    expect(android).toContain('takeIf { it.isFinite() }?.let { craftNativeLayoutNumber(it).coerceAtLeast(0.5f) } ?: 1f')
    expect(ios).toContain('let displayNone = style["display"] as? String == "none"')
    expect(ios).toMatch(/if displayNone \|\| props\["animating"\] as\? Bool == false \{\s+indicator\.stopAnimating\(\)/)
    expect(ios).toContain('indicator.isHidden = displayNone || indicator.hidesWhenStopped')
    expect(navigationHome).toContain('testID="toggle-indicator-hide"')
    expect(iosNavigationTest).toContain('a stopped indicator should reappear when hidesWhenStopped is cleared')
    expect(androidNavigationTest).toContain('hidden after dynamic prop change')
  })

  it('keeps account navigation buttons compatible with the release SDK', () => {
    expect(ios).toContain('let item = UIBarButtonItem(customView: button)')
    // iOS 26 bar-item APIs only behind a compiler guard: older SDKs in the
    // release matrix lack them, and without them iOS 26 draws the two
    // circles as tinted ovals on one glass platter.
    const guarded = '#if compiler(>=6.2)\n        if #available(iOS 26.0, *) { item.hidesSharedBackground = true; item.sharesBackground = false }\n        #endif'
    expect(ios).toContain(guarded)
    expect(ios.split('hidesSharedBackground').length - 1).toBe(1)
    expect(ios.split('sharesBackground').length - 1).toBe(1)
    // The unread dot and count are tinted symbols: iOS 26 drew a bar
    // item's plain backgroundColor white.
    expect(ios).toContain('let fill = UIImageView(image: UIImage(systemName: "circle.fill"))')
    expect(ios).toContain('fill.tintColor = dot ? .systemRed : .systemBlue')
    expect(ios).toContain('if let value = craftNativeNumber(spec["badge"]), value.intValue > 0 {')
    expect(iosLayoutUnitTests).toContain('testBooleanNavigationBadgeIsIgnored')
  })

  it('lets the keyboard cover the tab bar rather than carry it up', () => {
    const app = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    expect(app.split('.ignoresSafeArea(.keyboard, edges: .bottom)').length - 1).toBe(3)
    // The one-screen native host too: the screen avoids the keyboard itself
    // (its bottom safe area), and SwiftUI shrinking it as well took the
    // keyboard's height twice and squeezed its scroll and text views flat.
    expect(app).toMatch(/CraftNativeScreen\(config: appState\.config\)\n\s+\.ignoresSafeArea\(\.keyboard, edges: \.bottom\)/)
  })

  it('ends the hybrid web view at the keyboard, so sticky headers stay on screen', () => {
    const hybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
    const app = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    expect(hybrid).toContain('webHost.safeAreaRegions = [.keyboard]')
    expect(hybrid).toContain('CraftWebView(config: config).ignoresSafeArea(.container)')
    // The tab bar is covered while the keyboard is up, so the page stops leaving room for it.
    expect(app).toContain('let height = tabBarVisible && !keyboardUp ? Int(occupied) : 0')
  })

  it('moves the page to a native root\'s path when it has no history left to go back through', () => {
    const hybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
    expect(hybrid).toContain('hybrid.pageReset(to: rootPath)')
    expect(hybrid).toContain('hybrid.pageDepth == 0')
  })

  it('keeps FlatList gesture callbacks on the shared scroll payload', () => {
    for (const callback of ['onScroll', 'onScrollBeginDrag', 'onScrollEndDrag', 'onMomentumScrollBegin', 'onMomentumScrollEnd']) {
      const iosCallback = callback === 'onScroll' ? 'onScrollEvent' : callback
      expect(ios, `${callback} missing iOS FlatList payload`).toContain(`list.${iosCallback} =`)
      expect(android, `${callback} missing Android FlatList payload`).toContain(`list.${iosCallback} =`)
    }
    expect(ios).toContain('self?.scrollEvent(scrollView) ?? [:]')
    expect(android).toContain('flatListScrollEvent(list)')
    expect(guide).toContain('including the same')
  })

  it('treats a null image style resize mode as unset', () => {
    expect(ios).toContain('let requestedResizeMode = style["resizeMode"] as? String ?? props["resizeMode"] as? String')
    expect(ios).toContain('image.contentMode = imageContentMode(requestedResizeMode)')
    expect(android).toContain('scaleType = when (craftNativeResizeMode(style, props))')
    expect(android).toContain('image.scaleType = when (craftNativeResizeMode(style, props))')
  })

  it('recomputes iOS image clipping when resize mode changes', () => {
    expect(ios).toContain('applyImageClipping(image, contentMode: image.contentMode, style: style)')
    expect(ios).toContain('applyImageClipping(background, contentMode: background.contentMode, style: style)')
    expect(ios).toContain('let clips = authored || contentMode == .scaleAspectFill')
    expect(ios).not.toContain('image.clipsToBounds = image.clipsToBounds || image.contentMode == .scaleAspectFill')
    expect(guide).toContain('Changing `resizeMode` during reconciliation recomputes image clipping')
    expect(navigationHome).toContain('testID="dynamic-resize-image"')
    expect(navigationHome).toContain('testID="toggle-image-resize-mode"')
    expect(iosNavigationTest).toContain('dynamic image resize mode did not reconcile')
    expect(androidNavigationTest).toContain('dynamic image resize mode was not reconciled')
    expect(android).toContain('"cover" -> ImageView.ScaleType.CENTER_CROP')
    expect(android).toContain('else -> ImageView.ScaleType.CENTER_INSIDE')
  })

  it('shows local Image defaultSource placeholders before async loads', () => {
    expect(ios).toContain('updateImage(image, source: props["source"], defaultSource: props["defaultSource"])')
    expect(ios).toContain('private func immediateImage(_ source: Any?) -> UIImage?')
    expect(ios).toContain('view.image = immediateImage(defaultSource).map { imageForDisplay($0, view: view) }')
    expect(android).toContain('updateImage(screen, image, props.opt("source"), props.opt("defaultSource"))')
    expect(android).toContain('private fun immediateImage(uri: String): Bitmap?')
    expect(android).toContain('immediateImage(imageUri(defaultSource))?.let(view::setImageBitmap)')
  })

  it('preserves image failure accessibility details across reconciliation', () => {
    expect(ios).toContain('private var imageErrors: [ObjectIdentifier: String] = [:]')
    expect(ios).toContain('imageErrors[ObjectIdentifier(view)] = message')
    expect(ios).toContain('if (type == "Image" || type == "ImageBackground"), let message = imageErrors[ObjectIdentifier(view)]')
    expect(ios).toContain('if imageSources[id] == "" { return }')
    expect(ios).toContain('imageSources[id] = ""')
    expect(android).toContain('if (control is ImageView) imageErrors[control]?.let')
    expect(android).toContain('else if (control is CraftNativeImageBackgroundView) imageErrors[control.image]?.let')
    expect(android).toContain('if (!current.contains(message))')
    expect(android).toContain('current.ifBlank { view.tag?.toString() ?: "Image" }')
    expect(android).toContain('joinToString(", ")')
    expect(android).toContain('if (imageSources[view] == "") return')
    expect(android).toContain('imageSources[view] = ""')
  })

  it('keeps activity indicator visibility and sizing props aligned', () => {
    expect(ios).toContain('if let numericSize = number(requestedSize)')
    expect(navigationHome).toContain('testID="boolean-indicator"')
    expect(iosNavigationTest).toContain('Boolean ActivityIndicator size was treated as numeric')
    expect(androidNavigationTest).toContain('Boolean ActivityIndicator size was treated as numeric')
    expect(ios).toContain('indicator.indicatorScale = scale')
    expect(ios).toContain('affine = affine.scaledBy(x: intrinsicScale, y: intrinsicScale)')
    expect(ios).toContain('indicator.hidesWhenStopped = props["hidesWhenStopped"] as? Bool ?? true')
    expect(ios).toContain('indicator.stopAnimating()')
    expect(android).toContain('val requestedSize = props.opt("size")')
    expect(android).toContain('val intrinsicScale = (view as? CraftNativeActivityIndicator)?.indicatorScale ?: 1f')
    expect(android).toContain('is Number -> (requestedSize.toDouble() / 24.0).takeIf { it.isFinite() }?.let { craftNativeLayoutNumber(it).coerceAtLeast(0.5f) } ?: 1f')
    expect(android).toContain('isIndeterminate = animating')
    expect(android).toContain('craftNativeBoolean(props.opt("hidesWhenStopped"), true)')
    expect(android).toContain('if (craftNativeOptionalString(style.opt("display")) == "none" || (!animating && hidesWhenStopped))')
    expect(android).toContain('indeterminateTintList = (craftNativeOptionalString(props.opt("color")) ?: craftNativeOptionalString(style.opt("color")))')
    expect(androidNavigationTest).toContain('authored activity-indicator color was not applied')
  })

  it('snaps controlled slider values on initial render across hosts', () => {
    expect(ios).toContain('slider.value = snappedSliderValue(value, for: slider)')
    expect(android).toContain('val requested = craftNativeFiniteNumber(props, "value", minimum)')
    expect(android).toContain('if (step != null) minimum + ((requested - minimum) / step).roundToInt() * step else requested')
    expect(android).toContain('val progressMax = step?.let {')
    expect(android).toContain('ceil((maximum - minimum) / it).toLong()')
    expect(android).toContain('.coerceIn(1L, Int.MAX_VALUE.toLong())')
    expect(android).toContain('((value - minimum) / step).roundToInt().coerceIn(0, max)')
  })

  it('preserves exact Android slider step values for large ranges', () => {
    expect(android).toContain('minimum + progress * step else')
    expect(android).toContain('minimum + seekBar.progress * step else')
    expect(android).toContain('.coerceIn(minimum, maximum)')
    expect(android).not.toContain('val snappedProgress = (((value - minimum) / (maximum - minimum)) * max)')
  })

  it('resets removed accessibility metadata on both hosts', () => {
    expect(ios).toContain('} else if type != "TextInput" && type != "DatePicker" {\n            view.accessibilityValue = nil')
    expect(android).toContain('view.contentDescription = when {')
    expect(android).toContain('else -> null')
    expect(android).toContain('view.tooltipText = craftNativeOptionalString(props.opt("accessibilityHint"))')
    expect(android).toContain('val label = craftNativeOptionalString(props.opt("accessibilityLabel"))')
    expect(android).toContain('val value = craftNativeOptionalString(props.opt("accessibilityValue"))')
    expect(android).toContain('if (host.tooltipText != null) info.hintText = host.tooltipText')
    expect(android).toContain('info.isEnabled = host.isEnabled && !disabled')
  })

  it('keeps generic pressable views interactive without disabling scroll containers', () => {
    expect(ios).toContain('if !ownsTouches(view) { view.isUserInteractionEnabled = actionable || longPressHandlers[id] != nil || panHandlers[id] != nil || pinchHandlers[id] != nil || view is CraftNativeFlowView }')
    expect(ios).toContain('if let handler, !handler.isEmpty { handlers[id] = handler }')
    expect(ios).toContain('let handler = handler?.isEmpty == false ? handler : nil')
    expect(ios).toContain('list.onMomentumScrollEnd = nonEmptyHandler(events["onMomentumScrollEnd"]).map')
    expect(ios).toContain('private func nonEmptyHandler(_ handler: String?) -> String?')
    expect(ios).toContain('nonEmptyHandler(events["onPress"]) ?? nonEmptyHandler(events["onClick"])')
    expect(ios).toContain('nonEmptyHandler(events["onChange"]) ?? nonEmptyHandler(events["onChangeText"])')
    expect(ios).toContain('nonEmptyHandler(events["onValueChange"]) ?? nonEmptyHandler(events["onChange"])')
    expect(android).toContain('control.isClickable = true')
    expect(android).toContain('control.setOnClickListener {')
  })

  it('delivers long-press events and releases their native handlers', () => {
    expect(ios).toContain('private var longPressHandlers: [ObjectIdentifier: String] = [:]')
    expect(ios).toContain('UILongPressGestureRecognizer(target: self, action: #selector(viewLongPressed(_:)))')
    expect(ios).toContain('guard sender.state == .began')
    expect(ios).toContain('longPressRecognizers.removeValue(forKey: id)')
    expect(ios).toContain('handlers[ObjectIdentifier(view)] != nil || longPressHandlers[ObjectIdentifier(view)] != nil')
    expect(android).toContain('val longPressHandlers = mutableMapOf<View, String>()')
    expect(android).toContain('craftNativeEventName(events, "onLongPress").takeUnless { longPressDisabled } ?: ""')
    expect(android).toContain('val longPressDisabled = craftNativeBoolean(props.opt("disabled")) ||')
    expect(android).toContain('control.setOnLongClickListener {')
    expect(android).toContain('screen.longPressHandlers.keys.removeAll(released)')
    expect(guide).toContain('`onLongPress`')
    // Android times a long click in View.onTouchEvent, and a pressable with
    // onPress answers every touch event in a listener of its own, so that
    // never ran: a finger held on a row sent its press on lift, and
    // onLongPress (or a contextMenu) was never reached (#529). The listener
    // now times the hold itself, and a hold that was handled is not a press.
    expect(android).toContain('private object CraftNativePressHolds {')
    expect(android).toContain('view.postDelayed(fire, android.view.ViewConfiguration.getLongPressTimeout().toLong())')
    expect(android).toContain('if (view.isAttachedToWindow && view.isLongClickable && view.performLongClick()) handled[view] = true')
    expect(android).toContain('CraftNativePressHolds.began(view, event)')
    expect(android).toContain('android.view.MotionEvent.ACTION_MOVE -> {\n                                CraftNativePressHolds.moved(view, event)')
    expect(android).toContain('val held = CraftNativePressHolds.ended(view)')
    expect(android).toContain('if (event.actionMasked == android.view.MotionEvent.ACTION_UP && !held && inside) {')
    expect(androidNavigationTest).toContain('fun aHeldPressableSendsItsLongPressAndNoPress()')
    expect(guide).toContain('a held finger is the long\npress, and lifting it afterwards is not a press')
    expect(ios).toContain('if !ownsTouches(view) { view.isUserInteractionEnabled = true }')
    expect(ios).toContain('view.isUserInteractionEnabled = handlers[id] != nil || linkTargets[id] != nil || panHandlers[id] != nil || pinchHandlers[id] != nil || view is CraftNativeFlowView')
  })

  it('lets accessibility disabled state disable controls without re-enabling them', () => {
    expect(ios).toContain('if let control = view as? UIControl {')
    expect(ios).toContain('else if handlers[ObjectIdentifier(view)] != nil || longPressHandlers[ObjectIdentifier(view)] != nil {')
    expect(android).toContain('} else if (disabled) {\n            view.isEnabled = false')
    expect(android).not.toContain('if (state != null && state.has("disabled")) view.isEnabled = !disabled')
    expect(iosNavigationTest).toContain('clearing accessibilityState.disabled should restore the link')
    expect(iosNavigationTest).toContain('clearing accessibilityState.disabled should restore a generic pressable')
  })

  it('restores generic Android pressables when accessibility disabled clears', () => {
    expect(android).toContain('if (type !in setOf("Button", "Link", "Checkbox", "TextInput", "Picker", "SegmentedControl", "DatePicker", "Modal", "Switch", "Slider", "ActivityIndicator")) {\n            view.isEnabled = !disabled')
  })

  it('dismisses the keyboard from native scroll containers on drag', () => {
    expect(ios).toContain('scroll.keyboardDismissMode = keyboardDismissMode(props["keyboardDismissMode"])')
    expect(ios).toContain('case "interactive": return .interactive')
    expect(android).toContain('keyboardDismissMode: String')
    expect(android).toContain('keyboardDismissMode in setOf("on-drag", "interactive")')
    expect(android).toContain('hideSoftInputFromWindow(nativeScroll.windowToken, 0)')
    expect(ios).toContain('list.keyboardDismissMode = keyboardDismissMode(props["keyboardDismissMode"])')
    expect(android).toContain('setKeyboardDismissMode(craftNativeOptionalString(props.opt("keyboardDismissMode")).orEmpty())')
    expect(androidFlatList).toContain('fun setKeyboardDismissMode(mode: String, dismissKeyboard: () -> Unit)')
    expect(androidFlatList).toContain('android.view.MotionEvent.ACTION_MOVE')
    expect(navigationHome).toContain('<ScrollView testID="native-scroll" keyboardDismissMode="on-drag"')
    expect(navigationHome).toContain('<ScrollView testID="native-root-scroll" style={{"flex":1}}>')
    expect(navigationHome).toContain('keyboardShouldPersistTaps="handled"')
    expect(navigationDetails).toContain('keyboardShouldPersistTaps="handled"')
    expect(guide).toContain('both hosts, including keyboard and return-key traits on multiline inputs')
    expect(guide).toContain('`ScrollView` and `FlatList` emit the scroll callbacks described above, accept')
  })

  it('keeps keyboard tap persistence aligned across scroll hosts', () => {
    expect(ios).toContain('scroll.setKeyboardShouldPersistTaps(props["keyboardShouldPersistTaps"])')
    expect(ios).toContain('private var keyboardShouldPersistTaps = "never"')
    expect(iosFlatList).toContain('func setKeyboardShouldPersistTaps(_ value: Any?)')
    expect(ios).toContain('list.setKeyboardShouldPersistTaps(props["keyboardShouldPersistTaps"])')
    expect(android).toContain('setKeyboardShouldPersistTaps(craftNativeOptionalString(props.opt("keyboardShouldPersistTaps")) ?: "never")')
    expect(android).toContain('craftNativeOptionalString(style.opt("flexDirection")) in setOf("row", "row-reverse")')
    expect(android).toContain('"handled" -> (scroller as? ViewGroup)')
    expect(androidFlatList).toContain('fun setKeyboardShouldPersistTaps(value: String?)')
    expect(androidFlatList).toContain('shouldDismissKeyboard(event)')
    expect(guide).toContain('keyboardShouldPersistTaps')
  })

  it('delivers ScrollView momentum callbacks on both hosts', () => {
    expect(ios).toContain('events["onMomentumScrollBegin"]')
    expect(ios).toContain('scrollViewWillBeginDecelerating')
    expect(ios).toContain('scrollViewDidEndDecelerating')
    expect(android).toContain('scrollMomentumBeginHandlers')
    expect(android).toContain('onMomentumBegin: (() -> Unit)?')
    expect(android).toContain('if (moved && !momentumActive)')
    expect(guide).toContain('`onMomentumScrollBegin` and `onMomentumScrollEnd`')
  })

  it('forwards FlatList scroll and momentum callbacks through virtualized hosts', () => {
    expect(ios).toContain('list.onScrollEvent = nonEmptyHandler(events["onScroll"])')
    expect(iosFlatList).toContain('var onMomentumScrollBegin: ((UIScrollView) -> Void)?')
    expect(iosFlatList).toContain('func scrollViewDidEndDecelerating')
    expect(android).toContain('list.onScrollEvent = craftNativeEventName(events, "onScroll")')
    expect(androidFlatList).toContain('var onMomentumScrollEnd: (() -> Unit)? = null')
    expect(androidFlatList).toContain('RecyclerView.SCROLL_STATE_SETTLING')
  })

  it('keeps the maintained navigation fixture on the host-neutral keyed ScrollView path', () => {
    expect(android).toContain('val authoredThreshold = craftNativeNonNegativeDouble(props, "onEndReachedThreshold", threshold)')
    expect(android).toContain('endReachedThreshold = authoredThreshold')
    expect(navigationHome).toContain('testID="native-root-overlay"')
    expect(iosNavigationTest).toContain('root absolute sibling moved with ScrollView content')
    expect(androidNavigationTest).toContain('root absolute sibling moved with ScrollView content')
    expect(iosLayoutUnitTests).toContain('testAPlainRootKeepsAnAbsoluteSiblingPinnedBesideItsScrollView')
    expect(iosLayoutUnitTests).toContain('absolute sibling followed scroll content')
    expect(navigationDetails).toContain('<ScrollView')
    expect(navigationDetails).toContain(':for="(item, index) in people"')
    expect(navigationDetails).toContain(':stickyHeaderIndices="[0]"')
    expect(navigationDetails).toContain(':key="item.id"')
    expect(navigationDetails).toContain(':text="\'People: \' + people().length + \'; events: \' + listEvents"')
    expect(navigationDetails).toContain('testID="load-more-people"')
  })

  it('covers Android per-screen background options in the maintained fixture', () => {
    expect(navigationHome).toContain('testID="toggle-screen-background"')
    expect(navigationHome).toContain("setOptions({ backgroundColor: solid ? '#123456' : null })")
    expect(androidNavigationTest).toContain('fun nativeScreenBackgroundOptionAppliesAndResets()')
    expect(androidNavigationTest).toContain('is ColorDrawable -> background.color')
    expect(androidNavigationReadme).toContain('toggles a screen\'s explicit `backgroundColor`')
  })

  it('resets recycled Android button padding when a keyed style is removed', () => {
    expect(navigationHome).toContain('testID="toggle-button-padding"')
    expect(androidNavigationTest).toContain('removed button padding style was retained')
    expect(android).toContain('view.javaClass == TextView::class.java || view.javaClass == Button::class.java')
    expect(android).toContain('clear that old value just as iOS reapplies its padding every')
  })

  it('restores the native baseline when recycled Android input padding is removed', () => {
    expect(navigationHome).toContain('testID="toggle-input-padding"')
    expect(navigationHome).toContain('"paddingHorizontal":inputPadded ? 24 : null')
    expect(androidNavigationTest).toContain('removed input padding style was retained')
    expect(android).toContain('private val inputPaddingDefaults = mutableMapOf<EditText, IntArray>()')
    expect(android).toContain('Restore the native baseline')
  })

  it('clears Android icon minimums when explicit dimensions are authored', () => {
    expect(navigationHome).toContain('testID="toggle-icon-size"')
    expect(navigationHome).toContain('"width":iconSized ? 24 : null')
    expect(androidNavigationTest).toContain('explicit icon size retained the implicit minimum')
    expect(android).toContain('val hasExplicitWidth = style.has("width") && !style.isNull("width")')
    expect(android).toContain('view.minimumWidth = 0')
  })

  it('restores iOS multiline input insets when authored padding is removed', () => {
    expect(navigationHome).toContain('"paddingVertical":inputPadded ? 12 : null')
    expect(iosNavigationTest).toContain('multiline input padding was retained after removal')
    expect(ios).toContain('func applyAuthoredPadding(_ padding: UIEdgeInsets)')
    expect(ios).toContain('nativeLineFragmentPadding ?? 0')
    expect(ios).toContain('craftTextView.applyAuthoredPadding(padding)')
  })

  it('applies ImageBackground tint to the Android inner image', () => {
    expect(navigationHome).toContain('"tintColor":imageTinted ? "#2563eb" : null')
    expect(androidNavigationTest).toContain('initial ImageBackground tint was not applied')
    expect(androidNavigationTest).toContain('ImageBackground lost its cleared tint state')
    expect(androidNavigationTest).toContain('ImageBackground tint was not restored')
    expect(navigationHome).toContain('testID="toggle-invalid-image-tint"')
    expect(androidNavigationTest).toContain('invalid ImageBackground tint should clear its color filter')
    expect(android).toContain('craftNativeOptionalString(style.opt("tintColor"))')
    expect(android).toContain('image.clearColorFilter()')
  })

  it('applies ImageBackground tint to the iOS image view and clears it', () => {
    expect(ios).toContain('let backgroundID = ObjectIdentifier(background)')
    expect(ios).toContain('tintedImages.insert(backgroundID)')
    expect(ios).toContain('background.tintColor = tint')
    expect(ios).toContain('tintedImages.remove(backgroundID)')
    expect(ios).toContain('if let current = background.image { background.image = imageForDisplay(current, view: background) }')
    expect(iosNativeUnitTests).toContain('func testImageBackgroundTintFollowsStyle()')
  })

  it('exercises independent floating iOS navigation buttons in the maintained fixture', () => {
    expect(navigationHome).toContain("id: 'fixture-messages'")
    expect(navigationHome).toContain("id: 'fixture-account'")
    expect(iosNavigationTest).toContain('testMultipleFloatingNavigationButtonsStayIndependent')
    expect(iosNavigationTest).toContain('navigation button grew into a shared slab')
    expect(iosNavigationTest).toContain('navigation button ran past the screen edge')
    expect(iosNavigationTest).toContain('floating navigation buttons overlapped into one platter')
    expect(iosNavigationReadme).toContain('non-overlapping 36–52 point')
    expect(androidNavigationReadme).toContain('same two right navigation buttons')
  })

  it('keeps SectionList on the maintained native scroll path', () => {
    expect(navigationHome).toContain('<SectionList testID="native-section-list"')
    expect(ios).toContain('case "ScrollView", "SectionList":')
    expect(android).toContain('"ScrollView", "SectionList" ->')
    expect(androidBuilderTest).toContain('"ScrollView", "SectionList" -> (previous as? CraftNativeScrollView')
    expect(guide).toContain('`SectionList` currently follows the same native scroll host')
    expect(navigationHome).toContain('@scroll="captureSectionScroll()"')
    expect(navigationHome).toContain('testID="native-section-footer"')
    expect(iosNavigationTest).toContain('sectionList.swipeUp()')
    expect(iosNavigationTest).toContain('section-scroll-status')
    expect(androidNavigationTest).toContain('awaitText(activity, "section-scroll-status", "Section scrolls: 1")')
  })

  it('sanitizes FlatList end thresholds before native pagination math', () => {
    expect(ios).toContain('Double(number(props["onEndReachedThreshold"]) ?? number(props["threshold"]) ?? 0.1)')
    expect(ios).toContain('endReachedThreshold: threshold')
    expect(android).toContain('val authoredThreshold = craftNativeNonNegativeDouble(props, "onEndReachedThreshold", threshold)')
    expect(android).toContain('endReachedThreshold = authoredThreshold')
    expect(androidFlatList).toContain('endReachedThreshold.takeIf { it.isFinite() }?.coerceAtLeast(0.0) ?: 0.1')
  })

  it('keeps picker initialization assertions aligned with the shared status baseline', () => {
    expect(androidNavigationTest).toContain('initial picker selection must not emit onChange", "button prop default"')
    // Each host checks the status its own last action wrote: Android reaches
    // the picker after resetting the direct button color, iOS after the switch.
    expect(iosNavigationTest).toContain('app.staticTexts["native-link-status"].label, "switch on"')
  })

  it('keeps FlatList pull-to-refresh aligned across hosts', () => {
    expect(iosFlatList).toContain('UIRefreshControl')
    expect(iosFlatList).toContain('func setRefreshHandler(_ handler: (() -> Void)?, refreshing: Bool)')
    expect(iosFlatList).toContain('func setRefreshAppearance(_ props: [String: Any])')
    expect(ios).toContain('let propRefresh = props["refreshControl"] as? [String: Any] ?? [:]')
    expect(ios).toContain('list.setRefreshAppearance(propRefresh)')
    expect(ios).toContain('events["onRefresh"]')
    expect(ios).toContain('list.setRefreshHandler(nil, refreshing: false)')
    expect(android).toContain('CraftNativeRefreshableFlatList')
    expect(android).toContain('craftNativeEventName(events, "onRefresh")')
    expect(android).toContain('val propRefresh = props.optJSONObject("refreshControl") ?: JSONObject()')
    expect(android).toContain('setRefreshAppearance(craftNativeRefreshProps(propRefresh, craftNativeHasRefreshIndicator(children)), refreshTintFallback(screen))')
    expect(android).toContain('private fun refreshTintFallback(screen: Screen): Int')
    expect(androidRefreshableFlatList).toContain('fun setRefreshAppearance(props: JSONObject, fallback: Int)')
    expect(androidRefreshableFlatList).toContain('runCatching { craftNativeColor(it) }.getOrNull() } ?: fallback')
    expect(androidFlatListTest).toContain('invalid refresh tint should use the screen fallback')
    expect(androidRefreshableFlatList).toContain('SwipeRefreshLayout')
    expect(androidRefreshableFlatList).toContain('isRefreshing = handler != null && refreshing')
    expect(androidRefreshableFlatList).toContain('isRefreshing = false')
    expect(guide).toContain('pull-to-refresh')
  })

  it('tests the iOS refresh control callback and controlled state', () => {
    expect(iosNativeUnitTests).toContain('testFlatListRefreshControlForwardsAndTracksControlledState')
    expect(iosNativeUnitTests).toContain('control.sendActions(for: .valueChanged)')
    expect(iosNativeUnitTests).toContain('XCTAssertTrue(control.isRefreshing)')
  })

  it('emits onLayout for virtualized rows on both hosts', () => {
    expect(ios).toContain('flatListRows[ObjectIdentifier(list)]?.values.forEach { emitLayoutEvents(for: $0) }')
    expect(android).toContain('private fun emitLayoutEvents(screen: Screen, view: View)')
    expect(androidFlatList).toContain('var onLayoutChanged: (() -> Unit)? = null')
    expect(androidFlatList).toContain('onLayoutChanged?.invoke()')
    expect(androidFlatList).toContain('override fun onScrolled(recyclerView: RecyclerView, dx: Int, dy: Int)')
    expect(android).toContain('list.onLayoutChanged = {')
    expect(iosFlatList).toContain('onLayoutChanged?()')
  })

  it('keeps the native navigation fixture honest about recycled row layouts', () => {
    const details = readFileSync(join(root, 'packages/ios/fixtures/native-navigation/Details.stx'), 'utf8')
    const iosTests = readFileSync(join(root, 'packages/ios/fixtures/native-navigation/NativeNavigationUITests.swift'), 'utf8')
    const androidTests = readFileSync(join(root, 'packages/android/fixtures/native-navigation/NativeNavigationTest.kt'), 'utf8')
    expect(details).toContain('@layout="captureRowLayout()"')
    expect(details).toContain('@refresh="refreshPeople()"')
    expect(details).toContain('refreshing={peopleRefreshing}')
    expect(iosTests).toContain('ScrollView pull-to-refresh did not invoke onRefresh')
    expect(androidTests).toContain('pullToRefresh(peopleHost)')
    expect(details).toContain('testID="people-layout-status"')
    expect(iosTests).toContain('ScrollView did not report a row layout after insertion')
    expect(androidTests).toContain('awaitLayoutIncrease(activity, "people-layout-status", initialRowLayouts)')
    expect(androidTests).not.toContain('Rows laid out: ${initialRowLayouts + 1}')
    expect(iosNavigationScript).toContain("const prepareOnly = process.argv.includes('--prepare-only')")
    expect(iosNavigationScript).toContain("console.log('iOS native navigation fixture prepared')")
  })

  it('finds Android scroll controls through the native wrapper', () => {
    expect(androidNavigationTest).toContain('private fun awaitHorizontalScroller(activity: MainActivity, id: String)')
    expect(androidNavigationTest).toContain('findType(host, android.widget.HorizontalScrollView::class.java)')
    expect(androidNavigationTest).not.toContain('awaitView(activity, "tab-swipe-carousel") as android.widget.HorizontalScrollView')
    expect(android).toContain('internal class CraftNativeScrollView(context: Context) : SwipeRefreshLayout(context)')
    expect(android).toContain('private val horizontal = object : HorizontalScrollView(context)')
  })

  it('keeps the hybrid web transition fixture wired into iOS mobile E2E', () => {
    expect(hybridNavigationScript).toContain("'HybridNative.stx'")
    expect(hybridNavigationScript).toContain("'HybridNavigationUITests.swift'")
    expect(hybridNavigationScript).toContain('Bun.serve')
    expect(hybridNavigationScript).toContain('const firstPort = 38000 + (process.pid % 1000)')
    expect(hybridNavigationScript).toContain("const devServerURL = server?.url.toString() ?? 'http://127.0.0.1:38000/'")
    expect(hybridNavigationScript).toContain("console.log('Hybrid navigation simulator tests passed')")
    expect(hybridNavigationTest).toContain('testShellWebPushKeepsTheOutgoingPageVisible')
    // The precondition waits for the home page's first paint, bounded, and
    // keeps the frame it saw if that never comes (#550). One sample after the
    // button existed read a blank frame on a slow runner.
    expect(hybridNavigationTest).toContain('while visiblePage(screenshot) != .home && Date() < painted {')
    expect(hybridNavigationTest).toContain('let painted = Date().addingTimeInterval(30)')
    expect(hybridNavigationTest).toContain('attachment.name = "Home page not painted before the push"')
    expect(hybridNavigationTest).not.toContain('XCTAssertEqual(visiblePage(XCUIScreen.main.screenshot()), .home)')
    // And the transition after the tap still fails on any blank frame.
    expect(hybridNavigationTest).toContain('"the web page went blank during the hybrid push"')
    expect(hybridNavigationReadme).toContain('does not model a page-router web-to-web navigation')
    expect(hybridNavigationReadme).toContain('outgoing page during the UIKit transition')
    expect(mobileE2EWorkflow).toContain('Test hybrid web navigation transitions')
    expect(mobileE2EWorkflow).toContain('packages/ios/scripts/test-hybrid-navigation.ts')
  })

  it('keeps variable FlatList row heights intrinsic on both hosts', () => {
    expect(iosFlatList).not.toContain('sizeForItemAt indexPath')
    expect(iosNativeUnitTests).toContain('testFlatListUsesIntrinsicHeightsForVariableRows')
    expect(androidFlatListTest).toContain('usesRenderedHeightsForVariableRows')
    expect(androidFlatList).toContain('renderedLayout?.height ?: LayoutParams.WRAP_CONTENT')
  })

  it('keeps vertical FlatList row roots full-width across hosts', () => {
    expect(iosFlatList).toContain('view.leadingAnchor.constraint(equalTo: contentView.leadingAnchor)')
    expect(iosFlatList).toContain('contentView.trailingAnchor.constraint(equalTo: view.trailingAnchor)')
    expect(androidFlatList).toContain('val hostedWidth = if (!horizontal && renderedWidth == LayoutParams.WRAP_CONTENT)')
    expect(androidFlatList).toContain('LayoutParams.MATCH_PARENT')
    expect(androidFlatListTest).toContain('verticalRowsFillTheListWidthWhenNoWidthIsAuthored')
  })

  it('insets a FlatList row by its own margins on both hosts', () => {
    // A row's `mx-4` (HQ's grouped rows) leaves room either side, as a column does.
    expect(iosFlatList).toContain('let margins = view.craftLayoutMargins')
    expect(iosFlatList).toContain('let inner = max(0, width - margins.left - margins.right)')
    expect(ios).toContain('var craftLayoutMargins: UIEdgeInsets')
    expect(iosNativeUnitTests).toContain('func testFlatListRowsKeepTheirOwnSideMargins()')
    expect(androidFlatList).toContain('if (renderedLayout is ViewGroup.MarginLayoutParams) {')
  })

  it('plays SMIL path keyframes on native SVG on both hosts, only while shown', () => {
    expect(ios).toContain('static func keyframe(_ props: [String: Any], at elapsed: CFTimeInterval) -> [Any]?')
    expect(ios).toContain('CraftNativeFrameClock.shared.request(self) { [weak self] _ in self?.nextFrame() }')
    expect(ios).toContain('!UIAccessibility.isReduceMotionEnabled')
    expect(android).toContain('fun keyframe(props: JSONObject, elapsed: Double): List<Float>?')
    expect(android).toContain('android.view.Choreographer.getInstance().postFrameCallback(frameCallback)')
    expect(android).toContain('ValueAnimator.areAnimatorsEnabled()')
    expect(iosNativeUnitTests).toContain('func testSvgKeyframesPlayBetweenTheirKeyTimes()')
    expect(iosNativeUnitTests).toContain('func testAnimatedSvgAsksForFramesOnlyWhileOnScreen()')
  })

  it('verifies intrinsic horizontal FlatList row widths on both hosts', () => {
    expect(iosNativeUnitTests).toContain('testFlatListKeepsHorizontalRowsIntrinsicallySized')
    expect(androidFlatListTest).toContain('horizontalRowsKeepIntrinsicWidthWhenNoWidthIsAuthored')
    expect(iosFlatList).toContain('maxWidth: CraftNativeFlexLayout.unbounded')
    expect(androidFlatList).toContain('if (horizontal) LayoutParams.WRAP_CONTENT else LayoutParams.MATCH_PARENT')
  })

  it('keeps FlatList scroll indicators and bounce axes configurable on both hosts', () => {
    expect(ios).toContain('list.showsVerticalScrollIndicator = props["showsVerticalScrollIndicator"] as? Bool ?? true')
    expect(ios).toContain('list.alwaysBounceHorizontal = props["alwaysBounceHorizontal"] as? Bool ?? horizontal')
    expect(iosNativeUnitTests).toContain('testFlatListScrollIndicatorsAndBounceAxesFollowProps')
    expect(android).toContain('list.setScrollIndicators(')
    expect(android).toContain('list.setBounceOptions(')
    expect(androidFlatList).toContain('fun setScrollIndicators(vertical: Boolean, horizontal: Boolean)')
    expect(androidFlatList).toContain('fun setBounceOptions(enabled: Boolean, vertical: Boolean, horizontal: Boolean)')
    expect(androidFlatListTest).toContain('appliesScrollIndicatorsAndBounceAxes')
  })

  it('keeps FlatList scrollEnabled native on Android without disabling row touches', () => {
    expect(android).toContain('list.setScrollEnabled(craftNativeBoolean(props.opt("scrollEnabled"), true))')
    expect(androidFlatList).toContain('override fun onInterceptTouchEvent(event: android.view.MotionEvent): Boolean')
    expect(androidFlatList).toContain('if (!scrollEnabled) return false')
    expect(androidFlatListTest).toContain('preservesRowTouchTargetsWhenScrollingIsDisabled')
  })

  it('keeps non-scrolling FlatList intrinsic height aligned across hosts', () => {
    expect(iosFlatList).toContain('func fittingHeight(width: CGFloat)')
    expect(ios).toContain('list.onFittingHeightChanged = { [weak list] in')
    expect(androidFlatList).toContain('if (!scrollEnabled && !horizontal && heightMode != MeasureSpec.EXACTLY)')
    expect(androidFlatList).toContain('computeVerticalScrollRange()')
    expect(androidFlatList).toContain('var onContentSizeChanged: (() -> Unit)? = null')
    expect(android).toContain('CraftNativeFlexLayout.invalidateMeasurementAncestors(list.parent)')
    expect(androidFlatListTest).toContain('nonScrollingListMeasuresItsFullContentHeight')
  })

  it('pins Android sticky headers below the authored ScrollView inset', () => {
    expect(android).toContain('var pinnedBottom = content.paddingTop')
    expect(androidNavigationTest).toContain('ScrollView sticky header did not remain pinned')
  })

  it('keeps FlatList paging enabled through both native hosts', () => {
    expect(ios).toContain('list.isPagingEnabled = props["pagingEnabled"] as? Bool ?? false')
    expect(android).toContain('list.setPagingEnabled(craftNativeBoolean(props.opt("pagingEnabled")))')
    expect(androidFlatList).toContain('PagerSnapHelper')
    expect(androidFlatList).toContain('fun setPagingEnabled(enabled: Boolean)')
    expect(androidFlatListTest).toContain('appliesPagingToNativeList')
    expect(iosNativeUnitTests).toContain('testFlatListPagingFollowsProps')
  })

  it('keeps FlatList scrollTarget wired through virtualized hosts', () => {
    expect(ios).toContain('list.setScrollTarget(props["scrollTarget"])')
    expect(iosFlatList).toContain('func setScrollTarget(_ value: Any?)')
    expect(android).toContain('list.setScrollTarget(props.opt("scrollTarget"))')
    expect(androidFlatList).toContain('fun setScrollTarget(value: Any?)')
    expect(iosFlatList).toContain('guard !isApplyingSnapshot, pendingApply == nil')
    expect(iosFlatList).toContain('func scrollViewDidEndScrollingAnimation(')
    expect(androidFlatList).toContain('else if (!isSubmittingList) pendingScrollTarget = null')
    expect(androidFlatListTest).toContain('acceptsVirtualizedScrollTargets')
    expect(iosNativeUnitTests).toContain('testFlatListScrollTargetIsAccepted')
    expect(iosNativeUnitTests).toContain('testFlatListScrollTargetReachesTheTrueEndOfTallRowsAddedWithIt')
    expect(guide).toContain('`pagingEnabled` snaps virtualized rows to viewport pages')
    expect(iosScreenReadme).toContain('FlatList paging and row `scrollTarget` reconciliation')
    expect(androidNavigationReadme).toContain('paging, disabled-scroll row interaction')
  })

  it('routes authored links through both native hosts', () => {
    expect(navigationHome).toContain('<a testID="native-route-link" href="/linked-details">')
    expect(ios).toContain('private var linkTargets: [ObjectIdentifier: String] = [:]')
    expect(ios).toContain('hybridEvents?.nativeScreen(self, open: target, props: [:])')
    expect(android).toContain('val linkTargets = mutableMapOf<View, String>()')
    expect(android).toContain('navigateOpen(target)')
    expect(iosNavigationTest).toContain('func testNativeLinkOpensRoute()')
    expect(androidNavigationTest).toContain('fun nativeLinkOpensRoute()')
  })

  it('accepts native navigation from the visible Android screen', () => {
    expect(android).toContain('if (visibleScreen !== screen) return')
    expect(android).toContain('The\n                // app script has no stack of its own; it uses NAVIGATE_OPEN.')
    expect(android).toContain('"NAVIGATE_BACK" -> if (visibleScreen === screen) {\n                back()')
    // What a screen opens as it leaves by itself still opens (animations off: it closes at once).
    expect(android).toContain('val fromLeaving = screen.leaving && type == "NAVIGATE_OPEN"')
    expect(android).toContain('"NAVIGATE_POP_TO_ROOT" -> if (visibleScreen === screen) popToRoot()')
    expect(android).toContain('if (screen !== appScreen) {\n                    payload.keys().forEach')
    expect(android).not.toContain('if (screens.lastOrNull() !== screen && screen !== appScreen) return')
  })

  it('keeps navigation.open props separate from route params on both native hosts', () => {
    expect(ios).toContain('private(set) var routeProps: [String: Any]')
    expect(ios).toContain('__stxNativeProps')
    expect(ios).toContain('nativeScreen(self, open: path, props: payload["props"] as? [String: Any] ?? [:],')
    expect(iosHybrid).toContain('routeProps: props')
    expect(android).toContain('val props: JSONObject')
    expect(android).toContain('globalThis.__stxNativeProps = ${props};')
    expect(android).toContain('navigateOpen(it, props = payload.optJSONObject("props") ?: JSONObject(),')
    expect(android).toContain('.put("props", props)')
    expect(guide).toContain('craft.navigation.open(path, props?)')
    expect(guide).toContain('craft.route.props')
  })

  it('exercises Android native button, link, and retained-screen state paths', () => {
    expect(androidNavigationTest).toContain('awaitText(activity, "navigation-home-state", "Home state: Ada/0")')
    expect(androidNavigationTest).toContain('click(activity, "navigation-increment")')
    expect(androidNavigationTest).toContain('click(activity, "navigation-open-details")')
    expect(androidNavigationTest).toContain('click(activity, "details-back")')
    expect(androidNavigationTest).toContain('fun nativeLinkOpensRoute()')
    expect(androidNavigationTest).toContain('awaitText(activity, "navigation-home-state", "Home state: Ada/1")\n            val link = awaitView(activity, "native-route-link")')
  })

  it('inherits parent typography for raw native text children on both hosts', () => {
    expect(navigationHome).toContain('<Pressable testID="native-raw-pressable"')
    expect(navigationHome).toContain('textTransform":"uppercase"')
    expect(ios).toContain('return ["type": "Text", "style": typography, "children": [text]]')
    expect(android).toContain('configureText(this, child, craftNativeTypography(style))')
    expect(android).toContain('private fun craftNativeTypography(style: JSONObject): JSONObject')
    expect(androidNavigationTest).toContain('raw native text did not inherit its parent colour')
  })

  it('proves shared-runtime keyed rows through the maintained iOS host', () => {
    expect(navigationHome).toContain("globalThis.craft.storage.remove('native-navigation-details-destroyed')")
    expect(navigationHome).toContain('const navigationRows = state([')
    expect(navigationHome).toContain('navigationRows.set([')
    expect(navigationDetails).toContain('const people = state(')
    expect(navigationDetails).toContain('onDestroy(() => globalThis.craft.storage.setSync(')
    expect(navigationHome).toContain('<View :for="row in navigationRows" :key="row.id"')
      expect(navigationHome).toContain(":testID=\"'navigation-input-' + row.id\"")
    expect(navigationHome).toContain('@input="updateNavigationDraft(row.id, $event)"')
    expect(navigationHome).toContain('@click="selectNavigationRow(row.id)"')
    expect(iosNavigationTest).toContain('testSharedRuntimeKeyedForPreservesNativeRowState')
      expect(iosNavigationTest).toContain('app.textFields["navigation-input-b"]')
    expect(iosNavigationTest).toContain('beaInput.typeText("!")')
    expect(iosNavigationTest).toContain('value as? String, "draft!"')
    expect(iosNavigationTest).toContain('keyed reconciliation replaced the list scroll host')
  })

  it('covers retained View and SafeAreaView type switches on both native hosts', () => {
    expect(navigationHome).toContain('key="retained-safe-area"')
    expect(navigationHome).toContain('<View :if="!retainedSafeArea()"')
    expect(navigationHome).toContain('<SafeAreaView :if="retainedSafeArea()"')
    expect(navigationHome).toContain('function toggleRetainedSafeArea()')
    expect(iosNavigationTest).toContain('testRetainedContainerCanSwitchBetweenViewAndSafeAreaView')
    expect(androidNavigationTest).toContain('View type switch retained a stale window inset')
    expect(androidNavigationTest).toContain('type-switched retained container was replaced')
    expect(android).toContain('else setWindowSafeInsets(0, 0, 0, 0)')
  })

  it('routes AndroidX system Back through the native stack and modal handler', () => {
    expect(android).toContain('onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true)')
    expect(android).toContain('override fun handleOnBackPressed() = handleNativeBack()')
    expect(android).toContain('override fun onBackPressed() = handleNativeBack()')
    expect(android).toContain('private fun handleNativeBack()')
    expect(android).toContain('val imeTarget = currentFocus ?: root')
    expect(android).toContain('WindowCompat.getInsetsController(window, imeTarget).hide(WindowInsetsCompat.Type.ime())')
    expect(androidNavigationTest).toContain('activity.onBackPressedDispatcher.onBackPressed()')
    expect(androidNavigationTest).toContain('CraftImeTrace')
    expect(androidNavigationTest).toContain('WindowInsetsAnimationCompat.Callback')
    expect(androidNavigationTest).toContain('verifyKeyboardBackThenModal("system-keycode-back"')
    expect(androidNavigationTest).toContain('instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)')
  })

  // #523: compact tab actions float over the trailing end of whatever
  // scrolls behind them, and nothing was reserved, so the last rows of a
  // screen could not be brought out from under them.
  it('gives a scroll view or list behind the floating tab actions room at its end, on both hosts', () => {
    const iosChrome = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    // iOS: the shell says where its actions float after every layout.
    expect(iosChrome).toContain('func floatingActionsMoved(to frame: CGRect?, in host: UIView?) {')
    expect(iosHybrid).toContain('defer { CraftChrome.shared.floatingActionsMoved(to: floatingActionsFrame(), in: view) }')
    expect(iosHybrid).toContain('guard let model = accessoryModel, model.iconOnly, view.window != nil,')
    // Each screen measures how far they reach into each of its scroll views,
    // less what the safe area already clears, and only in its own shell.
    expect(ios).toContain('func insetScrollViewsForFloatingActions() {')
    expect(ios).toContain('let host = chrome.floatingActionsHost.flatMap { view.isDescendant(of: $0) ? $0 : nil }')
    // The obstruction is the floating actions, or the visible tab bar on a
    // screen they don't float over (lastsoulultra#45).
    expect(ios).toContain('let obstruction = [actions?.minY, barTop].compactMap { $0 }.min()')
    expect(ios).toContain('return max(0, end - obstruction - automaticBottom)')
    // 0.0.500 gave the room to two things that are not behind the actions
    // (#525). A sheet is presented in front of the shell: its scroll view
    // got 162 points and could be dragged up into blank space. A list inside
    // the screen's scroll view was measured where it sat in the page, below
    // the fold, and got the height of the page above it.
    expect(ios).toContain('guard let obstruction, let window = scroll.window else { return 0 }')
    expect(ios).toContain('if actions != nil, let host, !scroll.isDescendant(of: host) { return 0 }')
    expect(ios).toContain('let end = min(frame.maxY, shell.map { $0.convert($0.bounds, to: window).maxY } ?? window.bounds.maxY)')
    expect(ios).toContain('scroll.floatingCover = inside ? 0 : cover(scroll)')
    expect(ios).toContain('list.floatingCover = inside ? 0 : cover(list)')
    expect(ios).not.toContain('node.children.forEach(visit)\n        }\n        visit(renderedRoot)\n        floatingClearanceApplied')
    expect(ios).toContain('forName: CraftChrome.floatingActionsDidMove,')
    // The keyboard and the actions share one inset: the larger.
    expect(ios).toContain('let cover = max(keyboardCover, floatingCover)')
    expect(ios).toContain('scroll.keyboardCover = overlap')
    // A list adds it to its own padding, and is no taller for it.
    expect(iosFlatList).toContain('if flowLayout.scrollDirection == .vertical { inset.bottom += max(floatingCover, keyboardCover) }')
    expect(iosFlatList).toContain('return max(0, ceil(content + contentPadding.top + contentPadding.bottom))')
    // What it leaves alone, which earlier tests rely on: the safe area and
    // the web inset stay at the tab bar.
    expect(iosHybrid).toContain('let accessoryInset: CGFloat = accessoryModel != nil && !iconOnly ? 44 : 0')
    expect(iosHybrid).toContain('if chrome.tabAccessory?.iconOnly == true { return 0 }')
    // Android: the chrome measures after each layout and gives the same room.
    expect(androidChrome).toContain('internal fun floatingActionsReach(): Int =')
    expect(androidChrome).toContain('return (at[1] - origin[1] + view.height - top).coerceIn(0, reach)')
    expect(androidChrome).toContain('is CraftNativeFlatList -> view.setFloatingCover(if (inside) 0 else cover(view))')
    expect(androidChrome).toContain('view.setFloatingCover(if (inside) 0 else cover(view))\n                    visit(view.content, inside || view.scrollsVertically)')
    expect(android).toContain('val scrollsVertically: Boolean get() = horizontalMode != true')
    expect(android).toContain('vertical.setPadding(vertical.paddingLeft, vertical.paddingTop, vertical.paddingRight, next)')
    // A list's room is below its last row only: its padding and viewport stay.
    expect(androidFlatList).toContain('if (endsTheList) outRect.bottom = floatingCover')
    expect(androidFlatList).toContain('addItemDecoration(floatingCoverRoom)')
    for (const name of [
      'testCompactActionsGiveTheScrollBehindThemRoomAtItsEnd',
    ]) expect(iosNavigationUnitTests).toContain(`func ${name}(`)
    for (const name of [
      'testAScrollBehindFloatingActionsGetsRoomAtItsEndAndKeepsItsViewport',
      'testAScrollThatEndsAboveOrPartWayIntoFloatingActionsClearsOnlyWhatReachesIt',
      'testAListBehindFloatingActionsAddsTheirReachToItsOwnPadding',
      'testActionsFloatingInAnotherShellAreNotThisScreensToClear',
      'testASheetInFrontOfTheActionsIsNotGivenTheirRoom',
      'testAListInsideTheScreensScrollLeavesTheRoomToThatScroll',
      'testAScrollViewTallerThanTheScreenClearsNoMoreThanTheActionsReach',
    ]) expect(iosLayoutUnitTests).toContain(`func ${name}(`)
    expect(androidNavigationTest).toContain('fun groupedActionsGiveTheScrollViewBehindThemRoomAtItsEnd()')
    expect(androidNavigationTest).toContain('fun aScrollViewOrListInsideTheScreensScrollViewLeavesTheRoomToIt()')
    expect(androidFlatListTest).toContain('fun theLastRowIsGivenRoomToClearWhatFloatsOverTheEndOfTheList()')
    expect(guide).toContain('is given room at its end equal to how far the group')
    expect(guide).toContain('the viewport, the safe area and the web')
  })

  it('puts the Android bars and floating actions behind a blocking Modal', () => {
    // A Modal there is a view inside the screen, between the bars. Around
    // an open sheet the tab row and the bar stayed bright and live, and the
    // grouped actions were drawn over the sheet (#541).
    expect(androidChrome).toContain('internal fun setBlockedByModal(blocked: Boolean, dimmed: Boolean) {')
    // A gesture that begins on the bars goes nowhere; no tab is swiped to.
    expect(androidChrome).toContain('if (event.actionMasked == MotionEvent.ACTION_DOWN) modalTouchOnBars = event.y < body.top || event.y >= body.bottom')
    expect(androidChrome).toContain('swipeTracking = tabs.size > 1 && tabSwipeEnabled && !blockedByModal && !overActions')
    // Dimmed as the screen is, above and below it.
    expect(androidChrome).toContain('canvas.drawRect(0f, body.bottom.toFloat(), width.toFloat(), height.toFloat(), modalScrim)')
    // Both the grouped actions and the search dock stay in layout while
    // hidden behind the modal, so the underlying screen keeps its clearance.
    expect(androidChrome).toContain('val floating = grouped || isSearchBar')
    expect(androidChrome).toContain('floating && blockedByModal -> View.INVISIBLE')
    expect(androidChrome).toContain('accessoryGroup.parent === body && accessoryGroup.visibility != View.GONE && accessoryGroup.height > 0')
    // Nothing inside the Modal is under them.
    expect(androidChrome).toContain('if (!inside && isBlockingModal?.invoke(view) == true) return visit(view, true)')
    expect(android).toContain('bars.isBlockingModal = { it is CraftNativeModalView && it.blocksBackground && it.visibility == View.VISIBLE }')
    expect(android).toMatch(/fun presentedModalsFrontToBack\(\) = \(childCount - 1 downTo 0\)\.asSequence\(\)\s+\.mapNotNull \{ getChildAt\(it\) as\? CraftNativeModalView \}\s+\.filter \{ it\.visibility == View\.VISIBLE \}/)
    expect(android).toMatch(/private fun syncChromeModalBlock\(\) \{\s+val blocking = visibleScreen\?\.view\?\.presentedModalsFrontToBack\(\)\?\.filter \{ it\.blocksBackground \}\s+chrome\?\.setBlockedByModal\(blocking\?\.any\(\) == true, blocking\?\.any \{ !it\.transparent \} == true\)/)
    expect(android).toMatch(/craftNativeModalAccessibility\(screen\.view, screen\.modalAccessibility\) \{\s+it is CraftNativeModalView && it\.blocksBackground && it\.visibility == View\.VISIBLE/)
    expect(androidNavigationTest).toContain('fun aBlockingModalPutsTheBarsAndTheFloatingActionsBehindIt()')
    expect(guide).toContain('The bars around the screen go behind a blocking `Modal` as well, on both')
  })

  it('puts the iOS bars and floating actions behind a blocking Modal drawn in its screen', () => {
    // A Modal that is not a sheet is drawn inside its screen: the bars
    // stayed bright and live around it, the actions drawn over it (#547).
    expect(iosHybrid).toContain('func nativeScreenModalChanged(_ screen: CraftNativeScreenController) {')
    expect(iosHybrid).toContain('private func layoutModalScrims() {')
    expect(iosHybrid).toContain('if blockedByModal { return false }')
    expect(iosHybrid).toContain('tabBar.accessibilityElementsHidden = blocked')
    // A + leaving with its spring stays hidden through the modal's layout pass too.
    expect(iosHybrid).toContain('action.alpha = blockedByModal || leaving ? 0 : 1')
    // Dimmed once: the Modal's own scrim stops where the shell's starts.
    expect(ios).toContain('blocker.frame = bounds.inset(by: scrimInsets)')
    expect(ios).toContain('func setModalScrimInsets(_ insets: UIEdgeInsets) {')
    expect(iosNavigationUnitTests).toContain('func testABlockingModalPutsTheBarsAndTheFloatingActionsBehindIt(')
  })

  it('lets a backButton take a colour or the neutral variant on both hosts', () => {
    // The cross was the bar's tint beside neutral header buttons (#545).
    expect(ios).toContain('&& spec?["variant"] as? String == backButtonSpec?["variant"] as? String')
    expect(ios).toContain('&& spec?["color"] as? String == backButtonSpec?["color"] as? String')
    expect(androidChrome).toContain('backButton.imageTintList = ColorStateList.valueOf(backButtonSpec?.let { navButtonTint(it, dark) } ?: accent)')
    expect(craftTypes).toContain("    variant?: 'neutral';")
    expect(guide).toContain("`variant: 'neutral'` draws it in the label")
  })

  it('lists the phone\'s preferred languages in device info on both hosts', () => {
    // Before sign-in an app has only the phone to ask, and iOS's locale
    // names the app's own localization, English on a German phone (#551).
    const actions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')
    const bridge = readFileSync(join(root, 'packages/android/templates/CraftBridge.kt.template'), 'utf8')
    expect(actions).toContain('"languages": Locale.preferredLanguages,')
    expect(ios).toContain('preferredLanguages: Locale.preferredLanguages,')
    expect(ios).toContain('forKeyedSubscript: "languages" as NSString')
    expect(android).toContain('preferredLanguages: ${CraftNativePrelude.preferredLanguages(this)}')
    expect(android).toContain('.put("languages", CraftNativePrelude.preferredLanguages(this))')
    expect(androidChrome).toContain('val locales = context.resources.configuration.locales')
    expect(androidChrome).toContain('for (index in 0 until locales.size()) put(locales.get(index).toLanguageTag())')
    expect(androidChrome).toContain('navigator.languages = languages')
    expect(android).toContain('.put("locale", Locale.getDefault().toLanguageTag())')
    expect(bridge).toContain('put("languages", org.json.JSONArray().apply {')
    expect(craftTypes).toContain('languages?: readonly string[];')
    expect(iosNativeUnitTests).toContain('func testDeviceInfoListsThePhonesPreferredLanguages(')
    expect(androidNavigationTest).toContain('fun deviceInfoListsThePhonesPreferredLanguages()')
  })

  it('opens a path as a cover with its own stack, over the tabs, on both hosts', () => {
    // navigation.open could only push: Messages could not come up over
    // whatever screen was showing (#526).
    const app = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    expect(iosHybrid).toContain('final class CraftNativeCoverNavigationController: CraftNativeNavigationController {')
    expect(iosHybrid).toContain('nav.modalPresentationStyle = .fullScreen')
    expect(iosHybrid).toContain('if presentation == "cover", coverStack == nil, !replace {')
    // Paths opened while it is up go into it, and Back at its first screen closes it.
    expect(iosHybrid).toContain('private var frontStack: UINavigationController? { coverStack ?? visibleStack }')
    expect(iosHybrid).toContain('guard viewControllers.count <= 1 else { return super.popViewController(animated: animated) }')
    expect(iosHybrid).toContain('nav.onCloseAtRoot = { [weak self] in self?.dismissCover(animated: true) }')
    // Its first screen keeps its bar, for the close button.
    expect(iosHybrid).toContain('&& !asksForBar && !coverRoot)')
    expect(ios).toContain('let chosen = backButtonSpec ?? (coverRoot ? ["symbol": "xmark"] : nil)')
    expect(ios).toContain('presentation: payload["presentation"] as? String)')
    // The floating actions can ask for it.
    expect(app).toContain('presentation: item["presentation"] as? String == "cover" ? "cover" : nil,')
    expect(iosHybrid).toContain('hybrid.open(accessoryModel.id, presentation: accessoryModel.presentation)')
    // Android: bars and a stack of its own, above the app's.
    expect(android).toContain('private var cover: Cover? = null')
    expect(android).toContain('if (presentation == "cover" && cover == null) {')
    expect(android).toContain('if (cover != null && screens.size <= 1) {')
    expect(android).toContain('if (cover != null && routes.tabFor(path) != null) {')
    expect(android).toContain('presentation = payload.optString("presentation").takeIf { it == "cover" })')
    expect(androidChrome).toContain('internal var closesAtRoot = false')
    expect(androidChrome).toContain('backButton.visibility = if (depth > 0 || closesAtRoot) View.VISIBLE else View.GONE')
    expect(androidChrome).toContain('onOpen?.invoke(path, presentation) ?: onAccessory?.invoke(path)')
    expect(craftTypes).toContain("presentation?: 'cover';")
    for (const name of [
      'testAPathOpenedAsACoverGetsItsOwnStackOverTheTabs',
      'testACoverClosesFromItsButtonAndGivesWayToATab',
      'testATabAccessoryCanOpenItsPathAsACover',
    ]) expect(iosNavigationUnitTests).toContain(`func ${name}(`)
    expect(androidNavigationTest).toContain('fun aPathOpenedAsACoverGetsItsOwnStackOverTheBars()')
    expect(guide).toContain("Add `presentation: 'cover'` to the accessory")
  })

  it('exercises the pushed-screen tab accessory on both maintained hosts', () => {
    expect(navigationDetails).toContain("path: '/capabilities'")
    expect(navigationDetails).toContain("accessibilityLabel: 'Open capabilities'")
    expect(iosNavigationTest).toContain('testPushedScreenTabAccessoryOpensNativeRouteAndClearsOnBack')
    expect(iosNavigationTest).toContain('craft-tab-accessory')
    expect(androidNavigationTest).toContain('pushedScreenTabAccessoryOpensNativeRouteAndClearsOnBack')
    expect(androidNavigationTest).toContain('Open capabilities')
    expect(ios).toContain('CraftChrome.shared.releaseTabAccessory(ownedBy: self)')
    expect(ios).toContain('CraftChrome.shared.clearUnclaimedTabAccessory()')
    // A tap opens the accessory's menu when it has one, its path otherwise.
    expect(androidShell).toContain('accessory.setOnClickListener { if (!showAccessoryMenu(accessory, accessorySpec)) openFromActions(accessorySpec) }')
    expect(guide).toContain('`tabAccessory` adds one destination button beside the tab pill')
    expect(iosReadme).toContain('`tabAccessory` destination beside the tab pill')
    expect(androidReadme).toContain('right buttons with badges, `tabAccessory`, `tabBarHidden`')
    // `tabAccessory` must stay in the documented option list, without pinning
    // the list's exact wording: spelling the whole line here is what broke
    // when titleColor, leftButtons and tabItem were added to it (9cafe066).
    const documented = ios.slice(ios.indexOf('`craft.navigation.setOptions({'), ios.indexOf('})`', ios.indexOf('`craft.navigation.setOptions({')))
    expect(documented).toContain('tabAccessory')
    expect(documented).toContain('rightButtons')
    expect(documented).toContain('navigationBarSolid')
    // The Android list is read the same way, and for the same reason: pinning
    // its exact wording is what broke when it grew to name every key `apply`
    // reads. `packages/android/src/navigation-options-doc.test.ts` owns the
    // completeness rule; this only requires `tabAccessory` to be in it.
    const documentedOnAndroid = androidShell.slice(androidShell.indexOf('`craft.navigation.setOptions({'), androidShell.indexOf('})`', androidShell.indexOf('`craft.navigation.setOptions({')))
    expect(documentedOnAndroid).toContain('tabAccessory')
    expect(documentedOnAndroid).toContain('tabBarHidden')
  })

  it('keeps Dynamic Type scaling aligned with Android SP text sizing', () => {
    expect(ios).toContain('UIFontMetrics(forTextStyle: .body).scaledValue(')
    expect(ios).toContain('compatibleWith: traitCollection')
    expect(ios).toContain('UIFont(descriptor: descriptor, size: scaledSize)')
    expect(android).toContain('view.setTextSize(TypedValue.COMPLEX_UNIT_SP')
    expect(iosNativeUnitTests).toContain('testNativeTextScalesWithTheScreenContentSizeTrait')
    expect(iosNativeUnitTests).toContain('testItalicNativeTextKeepsDynamicTypeScaling')
    expect(ios).toContain('UIContentSizeCategory.didChangeNotification')
  })

  it('keeps reverse flex directions covered on both native hosts', () => {
    expect(navigationHome).toContain('testID="reverse-column"')
    expect(navigationHome).toContain('flexDirection":"column-reverse"')
    expect(navigationHome).toContain('tintColor":imageTinted ? "#2563eb" : null')
    expect(iosNavigationTest).toContain('column-reverse did not invert the main axis')
    expect(androidNavigationTest).toContain('column-reverse did not invert the main axis')
    expect(android).toContain('if (craftNativeOptionalString(style.opt("flexDirection"))?.endsWith("-reverse") == true) desired.reverse()')
    expect(android).toContain('val flexDirection = craftNativeOptionalString(style.opt("flexDirection")).orEmpty()')
    expect(android).toContain('when (craftNativeOptionalString(props.opt("textAnchor")))')
    expect(android).toContain('position = craftNativeOptionalString(raw.opt("position")) ?: "relative"')
    expect(android).toContain('alignSelf = craftNativeOptionalString(raw.opt("alignSelf"))?.takeUnless { it == "auto" }')
    expect(ios).toContain('if (style["flexDirection"] as? String)?.hasSuffix("-reverse") == true')
  })

  it('exercises shared non-reverse justify positions in the maintained fixture', () => {
    expect(navigationHome).toContain('testID="justify-center-wrap"')
    expect(navigationHome).toContain('"justifyContent":"center"')
    expect(navigationHome).toContain('testID="justify-between-wrap"')
    expect(navigationHome).toContain('"justifyContent":"space-between"')
    expect(iosNavigationTest).toContain('shared justify-center position was not applied')
    expect(androidNavigationTest).toContain('shared justify-center position was not applied')
    expect(iosNavigationTest).toContain('shared space-between trailing position was not applied')
    expect(androidNavigationTest).toContain('shared space-between trailing position was not applied')
  })

  it('exercises cross-axis alignItems and alignSelf in the maintained fixture', () => {
    expect(navigationHome).toContain('testID="cross-axis-wrap"')
    expect(navigationHome).toContain('"alignItems":"center"')
    expect(navigationHome).toContain('"alignSelf":"flex-end"')
    expect(iosNavigationTest).toContain('alignItems center did not center the child')
    expect(androidNavigationTest).toContain('alignSelf flex-end did not move the child to the line end')
  })

  it('keeps baseline flex alignment implemented and fixture-covered on both hosts', () => {
    expect(ios).toContain('private static func firstBaseline(_ view: UIView, cross: CGFloat)')
    expect(ios).toContain('label.insets.top + label.font.ascender')
    expect(ios).not.toContain('firstBaselineOffsetFromTop')
    expect(ios).toContain('if item.align == "baseline", let baseline')
    expect(android).toContain('private fun baselineOffset(view: View, cross: Int): Int')
    expect(android).toContain('if (align == "baseline" && baseline != null)')
    expect(android).toContain('baseline.toFloat(), childBaseline, crossLeading, crossTrailing, 3')
    expect(ios).toContain('available: baseline,')
    expect(ios).toContain('alignment: 3')
    expect(nativeLayout).toContain('3 => @max(safe_margin_start, safe_available - safe_size)')
    expect(navigationHome).toContain('"alignItems":"baseline"')
    expect(navigationHome).toContain('"fontSize":12,"paddingTop":4')
    expect(iosNavigationTest).toContain('baseline alignment did not lower the smaller label')
    expect(androidNavigationTest).toContain('baseline alignment did not lower the smaller label')
  })

  it('retains keyed iOS input drafts while FlatList rows recycle', () => {
    expect(ios).toContain('self.forgetHandlers(row, preservingInputDrafts: true)')
    expect(ios).toContain('private func forgetHandlers(_ node: RenderedNode, preservingInputDrafts: Bool = false)')
    expect(android).toContain('(screen.inputIdentities[this@apply] ?: identity).let { screen.drafts[it] = updated }')
    expect(android).toContain('val inputIdentities = mutableMapOf<EditText, String>()')
    expect(android).toContain('if (!preservingInputDrafts) identity?.let(screen.drafts::remove)')
    expect(android).toContain('releaseViewState(screen, controls.values.toList(), preservingInputDrafts = true)')
  })

  it('clears drafts when FlatList identities are permanently removed', () => {
    expect(iosFlatList).toContain('private var removeItem: ((String) -> Void)?')
    expect(iosFlatList).toContain('for identity in oldItems.keys where !nextIds.contains(identity) { removeItem(identity) }')
    expect(androidFlatList).toContain('private var removeItem: ((String) -> Unit)? = null')
    expect(androidFlatList).toContain('(oldIds - nextIds).forEach(removeItem)')
    expect(ios).toContain('let scopedIdentity = "list:\\(identity)"')
    expect(ios).toContain('self.forgetHandlers(row)')
    expect(android).toContain('releaseViewState(screen, controls.values.toList(), preservingInputDrafts = false)')
  })

  it('scopes iOS keyed row descendants to their row identity', () => {
    expect(ios).toContain('let identity = parent.identity.hasPrefix("list:") || parent.identity.hasPrefix("key:")')
    expect(ios).toContain('"\\(parent.identity)/\\(localIdentity)"')
  })

  it('detaches Android listeners before recycled rows can change identity', () => {
    expect(android).toContain('released.forEach {')
    expect(android).toContain('// AdapterView (including Spinner, our native Picker) rejects')
    expect(android).toContain('if (it !is android.widget.AdapterView<*>) it.setOnClickListener(null)')
    expect(android).toContain('it.setOnTouchListener(null)')
    expect(android).toContain('it.setOnLongClickListener(null)')
    expect(android).toContain('it.setOnFocusChangeListener(null)')
    expect(android).toContain('released.filterIsInstance<EditText>().forEach { it.setOnEditorActionListener(null) }')
  })

  it('detaches Android text watchers before released inputs can retain a screen', () => {
    expect(android).toContain('val inputWatchers = mutableMapOf<EditText, TextWatcher>()')
    expect(android).toContain('if (screen.inputWatchers[this] == null) {\n                    val watcher = object : TextWatcher')
    expect(android).toContain('screen.inputWatchers.remove(it)?.let(it::removeTextChangedListener)')
    expect(android).toContain('screen.inputWatchers.forEach { (input, watcher) -> input.removeTextChangedListener(watcher) }')
    expect(guide).toContain('Text-input watchers are detached too.')
  })

  it('invalidates Android scroll callbacks when a native scroll host is released', () => {
    expect(android).toContain('private var scrollListenerGeneration = 0')
    expect(android).toContain('val generation = ++scrollListenerGeneration')
    expect(android).toContain('if (generation != scrollListenerGeneration || !momentumActive) return')
    expect(android).toContain('fun clearScrollListeners()')
    expect(android).toContain('released.filterIsInstance<CraftNativeScrollView>().forEach {\n            it.setRefreshHandler(null, false)\n            it.clearScrollListeners()')
  })

  it('releases native video event bridges with the video view', () => {
    expect(android).toContain('onPictureInPictureChanged = null')
    expect(android).toContain('handlers = JSONObject()')
    expect(android).toContain('setOnPreparedListener(null)')
    expect(android).toContain('setOnCompletionListener(null)')
    expect(android).toContain('setOnErrorListener(null)')
    expect(ios).toContain('playerController.delegate = nil')
    expect(ios).toContain('handlers.removeAll()')
    expect(ios).toContain('emit = nil')
  })

  it('releases iOS map callbacks and overlays with the map view', () => {
    expect(ios).toContain('func destroy()')
    expect(ios).toContain('delegate = nil')
    expect(ios).toContain('onMarkerTap = nil')
    expect(ios).toContain('removeOverlays(Array(overlaysByID.values))')
    expect(ios).toContain('if let map = node.view as? CraftNativeMapView { map.destroy() }')
    expect(ios).toContain('delegate = self\n        onMarkerTap = markerHandler')
  })

  it('releases Android date-picker event bridges with the picker view', () => {
    expect(android).toContain('fun resetForTeardown()')
    expect(android).toContain('suppressChanges = true\n        onValueChanged = null')
    expect(android).toContain('released.filterIsInstance<CraftNativeDatePickerView>().forEach { it.resetForTeardown() }')
  })

  it('releases the Android refreshable FlatList wrapper before its recycler', () => {
    expect(androidRefreshableFlatList).toContain('fun resetForTeardown()')
    expect(androidRefreshableFlatList).toContain('refreshHandler = null')
    expect(android).toContain('released.filterIsInstance<CraftNativeRefreshableFlatList>().forEach { it.resetForTeardown() }')
  })

  it('detaches Android FlatList scroll listeners during permanent teardown', () => {
    expect(androidFlatList).toContain('private val scrollListener = object : OnScrollListener()')
    expect(androidFlatList).toContain('addOnScrollListener(scrollListener)')
    expect(androidFlatList).toContain('fun resetForTeardown()')
    expect(androidFlatList).toContain('removeOnScrollListener(scrollListener)')
    expect(android).toContain('val owner = screen.flatListOwnerByView.remove(list)\n        list.resetForTeardown()')
  })

  it('detaches Android control-specific listeners during native release', () => {
    expect(android).toContain('released.filterIsInstance<android.widget.CompoundButton>().forEach { it.setOnCheckedChangeListener(null) }')
    expect(android).toContain('released.filterIsInstance<SeekBar>().forEach { it.setOnSeekBarChangeListener(null) }')
    expect(android).toContain('released.filterIsInstance<Spinner>().forEach { it.onItemSelectedListener = null }')
  })

  it('prefers authored keys over compiler ids when reconciling native rows', () => {
    expect(ios).toContain('let direct = [node["key"], props["key"]]')
    expect(ios).toContain('[node["id"], props["testID"]]')
    // Through a lone wrapped child (a component's wrapper) only.
    expect(ios).toContain('return authoredKey(only, props: only["props"] as? [String: Any] ?? [:])')
    expect(iosFlatList).toContain('[node["key"], props["key"], props["testID"], node["id"]]')
    expect(android).toContain('screen.lastLayoutBounds.remove(updated)')
  })

  it('releases replaced iOS row roots only from their owning cell', () => {
    expect(ios).toContain('if let previous, previous.view !== next.view, !adopting {')
    expect(ios).toContain('self.forgetHandlers(previous)')
    expect(iosFlatList).toContain('guard hostedView !== view || view.superview !== contentView else { return applyHostedMargins() }')
    expect(iosFlatList).toContain('if let shown = hostedView, shown !== view, shown.superview === contentView { shown.removeFromSuperview() }')
    expect(iosFlatList).toContain('if let shown = hostedView, shown.superview === contentView { shown.removeFromSuperview() }')
    expect(iosNativeUnitTests).toContain('func testFlatListRowsOnScreenTakeTheirViewsBackFromASecondCell()')
    expect(iosFlatList).toContain('contentView.addSubview(view)')
    expect(ios).toContain('self.forgetHandlers(row, preservingInputDrafts: true)')
    expect(ios).toContain('for child in rootStack.arrangedSubviews where child !== next.view')
    expect(ios).toContain('if next.view.superview !== rootStack { rootStack.addArrangedSubview(next.view) }')
  })

  it('waits for asynchronous Android native fixture updates before asserting', () => {
    expect(androidFlatListTest).toContain('list.smoothScrollBy(0, list.height)')
    expect(androidFlatListTest).toContain('momentumEnded.await(2500, TimeUnit.MILLISECONDS)')
    expect(androidFlatListTest).toContain('assertEquals(RecyclerView.SCROLL_STATE_IDLE, list.scrollState)')
    expect(androidFlatListTest).toContain('ActivityScenario.launch(MainActivity::class.java)')
    expect(androidNavigationTest).toContain('awaitText(activity, "input-style-status", "input colors on")')
    expect(androidNavigationTest).toContain('awaitText(activity, "native-link-status", "link pressed")')
    expect(androidNavigationTest).toContain('awaitText(activity, "modal-status", "modal shown")')
    expect(androidNavigationTest).toContain('awaitText(activity, "native-link-status", "panel pressed")')
    expect(androidNavigationTest).toContain('awaitText(activity, "native-link-status", "pressable pressed")')
    expect(androidNavigationTest).toContain('awaitText(activity, "native-link-status", "button style accented")')
    expect(androidNavigationTest).toContain('awaitText(activity, "long-press-status", "panel long pressed")')
    expect(androidNavigationTest).toContain('awaitText(activity, "long-press-status", "long press disabled")')
    expect(androidNavigationTest).toContain('awaitText(activity, "long-press-status", "long press enabled")')
    expect(androidNavigationTest).toContain('awaitText(activity, "image-tint-status", "image tint off")')
    expect(androidNavigationTest).toContain('SystemClock.uptimeMillis()')
    expect(iosNavigationTest).toContain('reveal(panelStyleToggle, in: rootScroll)')
    expect(android).toContain('control.setOnClickListener {')
    expect(android).toContain('val disabled = craftNativeBoolean(props.opt("disabled")) || craftNativeBoolean(state?.opt("disabled"))')
    expect(iosLayoutUnitTests).toContain('private func waitForSnapshotFile(')
  })

  it('resets FlatList end-reached state when any data row changes', () => {
    expect(iosFlatList).toContain('private var dataContentSignature = ""')
    expect(iosFlatList).toContain('dataContentSignature = contentSignature')
    expect(iosFlatList).toContain('let signature = dataContentSignature')
    expect(iosFlatList).not.toContain('let signature = "\\(dataIndices.count):\\(lastIdentity)"')
    expect(androidFlatList).toContain('private var dataContentSignature = ""')
    expect(androidFlatList).toContain('dataContentSignature = contentSignature')
    expect(androidFlatList).toContain('val signature = dataContentSignature')
    expect(androidFlatList).not.toContain('val signature = "${dataPositions.size}:$lastIdentity"')
  })

  it('restores readable hint and system selection colors when overrides are removed', () => {
    expect(ios).toContain('field.attributedPlaceholder = nil')
    expect(ios).toContain('color(props["placeholderTextColor"]) ?? craftNativeInputPlaceholderColor')
    expect(ios).toContain('placeholderLabel.textColor = placeholderColor ?? craftNativeInputPlaceholderColor')
    expect(ios).toContain('field.tintColor = color(props["selectionColor"])')
    expect(android).toContain('?: if (colorScheme() == "dark") Color.rgb(166, 166, 166) else Color.rgb(102, 102, 102)')
    expect(android).toContain('inputHighlightDefaults.getOrPut(this)')
    expect(android).toContain('inputHighlightDefaults.remove(it)')
  })

  it('ignores malformed Android text-input colors instead of inventing a fallback', () => {
    expect(navigationHome).toContain('testID="toggle-invalid-input-colors"')
    expect(navigationHome).toContain('placeholderTextColor={invalidInputColors ? "not-a-color"')
    expect(navigationHome).toContain('selectionColor={invalidInputColors ? "not-a-color"')
    expect(androidNavigationTest).toContain('Invalid placeholder color should retain the native default')
    expect(androidNavigationTest).toContain('Invalid selection color should retain the native default')
    expect(android).toContain('?.let { runCatching { craftNativeColor(it) }.getOrNull() }')
  })

  it('restores native Android slider tints when authored colors are malformed', () => {
    expect(navigationHome).toContain('testID="toggle-invalid-slider-colors"')
    expect(navigationHome).toContain('minimumTrackTintColor={invalidSliderColors ? "not-a-color"')
    expect(androidNavigationTest).toContain('Invalid minimum slider tint should restore the native default')
    expect(androidNavigationTest).toContain('Invalid maximum slider tint should restore the native default')
    expect(androidNavigationTest).toContain('Invalid thumb slider tint should restore the native default')
    expect(android).toContain('progressTintList = craftNativeOptionalString(props.opt("minimumTrackTintColor"))')
    expect(android).toContain('progressBackgroundTintList = craftNativeOptionalString(props.opt("maximumTrackTintColor"))')
  })

  it('restores native Android checkbox and activity-indicator colors when malformed', () => {
    expect(navigationHome).toContain('testID="toggle-invalid-control-colors"')
    expect(navigationHome).toContain(':color="invalidControlColors ? \'not-a-color\' : \'#22c55e\'"')
    expect(navigationHome).toContain('color={invalidControlColors ? "not-a-color" : "#22c55e"}')
    expect(androidNavigationTest).toContain('Invalid checkbox color should restore the native default')
    expect(androidNavigationTest).toContain('Invalid activity-indicator color should restore the native default')
    expect(android).toContain('buttonTintList = checkboxColor')
    expect(android).toContain('indeterminateTintList = (craftNativeOptionalString(props.opt("color")) ?: craftNativeOptionalString(style.opt("color")))')
  })

  it('restores native Android switch colors when authored values are malformed', () => {
    expect(navigationHome).toContain('testID="toggle-invalid-switch-colors"')
    expect(navigationHome).toContain("return invalidSwitchColors() ? { false: 'not-a-color', true: 'not-a-color' }")
    expect(androidNavigationTest).toContain('Invalid switch track colors should restore the native default')
    expect(androidNavigationTest).toContain('Invalid switch thumb color should restore the native default')
    expect(android).toContain('val falseRaw = craftNativeOptionalString(track.opt("false"))')
    expect(android).toContain('if ((falseRaw != null && falseColor == null) || (trueRaw != null && trueColor == null))')
  })

  it('keeps malformed Switch state deterministic across native hosts', () => {
    expect(ios).toContain('if let value = props["value"] as? Bool ?? props["checked"] as? Bool')
    expect(ios).toContain('toggle.setOn(value, animated: false)')
    expect(ios).toContain('switchUserValues[id] != value')
    expect(android).toContain('requestedValue as? Boolean ?: false')
    expect(android).toContain('else if (requestedChecked is Boolean)')
    expect(android).not.toContain('requestedChecked.isBlank()')
  })

  it('keeps malformed Checkbox state deterministic across native hosts', () => {
    expect(ios).toContain('let checked = (props["checked"] as? Bool) ?? (props["value"] as? Bool) ?? false')
    expect(android).toContain('val checkboxChecked = props.opt("checked")')
    expect(android).toContain('checkboxChecked is Boolean -> checkboxChecked')
    expect(android).toContain('checkboxValue is Boolean -> checkboxValue')
    expect(android).not.toContain('requested.toDouble() != 0.0')
  })

  it('keeps native boolean props strict at the Android bridge boundary', () => {
    expect(android).toContain('private fun craftNativeBoolean(value: Any?, fallback: Boolean = false): Boolean = (value as? Boolean) ?: fallback')
    expect(android).toContain('craftNativeBoolean(refreshProps.opt("refreshing"), craftNativeBoolean(props.opt("refreshing")))')
    expect(android).not.toContain('optBoolean("disabled"')
    expect(android).not.toContain('optBoolean("visible"')
    expect(android).not.toContain('optBoolean("refreshing"')
  })

  it('keeps TextInput, ActivityIndicator, and Video booleans strict on Android', () => {
    expect(android).toContain('val multiline = craftNativeBoolean(props.opt("multiline"))')
    expect(android).toContain('isEnabled = craftNativeBoolean(props.opt("editable"), true)')
    expect(android).toContain('val animating = craftNativeBoolean(props.opt("animating"), true)')
    expect(android).toContain('autoplay = craftNativeBoolean(props.opt("autoplay"), craftNativeBoolean(props.opt("autoPlay")))')
    expect(android).toContain('pictureInPicture = craftNativeBoolean(props.opt("pictureInPicture"))')
    expect(android).not.toContain('optBoolean("multiline"')
    expect(android).not.toContain('optBoolean("controls"')
  })

  it('keeps native text limits numeric at the Android bridge boundary', () => {
    expect(android).toContain('private fun craftNativeInt(value: Any?, fallback: Int): Int = (value as? Number)?.toInt() ?: fallback')
    expect(android).toContain('maxLines = craftNativeInt(props.opt("numberOfLines"), 0).takeIf { it > 0 } ?: Int.MAX_VALUE')
    expect(android).toContain('val maxLength = craftNativeInt(props.opt("maxLength"), 0)')
    expect(android).not.toContain('props.optInt("maxLength", 0)')
    expect(ios).toContain('let maxLength = craftNativeInt(number(props["maxLength"]) ?? 0)')
    expect(ios).toContain('let numberOfLines = craftNativeInt(number(props["numberOfLines"]) ?? 0)')
    expect(navigationHome).toContain('testID="boolean-max-length"')
    expect(navigationHome).toContain('testID="boolean-input-lines"')
    expect(iosNavigationTest).toContain('Boolean maxLength was treated as numeric')
    expect(androidNavigationTest).toContain('Boolean maxLength was treated as numeric')
    expect(iosNavigationTest).toContain('Boolean TextInput numberOfLines was treated as numeric')
    expect(androidNavigationTest).toContain('Boolean TextInput numberOfLines was treated as numeric')
  })

  it('keeps iOS integer component props strict at the native bridge boundary', () => {
    expect(ios).toContain('let interval = craftNativeInt(number(props["minuteInterval"]) ?? 1)')
    expect(ios).toContain('columns: craftNativeInt(number(props["numColumns"]) ?? 1)')
    expect(ios).toContain('compactMap { number($0).map { craftNativeInt($0) } }')
    expect(iosNativeUnitTests).toContain('"invalid-interval"')
    expect(iosNativeUnitTests).toContain('XCTAssertEqual(invalid.minuteInterval, 1)')
    expect(iosFlatList).toContain('guard let number = craftNativeNumber(value) else { return nil }')
    expect(iosNativeUnitTests).toContain('testFlatListContentInsetsRejectBooleanNumbers')
    expect(android).toContain('minuteInterval = craftNativeInt(props.opt("minuteInterval"), 1)')
    expect(android).toContain('columns = craftNativeInt(props.opt("numColumns"), 1)')
  })

  it('keeps native integer component props numeric at the Android bridge boundary', () => {
    expect(android).toContain('minuteInterval = craftNativeInt(props.opt("minuteInterval"), 1)')
    expect(android).toContain('columns = craftNativeInt(props.opt("numColumns"), 1)')
    expect(android).not.toContain('props.optInt("minuteInterval", 1)')
    expect(android).not.toContain('columns = props.optInt("numColumns", 1)')
  })

  it('keeps native Map boolean props strict across hosts', () => {
    expect(ios).toContain('isScrollEnabled = props["scrollEnabled"] as? Bool ?? true')
    expect(android).toContain('map.uiSettings.isScrollGesturesEnabled = craftNativeBoolean(pendingProps.opt("scrollEnabled"), true)')
    expect(android).toContain('val showUserLocation = craftNativeBoolean(pendingProps.opt("showsUserLocation")) && hasLocationPermission()')
    expect(android).toContain('craftNativeBoolean(pendingProps.opt("fitToBounds"))')
    expect(android).not.toContain('pendingProps.optBoolean("fitToBounds", false)')
  })

  it('keeps status, accessibility, and text-input booleans strict on Android', () => {
    expect(android).toContain('craftNativeBoolean(props.opt("hidden"))')
    expect(android).toContain('if (state?.has("selected") == true)')
    expect(android).toContain('info.isSelected = craftNativeBoolean(state.opt("selected"))')
    expect(android).toContain('if (state?.has("checked") == true)')
    expect(android).toContain('info.isChecked = craftNativeBoolean(state.opt("checked"))')
    expect(android).toContain('craftNativeBoolean(props.opt("autoCorrect"), true)')
    expect(android).toContain('craftNativeBoolean(props.opt("secureTextEntry"))')
    expect(android).not.toContain('props.optBoolean("autoCorrect", true)')
    expect(android).not.toContain('props.optBoolean("secureTextEntry", false)')
  })

  it('keeps malformed native refresh colors from crashing or inventing a tint', () => {
    expect(android).toContain('setColorSchemeColors(tint?.let { runCatching { craftNativeColor(it) }.getOrNull() } ?: fallback)')
    expect(android).toContain('background?.let { runCatching { craftNativeColor(it) }.getOrNull() } ?: Color.TRANSPARENT')
    expect(ios).toContain('pullToRefresh.tintColor = refresh.indicator.isShown ? .clear : (props["tintColor"] as? String).flatMap { UIColor(css: $0) ?? UIColor(hex: $0) }')
    // A CSS colour, `transparent` included, so a screen can clear the spinner for its own figure.
    expect(iosFlatList).toContain('nativeRefreshControl.tintColor = refresh.indicator.isShown ? .clear : (props["tintColor"] as? String).flatMap { UIColor(css: $0) ?? UIColor(hex: $0) }')
  })

  it('restores native backgrounds when custom styles are removed', () => {
    expect(ios).toContain('view.backgroundColor = color(style["backgroundColor"]) ?? .clear')
    expect(android).toContain('if (defaultBackgrounds.containsKey(view))')
    expect(android).toContain('} else defaultBackground')
    expect(android).toContain('released.forEach(defaultBackgrounds::remove)')
  })

  it('restores Android outline shadow colors when a retained style is removed', () => {
    expect(navigationHome).toContain('testID="dynamic-shadow-box"')
    expect(navigationHome).toContain('shadowColor":shadowStyled ? "#123456" : null')
    expect(androidNavigationTest).toContain('removed shadow style retained ambient color')
    expect(androidNavigationTest).toContain('removed shadow style retained spot color')
    expect(android).toContain('view.outlineAmbientShadowColor = Color.BLACK')
    expect(android).toContain('view.outlineSpotShadowColor = Color.BLACK')
  })

  it('refreshes theme-default native controls when traits change', () => {
    expect(ios).toContain('if let document = mutationDocument.document')
    expect(ios).not.toContain('mutationDocument.node("root")')
    expect(ios).toContain('renderCommitted(document)')
    expect(ios).toContain('private func refreshTraitDefaults()')
    expect(ios).toContain('refreshTraitDefaults()')
    expect(ios).toContain('override func viewWillAppear(_ animated: Bool)')
    expect(android).toContain('override fun onConfigurationChanged(newConfig: Configuration)')
    expect(android).toContain('screen.mutations.document()?.let { renderCommitted(screen, it) }')
    expect(android).toContain('private fun refreshScreenTheme(screen: Screen)')
    expect(android).toContain('refreshScreenTheme(screen)')
    expect(android).toContain('private fun refreshThemeDefaults()')
    expect(android).toContain('refreshThemeDefaults()')
    expect(android).toContain('refreshInputDefaultsForTraitChange()')
    expect(android).toContain('val highlightColor = EditText(this).highlightColor')
  })

  it('exercises theme trait refresh in both maintained native fixtures', () => {
    expect(navigationHome).toContain('testID="theme-probe" class="bg-white dark:bg-slate-950"')
    expect(navigationHome).toContain('testID="theme-probe-label" class="text-slate-900 dark:text-white"')
    expect(androidNavigationTest).toContain('activity.delegate.localNightMode = ')
    expect(androidNavigationTest).toContain('native theme probe did not change background')
    expect(iosNavigationTest).toContain('testNativeAppearanceReconcilesTraitDefaults')
    expect(iosNavigationTest).toContain('device.appearance = original == .dark ? .light : .dark')
  })

  it('keeps fractional grid geometry covered by both maintained fixtures', () => {
    expect(navigationHome).toContain('testID="grid-fractional-wrap"')
    expect(navigationHome).toContain('gridTemplateColumns":"repeat(3, 1fr)"')
    expect(androidNavigationTest).toContain('fractional grid columns overlapped')
    expect(iosNavigationTest).toContain('fractional grid tracks diverged')
  })

  it('resolves percentage grid heights against definite containers on both hosts', () => {
    expect(ios).toContain('var fixedHeight = style.height?.resolve(innerHeight)')
    expect(ios).toContain('style.minHeight?.resolve(innerHeight), style.maxHeight?.resolve(innerHeight)')
    expect(android).toContain('it.style.height?.resolve(contentHeight)?.toFloat()')
    expect(android).toContain('it.style.minHeight?.resolve(contentHeight)?.toFloat()')
  })

  it('publishes dynamic color-scheme changes to the native runtime on both hosts', () => {
    expect(ios).toContain('send(type: "APPEARANCE", payload: CraftPageAppearance.snapshot(style: style))')
    expect(android).toContain('if (screen.active) send(screen, "APPEARANCE", appearance)')
    expect(ios).toContain('UIContentSizeCategory.didChangeNotification')
    expect(android).toContain('private fun appearance(): JSONObject')
    expect(android).toContain('.put("fontScale", (scale * 1000).roundToInt() / 1000.0)')
    expect(android).toContain('import android.animation.ValueAnimator')
    expect(android).toContain('.put("reduceMotion", !ValueAnimator.areAnimatorsEnabled())')
    expect(android).toContain('private val animationScaleObserver = object : ContentObserver')
    expect(android).toContain('Settings.Global.TRANSITION_ANIMATION_SCALE')
    expect(android).toContain('private fun publishAppearance()')
    expect(android).toContain('Configuration.UI_MODE_NIGHT_MASK')
    expect(android).toContain('colorScheme: ${JSONObject.quote(colorScheme())}')
  })

  it('rebinds unchanged virtualized rows when theme traits change', () => {
    expect(iosFlatList).toContain('func refreshThemeDefaults()')
    expect(iosFlatList).toContain('snapshot.reconfigureItems(identities)')
    expect(iosFlatList).toContain('private var pendingThemeRefresh = false')
    expect(iosFlatList).toContain('pendingThemeRefresh = true')
    expect(iosFlatList).toContain('if self.pendingThemeRefresh')
    expect(iosFlatList).toContain('isApplyingSnapshot = true')
    expect(ios).toContain('refreshTraitDefaults(in: renderedRoot)')
    expect(androidFlatList).toContain('fun refreshThemeDefaults()')
    expect(androidFlatList).toContain('notifyItemRangeChanged(0, listAdapter.itemCount)')
    expect(androidFlatList).toContain('private var pendingThemeRefresh = false')
    expect(androidFlatList).toContain('if (isSubmittingList)')
    expect(androidFlatList).toContain('if (pendingThemeRefresh)')
    expect(android).toContain('is CraftNativeRefreshableFlatList -> it.list')
    expect(android).toContain('is CraftNativeFlatList -> it')
    expect(android).toContain('val nestedLists = refreshableLists.map { it.list }.toSet()')
    expect(android).toContain('released.addAll(nestedLists)')
  })

  it('keeps scroll bounce behavior aligned across hosts', () => {
    expect(ios).toContain('scroll.bounces = props["bounces"] as? Bool ?? true')
    expect(ios).toContain('list.bounces = props["bounces"] as? Bool ?? true')
    expect(android).toContain('fun setBounces(value: Boolean)')
    expect(android).toContain('setBounces(craftNativeBoolean(props.opt("bounces"), true))')
    expect(android).toContain('private fun applyBounceModes()')
    expect(android).toContain('if (bounces && alwaysBounceVertical) View.OVER_SCROLL_ALWAYS')
    expect(guide).toContain('`bounces`, `alwaysBounceVertical`, and `alwaysBounceHorizontal` to control the')
  })

  it('keeps ScrollView paging behavior aligned across hosts', () => {
    expect(ios).toContain('scroll.isPagingEnabled = props["pagingEnabled"] as? Bool ?? false')
    expect(android).toContain('fun setPagingEnabled(value: Boolean)')
    expect(android).toContain('if (pagingEnabled) snapToPage(scroller)')
    expect(android).toContain('setPagingEnabled(craftNativeBoolean(props.opt("pagingEnabled")))')
    expect(guide).toContain('`pagingEnabled` snaps `ScrollView` content')
  })

  it('keeps ScrollView bounce axes aligned across hosts', () => {
    expect(ios).toContain('scroll.alwaysBounceVertical = props["alwaysBounceVertical"] as? Bool ?? (direction == .vertical)')
    expect(ios).toContain('scroll.alwaysBounceHorizontal = props["alwaysBounceHorizontal"] as? Bool ?? (direction == .horizontal)')
    expect(android).toContain('fun setAlwaysBounce(vertical: Boolean, horizontal: Boolean)')
    expect(android).toContain('alwaysBounceVertical')
    expect(android).toContain('alwaysBounceHorizontal')
    expect(android).toContain('setAlwaysBounce(')
  })

  it('keeps native horizontal scroll gestures ahead of iOS content back-swipe', () => {
    const hybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
    const chrome = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    const nativeScreen = readFileSync(join(root, 'packages/ios/templates/CraftNativeScreen.swift'), 'utf8')
    expect(hybrid).toContain('horizontalScrollCanScrollBack')
    expect(hybrid).toContain('scroll.alwaysBounceHorizontal || scroll.contentSize.width > scroll.bounds.width + 1')
    expect(hybrid).toContain('hit.isDescendant(of: webView) || webView.isDescendant(of: hit)')
    expect(hybrid).toContain('!native.tabSwipeEnabled || !native.contentSwipeBack')
    expect(nativeScreen).toContain('if let tabSwipeEnabled = options["tabSwipeEnabled"] as? Bool {')
    expect(nativeScreen).toContain('private var navigationBarSolid = false')
    expect(nativeScreen).toContain('appearance.backgroundColor = screenBackgroundColor ?? config.resolvedBackgroundColor')
    expect(nativeScreen).toContain('let colorChanged = previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle')
    expect(nativeScreen).toContain('appliedTraitDefaults = traits\n        view.backgroundColor = screenBackgroundColor ?? config.resolvedBackgroundColor\n        applyNavigationBarAppearance()')
    expect(nativeScreen).toContain('override func viewWillAppear(_ animated: Bool)')
    expect(nativeScreen).toContain('        applyNavigationBarAppearance()\n        // Each screen says whether it wants the tab bar')
    expect(iosLayoutUnitTests).toContain('try assertColor(light, red: 1, green: 1, blue: 1)')
    expect(hybrid).toContain('let recognizer = UIPanGestureRecognizer(target: self, action: #selector(tabSwipeRecognized(_:)))')
    expect(hybrid).toContain('beginInteractiveTabSwipe(to: tabs[next], direction: direction < 0 ? -1 : 1)')
    expect(hybrid).toContain('updateInteractiveTabSwipe(translation: translation)')
    expect(hybrid).toContain('finishInteractiveTabSwipe(completed: complete, velocity: velocity)')
    // The incoming root starts opposite the finger and keeps that edge for
    // the whole gesture; recomputing it from the moving frame makes it jump.
    expect(hybrid).toContain('tabSwipeFrom = -direction * width')
    expect(hybrid).toContain('target.view.frame.origin.x = tabSwipeFrom + offset')
    // The owning native stack supplies the origin even when the chrome is
    // already previewing another selection.
    expect(chrome).toContain('func beginTabSwipe(to id: String, from previous: String)')
    expect(hybrid).toContain('CraftChrome.shared.beginTabSwipe(to: id, from: currentTab)')
    expect(chrome).toContain('func commitTabSwipe(to id: String)')
    expect(chrome).toContain('func cancelTabSwipe(restoringSelection: Bool = true)')
    expect(hybrid).toContain('!(current.topViewController is CraftHybridWebSlot && target.topViewController is CraftHybridWebSlot)')
    expect(hybrid).toContain('target.awaitingPage = false')
    expect(hybrid).toContain('case .began, .changed:')
    expect(hybrid).toContain('guard shouldCompleteTabSwipe(progress: translation * sign, speed: velocity * sign) else { return }')
    expect(hybrid).toContain('horizontalScrollCanScrollBack(at: nav.view.convert(start, to: view), in: native.view)')
    expect(hybrid).toContain('if gestureRecognizer.location(in: nav.view).x - moved > 32 { return false }')
    expect(iosNavigationScript).toContain("{ id: '/', title: 'Home', symbol: 'house' }")
    expect(androidNavigationScript).toContain("{ id: '/', title: 'Home', symbol: 'house' }")
    expect(iosNavigationTest).toContain('testTabSwipeSwitchesNativeRootsAndReturns')
    expect(iosNavigationTest).toContain('testHorizontalCarouselKeepsItsSwipe')
    expect(androidNavigationTest).toContain('private fun swipeTab(activity: MainActivity, left: Boolean)')
    expect(androidNavigationTest).toContain('carousel.scrollTo(carousel.width, 0)')
    expect(androidNavigationTest).toContain('carousel content was not wider than its viewport')
    expect(androidNavigationTest).toContain('carousel.canScrollHorizontally(1)')
    expect(androidNavigationTest).toContain('carousel content did not scroll within its native range')
    expect(androidNavigationTest).toContain('awaitText(activity, "details-title", "Details for ")')
    expect(androidNavigationTest).toContain('overlayTopBeforeScroll')
    expect(androidNavigationTest).toContain('overlayRightBeforeScroll')
  })

  it('preserves solid navigation across iOS appearance states without covering content titles', () => {
    expect(ios).toContain('navigationItem.standardAppearance = styled(standard)')
    expect(ios).toContain('navigationItem.scrollEdgeAppearance = styled(scrollEdge)')
    expect(ios).toContain('navigationItem.compactAppearance = styled(bar?.compactAppearance ?? standard)')
    expect(ios).toContain('navigationItem.compactScrollEdgeAppearance = styled(bar?.compactScrollEdgeAppearance ?? scrollEdge)')
    expect(ios).toContain('if #available(iOS 26.0, *) {\n                    appearance.configureWithTransparentBackground()\n                } else {\n                    appearance.configureWithOpaqueBackground()')
    expect(ios).toContain('topScroll?.topEdgeEffect.style = topEdgeToEdge ? (navigationBarSolid ? .hard : .soft) : .automatic')
    expect(ios).toContain('private func topEdgeProtectedBottom() -> CGFloat')
    expect(ios).toContain('static let fadeTail: CGFloat = 24')
    expect(ios).not.toContain('fade.locations = [0, 0.5, 1]')
    expect(iosNavigationUnitTests).toContain('testTopEdgeFadeProtectsNavigationControlsInLightAndDarkAppearancesAndAcrossTransitions')
    expect(iosHybrid).toContain('private func observeBesideTabBarLayout()')
    expect(iosHybrid).toContain('private func reapplyBesideLayoutIfNeeded()')
    expect(iosHybrid).toContain('private func fullBesideTabBarFrame() -> CGRect')
    expect(iosNavigationUnitTests).toContain('testBesideAccessoryNeverOverlapsLastTabAfterRelayoutScrollPushPopModalAndRotation')
    expect(iosLayoutUnitTests).toContain('for appearance in appearances')
    expect(iosLayoutUnitTests).toContain('XCTAssertNil(appearance.backgroundEffect)')
    expect(iosLayoutUnitTests).toContain('try assertColor(solidNavigationBackground(appearance, controller: controller)')
    expect(iosLayoutUnitTests).toContain('XCTAssertEqual(current.topEdgeEffect.style, .hard)')
  })

  it('keeps the outgoing hybrid web page visible during navigation transitions', () => {
    const hybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
    const slot = hybrid.slice(hybrid.indexOf('final class CraftHybridWebSlot'))
    expect(slot.indexOf('prepareWebTransition(to: self)')).toBeLessThan(slot.indexOf('adoptWeb(into: self)'))
    expect(hybrid).toContain('private var webTransitionSnapshots: [UIView] = []')
    expect(hybrid).toContain('func prepareWebTransition(to slot: CraftHybridWebSlot)')
    expect(hybrid).toContain('webHost.view.snapshotView(afterScreenUpdates: false)')
    expect(hybrid).toContain('source.view.addSubview(snapshot)')
    expect(hybrid).toContain('for snapshot in webTransitionSnapshots { snapshot.removeFromSuperview() }')
    expect(hybrid).toContain('webTransitionSnapshots.removeAll()')
  })

  it('reconciles a canceled hybrid tab swipe before reattaching its web slot', () => {
    const hybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
    expect(hybrid).toContain('slot.markArrivedIfNeeded(hybrid.pagePath)')
    expect(hybrid).toContain('func markArrivedIfNeeded(_ currentPath: String?) -> Bool')
    expect(hybridNavigationUnitTest).toContain('testCanceledTabSwipeRevealsAWebSlotThatAlreadyReachedItsRoute')
  })

  it('keeps Android tab swipes interactive and screen-configurable', () => {
    expect(androidChrome).toContain('override fun onInterceptTouchEvent(event: MotionEvent)')
    expect(androidChrome).toContain('onTabSwipeStart?.invoke(dx, event.x, event.y)')
    expect(androidChrome).toContain('onTabSwipeEnd?.invoke(event.x - swipeDownX, false)')
    expect(androidChrome).toContain('tabSwipeEnabled = options.optBoolean("tabSwipeEnabled", true)')
    expect(android).toContain('private fun beginTabSwipe(dx: Float, x: Float, y: Float): Boolean')
    expect(android).toContain('private fun updateTabSwipe(dx: Float)')
    expect(android).toContain('private fun finishTabSwipe(dx: Float, cancelled: Boolean)')
    expect(android).toContain('chrome?.getLocationOnScreen(chromeLocation)')
    expect(android).toContain('horizontalScrollCanConsume(current.view, chromeLocation[0] + x, chromeLocation[1] + y, dx)')
    expect(android).toContain('Screen coordinates')
    expect(android).toContain('keep nested scroll offsets and translated parents out of the calculation.')
    expect(android).toContain('view.getLocationOnScreen(location)')
    expect(android).toContain('showImmediately: Boolean = true')
    expect(android).toContain('ensureTabRoot(targetIndex)')
    expect(android).toContain('updateSafeAreaInsets(target)')
    expect(android).toContain('private fun updateSafeAreaInsets(screen: Screen)')
    expect(androidNavigationTest).toContain('incoming SafeAreaView did not receive window insets before tab swipe movement')
    expect(androidShell).toContain('var onTabSwipeShouldDefer: ((Float, Float, String?) -> Boolean)? = null')
    expect(androidShell).toContain('val overHorizontalScroll = onTabSwipeShouldDefer?.invoke(event.x, event.y, null) == true')
    expect(androidShell).toContain('horizontalScrollDeferred = overHorizontalScroll')
    expect(androidShell).toContain('parent?.requestDisallowInterceptTouchEvent(true)')
    expect(androidShell).toContain('parent?.requestDisallowInterceptTouchEvent(false)')
    expect(android).toContain('bars.onTabSwipeShouldDefer = { x, y, direction ->')
    expect(android).toContain('horizontalScrollAtPoint(')
    expect(android).toContain('private fun horizontalScrollAtPoint(view: View, screenX: Float, screenY: Float, direction: String?): Boolean')
    expect(android).toContain('fun setUnboundedWidth(value: Boolean)')
    expect(android).toContain('val unboundedHorizontal = unboundedWidth && orientation == HORIZONTAL')
    expect(android).toContain('content.setUnboundedWidth(value)')
    expect(android).toContain('content.orientation = if (horizontal) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL')
    expect(android).toContain('content.setUnboundedWidth(horizontal)')
  })

  it('measures exact horizontal scroll viewports without clamping their content', () => {
    expect(android).toContain('Even when the viewport itself is exact')
    expect(android).toContain('content.measure(')
    expect(android).toContain('if (sideways || widthMode == MeasureSpec.UNSPECIFIED) unspecified')
    expect(androidNavigationTest).toContain('carousel content was not wider than its viewport')
  })

  it('documents the hybrid tab-swipe opt-out', () => {
    expect(guide).toContain('craft.tabBar.set(tabs, { swipeEnabled: false })')
    expect(iosReadme).toContain('craft.tabBar.set(tabs, { swipeEnabled: false })')
    expect(guide).toContain('Both maintained native hosts expose the same tab-swipe contract')
    expect(androidReadme).toContain('completed left/right swipes switch between tab roots')
    expect(androidReadme).toContain('craft.navigation.setOptions({ tabSwipeEnabled: false })')
  })

  it('keeps Android native file uploads on the owned-file multipart path', () => {
    expect(androidCapabilities).toContain('listOf("device", "clipboard", "haptics", "storage", "lifecycle", "fetch", "files", "uploadProgress")')
    expect(androidCapabilities).toContain('private fun multipart(parts: JSONArray): FileResult')
    expect(androidCapabilities).toContain('A form file must be one craft.files made, and still there')
    expect(androidCapabilities).not.toContain('form files are limited to $CRAFT_NATIVE_FETCH_MAX_RESPONSE_BYTES bytes')
    expect(androidCapabilities).toContain('Intent.ACTION_OPEN_DOCUMENT')
    expect(androidCapabilities).toContain('private fun ownedFile(path: String): File?')
    expect(androidCapabilities).toContain("files.write encoding is 'utf8' or 'base64'")
    expect(androidCapabilities).toContain('private fun files(requestToken: String, method: String, args: JSONArray): CraftNativeCapabilityResult {')
    expect(androidCapabilities).toContain('return when (method)')
    expect(androidCapabilities).toContain("files.pickImage source is 'library' or 'camera'")
    expect(androidCapabilities).toContain('fetchConnections[requestToken] = connection')
    expect(androidCapabilities).toContain('File download was cancelled')
    expect(androidCapabilities).toContain('private fun refusedDownload(')
    expect(androidCapabilities).toContain('CRAFT_NATIVE_FILE_ERROR_BODY_BYTES = 64 * 1024')
    expect(androidCapabilities).toContain('private fun sweepFiles()')
    expect(androidCapabilities).not.toContain('fileRoot.deleteRecursively()')
    expect(androidCapabilities).toContain('private fun writeImage(bitmap: Bitmap, maxPixels: Int, quality: Float, name: String, requestToken: String? = null): JSONObject?')
    expect(androidCapabilities).toContain('CRAFT_NATIVE_FILE_DEFAULT_MAX_PIXELS = 2048')
    expect(android).toContain('capabilities.onActivityResult(requestCode, resultCode, data)')
  })
  it('a multiline field starts its text at the top on both hosts', () => {
    // #501 and #502 are the same defect with different symptoms. On iOS a
    // UILabel placeholder centred itself in a frame as tall as the box while
    // the UITextView behind it laid glyphs from the top, so the two disagreed.
    // On Android the platform's `Widget.EditText` carries
    // `gravity = center_vertical`, so the hint and the text agree with each
    // other and both sit in the middle. The web and iOS start at the top, so
    // Android has to as well.
    //
    // Comments stripped on both sides: a note naming the rule is not the rule.
    const iosCode = ios.replace(/^\s*\/\/[^\n]*$/gm, '')
    const androidCode = android.replace(/^\s*\/\/[^\n]*$/gm, '')

    // iOS: the placeholder is anchored at the text inset's top edge and given
    // only the height its own text needs, so there is no spare height to
    // centre within.
    expect(iosCode, 'the iOS placeholder must sit at the top of the text')
      .toContain('y: inset.top')
    expect(iosCode, 'and must be no taller than the text it holds')
      .toContain('height: min(max(0, fittedHeight), available)')

    // Android: the field takes a vertical gravity from whether it is
    // multiline, rather than inheriting the theme's centred one.
    expect(androidCode, 'an Android field must choose its own vertical gravity')
      .toContain('craftNativeVerticalGravity(gravity, multiline)')
    expect(androidCode, 'multiline tops, single line stays centred')
      .toContain('if (multiline) Gravity.TOP else Gravity.CENTER_VERTICAL')

    // Neither host may answer this by centring. A single-line field on Android
    // is legitimately centred, so the ban is on the multiline branch only.
    expect(iosCode, 'the iOS placeholder must not be given the whole box again')
      .not.toContain('height: max(0, bounds.height - inset.top - inset.bottom)')
  })
})

describe('mobile acceptance scopes', () => {
  const workflow = readFileSync(join(root, '.github/workflows/mobile-e2e.yml'), 'utf8')
  const legs = ['harness', 'ios-native', 'ios-metal', 'ios-hybrid', 'ios-simulator', 'android-emulator', 'ios-zig-slice', 'android-navigation', 'android-vulkan', 'android-checkpoints', 'media-cache']
  const selected: Record<string, string[]> = {
    '': legs,
    'all': legs,
    'android': ['harness', 'android-emulator', 'android-navigation', 'android-vulkan', 'android-checkpoints'],
    'android-vulkan': ['harness', 'android-vulkan'],
    'android-checkpoints': ['harness', 'android-checkpoints'],
    'ios-checkpoints': ['harness', 'ios-native'],
    'ios-render': ['harness', 'ios-native', 'ios-metal'],
    'ios-navigation': ['harness', 'ios-native'],
    'ios-hybrid': ['harness', 'ios-hybrid'],
    'android-navigation': ['harness', 'android-navigation'],
  }
  const summary = workflow.match(/- name: Fail if any leg failed\n\s+if: >-\n([\s\S]*?)\n\s+run:/)?.[1]
  if (!summary) throw new Error('Missing mobile acceptance failure gate')

  function evaluate(expression: string, scope: string, results: Record<string, string> = {}): boolean {
    return Boolean(runInNewContext(`(${expression.replace(/needs\.([a-z-]+)\.result/g, 'needs["$1"].result')})`, {
      inputs: { scope },
      needs: Object.fromEntries(legs.map(leg => [leg, { result: results[leg] || 'success' }])),
      contains: (values: unknown[], value: unknown) => values.includes(value),
      fromJSON: JSON.parse,
    }, { timeout: 100 }))
  }

  function enabled(leg: string, scope: string): boolean {
    const block = workflow.split(/^  (?=[a-z][\w-]*:)/m).find(value => value.startsWith(`${leg}:`))
    if (!block) throw new Error(`Missing mobile job ${leg}`)
    const expression = block.match(/^    if:\s*\$\{\{(.*)\}\}\s*$/m)?.[1]
    return expression ? evaluate(expression, scope) : true
  }

  for (const [scope, required] of Object.entries(selected)) {
    it(`runs and requires every selected leg for ${scope || 'a normal push'}`, () => {
      expect(legs.filter(leg => enabled(leg, scope)).sort()).toEqual([...required].sort())
      const results = Object.fromEntries(legs.map(leg => [leg, required.includes(leg) ? 'success' : 'skipped']))
      expect(evaluate(summary, scope, results)).toBe(false)
      for (const leg of required) {
        expect(evaluate(summary, scope, { ...results, [leg]: 'failure' }), leg).toBe(true)
        expect(evaluate(summary, scope, { ...results, [leg]: 'skipped' }), leg).toBe(true)
      }
    })
  }
})


describe('a screen\'s own pull-to-refresh figure', () => {
  it('draws an <svg refreshIndicator> in the refresh control on iOS, spinner cleared, quicker while loading', () => {
    expect(ios).toContain('final class CraftRefreshIndicator')
    expect(ios).toContain('control.tintColor = .clear')
    expect(ios).toContain('view.animationRate = view.animationRate == 1 ? 2 : 1')
    expect(ios).toContain('scroll.setRefreshIndicator(CraftRefreshIndicator.node(in: children))')
    // A list keeps the figure out of its rows.
    expect(ios).toContain('children.filter { CraftRefreshIndicator.node(in: [$0]) == nil }')
    expect(ios).toContain('at: (CACurrentMediaTime() - start) * animationRate)')
  })

  it('clears the spinner on Android, where the screen shows its figure as a row', () => {
    expect(android).toContain('internal fun craftNativeHasRefreshIndicator(children: JSONArray?, depth: Int = 0): Boolean')
    expect(android).toContain('setRefreshAppearance(craftNativeRefreshProps(refreshProps, craftNativeHasRefreshIndicator(children))')
    expect(android).toContain('setRefreshAppearance(craftNativeRefreshProps(propRefresh, craftNativeHasRefreshIndicator(children))')
  })
})

describe('streaming fetch redirect, header, and UTF-8 parity across native hosts', () => {
  const iosServices = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
  const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')
  const iosEventStreams = iosServices.slice(
    iosServices.indexOf('final class CraftNativeEventStreams: NSObject, URLSessionDataDelegate {'),
    iosServices.indexOf('\n// MARK: - Push'),
  )
  const androidEventStreams = androidCapabilities.slice(
    androidCapabilities.indexOf('internal class CraftNativeEventStreams {'),
    androidCapabilities.indexOf('\n/**\n * Pure zero-dependency RFC 6455 WebSocket client'),
  )
  const macNetwork = macRuntime.slice(macRuntime.indexOf('final class CraftMacNetwork: NSObject, URLSessionDataDelegate {'))

  it('validates HTTP headers, methods, and bodies and blocks HTTPS->HTTP downgrades and cross-origin credential leaks on iOS, Android, and macOS', () => {
    for (const host of [iosEventStreams, androidEventStreams]) {
      expect(host).toContain('fetch method must be an HTTP token')
      expect(host).toContain('fetch header values must be strings')
      expect(host).toContain('Invalid HTTP header name')
      expect(host).toContain('Invalid HTTP header value')
      expect(host).toContain('A GET or HEAD request cannot have a body')
      expect(host).toContain('fetch body must be a string')
      expect(host).toContain('HOST_CLOSED')
      expect(host).toContain('Too many redirects')
      expect(host).toContain('Blocked or invalid redirect target')
    }

    expect(iosEventStreams).toContain('willPerformHTTPRedirection response: HTTPURLResponse')
    expect(iosEventStreams).toContain('if lower == "authorization" || lower == "cookie" || lower == "proxy-authorization"')
    expect(iosEventStreams).toContain('if let trailing, !trailing.isEmpty {')

    expect(androidEventStreams).toContain('!it.equals("Proxy-Authorization", ignoreCase = true)')
    expect(androidEventStreams).toContain('if (carry.isNotEmpty()) deliver(stream, JSONObject().put("id", stream.id).put("chunk", String(carry, Charsets.UTF_8)))')

    expect(macNetwork).toContain('static let maxRedirects = 10')
    expect(macNetwork).toContain('guard method != "GET", method != "HEAD" else { return nil }')
    expect(macNetwork).toContain('redirected.setValue(nil, forHTTPHeaderField: "Proxy-Authorization")')
    expect(macNetwork).toContain('if !stream.carry.isEmpty { stream.owner?.send("NETWORK_STREAM", ["id": stream.id, "chunk": String(decoding: stream.carry, as: UTF8.self)]) }')
  })
})

describe('native camera payment card scanner parity across SDK, iOS, and Android (#662)', () => {
  const sdkCardScanner = readFileSync(join(root, 'packages/typescript/src/api/card-scanner.ts'), 'utf8')
  const iosActions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')
  const iosScreen = readFileSync(join(root, 'packages/ios/templates/CraftNativeScreen.swift'), 'utf8')

  it('exposes craft.cardScanner.isSupported and scan with matching contract, deliberate back-side CVC, and transient state cleanup', () => {
    // TypeScript SDK contract
    expect(sdkCardScanner).toContain('export const cardScanner: CardScannerAPI')
    expect(sdkCardScanner).toContain('export function isValidLuhn(')
    expect(sdkCardScanner).toContain('export function extractBackSideCvc(')
    expect(sdkCardScanner).toContain('export function redactCardScanResult(')

    // iOS native host
    expect(iosActions).toContain('if config.enableCardScanner { values.append("cardScanner") }')
    expect(iosActions).toContain('case ("CardScanner", "isSupported"):')
    expect(iosActions).toContain('case ("CardScanner", "scan"):')
    expect(iosActions).toContain('enum CraftCardTextParser')
    expect(iosActions).toContain('clearSensitiveState()')
    expect(iosScreen).toContain("bridge.capabilities.indexOf('cardScanner') >= 0")

    // Android native host
    expect(androidCapabilities).toContain('if (config.optBoolean("enableCardScanner")) put("cardScanner")')
    expect(androidCapabilities).toContain('"CardScanner" -> when (method)')
    expect(androidCapabilities).toContain('internal object CraftCardTextParser')
    expect(androidCapabilities).toContain('WindowManager.LayoutParams.FLAG_SECURE')
    expect(androidCapabilities).toContain('clearSensitiveState()')
    expect(androidShell).toContain("__stxNativeBridge.capabilities.indexOf('cardScanner') >= 0")

    // Zig iOS config mirror (#662, #601)
    const zigIosConfig = readFileSync(join(root, 'packages/zig/src/ios_config.zig'), 'utf8')
    expect(zigIosConfig).toContain('.card_scanner => "enableCardScanner"')
    expect(zigIosConfig).toContain('const remote_site_chooser_fields = [_]Field{')

    // iOS device-SDK compile probe exercises card scanner capability (#662)
    const iosCompileTemplates = readFileSync(join(root, 'packages/ios/scripts/compile-templates.ts'), 'utf8')
    expect(iosCompileTemplates).toContain('enableCardScanner: true,')

    // Single-flight busy guards on iOS (CardScanner + QRScanner) and Android (CardScanner) (#662)
    expect(iosActions).toContain('A card scan is already in progress')
    expect(iosActions).toContain('A QR scan is already in progress')
    expect(androidCapabilities).toContain('A card scan is already in progress')

    // Explicit unsupported fallback on macOS AppKit and desktop WebView hosts (#662)
    const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')
    const desktopBridge = readFileSync(join(root, 'packages/zig/src/js/craft-bridge.js'), 'utf8')
    const desktopTypes = readFileSync(join(root, 'packages/zig/types/craft-bridge.d.ts'), 'utf8')
    expect(macRuntime).toContain('craft.cardScanner = {')
    expect(macRuntime).toContain('case "CardScanner":')
    expect(macRuntime).toContain('"reason": "UNSUPPORTED_PLATFORM"')
    expect(desktopBridge).toContain('window.craft.cardScanner = {')
    expect(desktopBridge).toContain("reason: 'UNSUPPORTED_PLATFORM'")
    expect(desktopTypes).toContain('export interface CardScannerBridge')
    expect(desktopTypes).toContain('cardScanner: CardScannerBridge;')
  })
})

describe('iOS video export cancellation serialization', () => {
  it('serializes CraftVideoExport cancellation onto the media pump queue to avoid AVAssetReader SIGSEGV', () => {
    const iosFiles = readFileSync(join(root, 'packages/ios/templates/CraftNativeFiles.swift'), 'utf8')
    const stopStart = iosFiles.indexOf('func stop(_ error: CraftNativeActionError)')
    const stopEnd = iosFiles.indexOf('private var stopError:', stopStart)
    expect(stopStart).toBeGreaterThan(0)
    expect(stopEnd).toBeGreaterThan(stopStart)
    const stopCode = iosFiles.slice(stopStart, stopEnd).replace(/\/\/[^\n]*/g, '')
    expect(stopCode).not.toContain('cancelReading()')
    expect(stopCode).not.toContain('cancelWriting()')
    expect(stopCode).toContain('cancel?()')
    expect(iosFiles).toContain('let mediaQueue = DispatchQueue(label: "craft.files.exportVideo.media", qos: .userInitiated)')
    expect(iosFiles).toContain('guard !cancelledOnMediaQueue, !(videoFinished && audioFinished) else { return }')
  })

  it('maps iOS 18+ ActivityState.pending in CraftLiveActivities instead of falling back to unknown', () => {
    const iosLiveActivities = readFileSync(join(root, 'packages/ios/templates/CraftLiveActivities.swift'), 'utf8')
    expect(iosLiveActivities).toContain('case .pending: return "pending"')
  })

  it('cleans up Android CraftVideoExport outputs and poster directory on late cancellation', () => {
    const androidExport = readFileSync(join(root, 'packages/android/templates/CraftVideoExport.kt.template'), 'utf8')
    const androidCaps = readFileSync(join(root, 'packages/android/templates/CraftNativeCapabilities.kt.template'), 'utf8')
    expect(androidExport).toContain('private fun deleteOutputs()')
    expect(androidExport).toContain('if (stopped != null || settled.get()) {\n                deleteOutputs()')
    expect(androidExport).toContain('if (posterInfo == JSONObject.NULL) {\n                poster.delete()\n                poster.parentFile?.delete()\n            }')
    expect(androidCaps).toContain('videoExports[requestToken] = export\n        if (fileRequestCancelled(requestToken))')
  })

  it('serializes iOS Passkeys and SignInWithApple delegates on the main queue with identity and cancellation checks', () => {
    const iosActions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')
    const iosUI = readFileSync(join(root, 'packages/ios/templates/CraftNativeUI.swift'), 'utf8')
    expect(iosActions).toContain('guard !isCancelled(requestToken) else {\n                    complete(requestToken, failure("CANCELLED", "Passkey request cancelled"), completion)')
    expect(iosActions).toContain('guard !isCancelled(requestToken) else {\n                    complete(requestToken, failure("CANCELLED", "Sign in with Apple cancelled"), completion)')
    expect(iosActions).toContain('let controller = self.controllers.removeValue(forKey: requestToken)')
    expect(iosActions).toContain('if #available(iOS 16.0, *) { controller?.cancel() }')
    expect(iosUI).toContain('guard self.controller === controller else { return }')
    expect(iosUI).toContain('if #available(iOS 16.0, *) { previous?.cancel() }')
  })

  it('guards iOS CraftBrowser session identity and cancels Browser.open and Dialog before presenting', () => {
    const iosActions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')
    const iosUI = readFileSync(join(root, 'packages/ios/templates/CraftNativeUI.swift'), 'utf8')
    expect(iosUI).toContain('guard safariController === controller else { return }')
    expect(iosUI).toContain('if let activeSession, self?.authSession === activeSession {')
    expect(iosActions).toContain('guard !isCancelled(requestToken) else {\n                    complete(requestToken, failure("CANCELLED", "Browser open cancelled"), completion)')
    expect(iosActions).toContain('guard !isCancelled(requestToken) else {\n                    complete(requestToken, failure("CANCELLED", "Dialog cancelled"), completion)')
  })

  it('clears Android pendingNotificationPermission on cancel/close/errors and guards Biometrics against closed hosts', () => {
    const androidCaps = readFileSync(join(root, 'packages/android/templates/CraftNativeCapabilities.kt.template'), 'utf8')
    expect(androidCaps).toContain('private var pendingNotificationPermission: Pair<String, (Boolean) -> Unit>? = null')
    expect(androidCaps).toContain('if (pendingNotificationPermission?.first == requestToken) {')
    expect(androidCaps).toContain('pendingNotificationPermission = null; pendingPedometerPermission = null;')
    expect(androidCaps).toContain('if (!cancelled.remove(requestToken) && !closed.get()) {')
    expect(androidCaps).toContain('if (cancelled.remove(requestToken) || closed.get()) return@post')
  })

  it('serializes Android CraftBluetooth lifecycle on main, settles once on errors, and supports API_CANCEL', () => {
    const bt = readFileSync(join(root, 'packages/android/templates/CraftBluetooth.kt.template'), 'utf8')
    const androidCaps = readFileSync(join(root, 'packages/android/templates/CraftNativeCapabilities.kt.template'), 'utf8')
    const androidIndex = readFileSync(join(root, 'packages/android/src/index.ts'), 'utf8')

    expect(bt).toContain('private fun onMain(action: () -> Unit)')
    expect(bt).toContain('fun perform(requestToken: String, method: String, args: JSONArray, done: (CraftNativeCapabilityResult) -> Unit)')
    expect(bt).toContain('fun cancel(requestToken: String): Boolean')
    expect(bt).toContain('val once: (CraftNativeCapabilityResult) -> Unit = { result ->')
    expect(bt).toContain('once(failure("NOT_AUTHORIZED", "Bluetooth permission is required"))\n                disconnect()')
    expect(bt).toContain('fun disconnect() {\n        onMain {')

    expect(androidCaps).toContain('private var bluetoothInstance: CraftBluetooth? = null')
    expect(androidCaps).toContain('bluetooth().perform(requestToken, method, args) { complete(requestToken, it, completion) }')
    expect(androidCaps).toContain('if (config.optBoolean("enableBluetooth") && bluetoothInstance?.cancel(requestToken) == true)')
    expect(androidIndex).toContain('fun cancel(@Suppress("UNUSED_PARAMETER") requestToken: String): Boolean = false')
  })

  it('cancels iOS CraftBluetooth requests by token, guards stopScan on poweredOn, and clears peripheral state on disconnect/radio-off', () => {
    const iosBt = readFileSync(join(root, 'packages/ios/templates/CraftBluetooth.swift'), 'utf8')
    const iosActions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')

    expect(iosBt).toContain('func perform(method: String, args: [Any], requestToken: String? = nil, completion: @escaping Completion)')
    expect(iosBt).toContain('func cancel(requestToken: String)')
    expect(iosBt).toContain('if central?.state == .poweredOn { central?.stopScan() }')
    expect(iosBt).toContain('peripheral?.delegate = nil; peripheral = nil; writer = nil; notifier = nil')
    expect(iosBt).toContain('peripheral.delegate = nil\n        self.peripheral = nil\n        connected = false; writer = nil; notifier = nil; streaming = false')
    expect(iosActions).toContain('CraftBluetooth.shared.perform(method: method, args: args, requestToken: requestToken)')
    expect(iosActions).toContain('CraftBluetooth.shared.cancel(requestToken: requestToken)')
  })

  it('hardens iOS CraftHeartRate cancellation/radio teardown and CraftMusic observer cleanup', () => {
    const hrSource = readFileSync(join(root, 'packages/ios/templates/CraftHeartRate.swift'), 'utf8')
    const musicSource = readFileSync(join(root, 'packages/ios/templates/CraftMusic.swift'), 'utf8')
    const iosActions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')

    expect(hrSource).toContain('func perform(method: String, args: [Any], requestToken: String? = nil, completion: @escaping Completion)')
    expect(hrSource).toContain('func cancel(requestToken: String)')
    expect(hrSource).toContain('if central.state != .resetting, !connectWaiters.isEmpty {')
    expect(hrSource).toContain('peripheral.delegate = nil\n        central?.cancelPeripheralConnection(peripheral)\n        self.peripheral = nil\n        deviceId = nil\n        deviceName = nil')
    expect(iosActions).toContain('CraftHeartRate.shared.perform(method: method, args: args, requestToken: requestToken)')
    expect(iosActions).toContain('CraftHeartRate.shared.cancel(requestToken: requestToken)')

    expect(musicSource).toContain('private var playerObserving = false')
    expect(musicSource).toContain('if playerObserving {\n                playerObserving = false\n                player.stopObserving()\n            }')
    expect(musicSource).toContain('deinit { stopObserving() }')
  })

  it('hardens Android CraftNativeServices dialog/browser/permission cancellation, share FileProvider errors, and Speech init failures', () => {
    const androidServices = readFileSync(join(root, 'packages/android/templates/CraftNativeServices.kt.template'), 'utf8')
    const androidIndex = readFileSync(join(root, 'packages/android/src/index.ts'), 'utf8')

    expect(androidServices).toContain('private val activeDialogs = mutableMapOf<String, AlertDialog>()')
    expect(androidServices).toContain('activeDialogs.remove(requestToken)?.let { runCatching { it.dismiss() } }')
    expect(androidServices).toContain('if (pendingBrowser?.first == requestToken) {')
    expect(androidServices).toContain('if (pendingPushPermission?.first == requestToken) pendingPushPermission = null')
    expect(androidServices).toContain('if (pendingLocationPermission?.first == requestToken) pendingLocationPermission = null')
    expect(androidServices).toContain('return done(failure("INVALID_ARGUMENT", "Shared files must live inside craft.files or craft.media"))')
    expect(androidServices).toContain('private fun withSpeech(onUnavailable: () -> Unit, use: (TextToSpeech) -> Unit)')
    expect(androidServices).toContain('speech?.shutdown()\n                    speech = null\n                    val queued = speechQueue.toList()\n                    speechQueue.clear()\n                    queued.forEach { it.second() }')
    expect(androidIndex).toContain('private fun location(method: String, args: JSONArray, requestToken: String?, done: (CraftNativeCapabilityResult) -> Unit)')
  })

  it('hardens iOS CraftNativePush/CraftNativeShare cancellation and guards CraftNativeWebSockets after closeAll', () => {
    const iosServices = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
    const iosActions = readFileSync(join(root, 'packages/ios/templates/CraftNativeActions.swift'), 'utf8')

    expect(iosServices).toContain('activeTasks.removeValue(forKey: requestToken)')
    expect(iosServices).toContain('activeSheets.removeValue(forKey: requestToken)?.dismiss(animated: false)')
    expect(iosServices).toContain('guard !isCancelled() else {\n                    done(.failure(CraftNativeActionError(code: "CANCELLED", message: "Push registration cancelled")))')
    expect(iosServices).toContain('private var closed = false')
    expect(iosServices).toContain('func closeAll() {\n        closed = true\n        emit = nil')
    expect(iosActions).toContain('CraftNativeShare.cancel(requestToken: requestToken)')
    expect(iosActions).toContain('CraftNativePush.cancel(requestToken: requestToken)')
  })

  it('guards Android CraftNativeWebSockets against post-closeAll executor rejection, handshake-in-flight sends, and socket leaks', () => {
    const wsStart = androidCapabilities.indexOf('internal class CraftNativeWebSockets {')
    const wsEnd = androidCapabilities.indexOf('\n/**\n * Pure on-device OCR parser', wsStart)
    expect(wsStart).toBeGreaterThan(0)
    expect(wsEnd).toBeGreaterThan(wsStart)
    const wsBlock = androidCapabilities.slice(wsStart, wsEnd)

    expect(wsBlock).toContain('private val closed = AtomicBoolean(false)')
    expect(wsBlock).toContain('if (!closed.compareAndSet(false, true)) return\n        emit = null')
    expect(wsBlock).toContain('if (sockets.putIfAbsent(id, conn) != null)')
    expect(wsBlock).toContain('catch (_: java.util.concurrent.RejectedExecutionException)')
    expect(wsBlock).toContain('if (closed.get()) return\n        mainHandler.post {\n            if (!closed.get()) emit?.invoke(payload)')
    // conn.socket is published before checking closed (Dekker ordering), while conn.output is published only after Sec-WebSocket-Accept verification.
    expect(wsBlock).toContain('conn.socket = sock\n            if (conn.closed.get() || closed.get())')
    const acceptIdx = wsBlock.indexOf('acceptHeader != expectedAccept(wsKey)')
    const outputPublishIdx = wsBlock.indexOf('conn.output = output')
    expect(acceptIdx).toBeGreaterThan(0)
    expect(outputPublishIdx).toBeGreaterThan(acceptIdx)
  })

  it('guards Android capability/activity executor submissions and shuts down preludeExecutor on destroy', () => {
    expect(androidCapabilities).toContain('private fun submitNetwork(')
    expect(androidCapabilities).toContain('} catch (_: java.util.concurrent.RejectedExecutionException) {\n                    complete(requestToken, failure("HOST_CLOSED", "The native capability host is closed"), completion)')
    expect(androidCapabilities).toContain('fun vault(work: () -> Any?) = submitNetwork(requestToken, completion) {')
    expect(androidCapabilities).toContain('if (closed.get()) return@post\n                    if (cancelled.remove(requestToken)) { complete(requestToken, success(JSONObject.NULL), completion); return@post }')
    expect(android).toContain('private fun submitImageJob(view: ImageView, work: () -> Unit)')
    expect(android).toContain('catch (_: java.util.concurrent.RejectedExecutionException) {\n            preludeReady.cancel(false)')
    expect(android).toContain('imageExecutor.shutdownNow()\n        preludeExecutor.shutdownNow()\n        if (::capabilities.isInitialized) capabilities.close()')
  })

  it('hardens iOS CraftNativeFiles DocumentDelegate selectionLimit/cancellation, failed folder cleanup, and atomic CraftNativeMedia.store', () => {
    const iosFiles = readFileSync(join(root, 'packages/ios/templates/CraftNativeFiles.swift'), 'utf8')
    expect(iosFiles).toContain('let urls = video ? Array(urls.prefix(1)) : Array(urls.prefix(selectionLimit))')
    expect(iosFiles).toContain('else if let files = value as? [[String: Any]] {')
    expect(iosFiles).toContain('if let created { try? FileManager.default.removeItem(at: created.deletingLastPathComponent()) }')
    expect(iosFiles).toContain('if let temporary, !remove(temporary.path) {')
    expect(iosFiles).toContain('_ = try fm.replaceItemAt(target, withItemAt: staging)')
  })

  it('hardens iOS and Android map marker photo streaming/redirect bounds, teardown cleanup, and iOS location probe caching', () => {
    expect(ios).toContain('static let delegate = CraftTileOverlayDelegate()')
    expect(ios).toContain('CraftMarkerPhotoRedirects.delegate.register(task: task, maxBytes: CraftMarkerPhotoRedirects.maxPhotoBytes)')
    expect(ios).toContain('(tileOverlay as? CraftCachedTileOverlay)?.onFailure = nil')
    expect(ios).toContain('private static let permissionProbe = CLLocationManager()')
    expect(android).toContain('if (destroyed || executor.isShutdown) return')
    expect(android).toContain('if (destroyed || entries[id] !== entry) return@post')
    expect(android).toContain('require(url.protocol.equals("https", true) && !url.host.isNullOrBlank() && url.userInfo == null)')
  })

  it('hardens iOS CraftApp downloads with streaming byte caps, atomic replacement, picker fallback/rejection, and audio recording cleanup', () => {
    const iosApp = readFileSync(join(root, 'packages/ios/templates/CraftApp.swift'), 'utf8')
    expect(iosApp).toContain('private final class CraftDownloadSessionDelegate: NSObject, URLSessionDownloadDelegate {')
    expect(iosApp).toContain('static let defaultMaxBytes: Int64 = 100 * 1024 * 1024')
    expect(iosApp).toContain('onComplete(.failure(Failure(message: "File downloads are limited to \\(maxBytes) bytes", code: "RESPONSE_TOO_LARGE")))')
    expect(iosApp).toContain('_ = try fm.replaceItemAt(destinationURL, withItemAt: location)')
    expect(iosApp).toContain('if scheme == "https" { return url.host?.isEmpty == false && url.user == nil && url.password == nil }')
    expect(iosApp).toContain('if !parsed.isEmpty { allowedTypes = parsed }')
    expect(iosApp).toContain('guard recorder.record() else {')
    expect(iosApp).toContain('try? FileManager.default.removeItem(at: url)\n                    let base64 = "data:audio/m4a;base64,"')
  })

  it('hardens Android CraftBridge HTTPS credential rejection, atomic saveFile, audio recorder cleanup, and CraftNativeShell tab icon/atomic media rename', () => {
    const androidBridge = readFileSync(join(root, 'packages/android/templates/CraftBridge.kt.template'), 'utf8')
    const androidShell = readFileSync(join(root, 'packages/android/templates/CraftNativeShell.kt.template'), 'utf8')
    expect(androidBridge).toContain('if (scheme == "https") return uri.userInfo.isNullOrEmpty()')
    expect(androidBridge).toContain('tempFile = File.createTempFile(".craft-save-", ".tmp", parentDir)')
    expect(androidBridge).toContain('private fun releaseAudioRecorder(deleteFile: Boolean)')
    expect(androidBridge).toContain('recorded?.delete()')
    expect(androidShell).toContain('if (!parsed.protocol.equals("https", true) || parsed.host.isNullOrBlank() || !parsed.userInfo.isNullOrEmpty())')
    expect(androidShell).toContain('if (!staging.renameTo(target) && !(target.delete() && staging.renameTo(target)))')
  })

  it('hardens iOS and Android CraftCrashReporter with iterative outbox flush, cancellable retry timers, lazy Android HandlerThread, and atomic temp cleanup', () => {
    const iosCrash = readFileSync(join(root, 'packages/ios/templates/CraftCrashReporter.swift'), 'utf8')
    const androidCrash = readFileSync(join(root, 'packages/android/templates/CraftCrashReporter.kt.template'), 'utf8')
    expect(iosCrash).toContain('private var retryWork: DispatchWorkItem?')
    expect(iosCrash).toContain('for next in files {')
    expect(iosCrash).toContain('let work = DispatchWorkItem { [weak self] in')
    expect(androidCrash).toContain('private val thread by lazy { HandlerThread("craft-crash-reporter").apply { start() } }')
    expect(androidCrash).toContain('val temp = File(directory, "breadcrumbs.json.tmp")')
    expect(androidCrash).toContain('outbox.listFiles { file -> file.name.endsWith(".tmp") }?.forEach')
    expect(androidCrash).toContain('handler.removeCallbacks(retryFlush)')
    expect(androidCrash).toContain('for (candidate in candidates) {')
  })

  it('hardens iOS CraftRemoteSiteChooser and CraftNotificationService with streaming caps, credentialed origin rejection, bounded redirects, and cancellation', () => {
    const chooser = readFileSync(join(root, 'packages/ios/templates/CraftRemoteSiteChooser.swift'), 'utf8')
    const notif = readFileSync(join(root, 'packages/ios/templates/CraftNotificationService.swift'), 'utf8')
    expect(chooser).toContain('url.user == nil, url.password == nil')
    expect(chooser).toContain('static let maxResponseBytes = 1 * 1024 * 1024')
    expect(chooser).toContain('static let maxRedirects = 5')
    expect(chooser).toContain('withTaskCancellationHandler')
    expect(chooser).toContain('func cancelPendingVerification()')
    expect(chooser).toContain('verifyTask?.cancel()')
    expect(notif).toContain('static let maxRedirects = 5')
    expect(notif).toContain('self.redirectCount <= Self.maxRedirects')
    expect(notif).toContain('sanitized.httpShouldHandleCookies = false')
  })

  it('hardens iOS CraftWebAudio and CraftNativeServices teardown, non-finite fade guards, and stream/share cancellation', () => {
    const webAudio = readFileSync(join(root, 'packages/ios/templates/CraftWebAudio.swift'), 'utf8')
    const services = readFileSync(join(root, 'packages/ios/templates/CraftNativeServices.swift'), 'utf8')
    expect(webAudio).toContain('observers.forEach(NotificationCenter.default.removeObserver)\n        engine?.stop()')
    expect(webAudio).toContain('if contexts[id] != nil { closeContext(id) }')
    expect(webAudio).toContain('guard length > 0, rate.isFinite, rate > 0, let context = JSContext.current() else { return nil }')
    expect(webAudio).toContain('guard count > 0, count <= 32 else { return nil }')
    expect(services).toContain('guard let sound = sounds[id], volume.isFinite, fade.isFinite, fade >= 0 else { return false }')
    expect(services).toContain('guard fadeOut.isFinite else { remove(id); return true }')
    expect(services).toContain('guard seconds.isFinite, seconds > 0 else {')
    expect(services).toContain('let pendingHeads = Array(heads.values)')
    expect(services).toContain('pendingHeads.forEach { $0(.failure(error)) }')
    expect(services).toContain('func unregister(task: URLSessionDataTask)')
    expect(services).toContain('imageDelegate.unregister(task: task)')
  })

  it('defers iOS UIRefreshControl endRefreshing while dragging and gates refresh animations on visibility (#522)', () => {
    expect(ios).toContain('private var isScrollTracking: Bool {')
    expect(ios).toContain('private static func canShowRefresh(in scroll: UIScrollView?) -> Bool {')
    expect(ios).toContain('private static func clearHiddenAnimations(in layer: CALayer) {')
    expect(ios).toContain('private static func stripStuckTransformAnimations(in layer: CALayer) {')
    expect(ios).toContain('private var isReadyToEnd: Bool { !refreshing && !awaitingAnswer && !isScrollTracking && control.isRefreshing }')
    expect(ios).toContain('private func refreshPullToRefreshVisibility() {')
    expect(ios).toContain('(scrollView as? CraftNativeScrollView)?.refreshDragEnded()')
    expect(ios).toContain('(scrollView as? CraftNativeScrollView)?.refreshMotionEnded()')
    expect(iosFlatList).toContain('func setRefreshHostVisible(_ visible: Bool)')
    expect(iosFlatList).toContain('refresh.scrollDragEnded()')
    expect(iosFlatList).toContain('refresh.scrollMotionEnded()')
  })
})

describe('native tab route delivery and sparse Pressable release guards (#657, #658)', () => {
  const iosHybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')

  it('delivers iOS native tab route parameters before mounting or revealing the destination tab (#657)', () => {
    const start = iosHybrid.indexOf('func showNative(path raw: String,')
    const end = iosHybrid.indexOf('if fromLink, coverStack == nil', start)
    expect(start).toBeGreaterThan(0)
    expect(end).toBeGreaterThan(start)
    const tabBranch = iosHybrid.slice(start, end)
    const deliverIdx = tabBranch.indexOf('receiveRouteParams(params(for: raw, match), props: props)')
    const coldMountIdx = tabBranch.indexOf('makeStack(tab: tab, rootPath: raw, hidden: true, props: props)')
    const selectIdx = tabBranch.indexOf('selectTabAsIfTapped(tab)')
    expect(deliverIdx).toBeGreaterThan(0)
    expect(coldMountIdx).toBeGreaterThan(0)
    expect(selectIdx).toBeGreaterThan(deliverIdx)
    expect(selectIdx).toBeGreaterThan(coldMountIdx)
  })

  it('cancels Android ripple Pressable clicks when sparse ACTION_UP ends outside touch slop (#658)', () => {
    expect(android).toContain('internal fun craftNativePointInView(')
    expect(android).toContain('if (!craftNativePointInView(event.x, event.y, view.width, view.height, slop))')
    expect(android).toContain('cancel.action = android.view.MotionEvent.ACTION_CANCEL')
  })
})

describe('animated transform, cornerRadius, and staying-view opacity in craft.animation.next() (#664)', () => {
  it('animates staying-view transform, cornerRadius, opacity, and background fill on iOS, Android, and macOS (#664)', () => {
    const macRenderer = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')

    expect(ios).toContain('let position: CGPoint')
    expect(ios).toContain('let boundsSize: CGSize')
    expect(ios).toContain('let transform: CATransform3D')
    expect(ios).toContain('let cornerRadius: CGFloat')
    expect(ios).toContain('let transformChanged = !CATransform3DEqualToTransform(record.transform, stays.layer.transform)')
    expect(ios).toContain('animate(stays.layer, "cornerRadius", from: record.cornerRadius)')
    expect(ios).toContain('animate(stays.layer, "opacity", from: Float(record.alpha), spring: false)')

    expect(android).toContain('internal class CraftNativeSurfaceTransition : Transition()')
    expect(android).toContain('listOf(ChangeBounds(), ChangeTransform(), CraftNativeSurfaceTransition(), Fade())')
    expect(android).toContain('if (bounce > 0.0) OvershootInterpolator((bounce * 3.2).toFloat())')
    expect(android).toContain('if (view.clipToOutline) view.invalidateOutline()')

    expect(macRuntime).toContain('"animation"')
    expect(macRuntime).toContain('case "RENDER", "MUTATE", "ANIMATE_NEXT":')
    expect(macRuntime).toContain('case "ANIMATE_NEXT":\n            drawingScene?.renderer.beginAnimatedChange(payload)')
    expect(macRuntime).toContain('self.drawingScene?.renderer.finishActiveAnimation()')
    expect(macRenderer).toContain('struct CraftMacAnimationSpec')
    expect(macRenderer).toContain('func beginAnimatedChange(_ payload: [String: Any], reduceMotion: Bool? = nil)')
    expect(macRenderer).toContain('func commitAnimatedChange()')
    expect(macRenderer).toContain('let transformChanged = !CATransform3DEqualToTransform(record.transform, layer.transform)')
    expect(macRenderer).toContain('animate(layer, "cornerRadius", from: record.cornerRadius, to: layer.cornerRadius)')
    expect(macRenderer).toContain('animate(layer, "opacity", from: Float(record.opacity), to: Float(stays.alphaValue), spring: false)')
    expect(macRenderer).toContain('private func applyCornerRadius(_ look: [String: Any], _ duration: CFTimeInterval)')

    // iOS, Android, & macOS stretch goals (#664): SVG strokeDashoffset animation (string strokeDasharray + scalar <Animate> + craft.animation.next()) and multi-stage keyframes.
    const craftDts = readFileSync(join(root, 'packages/typescript/types/craft.d.ts'), 'utf8')
    expect(craftDts).toContain('export interface CraftAnimationKeyframe')
    expect(craftDts).toContain('export interface CraftAnimationNextOptions')
    expect(craftDts).toContain('next(options?: CraftAnimationNextOptions): void;')
    expect(ios).toContain('final class CraftNativeSvgLayer: CALayer')
    expect(ios).toContain('@NSManaged var craftStrokeProgress: CGFloat')
    expect(ios).toContain('static func scalarKeyframe(_ props: [String: Any], attribute: String, at elapsed: CFTimeInterval) -> CGFloat?')
    expect(ios).toContain('static func parseDashArray(_ raw: Any?) -> [CGFloat]?')
    expect(ios).toContain('struct CraftNativeAnimationKeyframe')
    expect(ios).toContain('func animateKeyframes(_ layer: CALayer, _ keyPath: String, values: [Any], keyTimes: [NSNumber])')

    expect(android).toContain('internal class CraftNativeSvgView(context: Context) : View(context)')
    expect(android).toContain('fun parseDashArray(rawValue: Any?): List<Float>?')
    expect(android).toContain('fun scalarKeyframe(props: JSONObject, attribute: String, elapsed: Double): Float?')
    expect(android).toContain('internal data class CraftNativeAnimationKeyframe(')
    expect(android).toContain('internal data class CraftNativeAnimationSpec(')
    expect(android).toContain('internal fun createKeyframeAnimator(view: View, spec: CraftNativeAnimationSpec, density: Float): Animator?')
    expect(android).toContain('private const val PROP_SVG_DASHOFFSETS = "craft:surface:svgDashoffsets"')

    expect(macRenderer).toContain('final class CraftMacSvgLayer: CALayer')
    expect(macRenderer).not.toContain('override func makeBackingLayer() -> CALayer { CraftMacSvgLayer() }')
    expect(macRenderer).toContain('static func parseDashArray(_ raw: Any?) -> [CGFloat]?')
    expect(macRenderer).toContain('static func scalarKeyframe(_ props: [String: Any], attribute: String, at elapsed: CFTimeInterval) -> CGFloat?')
    expect(macRenderer).toContain('struct CraftMacAnimationKeyframe')
    expect(macRenderer).toContain('func animateKeyframes(_ layer: CALayer, _ keyPath: String, values: [Any], keyTimes: [NSNumber])')
  })
})

describe('transformOrigin and 3D perspective across TypeScript, iOS, Android, and macOS (#665)', () => {
  it('exposes transformOrigin and perspective in TransformStyle and implements them across iOS, Android, and macOS (#665)', () => {
    const macos = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')

    // TypeScript public style types
    expect(componentTypes).toContain('export type TransformOriginKeyword =')
    expect(componentTypes).toContain('export type TransformOriginValue =')
    expect(componentTypes).toContain('| { perspective: number }')
    expect(componentTypes).toContain('transformOrigin?: TransformOriginValue')
    expect(componentTypes).toContain('perspective?: number')

    // iOS: anchorPoint with frame/position compensation + m34 perspective
    expect(ios).toContain('struct CraftNativeTransformOrigin: Equatable')
    expect(ios).toContain('func craftSetAnchorPointPreservingFrame(_ anchor: CGPoint)')
    expect(ios).toContain('view.craftTransformOrigin = CraftNativeTransformOrigin.parse(style["transformOrigin"])')
    expect(ios).toContain('view.craftPerspective = transformPerspective(style["perspective"])')
    expect(ios).toContain('threeDimensional.m34 = m34')
    expect(iosNativeUnitTests).toContain('final class NativeTransformOriginAndPerspectiveUnitTests: XCTestCase')

    // Android: layout-synced pivotX/pivotY, skew pivot, and density-scaled cameraDistance
    expect(android).toContain('internal data class CraftNativeTransformOrigin(')
    expect(android).toContain('internal object CraftNativeTransformOrigins')
    expect(android).toContain('CraftNativeTransformOrigins.apply(view, CraftNativeTransformOrigin.parse(style.opt("transformOrigin")))')
    expect(android).toContain('CraftNativeTransformOrigins.applyPerspective(view, style)')
    expect(android).toContain('val (pivotX, pivotY) = CraftNativeTransformOrigins.pivot(view)')
    expect(android).toContain('view.cameraDistance = distance')
    expect(androidNavigationTest).toContain('fun transformOriginUpdatesPivotAcrossLayoutsAndPerspectiveScalesCameraDistance()')

    // macOS: AppKit layer anchorPoint/frame compensation + m34 perspective
    expect(macos).toContain('struct CraftMacTransformOrigin: Equatable')
    expect(macos).toContain('func applyTransform(_ look: [String: Any], duration: CFTimeInterval = 0)')
    expect(macos).toContain('layer.anchorPoint = anchor')
    expect(macos).toContain('threeDimensional.m34 = m34')
  })
})

describe('hold-to-confirm press progress, gradient skeleton shimmer, and Android solid switch parity (#667)', () => {
  it('exposes shimmer, hold-to-confirm, and solid switch contracts across TypeScript, iOS, and Android (#667)', () => {
    // TypeScript public props
    expect(componentTypes).toContain("pulse?: boolean | 'shimmer'")
    expect(componentTypes).toContain('shimmer?: boolean')
    expect(componentTypes).toContain('delayLongPress?: number')
    expect(componentTypes).toContain('holdDuration?: number')
    expect(componentTypes).toContain("holdProgress?: boolean | 'linear' | 'radial'")
    expect(componentTypes).toContain('holdProgressColor?: string')
    expect(componentTypes).toContain('holdHaptic?: boolean')
    expect(componentTypes).toContain('onHoldComplete?: () => void')
    expect(componentTypes).toContain('onHoldCancel?: () => void')
    expect(componentTypes).toContain('solid?: boolean')

    // iOS: gradient shimmer, hold-to-confirm, and solid switch opt-in
    expect(ios).toContain('final class CraftNativeShimmerLayer: CAGradientLayer')
    expect(ios).toContain('applyShimmerAnimation(props["shimmer"], pulseRaw: props["pulse"], to: result)')
    expect(ios).toContain('final class CraftNativeHoldConfirmController: NSObject, UIGestureRecognizerDelegate')
    expect(ios).toContain('final class CraftNativeHoldProgressLayer: CALayer')
    expect(ios).toContain('if props["ios_solid"] as? Bool == true || props["solid"] as? Bool == true')
    expect(iosNativeUnitTests).toContain('final class NativePolishControlsUnitTests: XCTestCase')

    // Android: gradient shimmer, hold-to-confirm, and CraftNativeSolidSwitch squash/spring parity
    expect(android).toContain('internal class CraftNativeShimmerDrawable(private val target: View) : Drawable()')
    expect(android).toContain('applyNativeShimmer(control, props.opt("pulse"), props.opt("shimmer"))')
    expect(android).toContain('internal class CraftNativeHoldConfirmController(private val view: View)')
    expect(android).toContain('private fun cancelAnimator()')
    expect(android).toContain('if (animator === animation) resetImmediate()')
    expect(android).toContain('internal class CraftNativeHoldProgressDrawable(private val target: View) : Drawable()')
    expect(android).toContain('internal class CraftNativeSolidSwitch(context: Context) : View(context)')
    expect(android).toContain('val damping = 0.68')
    expect(android).toContain('val stretch = baseWidth * 0.18f * squash.coerceIn(0f, 1f)')
    expect(androidNavigationTest).toContain('fun polishControlsSupportSolidSwitchSquashGradientShimmerAndHoldToConfirm()')

    // macOS: gradient shimmer, pulse, and native UI-thread hold-to-confirm parity
    const macRenderer = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    expect(macRenderer).toContain('final class CraftMacShimmerLayer: CAGradientLayer')
    expect(macRenderer).toContain('func updateSkeletonAnimations()')
    expect(macRenderer).toContain('final class CraftMacHoldProgressLayer: CALayer')
    expect(macRenderer).toContain('final class CraftMacHoldConfirmController')
    expect(macRenderer).toContain('private func updateHoldConfirm()')
  })
})

describe('continuous pan and pointer-move gestures with velocity across TypeScript, iOS, Android, and macOS (#666)', () => {
  it('exposes onPan, panAxis/panEnabled, onHoverMove, and onPointerMove contracts across all maintained hosts (#666)', () => {
    const macos = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    const iosHybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')

    // TypeScript public types & props
    expect(componentTypes).toContain("export type GesturePhase = 'began' | 'changed' | 'ended' | 'cancelled'")
    expect(componentTypes).toContain("export type PanAxis = 'both' | 'horizontal' | 'vertical'")
    expect(componentTypes).toContain('export interface PanEvent {')
    expect(componentTypes).toContain('export interface PointerMoveEvent {')
    expect(componentTypes).toContain('export interface HoverEvent {')
    expect(componentTypes).toContain('onPan?: (event: PanEvent) => void')
    expect(componentTypes).toContain('panEnabled?: boolean')
    expect(componentTypes).toContain('panAxis?: PanAxis')
    expect(componentTypes).toContain('onHoverChange?: (event: HoverEvent) => void')
    expect(componentTypes).toContain('onHoverMove?: (event: PointerMoveEvent) => void')
    expect(componentTypes).toContain('onPointerMove?: (event: PointerMoveEvent) => void')

    // macOS AppKit host
    expect(macos).toContain('if tracksMove { options.insert(.mouseMoved) }')
    expect(macos).toContain('override func mouseMoved(with event: NSEvent)')
    expect(macos).toContain('func panPayload(state: String, translation: CGPoint, velocity: CGPoint, at local: NSPoint)')
    expect(macos).toContain('fire("onPan", panPayload(')
    expect(macos).toContain('fire("onHoverMove", pointerPayload(')
    expect(macos).toContain('fire("onPointerMove", pointerPayload(')

    // iOS UIKit host + tab-swipe coexistence
    expect(ios).toContain('final class CraftNativePanGesture: UIPanGestureRecognizer, UIGestureRecognizerDelegate')
    expect(ios).toContain('if other is CraftNativePanGesture { return false }')
    expect(ios).toContain('other is CraftNativeRowSwipe || other.delegate is CraftRowSwipeReveal')
    expect(ios).toContain('final class CraftNativeHoverController: NSObject')
    expect(ios).toContain('UIHoverGestureRecognizer()')
    expect(ios).toContain('final class CraftNativePointerMoveGesture: UIGestureRecognizer, UIGestureRecognizerDelegate')
    expect(iosHybrid).toContain('if let pan = recognizer as? CraftNativePanGesture, pan.acceptsHorizontal')
    expect(iosNativeUnitTests).toContain('final class NativePanAndPointerUnitTests: XCTestCase')

    // Android View host + scroll/row-swipe/tab-swipe coexistence
    expect(android).toContain('internal class CraftNativePanController(private val view: View)')
    expect(android).toContain('internal object CraftNativePans')
    expect(android).toContain('internal class CraftNativePointerTracker(private val view: View)')
    expect(android).toContain('internal object CraftNativePointerTrackers')
    expect(android).toContain('MotionEvent.ACTION_HOVER_MOVE')
    expect(android).toContain('if (CraftNativePans.acceptsHorizontal(view)) return true')
    expect(androidNavigationTest).toContain('fun panAndPointerMoveTrackTranslationVelocityCoordinatesAndAxisCoexistence()')
  })
})

describe('Android 14 live device appearance status bar contrast sync (#670)', () => {
  it('observes application-level system uiMode changes, re-applies status bar contrast on focus, and reports diagnostic snapshots (#670)', () => {
    expect(android).toContain('private val systemAppearanceCallback = object : ComponentCallbacks')
    expect(android).toContain('applicationContext.registerComponentCallbacks(systemAppearanceCallback)')
    expect(android).toContain('applicationContext.unregisterComponentCallbacks(systemAppearanceCallback)')
    expect(android).toContain('private fun syncFollowingSystemAppearance(systemConfig: Configuration = applicationContext.resources.configuration)')
    expect(android).toContain('internal fun craftIsFollowingSystemNightMode(localNightMode: Int, defaultNightMode: Int): Boolean')
    expect(android).toContain('override fun onWindowFocusChanged(hasFocus: Boolean)')
    expect(android).toContain('visibleScreen?.let(::applyStatusBar) ?: applyDefaultStatusBar()')

    // Preserves all three transitions and the five-second deadline while capturing full failure diagnostics.
    expect(androidNavigationTest).toContain('for ((iteration, dark) in listOf(false, true, false).withIndex())')
    expect(androidNavigationTest).toContain('val deadline = SystemClock.uptimeMillis() + 5000')
    expect(androidNavigationTest).toContain('hasWindowFocus=${activity.hasWindowFocus()}')
    expect(androidNavigationTest).toContain('appContextDark=$appContextDark')
  })
})

describe('high-craft transition, transform, gesture, and hold-to-confirm documentation (#664-#667)', () => {
  it('documents craft.animation.next() skeleton-to-content handoff, keyframes, SVG strokeDashoffset, transformOrigin/perspective, pan/pointer gestures, holdProgress, and solid switches across guide and host READMEs', () => {
    expect(guide).toContain('#### Skeleton-to-content handoff with `craft.animation.next()`')
    expect(guide).toContain('pulse="shimmer"')
    expect(guide).toContain('transitionID="hero-card"')
    expect(guide).toContain('strokeDashoffset')
    expect(guide).toContain('keyframes')
    expect(guide).toContain('transformOrigin')
    expect(guide).toContain('perspective')
    expect(guide).toContain('onPan')
    expect(guide).toContain('onHoverMove')
    expect(guide).toContain('onPointerMove')
    expect(guide).toContain('holdProgress')
    expect(guide).toContain('onHoldComplete')
    expect(guide).toContain('onHoldCancel')
    expect(guide).toContain('<Switch :solid="true"')

    for (const readme of [iosReadme, androidReadme, macosReadme]) {
      expect(readme).toContain('High-craft transitions, transforms, gestures, and hold-to-confirm')
      expect(readme).toContain('craft.animation.next()')
      expect(readme).toContain('strokeDashoffset')
      expect(readme).toContain('keyframes')
      expect(readme).toContain('transformOrigin')
      expect(readme).toContain('perspective')
      expect(readme).toContain('onPan')
      expect(readme).toContain('onHoverMove')
      expect(readme).toContain('pulse="shimmer"')
      expect(readme).toContain('skeleton-to-content')
      expect(readme).toContain('holdProgress')
    }

    expect(iosReadme).toContain('CraftNativeSolidSwitch')
    expect(androidReadme).toContain('CraftNativeSolidSwitch')
    expect(macosReadme).toContain('advertises `"animation"` in `craft.capabilities`')
  })
})

describe('macOS SplitView/Sidebar updateNode, CSS flex shorthand, and attach-time swapScreen isolation (#673)', () => {
  it('accepts SplitView child mutations across Swift/Kotlin, syncs pane rules on updateNode, parses string flex shorthands, and isolates outgoing runtimes on swapScreen (#673)', () => {
    const iosMutation = readFileSync(join(root, 'packages/ios/templates/CraftNativeMutation.swift'), 'utf8')
    const androidMutation = readFileSync(join(root, 'packages/android/templates/CraftNativeMutation.kt.template'), 'utf8')
    const macRenderer = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')
    const macApp = readFileSync(join(root, 'packages/macos/templates/CraftMacApplication.swift'), 'utf8')
    const macControlChecks = readFileSync(join(root, 'packages/macos/fixtures/ControlChecks.swift'), 'utf8')

    expect(iosMutation).toContain('"SplitView"')
    expect(androidMutation).toContain('"SplitView"')

    expect(macRenderer).toContain('func flexMetrics(_ layout: [String: Any], base: CGFloat, natural: CGFloat)')
    expect(macRenderer).toContain('func syncPaneRules()')
    expect(macRenderer).toContain('for split in touchedSplits { split.syncPaneRules() }')
    expect(macRenderer).toContain('override func layout() {\n        if !placed { placeFirst() }\n        super.layout()\n    }')
    expect(macRenderer).toContain('outline.tableColumns.first?.width = contentSize.width')

    expect(macRuntime).toContain('func detachScene()')
    expect(macRuntime).toContain('guard !isDisposed, self.scene === scene, scene.runtime === self else { break }')
    expect(macRuntime).toContain('guard !isDisposed, scene?.runtime === self else { return }')
    expect(macApp).toContain('oldRuntime.detachScene()')
    expect(macApp).toContain('let contentFrame = hasLayoutSize ? layoutRect : CGRect(origin: .zero, size: viewport)')

    expect(macControlChecks).toContain('Sidebar rows did not populate from updateNode')
    expect(macControlChecks).toContain('Wrapped SplitView with string flex shorthand did not fill root')
  })
})

describe('iOS templates avoid Swift WebKit overlay linkage on iOS < 18.4 (#674)', () => {
  it('calls Objective-C WKWebView selectors directly instead of libswiftWebKit overlay wrappers (#674)', () => {
    const hybrid = readFileSync(join(root, 'packages/ios/templates/CraftHybrid.swift'), 'utf8')
    expect(hybrid).toContain('webView.__callAsyncJavaScript(')
    expect(hybrid).not.toMatch(/\.callAsyncJavaScript\s*\(/)

    const templatesDir = join(root, 'packages/ios/templates')
    for (const file of ['CraftApp.swift', 'CraftHybrid.swift', 'CraftNativeUI.swift', 'CraftRemoteSiteChooser.swift']) {
      const source = readFileSync(join(templatesDir, file), 'utf8')
      expect(source, `${file} must not reference Swift WebKit overlay callAsyncJavaScript`).not.toMatch(/\.callAsyncJavaScript\s*\(/)
      expect(source, `${file} must not reference Swift WebKit overlay createWebArchiveData`).not.toMatch(/\.createWebArchiveData\s*\(/)
      expect(source, `${file} must not reference Swift WebKit overlay createPDF`).not.toMatch(/\.createPDF\s*\(/)
      expect(source, `${file} must not reference Swift WebKit overlay pdf(configuration:)`).not.toMatch(/\.pdf\s*\(\s*configuration\s*:/)
      expect(source, `${file} must not reference Swift WebKit overlay find(_:configuration:)`).not.toMatch(/\.find\s*\([^)]*configuration\s*:/)
      expect(source, `${file} must not reference Swift WebKit overlay evaluateJavaScript(_:in:contentWorld:)`).not.toMatch(/\.evaluateJavaScript\s*\([^)]*contentWorld\s*:/)
    }
  })
})

describe('macOS AppKit accessibilityLiveRegion announcements (#669)', () => {
  it('announces changed visible non-input live regions for targeted updates and full renders while skipping initial, duplicate, hidden, and input text (#669)', () => {
    const macRenderer = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    const macControlChecks = readFileSync(join(root, 'packages/macos/fixtures/ControlChecks.swift'), 'utf8')

    expect(macRenderer).toContain('box.props["accessibilityLiveRegion"]')
    expect(macRenderer).toContain('private static func isInputControlBox(_ box: CraftMacBox) -> Bool')
    expect(macRenderer).toContain('private func processLiveRegions()')
    expect(macRenderer).toContain('notification: .announcementRequested')
    expect(macRenderer).toContain('liveRegionSnapshots.removeValue(forKey: box.id)')
    expect(macControlChecks).toContain('static func liveRegionChecks(_ renderer: CraftMacRenderer, _ window: NSWindow)')
    expect(macControlChecks).toContain('TextInput edits inside live region must never announce')
  })
})

describe('macOS native NSToolbar support in AppKit host (#676)', () => {
  it('supports .preference and .unified NSToolbar, selectable SF Symbol tabs, search/segmented/spacer items, and runtime selection/title updates (#676)', () => {
    const macApp = readFileSync(join(root, 'packages/macos/templates/CraftMacApplication.swift'), 'utf8')
    const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')

    expect(macRuntime).toContain('"toolbar"')
    expect(macApp).toContain('final class CraftMacToolbarController: NSObject, NSToolbarDelegate, NSSearchFieldDelegate')
    expect(macApp).toContain('case "preference": return .preference')
    expect(macApp).toContain('case "unified": return .unified')
    expect(macApp).toContain('case "unifiedCompact": return .unifiedCompact')
    expect(macApp).toContain('func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar)')
    expect(macApp).toContain('NSSearchToolbarItem(itemIdentifier: itemIdentifier)')
    expect(macApp).toContain('case "setToolbar":')
    expect(macApp).toContain('case "setToolbarSelectedItem":')
    expect(macApp).toContain('case "setTitle":')
    expect(macApp).toContain('"event": "craft:toolbar:select"')
  })

  it('wires NSToolbar in the Zig WebView host, JS bridge, and TypeScript window SDK (#676)', () => {
    const zigToolbar = readFileSync(join(root, 'packages/zig/src/macos_toolbar.zig'), 'utf8')
    const zigWindow = readFileSync(join(root, 'packages/zig/src/bridge_window.zig'), 'utf8')
    const zigCaps = readFileSync(join(root, 'packages/zig/src/capabilities.zig'), 'utf8')
    const bridgeJs = readFileSync(join(root, 'packages/zig/src/js/craft-bridge.js'), 'utf8')
    const bridgeDts = readFileSync(join(root, 'packages/zig/types/craft-bridge.d.ts'), 'utf8')
    const tsWindow = readFileSync(join(root, 'packages/typescript/src/api/window.ts'), 'utf8')

    expect(zigToolbar).toContain('setToolbarStyle:')
    expect(zigToolbar).toContain('toolbarSelectableItemIdentifiers:')
    expect(zigToolbar).toContain('NSSearchToolbarItem')
    expect(zigToolbar).toContain('craft:toolbar:select')
    expect(zigWindow).toContain('action, A.set_toolbar)')
    expect(zigWindow).toContain('action, A.set_toolbar_selected_item)')
    expect(zigCaps).toContain('.toolbar_select => "craft:toolbar:select"')
    expect(bridgeJs).toContain('setToolbarSelectedItem: 1')
    expect(bridgeJs).toContain("window.craft.window.onToolbarSelect   = _evt('craft:toolbar:select')")
    expect(bridgeDts).toContain('export type ToolbarStyle =')
    expect(bridgeDts).toContain('setToolbarSelectedItem(itemId: string | null)')
    expect(tsWindow).toContain('toolbarStyle?: WindowToolbarStyle')
    expect(tsWindow).toContain('onToolbarSelect(')
  })
})

describe('macOS top-anchored animated resize, native NSPopover, and Help button chrome (#677)', () => {
  it('supports top-anchored Reduce-Motion resize, NSPopover lifecycle, and .helpButton across AppKit, Zig runtime, and JS/TS SDK (#677)', () => {
    const macApp = readFileSync(join(root, 'packages/macos/templates/CraftMacApplication.swift'), 'utf8')
    const macRenderer = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')
    const zigPopover = readFileSync(join(root, 'packages/zig/src/macos_popover.zig'), 'utf8')
    const zigMacos = readFileSync(join(root, 'packages/zig/src/macos.zig'), 'utf8')
    const zigWindow = readFileSync(join(root, 'packages/zig/src/bridge_window.zig'), 'utf8')
    const zigCaps = readFileSync(join(root, 'packages/zig/src/capabilities.zig'), 'utf8')
    const bridgeJs = readFileSync(join(root, 'packages/zig/src/js/craft-bridge.js'), 'utf8')
    const bridgeDts = readFileSync(join(root, 'packages/zig/types/craft-bridge.d.ts'), 'utf8')
    const tsWindow = readFileSync(join(root, 'packages/typescript/src/api/window.ts'), 'utf8')

    expect(macRenderer).toContain('button.bezelStyle = .helpButton')
    expect(macRuntime).toContain('"popover"')
    expect(macApp).toContain('enum CraftMacWindowResize')
    expect(macApp).toContain('accessibilityDisplayShouldReduceMotion')
    expect(macApp).toContain('final class CraftMacPopoverController: NSObject, NSPopoverDelegate')
    expect(macApp).toContain('case "showPopover", "openPopover":')
    expect(macApp).toContain('case "closePopover", "hidePopover":')

    expect(zigPopover).toContain('computeAnchoredFrame')
    expect(zigPopover).toContain('showRelativeToRect:ofView:preferredEdge:')
    expect(zigMacos).toContain('accessibilityDisplayShouldReduceMotion')
    expect(zigMacos).toContain('setFrame:display:animate:')
    expect(zigWindow).toContain('action, A.show_popover)')
    expect(zigWindow).toContain('action, A.close_popover)')
    expect(zigCaps).toContain('.popover_open => "craft:popover:open"')
    expect(zigCaps).toContain('.popover_close => "craft:popover:close"')

    expect(bridgeJs).toContain('showPopover: 1')
    expect(bridgeJs).toContain('closePopover: 1')
    expect(bridgeJs).toContain("window.craft.window.onPopoverOpen     = _evt('craft:popover:open')")
    expect(bridgeJs).toContain("window.craft.window.onPopoverClose    = _evt('craft:popover:close')")
    expect(bridgeDts).toContain('export type WindowResizeAnchor =')
    expect(bridgeDts).toContain('export interface PopoverOptions {')
    expect(tsWindow).toContain('export type WindowResizeAnchor =')
    expect(tsWindow).toContain('async showPopover(')
    expect(tsWindow).toContain('onPopoverClose(')
  })
})

describe('macOS AppKit NSTabView, NSBox, NSColorWell, NSFontPanel, and full-height NSSplitViewController (#678)', () => {
  it('implements TabView, GroupBox/Separator, ColorWell, FontPicker/craft.fontPanel, and full-height SplitViewController with ControlChecks coverage (#678)', () => {
    const macRenderer = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    const macApp = readFileSync(join(root, 'packages/macos/templates/CraftMacApplication.swift'), 'utf8')
    const macRuntime = readFileSync(join(root, 'packages/macos/templates/CraftMacRuntime.swift'), 'utf8')
    const macChecks = readFileSync(join(root, 'packages/macos/fixtures/ControlChecks.swift'), 'utf8')
    const tsNative = readFileSync(join(root, 'packages/typescript/src/components/native.ts'), 'utf8')

    expect(macRenderer).toContain('final class CraftMacTabView: NSTabView, NSTabViewDelegate')
    expect(macRenderer).toContain('case "TabView": control = CraftMacTabView(box: self)')
    expect(macRenderer).toContain('case "GroupBox", "Box":')
    expect(macRenderer).toContain('case "Separator":')
    expect(macRenderer).toContain('sep.boxType = .separator')
    expect(macRenderer).toContain('case "ColorWell":')
    expect(macRenderer).toContain('let well = NSColorWell(frame: .zero)')
    expect(macRenderer).toContain('final class CraftMacFontPanelCoordinator: NSObject')
    expect(macRenderer).toContain('final class CraftMacFontPicker: NSView')
    expect(macRenderer).toContain('final class CraftMacSplitController: NSSplitViewController')
    expect(macRenderer).toContain('NSSplitViewItem(sidebarWithViewController: vc)')
    expect(macRenderer).toContain('NSSplitViewItem(inspectorWithViewController: vc)')
    expect(macRenderer).toContain('item.allowsFullHeightLayout = true')

    expect(macApp).toContain('toggleInspector(_ sender: Any?)')
    expect(macApp).toContain('case "openFontPanel":')
    expect(macApp).toContain('case "closeFontPanel":')

    expect(macRuntime).toContain('"fontPanel"')
    expect(macRuntime).toContain('craft.fontPanel = (function() {')
    expect(macRuntime).toContain('case "FontPanel":')

    expect(macChecks).toContain('static func appKitControlsChecks(')
    expect(tsNative).toContain('fullHeightSidebar?: boolean')
    expect(tsNative).toContain('export interface TabViewConfig')
    expect(tsNative).toContain('export interface ColorWellConfig')
    expect(tsNative).toContain('export interface FontPanelSelection')
  })
})

describe('macOS hybrid native AppKit Settings windows and native popup menus in craft-runtime (#679)', () => {
  it('wires craft.menu.popup, craft.settings.openNative, capabilities channels, types, and Option A/B architecture guide (#679)', () => {
    const zigPopup = readFileSync(join(root, 'packages/zig/src/macos_popup_menu.zig'), 'utf8')
    const zigMenu = readFileSync(join(root, 'packages/zig/src/bridge_menu.zig'), 'utf8')
    const zigSettings = readFileSync(join(root, 'packages/zig/src/macos_native_settings.zig'), 'utf8')
    const zigWindow = readFileSync(join(root, 'packages/zig/src/bridge_window.zig'), 'utf8')
    const zigCaps = readFileSync(join(root, 'packages/zig/src/capabilities.zig'), 'utf8')
    const bridgeJs = readFileSync(join(root, 'packages/zig/src/js/craft-bridge.js'), 'utf8')
    const bridgeDts = readFileSync(join(root, 'packages/zig/types/craft-bridge.d.ts'), 'utf8')
    const guide = readFileSync(join(root, 'docs/features/macos-hybrid-native.md'), 'utf8')

    expect(zigPopup).toContain('popUpMenuPositioningItem:atLocation:inView:')
    expect(zigPopup).toContain('viewportPointToViewPoint')
    expect(zigMenu).toContain('std.mem.eql(u8, action, A.popup)')

    expect(zigSettings).toContain('CraftNativeSettingsDelegate')
    expect(zigSettings).toContain('setToolbarStyle:')
    expect(zigSettings).toContain('setWindowSizeAnchored')
    expect(zigSettings).toContain('craft:settings:change')
    expect(zigSettings).toContain('craft:settings:close')
    expect(zigWindow).toContain('action, A.open_native_settings)')
    expect(zigWindow).toContain('action, A.update_native_settings)')
    expect(zigWindow).toContain('action, A.close_native_settings)')
    expect(zigCaps).toContain('.settings_change => "craft:settings:change"')
    expect(zigCaps).toContain('.settings_close => "craft:settings:close"')

    expect(bridgeJs).toContain("_req('nativeUI', 'showContextMenu'")
    expect(bridgeJs).toContain("_req('window', 'openNativeSettings'")
    expect(bridgeJs).toContain("_evt('craft:settings:change')")
    expect(bridgeJs).toContain("_evt('craft:settings:close')")
    expect(bridgeDts).toContain('export interface PopupMenuOptions')
    expect(bridgeDts).toContain('export interface SettingsBridge')
    expect(bridgeDts).toContain('openNative(options: NativeSettingsOptions)')

    expect(guide).toContain('craft.menu.popup')
    expect(guide).toContain('craft.settings.openNative')
    expect(guide).toContain('Option A')
    expect(guide).toContain('Option B')
  })
})

describe('targeted native mutation O(1) hot paths and benchmark cache hygiene', () => {
  it('avoids full-tree scans and parent subtree materialization during targeted mutations across Android, iOS, and macOS', () => {
    const androidMutation = readFileSync(join(root, 'packages/android/templates/CraftNativeMutation.kt.template'), 'utf8')
    const androidActivity = readFileSync(join(root, 'packages/android/templates/MainActivityNative.kt.template'), 'utf8')
    const iosScreen = readFileSync(join(root, 'packages/ios/templates/CraftNativeScreen.swift'), 'utf8')
    const iosMutation = readFileSync(join(root, 'packages/ios/templates/CraftNativeMutation.swift'), 'utf8')
    const macRenderer = readFileSync(join(root, 'packages/macos/templates/CraftMacRenderer.swift'), 'utf8')
    const zigMacos = readFileSync(join(root, 'packages/zig/src/macos.zig'), 'utf8')
    const benchmarksWorkflow = readFileSync(join(root, '.github/workflows/benchmarks.yml'), 'utf8')
    const binarySizeWorkflow = readFileSync(join(root, '.github/workflows/binary-size.yml'), 'utf8')

    expect(androidMutation).toContain('fun isSingleNonModalComponentWrapper(id: String): Boolean')
    expect(androidMutation).toContain('val ALLOWED_PATCH_FIELDS = setOf("props", "style", "events", "children", "text")')
    expect(androidMutation).toContain('if (!kept.add(childId)) fail("DUPLICATE_CHILD"')
    expect(androidMutation).toContain('fun hasDetachedNodes(): Boolean')
    expect(androidMutation).toContain('fun mutableProps(id: String, node: Node): JSONObject')
    expect(androidMutation).toContain('private fun removeSubtree(id: String, nodes: StagedNodes)')
    expect(androidActivity).toContain('if (!screen.mutations.isSingleNonModalComponentWrapper(parentId)) break')

    expect(iosMutation).toContain('private static let allowedPatchFields: Set<String>')
    expect(iosMutation).toContain('base = [:]')

    expect(iosScreen).toContain('private var renderedNodesByProtocolID: [String: RenderedNode] = [:]')
    expect(iosScreen).toContain('return renderedNodesByProtocolID[id]')
    expect(iosScreen).toContain('unindexRenderedNodes(previous)')
    expect(iosScreen).toContain('indexRenderedNodes(next)')

    expect(macRenderer).toContain('private var liveRegionIds = Set<String>()')
    expect(macRenderer).toContain('guard !liveRegionIds.isEmpty || !liveRegionSnapshots.isEmpty else { return }')
    expect(macRenderer).toContain('var targetSet = Set<String>()')
    expect(macRenderer).toContain('if let parentBox = view as? CraftMacBox, targetSet.contains(parentBox.id)')
    expect(macRenderer).toContain('func revalidateCachedMeasurements() -> Bool')
    expect(macRenderer).toContain('if box.frame != nextFrame { box.frame = nextFrame }')

    expect(zigMacos).toContain('try loadHTMLInWebView(webview, h);\n        }\n        startup_timing.mark(.load_started);')
    expect(zigMacos).toContain('fn addCachedUserScriptSource(')

    const nativeLayout = readFileSync(join(root, 'packages/zig/src/native_layout.zig'), 'utf8')
    expect(nativeLayout).toContain('const stack_layout_nodes: usize = 256;')
    expect(nativeLayout).toContain('fn layoutTreeEntry(')
    expect(nativeLayout).not.toContain('std.heap.page_allocator.alloc(')

    expect(benchmarksWorkflow).toContain('packages/zig/.zig-cache')
    expect(benchmarksWorkflow).not.toContain('packages/zig/zig-cache')
    expect(binarySizeWorkflow).toContain('packages/zig/.zig-cache')
    expect(binarySizeWorkflow).not.toContain('packages/zig/zig-cache')
  })
})

describe('macOS passive CGEventTap global keystroke tap contract (scout#38)', () => {
  it('enforces App Sandbox gating, Secure Event Input redaction, listen-only tap, silent JS delivery, and clean teardown', () => {
    const zigTap = readFileSync(join(root, 'packages/zig/src/macos_keystroke_tap.zig'), 'utf8')
    const zigBridge = readFileSync(join(root, 'packages/zig/src/bridge_keystroke_tap.zig'), 'utf8')
    const zigMacos = readFileSync(join(root, 'packages/zig/src/macos.zig'), 'utf8')
    const zigCaps = readFileSync(join(root, 'packages/zig/src/capabilities.zig'), 'utf8')
    const zigRegistry = readFileSync(join(root, 'packages/zig/src/capability_registry.zig'), 'utf8')
    const bridgeJs = readFileSync(join(root, 'packages/zig/src/js/craft-bridge.js'), 'utf8')
    const tsClient = readFileSync(join(root, 'packages/typescript/src/client.ts'), 'utf8')
    const bridgeDts = readFileSync(join(root, 'packages/typescript/types/craft.d.ts'), 'utf8')

    expect(zigTap).toContain('APP_SANDBOX_CONTAINER_ID')
    expect(zigTap).toContain('IsSecureEventInputEnabled')
    expect(zigTap).toContain('kCGEventTapOptionListenOnly')
    expect(zigTap).toContain('CGEventTapCreate')
    expect(zigTap).toContain('CGPreflightListenEventAccess')
    expect(zigTap).toContain('AXIsProcessTrusted')
    expect(zigTap).toContain('CFRunLoopRemoveSource')
    expect(zigTap).toContain('CFMachPortInvalidate')
    expect(zigTap).not.toContain('std.log')
    expect(zigTap).not.toContain('std.debug.print')

    expect(zigBridge).toContain('tryEvalJSSilent')
    expect(zigBridge).toContain('capabilities.registerEmitter(.keystroke)')
    expect(zigBridge).not.toContain('std.log')
    expect(zigBridge).not.toContain('std.debug.print')

    expect(zigMacos).toContain('pub fn tryEvalJSSilent(')
    expect(zigMacos).toContain('msg_type, "keystrokeTap"')
    expect(zigMacos).toContain('global_keystroke_tap_bridge')
    expect(zigMacos).toContain('bridge.stopTap()')

    expect(zigCaps).toContain('.keystroke => "craft:keystroke"')
    expect(zigRegistry).toContain('.name = "keystrokeTap"')

    expect(bridgeJs).toContain('window.craft.keystrokeTap = {')
    expect(bridgeJs).toContain("_req('keystrokeTap', 'start')")
    expect(bridgeJs).toContain("_req('keystrokeTap', 'stop')")
    expect(bridgeJs).toContain("_req('keystrokeTap', 'status')")
    expect(bridgeJs).toContain("_evt('craft:keystroke')")

    expect(tsClient).toContain("export { keystrokeTap } from './api/keystroke-tap.js'")
    expect(bridgeDts).toContain('keystrokeTap?: CraftKeystrokeTapBridge;')
  })
})
