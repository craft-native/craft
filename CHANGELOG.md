# Changelog

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.600...v0.0.601)

## 🚀 Features

- **macos**: add craft.menu.popup with native NSMenu positioning ([d00fb79](https://github.com/craft-native/craft/commit/d00fb79)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ts**: type bridge request params and result in popupMenu ([40814fa](https://github.com/craft-native/craft/commit/40814fa)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.599...v0.0.600)

## 🚀 Features

- **mobile**: animate branded splash once on cold launch across iOS and Android ([d6e3f48](https://github.com/craft-native/craft/commit/d6e3f48)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: start scroll gestures inside the target scroll view ([314a09f](https://github.com/craft-native/craft/commit/314a09f)) _(by Chris)_ ([#630](https://github.com/craft-native/craft/issues/630), [stacksjs/tipami#289](https://github.com/stacksjs/tipami/issues/289))

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.598...v0.0.599)

## 🐛 Bug Fixes

- **macos**: separate pointer selection from keyboard focus on rounded pressables ([204a2bc](https://github.com/craft-native/craft/commit/204a2bc)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.597...v0.0.598)

## 🚀 Features

- **macos**: blend individual shadows directly against window materials ([9f8395a](https://github.com/craft-native/craft/commit/9f8395a)) _(by Chris Breuer)_
- **macos**: composite stacked inset and outer box shadows on AppKit surfaces ([af11bf0](https://github.com/craft-native/craft/commit/af11bf0)) _(by Chris Breuer)_
- **ios**: localized permission purpose strings (InfoPlist.strings) ([20999de](https://github.com/craft-native/craft/commit/20999de)) _(by Chris)_

## 🐛 Bug Fixes

- **macos**: preserve AppKit button spacing when positioning traffic lights ([269606d](https://github.com/craft-native/craft/commit/269606d)) _(by Chris Breuer)_
- **ci**: keep regex literals from hiding subprocess deadlines ([9f22b3f](https://github.com/craft-native/craft/commit/9f22b3f)) _(by Chris Breuer)_
- **ios**: recheck the keyboard viewport before confirming scroll targets ([ef8c7c9](https://github.com/craft-native/craft/commit/ef8c7c9)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.596...v0.0.597)

## 🚀 Features

- **macos**: emit modifier keys, pointer move with SVG hit-testing, and segments prop ([df32316](https://github.com/craft-native/craft/commit/df32316)) _(by Chris Breuer)_
- **macos**: persist window appearance and drive segmented controls in tests ([270a5aa](https://github.com/craft-native/craft/commit/270a5aa)) _(by Chris Breuer)_
- **macos**: reveal scroll targets and fit multiline editors to content ([3ba4c8a](https://github.com/craft-native/craft/commit/3ba4c8a)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **macos**: distinguish card drags from clicks on nested controls ([43d9c4a](https://github.com/craft-native/craft/commit/43d9c4a)) _(by Chris Breuer)_
- **macos**: synchronize split panes after restore and resize ([0d261ff](https://github.com/craft-native/craft/commit/0d261ff)) _(by Chris Breuer)_
- **macos**: preserve native control sizing, appearance and picker identities ([32d05b8](https://github.com/craft-native/craft/commit/32d05b8)) _(by Chris Breuer)_
- **ios**: keep scroll targets above the system keyboard and its accessory views ([5ecae60](https://github.com/craft-native/craft/commit/5ecae60)) _(by Chris Breuer)_ ([#672](https://github.com/craft-native/craft/issues/672), [stacksjs/tipami#356](https://github.com/stacksjs/tipami/issues/356))
- **ios**: verify exact labels in live Safari views omitted from app snapshots ([bf7be42](https://github.com/craft-native/craft/commit/bf7be42)) _(by Chris Breuer)_ ([#672](https://github.com/craft-native/craft/issues/672))
- **ios**: check live web controls during keyboard editing when snapshot labels are absent ([f3e557c](https://github.com/craft-native/craft/commit/f3e557c)) _(by Chris Breuer)_
- **release**: require npm OIDC and verify repository metadata before publication ([6b4fd6b](https://github.com/craft-native/craft/commit/6b4fd6b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.594...v0.0.596)

## 🚀 Features

- **tvos**: add @craft-native/tvos UIKit/TVUIKit native Apple TV host package ([0fbab02](https://github.com/craft-native/craft/commit/0fbab02)) _(by Chris Breuer)_
- **macos**: add 2D Grid, GPU animations, WebSocket, and wallboard window/power controls ([c086a62](https://github.com/craft-native/craft/commit/c086a62)) _(by Chris Breuer)_
- **zig**: add 2D weighted CSS Grid C-ABI (craft_native_grid_v2) to native_layout ([86c57e0](https://github.com/craft-native/craft/commit/86c57e0)) _(by Chris Breuer)_
- **macos**: add native horizontal trackpad ScrollView and scroll test driver action ([7c55bdc](https://github.com/craft-native/craft/commit/7c55bdc)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: check exact label geometry before requesting XCTest hit points ([7f193cf](https://github.com/craft-native/craft/commit/7f193cf)) _(by Chris Breuer)_ ([stacksjs/tipami#353](https://github.com/stacksjs/tipami/issues/353))
- **android**: apply native live regions and reset recycled views ([85957f1](https://github.com/craft-native/craft/commit/85957f1)) _(by Chris Breuer)_ ([#669](https://github.com/craft-native/craft/issues/669))
- **ios**: announce changes to visible native live regions for VoiceOver ([c8799b2](https://github.com/craft-native/craft/commit/c8799b2)) _(by Chris Breuer)_ ([#669](https://github.com/craft-native/craft/issues/669))
- **tvos**: ship standalone declarations and embed native builder sources ([6af2e30](https://github.com/craft-native/craft/commit/6af2e30)) _(by Chris Breuer)_
- **ios**: check the accessibility snapshot before querying dismissing browser dialogs ([b3097a7](https://github.com/craft-native/craft/commit/b3097a7)) _(by Chris Breuer)_ ([#649](https://github.com/craft-native/craft/issues/649))
- **macos**: bind native grid layout through C-compatible pointers ([9c67846](https://github.com/craft-native/craft/commit/9c67846)) _(by Chris Breuer)_
- **tvos**: ship resolvable SDK declarations and run host tests on macOS ([6a4449b](https://github.com/craft-native/craft/commit/6a4449b)) _(by Chris Breuer)_
- **native**: allow SplitView as a container in CraftNativeMutation ([145add8](https://github.com/craft-native/craft/commit/145add8)) _(by Chris)_
- **macos**: send STACKS_DESKTOP_LAUNCH_TOKEN on /native/session and add split/session test driver hooks ([12a3743](https://github.com/craft-native/craft/commit/12a3743)) _(by Chris)_
- **macos**: expand SplitView thin-divider hit-target, support dividerColor, and place dynamically mounted panes ([ec2a161](https://github.com/craft-native/craft/commit/ec2a161)) _(by Chris Breuer)_
- **macos**: vertically center single-line TextInput and suppress double bezels on custom-bordered inputs ([dd9562e](https://github.com/craft-native/craft/commit/dd9562e)) _(by Chris)_
- **macos**: match circular cornerCurve on rounded-full layers, gradients, and clipped controls ([2b8030e](https://github.com/craft-native/craft/commit/2b8030e)) _(by Chris)_
- **macos**: allow loopback --api-url for packaged apps backed by an embedded local agent ([ba4d304](https://github.com/craft-native/craft/commit/ba4d304)) _(by Chris Breuer)_
- **macos**: measure text tightly and center labels vertically inside pills and badges ([e785fbd](https://github.com/craft-native/craft/commit/e785fbd)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: verify typed input and wait for the rendered greeting ([12db412](https://github.com/craft-native/craft/commit/12db412)) _(by Chris Breuer)_

## 🧹 Chores

- **sdk**: export craft-native/tvos in TypeScript SDK build ([9292970](https://github.com/craft-native/craft/commit/9292970)) _(by Chris Breuer)_
- release v0.0.595 ([e780276](https://github.com/craft-native/craft/commit/e780276)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.594...v0.0.595)

## 🐛 Bug Fixes

- **macos**: expand SplitView thin-divider hit-target, support dividerColor, and place dynamically mounted panes ([ec2a161](https://github.com/craft-native/craft/commit/ec2a161)) _(by Chris Breuer)_
- **macos**: vertically center single-line TextInput and suppress double bezels on custom-bordered inputs ([dd9562e](https://github.com/craft-native/craft/commit/dd9562e)) _(by Chris)_
- **macos**: match circular cornerCurve on rounded-full layers, gradients, and clipped controls ([2b8030e](https://github.com/craft-native/craft/commit/2b8030e)) _(by Chris)_
- **macos**: allow loopback --api-url for packaged apps backed by an embedded local agent ([ba4d304](https://github.com/craft-native/craft/commit/ba4d304)) _(by Chris Breuer)_
- **macos**: measure text tightly and center labels vertically inside pills and badges ([e785fbd](https://github.com/craft-native/craft/commit/e785fbd)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.593...v0.0.594)

## 🐛 Bug Fixes

- **ios**: measure scroll chrome from one accessibility snapshot ([698155e](https://github.com/craft-native/craft/commit/698155e)) _(by Chris Breuer)_ ([stacksjs/tipami#268](https://github.com/stacksjs/tipami/issues/268))

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.592...v0.0.593)

## 🐛 Bug Fixes

- **android**: cancel ripple presses released outside the control ([15a608e](https://github.com/craft-native/craft/commit/15a608e)) _(by Chris Breuer)_ ([#658](https://github.com/craft-native/craft/issues/658))
- **ios**: apply native tab parameters before appearance ([0528295](https://github.com/craft-native/craft/commit/0528295)) _(by Chris Breuer)_ ([#657](https://github.com/craft-native/craft/issues/657))

## 🧪 Tests

- synchronize iOS fetch timeout trace output ([bfb67d9](https://github.com/craft-native/craft/commit/bfb67d9)) _(by Chris Breuer)_ ([#656](https://github.com/craft-native/craft/issues/656))

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.591...v0.0.592)

## 🐛 Bug Fixes

- **macos**: match 600s cold zig-js build budget in standalone-audio test ([2d96ca9](https://github.com/craft-native/craft/commit/2d96ca9)) _(by Chris Breuer)_
- **ios**: scale held scroll gestures for distant targets ([cd9db06](https://github.com/craft-native/craft/commit/cd9db06)) _(by Chris Breuer)_
- **ios**: change drag columns when scroll targets stall ([5d2d975](https://github.com/craft-native/craft/commit/5d2d975)) _(by Chris Breuer)_

## 🧪 Tests

- separate AppKit fixture build from audio acceptance ([3d5a8f2](https://github.com/craft-native/craft/commit/3d5a8f2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.590...v0.0.591)

## 🚀 Features

- **macos**: add native audio, standalone mode, launch at login, and menubar polish ([c910104](https://github.com/craft-native/craft/commit/c910104)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: measure touch holds at event delivery ([966f545](https://github.com/craft-native/craft/commit/966f545)) _(by Chris Breuer)_
- **macos**: observe an intermediate map camera frame ([9200417](https://github.com/craft-native/craft/commit/9200417)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.589...v0.0.590)

## 🚀 Features

- **tray,power**: add native tray icon animation, full tray menus, and IOKit battery info ([5d4d4cc](https://github.com/craft-native/craft/commit/5d4d4cc)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: validate simulator scroll gesture coordinates ([a9cd7d8](https://github.com/craft-native/craft/commit/a9cd7d8)) _(by Chris)_
- **cli**: honor desktop window and capability settings ([5f7b428](https://github.com/craft-native/craft/commit/5f7b428)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.588...v0.0.589)

## 🚀 Features

- **release**: build slim webview-only runtimes for Linux and Windows ([90b82c8](https://github.com/craft-native/craft/commit/90b82c8)) _(by Chris Breuer)_
- **android**: add native onPan and onPinch gesture view events ([370462c](https://github.com/craft-native/craft/commit/370462c)) _(by Chris Breuer)_
- **ios**: add native UIPanGestureRecognizer and UIPinchGestureRecognizer view events ([7a077da](https://github.com/craft-native/craft/commit/7a077da)) _(by Chris Breuer)_
- **window**: add macOS ignoresMouseEvents support for click-through overlay windows ([38c1fee](https://github.com/craft-native/craft/commit/38c1fee)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ci**: format bridge_test.zig and update iOS gesture interaction assertions ([7c4deba](https://github.com/craft-native/craft/commit/7c4deba)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.587...v0.0.588)

## 🚀 Features

- **android**: add native RFC 6455 WebSocket runtime for native screens ([d061c3e](https://github.com/craft-native/craft/commit/d061c3e)) _(by Chris Breuer)_
- **ios**: add native URLSessionWebSocketTask WebSocket runtime for JSC screens ([f8d67f3](https://github.com/craft-native/craft/commit/f8d67f3)) _(by Chris Breuer)_
- **android**: add flicker-free data:image streaming, press tap coordinates, and native QR scanner ([76da050](https://github.com/craft-native/craft/commit/76da050)) _(by Chris Breuer)_
- **ios**: add flicker-free data:image streaming, press tap coordinates, and native QR scanner ([11090f0](https://github.com/craft-native/craft/commit/11090f0)) _(by Chris Breuer)_
- **bridge,macos**: exempt interactive sheets from 30s timeout, add drag-region double-click zoom, and emit craft:window:reopen ([6310fde](https://github.com/craft-native/craft/commit/6310fde)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ci**: use menubar AppKit host test in Xcode 16.4 compatibility check ([b84ee58](https://github.com/craft-native/craft/commit/b84ee58)) _(by glennmichael123)_ ([#641](https://github.com/craft-native/craft/issues/641))
- **ios**: guard fetch stage diagnostics in pruned web-only builds ([bbc1776](https://github.com/craft-native/craft/commit/bbc1776)) _(by glennmichael123)_ ([#613](https://github.com/craft-native/craft/issues/613))
- **ios**: close up keyed FlatList gaps across structural diffs, hidden rows, and revisits ([742a0f0](https://github.com/craft-native/craft/commit/742a0f0)) _(by glennmichael123)_
- **ios**: retain stage diagnostics for timed-out native Network.fetch ([e1286c0](https://github.com/craft-native/craft/commit/e1286c0)) _(by glennmichael123)_ ([#613](https://github.com/craft-native/craft/issues/613))
- **ios**: refresh switch accessibility before script callbacks ([5ad9add](https://github.com/craft-native/craft/commit/5ad9add)) _(by glennmichael123)_ ([#616](https://github.com/craft-native/craft/issues/616))
- **macos**: wait for WebKit store release before removal ([e0bed63](https://github.com/craft-native/craft/commit/e0bed63)) _(by glennmichael123)_ ([#642](https://github.com/craft-native/craft/issues/642))
- **macos**: simplify line-height type inference ([76e748d](https://github.com/craft-native/craft/commit/76e748d)) _(by glennmichael123)_ ([#641](https://github.com/craft-native/craft/issues/641))
- **ios**: refresh bar insets after targeted visibility updates ([56eee3d](https://github.com/craft-native/craft/commit/56eee3d)) _(by glennmichael123)_ ([#634](https://github.com/craft-native/craft/issues/634))
- **android**: preserve Gradle wrapper failure diagnostics ([49d0aa2](https://github.com/craft-native/craft/commit/49d0aa2)) _(by glennmichael123)_ ([#633](https://github.com/craft-native/craft/issues/633))
- **ios**: scroll controls clear of native tab bars ([11f6c26](https://github.com/craft-native/craft/commit/11f6c26)) _(by glennmichael123)_ ([#630](https://github.com/craft-native/craft/issues/630))
- **android**: keep native tab icons tinted and labels readable ([5b83e5c](https://github.com/craft-native/craft/commit/5b83e5c)) _(by glennmichael123)_ ([#628](https://github.com/craft-native/craft/issues/628), [#629](https://github.com/craft-native/craft/issues/629))
- **ios**: pause skeleton pulses on hidden native screens ([569a0a4](https://github.com/craft-native/craft/commit/569a0a4)) _(by glennmichael123)_ ([#632](https://github.com/craft-native/craft/issues/632))
- **ios**: preserve base capabilities list shape and use app scheme in cold-link unit test ([c3d16d4](https://github.com/craft-native/craft/commit/c3d16d4)) _(by glennmichael123)_
- **zig**: fix Windows tray Win32 ABI types, declare window reopen channel, and align drag-region test ([e58f556](https://github.com/craft-native/craft/commit/e58f556)) _(by glennmichael123)_
- **ios,android**: use canonical CraftErrorCode values for QR scanner and WebSocket errors ([7c1cf29](https://github.com/craft-native/craft/commit/7c1cf29)) _(by Chris Breuer)_
- **macos**: follow window light/dark/system appearance on web-sidebar-material backdrops ([d12fa68](https://github.com/craft-native/craft/commit/d12fa68)) _(by Chris Breuer)_
- **bridge,windows,notifications**: route async replies to sender webview, fix Windows tray class registration, and forward notification route/data ([90b1926](https://github.com/craft-native/craft/commit/90b1926)) _(by Chris Breuer)_
- **ios**: draw the + beside the tab bar at the bar's own stroke, a step smaller ([2968d1b](https://github.com/craft-native/craft/commit/2968d1b)) _(by glennmichael123)_
- **ios**: play native-screen Web Audio as media when the page asks for a playback audio session ([f453e08](https://github.com/craft-native/craft/commit/f453e08)) _(by glennmichael123)_

## 📚 Documentation

- **macos**: restore blank line before heading in README ([b808e70](https://github.com/craft-native/craft/commit/b808e70)) _(by glennmichael123)_ ([#641](https://github.com/craft-native/craft/issues/641))

## 🧪 Tests

- **ios**: await compiled navigation screens before assertions ([f9f981e](https://github.com/craft-native/craft/commit/f9f981e)) _(by glennmichael123)_ ([#636](https://github.com/craft-native/craft/issues/636))
- **ios**: exercise switch transitions under native input load ([f4e32f9](https://github.com/craft-native/craft/commit/f4e32f9)) _(by glennmichael123)_ ([#616](https://github.com/craft-native/craft/issues/616))
- **ios**: exercise footer visibility in native tab stacks ([953160d](https://github.com/craft-native/craft/commit/953160d)) _(by glennmichael123)_ ([#634](https://github.com/craft-native/craft/issues/634))
- **ios**: exercise scrolling behind native tab chrome ([7a28cec](https://github.com/craft-native/craft/commit/7a28cec)) _(by glennmichael123)_ ([#630](https://github.com/craft-native/craft/issues/630))
- **ios**: trace controlled switch transitions without cascading failures ([2089ed4](https://github.com/craft-native/craft/commit/2089ed4)) _(by glennmichael123)_ ([#616](https://github.com/craft-native/craft/issues/616))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.586...v0.0.587)

## 🐛 Bug Fixes

- **android**: avoid @JavascriptInterface literal in log message parsed by conformance test ([5603383](https://github.com/craft-native/craft/commit/5603383)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.585...v0.0.586)

## 🚀 Features

- **macos**: harden Keychain, add Snapshots and __app runtime, strip localePrefixes, and add updater menu ([4c46198](https://github.com/craft-native/craft/commit/4c46198)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: observe Live Activity token rotations, escalate location in two steps, and validate deep link origins ([c509d9a](https://github.com/craft-native/craft/commit/c509d9a)) _(by Chris)_
- **android**: isolate WebMessageListener bridge, harden foreground location service, and hold splash ([b8394ac](https://github.com/craft-native/craft/commit/b8394ac)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.578...v0.0.585)

## 🚀 Features

- **macos**: support Shift-click Peek, Option-click download, and Web.downloadURL ([789e3f5](https://github.com/craft-native/craft/commit/789e3f5)) _(by Chris Breuer)_
- **macos**: add WebView history, mute/media state, PDF export, custom UA, clearFind, and view tooltips ([a4c6312](https://github.com/craft-native/craft/commit/a4c6312)) _(by Chris Breuer)_
- **native**: add Apple Mail-style Liquid Glass floating search bar dock across iOS, macOS, and Android ([3935f13](https://github.com/craft-native/craft/commit/3935f13)) _(by Chris Breuer)_
- **macos**: support atomic secure guest session creation ([600b95e](https://github.com/craft-native/craft/commit/600b95e)) _(by Chris)_
- **macos**: add in-window Navigation stack, Browser/Share capabilities, and cover image fitting ([acb7486](https://github.com/craft-native/craft/commit/acb7486)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: adopt UIKit scenes in the standalone Zig host ([9211229](https://github.com/craft-native/craft/commit/9211229)) _(by Chris)_
- **ios**: stop hidden activity indicator animations ([8d1aa15](https://github.com/craft-native/craft/commit/8d1aa15)) _(by Chris)_
- **macos**: compile native hosts for their deployment target ([6186e05](https://github.com/craft-native/craft/commit/6186e05)) _(by Chris)_
- **ios**: compare XCTest scroll visibility by edge ([7986d4a](https://github.com/craft-native/craft/commit/7986d4a)) _(by Chris)_ ([#645](https://github.com/craft-native/craft/issues/645))
- **macos**: persist a split collapse before closing ([b8eafe5](https://github.com/craft-native/craft/commit/b8eafe5)) _(by Chris)_
- **macos**: expose named pressable controls to accessibility ([3034948](https://github.com/craft-native/craft/commit/3034948)) _(by Chris)_
- **ios**: retain accessibility evidence when taps cannot find controls ([9f1b899](https://github.com/craft-native/craft/commit/9f1b899)) _(by Chris)_
- **macos**: apply authored button title colors ([72ba661](https://github.com/craft-native/craft/commit/72ba661)) _(by Chris)_
- **macos**: handle top-level STX NAVIGATE_* and NAVIGATION_SET_OPTIONS protocol messages ([3b2b561](https://github.com/craft-native/craft/commit/3b2b561)) _(by Chris Breuer)_
- **ios**: spring the + beside the tab bar in and out with the screen transition ([c3964fa](https://github.com/craft-native/craft/commit/c3964fa)) _(by glennmichael123)_
- **android**: preserve route parameters when opening a tab ([2ab45ec](https://github.com/craft-native/craft/commit/2ab45ec)) _(by Chris)_

## 🧪 Tests

- **ios**: let the Zig fixture target an isolated simulator ([25c1029](https://github.com/craft-native/craft/commit/25c1029)) _(by Chris)_
- **ios**: align UIKit spinner fixture with hidden state ([e444736](https://github.com/craft-native/craft/commit/e444736)) _(by Chris)_
- **android**: select the visible grouped tab action ([71b55de](https://github.com/craft-native/craft/commit/71b55de)) _(by Chris)_
- **android**: verify floating chrome stays behind blocking modals ([1d78330](https://github.com/craft-native/craft/commit/1d78330)) _(by Chris)_
- **android**: update the non-tab startup fixture for route props ([2542326](https://github.com/craft-native/craft/commit/2542326)) _(by Chris)_
- **ios**: the contract pins the + staying hidden while it springs away ([9c2c1e2](https://github.com/craft-native/craft/commit/9c2c1e2)) _(by glennmichael123)_

## 🧹 Chores

- release v0.0.584 ([10012f6](https://github.com/craft-native/craft/commit/10012f6)) _(by Chris Breuer)_
- release v0.0.583 ([c398d17](https://github.com/craft-native/craft/commit/c398d17)) _(by Chris Breuer)_
- release v0.0.582 ([e8911ca](https://github.com/craft-native/craft/commit/e8911ca)) _(by Chris Breuer)_
- release v0.0.581 ([6672a04](https://github.com/craft-native/craft/commit/6672a04)) _(by Chris)_
- release v0.0.580 ([152df44](https://github.com/craft-native/craft/commit/152df44)) _(by Chris)_
- release v0.0.579 ([8fcb0f3](https://github.com/craft-native/craft/commit/8fcb0f3)) _(by glennmichael123)_

## Contributors

- _Chris_
- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.583...v0.0.584)

## 🚀 Features

- **macos**: support Shift-click Peek, Option-click download, and Web.downloadURL ([789e3f5](https://github.com/craft-native/craft/commit/789e3f5)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.582...v0.0.583)

## 🚀 Features

- **macos**: add WebView history, mute/media state, PDF export, custom UA, clearFind, and view tooltips ([a4c6312](https://github.com/craft-native/craft/commit/a4c6312)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: stop hidden activity indicator animations ([8d1aa15](https://github.com/craft-native/craft/commit/8d1aa15)) _(by Chris)_

## 🧪 Tests

- **android**: select the visible grouped tab action ([71b55de](https://github.com/craft-native/craft/commit/71b55de)) _(by Chris)_
- **android**: verify floating chrome stays behind blocking modals ([1d78330](https://github.com/craft-native/craft/commit/1d78330)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.581...v0.0.582)

## 🚀 Features

- **native**: add Apple Mail-style Liquid Glass floating search bar dock across iOS, macOS, and Android ([3935f13](https://github.com/craft-native/craft/commit/3935f13)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **macos**: compile native hosts for their deployment target ([6186e05](https://github.com/craft-native/craft/commit/6186e05)) _(by Chris)_
- **ios**: compare XCTest scroll visibility by edge ([7986d4a](https://github.com/craft-native/craft/commit/7986d4a)) _(by Chris)_ ([#645](https://github.com/craft-native/craft/issues/645))
- **macos**: persist a split collapse before closing ([b8eafe5](https://github.com/craft-native/craft/commit/b8eafe5)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.580...v0.0.581)

## 🚀 Features

- **macos**: support atomic secure guest session creation ([600b95e](https://github.com/craft-native/craft/commit/600b95e)) _(by Chris)_

## 🐛 Bug Fixes

- **macos**: expose named pressable controls to accessibility ([3034948](https://github.com/craft-native/craft/commit/3034948)) _(by Chris)_
- **ios**: retain accessibility evidence when taps cannot find controls ([9f1b899](https://github.com/craft-native/craft/commit/9f1b899)) _(by Chris)_
- **macos**: apply authored button title colors ([72ba661](https://github.com/craft-native/craft/commit/72ba661)) _(by Chris)_

## 🧪 Tests

- **android**: update the non-tab startup fixture for route props ([2542326](https://github.com/craft-native/craft/commit/2542326)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.579...v0.0.580)

## 🚀 Features

- **macos**: add in-window Navigation stack, Browser/Share capabilities, and cover image fitting ([acb7486](https://github.com/craft-native/craft/commit/acb7486)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **macos**: handle top-level STX NAVIGATE_* and NAVIGATION_SET_OPTIONS protocol messages ([3b2b561](https://github.com/craft-native/craft/commit/3b2b561)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.578...v0.0.579)

## 🐛 Bug Fixes

- **ios**: spring the + beside the tab bar in and out with the screen transition ([c3964fa](https://github.com/craft-native/craft/commit/c3964fa)) _(by glennmichael123)_
- **android**: preserve route parameters when opening a tab ([2ab45ec](https://github.com/craft-native/craft/commit/2ab45ec)) _(by Chris)_

## 🧪 Tests

- **ios**: the contract pins the + staying hidden while it springs away ([9c2c1e2](https://github.com/craft-native/craft/commit/9c2c1e2)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.577...v0.0.578)

## 🐛 Bug Fixes

- **ios**: build the secure-item read order a part at a time ([a6e8522](https://github.com/craft-native/craft/commit/a6e8522)) _(by glennmichael123)_
- **ios**: read the native gate's token key as the renderer contract pins it ([f932d77](https://github.com/craft-native/craft/commit/f932d77)) _(by glennmichael123)_
- **android**: native maps by default, speech queries and a wider network pool ([090086f](https://github.com/craft-native/craft/commit/090086f)) _(by glennmichael123)_
- **android**: keep secure storage across the update from v0.0.565 ([74c896b](https://github.com/craft-native/craft/commit/74c896b)) _(by glennmichael123)_
- **ios**: keep people signed in across the update from v0.0.565 ([2588817](https://github.com/craft-native/craft/commit/2588817)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: Keychain tests write where secure storage lives now ([69a27eb](https://github.com/craft-native/craft/commit/69a27eb)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.576...v0.0.577)

## 🐛 Bug Fixes

- **e2e,macos,ios**: override reduce-motion in macOS MapChecks, pin iOS unit fixtures to main script thread, enable local DB in NativeRender, and match bundle-scoped Keychain services ([15ba45c](https://github.com/craft-native/craft/commit/15ba45c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.575...v0.0.576)

## 🚀 Features

- **native**: anchored suggestions under a TextInput on macOS, iOS and Android ([f20370e](https://github.com/craft-native/craft/commit/f20370e)) _(by Chris Breuer)_ ([#623](https://github.com/craft-native/craft/issues/623))

## 🐛 Bug Fixes

- **types,tests**: declare MAP_ERROR, sync hostile-numbers map keys, and drain background script queue in iOS navigation setUp ([1919fa9](https://github.com/craft-native/craft/commit/1919fa9)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.574...v0.0.575)

## 🚀 Features

- **maps**: vector styles, request headers and onError ([b8c55c1](https://github.com/craft-native/craft/commit/b8c55c1)) _(by Chris Breuer)_ ([#621](https://github.com/craft-native/craft/issues/621))
- **maps**: animated camera and flyTo on iOS and Android ([a19688c](https://github.com/craft-native/craft/commit/a19688c)) _(by Chris Breuer)_ ([#622](https://github.com/craft-native/craft/issues/622))
- **macos**: draw Map, markers, lines and polygons with MapKit ([023cc47](https://github.com/craft-native/craft/commit/023cc47)) _(by Chris Breuer)_ ([#619](https://github.com/craft-native/craft/issues/619))

## 🐛 Bug Fixes

- **e2e**: use loopback HTTP URL in iOS zig-slice downloadFile test and poll SplitView onResize settle ([c80a4db](https://github.com/craft-native/craft/commit/c80a4db)) _(by Chris Breuer)_

## 🧪 Tests

- **maps**: update fitToBounds(animated) contract assertion for Android ([53c6b67](https://github.com/craft-native/craft/commit/53c6b67)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.573...v0.0.574)

## 🚀 Features

- **macos**: status items, menu-bar-only apps and global shortcuts for native screens ([20b501d](https://github.com/craft-native/craft/commit/20b501d)) _(by Chris Breuer)_ ([#626](https://github.com/craft-native/craft/issues/626), [#627](https://github.com/craft-native/craft/issues/627))
- **macos**: back SplitView with NSSplitView ([b2925bb](https://github.com/craft-native/craft/commit/b2925bb)) _(by Chris Breuer)_ ([#625](https://github.com/craft-native/craft/issues/625))
- **macos**: auto row heights, dropped-selection reports and scroll checks for tables ([108583d](https://github.com/craft-native/craft/commit/108583d)) _(by Chris Breuer)_ ([#624](https://github.com/craft-native/craft/issues/624))
- **macos**: table-backed FlatList and SectionList ([0dfbc0f](https://github.com/craft-native/craft/commit/0dfbc0f)) _(by Chris Breuer)_ ([#624](https://github.com/craft-native/craft/issues/624))
- **macos**: SegmentedControl, Slider and DatePicker in the native-screen host ([9a09179](https://github.com/craft-native/craft/commit/9a09179)) _(by Chris Breuer)_ ([#620](https://github.com/craft-native/craft/issues/620))
- **macos**: draw Svg nodes in the native-screen host ([c5ceba8](https://github.com/craft-native/craft/commit/c5ceba8)) _(by Chris Breuer)_ ([#618](https://github.com/craft-native/craft/issues/618))

## 🐛 Bug Fixes

- **ios**: enable Metal in NativeRender E2E fixture for render surface unit tests ([2d04b10](https://github.com/craft-native/craft/commit/2d04b10)) _(by Chris Breuer)_

## 🧪 Tests

- **macos**: declare explicit timeout budget on menubar afterAll cleanup ([b3e855d](https://github.com/craft-native/craft/commit/b3e855d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.572...v0.0.573)

## 🐛 Bug Fixes

- **ios,zig,ci**: avoid variadic sqlite3_db_config arm64 crash, wire minified JS imports on iOS libs, and build create-craft before verify:packages ([9a8eac9](https://github.com/craft-native/craft/commit/9a8eac9)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.571...v0.0.572)

## 🐛 Bug Fixes

- **ios**: enable Live Activities in native navigation E2E fixture for unit tests ([46c3e20](https://github.com/craft-native/craft/commit/46c3e20)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.570...v0.0.571)

## 🐛 Bug Fixes

- **ios**: guard CoreLocation types and delegate conformance with CRAFT_PERMISSION_LOCATION ([e830eed](https://github.com/craft-native/craft/commit/e830eed)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.569...v0.0.570)

## 🐛 Bug Fixes

- **ci**: link libc for Linux zig tests and verify Android map assertions with enableMaps ([96fa860](https://github.com/craft-native/craft/commit/96fa860)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.568...v0.0.569)

## 🤖 Continuous Integration

- **ts-maps**: build craft-native SDK before running ts-maps tests ([a0e0f36](https://github.com/craft-native/craft/commit/a0e0f36)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.567...v0.0.568)

## 🐛 Bug Fixes

- **release**: separate batched Windows init scripts with semicolon, declare craft-native types for ts-maps build, and enable geolocation in navigation E2E fixture ([ee217c7](https://github.com/craft-native/craft/commit/ee217c7)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.566...v0.0.567)

## 🐛 Bug Fixes

- **release**: fix pruned Android Kotlin stubs, ts-maps paths, Windows extern struct, and cross-spawn CVE ([ac184c3](https://github.com/craft-native/craft/commit/ac184c3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.565...v0.0.566)

## 🚀 Features

- **android**: replace security-crypto with Keystore AES-GCM and fix pruned SDK compilation ([cce8f01](https://github.com/craft-native/craft/commit/cce8f01)) _(by Chris Breuer)_
- **zig**: add build-time JS minifier and comptime desktop/iOS bridge pruning ([803479c](https://github.com/craft-native/craft/commit/803479c)) _(by Chris Breuer)_
- **macos**: harden WebView inspection/navigation and gate optional frameworks ([df1c7a5](https://github.com/craft-native/craft/commit/df1c7a5)) _(by Chris Breuer)_
- **android**: harden WebView bridges, add CoW mutations, isolate pooling, and prune SDKs ([cd28808](https://github.com/craft-native/craft/commit/cd28808)) _(by Chris Breuer)_
- **ios**: harden WebView security, throttle scroll, and prune unused frameworks ([b742dc6](https://github.com/craft-native/craft/commit/b742dc6)) _(by Chris Breuer)_
- **sdk**: optimize tree-shaking, CLI dev/build, and capability forwarding ([4ad3ee0](https://github.com/craft-native/craft/commit/4ad3ee0)) _(by Chris Breuer)_
- **zig**: add fail-closed desktop capability gating and fs root scoping ([3896405](https://github.com/craft-native/craft/commit/3896405)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: draw a floating action that is off in the label colour ([bc97a9c](https://github.com/craft-native/craft/commit/bc97a9c)) _(by glennmichael123)_
- **templates**: harden Fastfiles, project template CSP/DOM handling, and db capabilities ([a1a4197](https://github.com/craft-native/craft/commit/a1a4197)) _(by Chris Breuer)_
- **cli**: harden desktop packaging, CLI watch/cache behavior, and create-craft distribution ([6c9fbe1](https://github.com/craft-native/craft/commit/6c9fbe1)) _(by Chris Breuer)_
- **sdk**: fix offline queue, navigation serialization, virtual list grid, http retries, and dev servers ([a25b730](https://github.com/craft-native/craft/commit/a25b730)) _(by Chris Breuer)_
- **sdk**: fix wire protocols across fs/shell/db/window/tray/sidebar and decouple notifications subpath ([3c5acf8](https://github.com/craft-native/craft/commit/3c5acf8)) _(by Chris Breuer)_
- **sdk**: harden plugins, security primitives, sidebar templates, and auto-updater ([7517b14](https://github.com/craft-native/craft/commit/7517b14)) _(by Chris Breuer)_
- **macos**: gate packaged CLI/profile overrides, bound WebView crash reloads, and enable ThinLTO ([3de410e](https://github.com/craft-native/craft/commit/3de410e)) _(by Chris Breuer)_
- **ios**: harden SQLite limits, Keychain scoping, Share confinement, and streaming fetch redirects ([287ff8a](https://github.com/craft-native/craft/commit/287ff8a)) _(by Chris Breuer)_
- **android**: harden secure preferences, bridge origin checks, SQLite, networking, and bitmaps ([a265dbe](https://github.com/craft-native/craft/commit/a265dbe)) _(by Chris Breuer)_
- **zig**: harden mobile Zig bridges with URL/path confinement, SQL validation, and JNI/ObjC leak fixes ([9aecea2](https://github.com/craft-native/craft/commit/9aecea2)) _(by Chris Breuer)_
- **zig**: fix Objective-C MRC leaks, NSRect reads, dialog UAF, and location ABI across desktop bridges ([7100651](https://github.com/craft-native/craft/commit/7100651)) _(by Chris Breuer)_
- **zig**: harden desktop bridges for fs containment, keychain boundaries, concurrency, and SIGPIPE ([dd5db7f](https://github.com/craft-native/craft/commit/dd5db7f)) _(by Chris Breuer)_
- **zig**: fix desktop WebView navigation origin guards, Linux policy check, and Windows path canonicalization ([226ad93](https://github.com/craft-native/craft/commit/226ad93)) _(by Chris Breuer)_
- **ios**: place a render's content before ending its refresh ([5f65238](https://github.com/craft-native/craft/commit/5f65238)) _(by Chris Breuer)_
- **adapters**: fix binary filesystem, database paths, SSR safety, and store cleanup in React, Vue, and Svelte ([a8e888b](https://github.com/craft-native/craft/commit/a8e888b)) _(by Chris Breuer)_
- **sdk**: harden security storage, CORS, updater, HTTP, crypto, fs, db, browser, and packaging ([533a8fb](https://github.com/craft-native/craft/commit/533a8fb)) _(by Chris Breuer)_
- **sdk**: align clipboard/dialog/app bridge wire envelopes and extract lightweight invoke ([9963d8a](https://github.com/craft-native/craft/commit/9963d8a)) _(by Chris Breuer)_
- **cli**: harden craft build CSP hashes, dev/preview servers, init validation, and create-craft templates ([ad70883](https://github.com/craft-native/craft/commit/ad70883)) _(by Chris Breuer)_
- **macos**: gate test driver behind build flag and harden WebView, networking, keychain, and release builds ([f5c3b7e](https://github.com/craft-native/craft/commit/f5c3b7e)) _(by Chris Breuer)_
- **android**: harden manifest network/backup rules, ProGuard, config cache, and sensor throttling ([9d867ab](https://github.com/craft-native/craft/commit/9d867ab)) _(by Chris Breuer)_
- **ios**: harden Keychain scoping, shared items gate, SQLite limits, and release flags ([74a683e](https://github.com/craft-native/craft/commit/74a683e)) _(by Chris Breuer)_
- **zig**: harden mobile Keychain scoping, biometric expiry, SQLite limits, and JNI dispatch ([3fe3990](https://github.com/craft-native/craft/commit/3fe3990)) _(by Chris Breuer)_
- **zig**: fix IPC queue/shm safety and Objective-C retain leaks in desktop bridges ([0258bfb](https://github.com/craft-native/craft/commit/0258bfb)) _(by Chris Breuer)_
- **zig**: harden shell, keychain, AppleScript, local server, and screen capture bridges ([4b69684](https://github.com/craft-native/craft/commit/4b69684)) _(by Chris Breuer)_
- **zig**: enforce --fs-root confinement across desktop file bridges ([db8ba87](https://github.com/craft-native/craft/commit/db8ba87)) _(by Chris Breuer)_
- **zig**: harden desktop host origins, bridge dispatch, and Windows path checks ([3f8ccb8](https://github.com/craft-native/craft/commit/3f8ccb8)) _(by Chris Breuer)_
- **templates**: eliminate DOM XSS, add strict CSP, and adopt craft-native/client ([1b2c136](https://github.com/craft-native/craft/commit/1b2c136)) _(by Chris Breuer)_
- **sdk**: harden security primitives, updater, signing, and packaging ([a7a0dda](https://github.com/craft-native/craft/commit/a7a0dda)) _(by Chris Breuer)_
- **sdk**: harden db, process, sidebar, browser storage, and make managers lazy ([af2cf2a](https://github.com/craft-native/craft/commit/af2cf2a)) _(by Chris Breuer)_
- **sdk**: harden bridge messaging, request correlation, and remove node:events polyfill ([8534f2a](https://github.com/craft-native/craft/commit/8534f2a)) _(by Chris Breuer)_
- **zig**: harden database, crypto, keychain, and plugin security APIs ([2de7a3c](https://github.com/craft-native/craft/commit/2de7a3c)) _(by Chris Breuer)_
- **zig**: fix memory leaks, UAFs, and pipe deadlocks in desktop bridges ([8b7849d](https://github.com/craft-native/craft/commit/8b7849d)) _(by Chris Breuer)_
- **zig**: eliminate JS eval injection and leaks across native bridges ([887b2ea](https://github.com/craft-native/craft/commit/887b2ea)) _(by Chris Breuer)_
- **zig**: harden fs, shell, serial, and local server desktop bridges ([fa3464f](https://github.com/craft-native/craft/commit/fa3464f)) _(by Chris Breuer)_
- **zig**: harden desktop webview origin isolation, permissions, and startup ([5a2f168](https://github.com/craft-native/craft/commit/5a2f168)) _(by Chris Breuer)_

## ⚡ Performance Improvements

- **native**: versioned FlatList diffing, zero-alloc scroll/mutation checks, iOS font/color/UILabel caches, and async Android asset decoding ([a4f4a75](https://github.com/craft-native/craft/commit/a4f4a75)) _(by Chris Breuer)_
- **adapters**: migrate React, Vue, and Svelte adapters to granular craft-native subpaths and fix lifecycle bugs ([00e0487](https://github.com/craft-native/craft/commit/00e0487)) _(by Chris Breuer)_
- **ts-maps**: externalize craft-native and ts-maps dependencies and harden tile backend and WebGL probing ([6dd615e](https://github.com/craft-native/craft/commit/6dd615e)) _(by Chris Breuer)_
- **ios**: cache date formatters, bound bar image cache, and prune unused optional Swift files ([b72579a](https://github.com/craft-native/craft/commit/b72579a)) _(by Chris Breuer)_
- **android**: enable R8 full mode, gate unused dependencies, and prune unused Kotlin sources ([dc7e0a8](https://github.com/craft-native/craft/commit/dc7e0a8)) _(by Chris Breuer)_
- **zig**: prune optional bridges cleanly in -Dbridges=core and minify all embedded JS ([77813d7](https://github.com/craft-native/craft/commit/77813d7)) _(by Chris Breuer)_
- **sdk**: minify dist builds, add granular subpath exports, and improve tree-shaking ([f8eb210](https://github.com/craft-native/craft/commit/f8eb210)) _(by Chris Breuer)_
- **ios**: fix pruned Swift compilation, optimize CoW mutations, and add swiftc checks ([1ac5613](https://github.com/craft-native/craft/commit/1ac5613)) _(by Chris Breuer)_
- **adapters**: eliminate polling loops, fix StrictMode/reactivity, and enable tree-shaking ([f905145](https://github.com/craft-native/craft/commit/f905145)) _(by Chris Breuer)_
- **zig**: shrink desktop release binary and harden macOS release entitlements ([4459ddf](https://github.com/craft-native/craft/commit/4459ddf)) _(by Chris Breuer)_
- **zig**: optimize iOS and Android bridge dispatch, event delivery, and validation ([02a18ee](https://github.com/craft-native/craft/commit/02a18ee)) _(by Chris Breuer)_

## 🧪 Tests

- **sdk**: add security, minimalism, and storage regression coverage ([c96ba94](https://github.com/craft-native/craft/commit/c96ba94)) _(by Chris Breuer)_

## 🧹 Chores

- **benchmarks**: add full-load startup mode and JS/TS bundle size benchmarks ([7e4527d](https://github.com/craft-native/craft/commit/7e4527d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.564...v0.0.565)

## 🐛 Bug Fixes

- harden native iOS/Android modals, FlatList grids/diffs, row swipe reveal, and BLE scan ([d4ab778](https://github.com/craft-native/craft/commit/d4ab778)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.563...v0.0.564)

## 🐛 Bug Fixes

- **ios**: restore Pressable highlight-only default, let disabled CraftNativeSolidSwitch finish spring travel, and match queued runs in release-acceptance ([938a523](https://github.com/craft-native/craft/commit/938a523)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.562...v0.0.563)

## 🐛 Bug Fixes

- **android**: clamp lineHeight before TextView.setLineHeight to avoid API 34/35 TypedValue overflow ([9cb9dac](https://github.com/craft-native/craft/commit/9cb9dac)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.561...v0.0.562)

## 🐛 Bug Fixes

- **native**: preserve Android refresh across detach, fix swipeReveal velocity/NPE, FlatList key priority and gap, Android sp lineHeight, iOS KeyboardAvoidingView height ([7b6ba25](https://github.com/craft-native/craft/commit/7b6ba25)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.560...v0.0.561)

## 🐛 Bug Fixes

- **android**: preserve Material ripple highlight on Pressable without explicit activeOpacity ([59541e2](https://github.com/craft-native/craft/commit/59541e2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.559...v0.0.560)

## 🚀 Features

- **native**: add pulse skeleton animations and smooth Reduce Motion splash dismissal ([ddad44c](https://github.com/craft-native/craft/commit/ddad44c)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **native**: fix iOS/Android layout, sheet detents, FlatList keyboard/scroll, swipe-reveal, shadows, Picker/Video, and restore Pressable/Switch E2E contracts ([29525a4](https://github.com/craft-native/craft/commit/29525a4)) _(by Chris Breuer)_
- **ios**: keep the tab bar's width beside the accessory button ([5d417ec](https://github.com/craft-native/craft/commit/5d417ec)) _(by glennmichael123)_
- **ios**: build again after the pulse and splash changes ([d4b797e](https://github.com/craft-native/craft/commit/d4b797e)) _(by glennmichael123)_

## 🧪 Tests

- **android**: draw the pulse prop with hostile numbers ([c0e1bd4](https://github.com/craft-native/craft/commit/c0e1bd4)) _(by glennmichael123)_
- **ios**: follow the Pressable and switch rules from fa8868f09 ([26e0860](https://github.com/craft-native/craft/commit/26e0860)) _(by glennmichael123)_
- **android**: follow the Pressable press rules from fa8868f09 ([d77e0cf](https://github.com/craft-native/craft/commit/d77e0cf)) _(by glennmichael123)_
- **android**: let the keyboard settle before Back in the nested-modals test ([0992f9a](https://github.com/craft-native/craft/commit/0992f9a)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.558...v0.0.559)

## 🚀 Features

- **android**: expose local notifications to the WebView ([7c8da02](https://github.com/craft-native/craft/commit/7c8da02)) _(by Chris)_
- **ios**: support silent local notification delivery ([0896c13](https://github.com/craft-native/craft/commit/0896c13)) _(by Chris)_
- **bindings**: add useNativeStore, useSpeechRecognition, and nativeStore across React, Vue, and Svelte ([4d9454a](https://github.com/craft-native/craft/commit/4d9454a)) _(by Chris Breuer)_
- **sdk**: export native hardware, continuity, menubar, and store APIs across entrypoints ([33d43fc](https://github.com/craft-native/craft/commit/33d43fc)) _(by Chris Breuer)_
- **sdk**: add createNativeStore with debounced persistence, migrations, and cross-window sync ([5a9bd30](https://github.com/craft-native/craft/commit/5a9bd30)) _(by Chris Breuer)_
- **sdk**: add vision, speechRecognition, coreml, midi, serial, handoff, and menubar APIs ([29120f5](https://github.com/craft-native/craft/commit/29120f5)) _(by Chris Breuer)_
- **bindings**: add useVirtualList, useNavigation, and useOfflineQueue hooks ([4e1420d](https://github.com/craft-native/craft/commit/4e1420d)) _(by Chris Breuer)_
- **sdk**: export virtualList, offlineQueue, navigation, and runtime perf APIs ([f1a94c7](https://github.com/craft-native/craft/commit/f1a94c7)) _(by Chris Breuer)_
- **sdk**: add cross-platform navigation stack and hardware back-button API ([63e2505](https://github.com/craft-native/craft/commit/63e2505)) _(by Chris Breuer)_
- **sdk**: add 120fps virtual list/grid engine and offline-first sync queue ([2ecb0c5](https://github.com/craft-native/craft/commit/2ecb0c5)) _(by Chris Breuer)_
- **bindings**: add adaptive viewport, keyboard, network, biometrics, and audio hooks ([dec9392](https://github.com/craft-native/craft/commit/dec9392)) _(by Chris Breuer)_
- **sdk**: export viewport, timers, audio, perf, and platform APIs from entrypoints ([9154303](https://github.com/craft-native/craft/commit/9154303)) _(by Chris Breuer)_
- **sdk**: add focus, bluetooth, bonjour, updater, iap, log, tags, and fileAssociations APIs ([b195bea](https://github.com/craft-native/craft/commit/b195bea)) _(by Chris Breuer)_
- **sdk**: add adaptive viewport, background timers, frame scheduler, and audio APIs ([19651b5](https://github.com/craft-native/craft/commit/19651b5)) _(by Chris Breuer)_
- **sdk**: unify biometrics, network, location, and permissions across mobile and desktop ([ed2baf8](https://github.com/craft-native/craft/commit/ed2baf8)) _(by Chris Breuer)_
- **sdk**: add HTTP AbortSignal/retries/interceptors and SQLite batch/migrations ([5294637](https://github.com/craft-native/craft/commit/5294637)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **android**: preserve silent notifications and validate local taps ([391b6ef](https://github.com/craft-native/craft/commit/391b6ef)) _(by Chris)_
- **ios**: replay notification taps across route remounts ([ec3bed9](https://github.com/craft-native/craft/commit/ec3bed9)) _(by Chris)_
- **android**: queue activity events during native screen startup ([0633a2f](https://github.com/craft-native/craft/commit/0633a2f)) _(by Chris)_ ([#615](https://github.com/craft-native/craft/issues/615))
- **ios**: match editable fields by exact accessibility labels ([1aacb89](https://github.com/craft-native/craft/commit/1aacb89)) _(by Chris)_
- **android**: keep WebView status insets with the navigation overlay ([d59ce93](https://github.com/craft-native/craft/commit/d59ce93)) _(by Chris)_
- **ios**: tap and confirm Photos selections through the system screen ([ccbb36b](https://github.com/craft-native/craft/commit/ccbb36b)) _(by Chris)_
- **android**: preserve WebView system navigation contrast ([a3f810f](https://github.com/craft-native/craft/commit/a3f810f)) _(by Chris)_
- **android**: open trusted WebView uploads in the system picker ([398d0f2](https://github.com/craft-native/craft/commit/398d0f2)) _(by Chris)_
- **native**: polish iOS and Android touch feedback, scroll focus, image caching, and accessibility ([fa8868f](https://github.com/craft-native/craft/commit/fa8868f)) _(by Chris Breuer)_
- **bridge**: contain automatic crash report failures ([2e85fef](https://github.com/craft-native/craft/commit/2e85fef)) _(by Chris)_
- **android**: contrast WebView status icons with app appearance ([73c7777](https://github.com/craft-native/craft/commit/73c7777)) _(by Chris)_
- **sdk**: fix sidebar style leak, drop node import, and add window/app methods ([0855530](https://github.com/craft-native/craft/commit/0855530)) _(by Chris Breuer)_
- **perf**: stop idle rAF spin, lazy-poll memory monitor, and use ring buffer for FPS ([82ba876](https://github.com/craft-native/craft/commit/82ba876)) _(by Chris Breuer)_
- **perf**: eliminate native component listener leaks and add bridge AbortSignal ([d0a83b1](https://github.com/craft-native/craft/commit/d0a83b1)) _(by Chris Breuer)_

## 🧪 Tests

- **native**: align renderer contract assertions and AbortSignal timeout budget ([337ae9e](https://github.com/craft-native/craft/commit/337ae9e)) _(by Chris Breuer)_
- repair bridge deadline and workflow region checks ([7b7b0c2](https://github.com/craft-native/craft/commit/7b7b0c2)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.557...v0.0.558)

## 🚀 Features

- **svelte**: improve craft readiness, align fs api, and add native stores ([d8a435d](https://github.com/craft-native/craft/commit/d8a435d)) _(by Chris Breuer)_
- **vue**: improve craft readiness, align fs composable, and add native composables ([71003b5](https://github.com/craft-native/craft/commit/71003b5)) _(by Chris Breuer)_
- **react**: fix shadowed index.tsx, align fs hook, and add native hooks ([d061e5b](https://github.com/craft-native/craft/commit/d061e5b)) _(by Chris Breuer)_
- **types**: align CraftBridgeAPI and craft.d.ts with complete native bridge surface ([40cc7fd](https://github.com/craft-native/craft/commit/40cc7fd)) _(by Chris Breuer)_
- **sdk**: add browser-safe craft-native/client entrypoint and complete API exports ([d734f05](https://github.com/craft-native/craft/commit/d734f05)) _(by Chris Breuer)_
- **sdk**: add shell, dragDrop, deepLink, localServer, system, printing, and pdf APIs ([41ed3d5](https://github.com/craft-native/craft/commit/41ed3d5)) _(by Chris Breuer)_
- **sdk**: add prefs, settings, keychain, screen, and power native APIs ([95b178d](https://github.com/craft-native/craft/commit/95b178d)) _(by Chris Breuer)_
- **sdk**: add runtime, menu, shortcuts, and theme native APIs ([ce832a9](https://github.com/craft-native/craft/commit/ce832a9)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **sdk**: keep deepLinks scoped to mobile and client entrypoints ([98718f4](https://github.com/craft-native/craft/commit/98718f4)) _(by Chris Breuer)_
- **sdk**: align fs, dialog, clipboard, and app APIs with native desktop bridge ([c2a88a1](https://github.com/craft-native/craft/commit/c2a88a1)) _(by Chris Breuer)_
- **bridge**: remove misplaced destroy methods and fix crashReporter detach ([c24b495](https://github.com/craft-native/craft/commit/c24b495)) _(by Chris Breuer)_
- **sdk**: add explicit types and HTML escaping to payments and printer APIs ([43c9e97](https://github.com/craft-native/craft/commit/43c9e97)) _(by Chris Breuer)_

## 📚 Documentation

- **sdk**: document craft-native/client entrypoint and native JS/TS APIs ([bfcbbe3](https://github.com/craft-native/craft/commit/bfcbbe3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.555...v0.0.557)

## 🚀 Features

- **mobile**: add content-sized fit sheet detents, continuous iOS corners, solid switch haptics, and instant touch highlight ([215ece2](https://github.com/craft-native/craft/commit/215ece2)) _(by Chris Breuer)_
- **api**: add native Apple/Google Pay sheet and ESC/POS kitchen ticket printer APIs ([8a7ea44](https://github.com/craft-native/craft/commit/8a7ea44)) _(by Chris Breuer)_
- **macos**: expose an opt-in relay to external HTTPS windows ([6bb40d7](https://github.com/craft-native/craft/commit/6bb40d7)) _(by Chris)_
- **macos**: relay a secure cookie to a private local socket ([67cf9e3](https://github.com/craft-native/craft/commit/67cf9e3)) _(by Chris)_
- **macos**: pick elements inside embedded web previews ([9850b61](https://github.com/craft-native/craft/commit/9850b61)) _(by Chris)_
- **macos**: capture a region of the app webview ([5357ad6](https://github.com/craft-native/craft/commit/5357ad6)) _(by Chris)_
- **android**: streaming fetch for native screens ([1c00398](https://github.com/craft-native/craft/commit/1c00398)) _(by glennmichael123)_ ([#614](https://github.com/craft-native/craft/issues/614))
- **android**: an atomic secureStorage.setIfAbsent for native screens ([789867a](https://github.com/craft-native/craft/commit/789867a)) _(by glennmichael123)_ ([#612](https://github.com/craft-native/craft/issues/612))
- **ios**: an atomic secureStorage.setIfAbsent for native screens ([3e2f547](https://github.com/craft-native/craft/commit/3e2f547)) _(by glennmichael123)_ ([#612](https://github.com/craft-native/craft/issues/612))
- **window**: add a native return action for external webviews ([b1eca98](https://github.com/craft-native/craft/commit/b1eca98)) _(by Chris)_
- **window**: launch isolated external webviews from the CLI ([49f7563](https://github.com/craft-native/craft/commit/49f7563)) _(by Chris)_
- **mobile**: clear the tab bar on pushed screens, and let a hero run under the bar ([d7bf926](https://github.com/craft-native/craft/commit/d7bf926)) _(by glennmichael123)_ ([#46](https://github.com/craft-native/craft/issues/46), [#45](https://github.com/craft-native/craft/issues/45))
- **android**: the interactive row swipe, matching iOS ([f1262a2](https://github.com/craft-native/craft/commit/f1262a2)) _(by glennmichael123)_
- **ios**: an interactive row swipe that follows the finger and springs open ([1b18652](https://github.com/craft-native/craft/commit/1b18652)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **macos**: clear callback targets when destroying the primary window ([909d732](https://github.com/craft-native/craft/commit/909d732)) _(by Chris)_ ([#609](https://github.com/craft-native/craft/issues/609), [stacksjs/postline#287](https://github.com/stacksjs/postline/issues/287))
- **release**: correct native contract checks ([e5ba852](https://github.com/craft-native/craft/commit/e5ba852)) _(by Chris)_ ([#609](https://github.com/craft-native/craft/issues/609), [stacksjs/postline#287](https://github.com/stacksjs/postline/issues/287))
- **release**: target Ventura for Apple Silicon webviews ([2a38197](https://github.com/craft-native/craft/commit/2a38197)) _(by Chris)_ ([#609](https://github.com/craft-native/craft/issues/609), [stacksjs/postline#287](https://github.com/stacksjs/postline/issues/287))
- **android**: honour readRecording's since cursor ([2fff6f4](https://github.com/craft-native/craft/commit/2fff6f4)) _(by glennmichael123)_ ([#610](https://github.com/craft-native/craft/issues/610))
- **android**: say active again when a permission prompt closes ([a5ae3f6](https://github.com/craft-native/craft/commit/a5ae3f6)) _(by glennmichael123)_ ([#611](https://github.com/craft-native/craft/issues/611))

## 📚 Documentation

- **release**: refresh the Craft 0.0.556 notes ([1980f28](https://github.com/craft-native/craft/commit/1980f28)) _(by Chris)_

## 🧪 Tests

- **macos**: verify cross-origin preview element selection ([cc8caca](https://github.com/craft-native/craft/commit/cc8caca)) _(by Chris)_
- **macos**: verify webview cropping and child frame isolation ([fc9ed01](https://github.com/craft-native/craft/commit/fc9ed01)) _(by Chris)_
- **ios**: keep the main render page its old height ([dab79d8](https://github.com/craft-native/craft/commit/dab79d8)) _(by glennmichael123)_
- **android**: measure the under-bar layout from the root, not the window ([a04763f](https://github.com/craft-native/craft/commit/a04763f)) _(by glennmichael123)_
- **window**: allow cold WebKit launches in isolation checks ([f752c00](https://github.com/craft-native/craft/commit/f752c00)) _(by Chris)_

## 🧹 Chores

- release v0.0.556 ([76903d1](https://github.com/craft-native/craft/commit/76903d1)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.555...v0.0.556)

## 🚀 Features

- **macos**: pick elements inside embedded web previews ([9850b61](https://github.com/craft-native/craft/commit/9850b61)) _(by Chris)_
- **macos**: capture a region of the app webview ([5357ad6](https://github.com/craft-native/craft/commit/5357ad6)) _(by Chris)_
- **android**: streaming fetch for native screens ([1c00398](https://github.com/craft-native/craft/commit/1c00398)) _(by glennmichael123)_ ([#614](https://github.com/craft-native/craft/issues/614))
- **android**: an atomic secureStorage.setIfAbsent for native screens ([789867a](https://github.com/craft-native/craft/commit/789867a)) _(by glennmichael123)_ ([#612](https://github.com/craft-native/craft/issues/612))
- **ios**: an atomic secureStorage.setIfAbsent for native screens ([3e2f547](https://github.com/craft-native/craft/commit/3e2f547)) _(by glennmichael123)_ ([#612](https://github.com/craft-native/craft/issues/612))
- **window**: add a native return action for external webviews ([b1eca98](https://github.com/craft-native/craft/commit/b1eca98)) _(by Chris)_
- **window**: launch isolated external webviews from the CLI ([49f7563](https://github.com/craft-native/craft/commit/49f7563)) _(by Chris)_
- **mobile**: clear the tab bar on pushed screens, and let a hero run under the bar ([d7bf926](https://github.com/craft-native/craft/commit/d7bf926)) _(by glennmichael123)_ ([#46](https://github.com/craft-native/craft/issues/46), [#45](https://github.com/craft-native/craft/issues/45))
- **android**: the interactive row swipe, matching iOS ([f1262a2](https://github.com/craft-native/craft/commit/f1262a2)) _(by glennmichael123)_
- **ios**: an interactive row swipe that follows the finger and springs open ([1b18652](https://github.com/craft-native/craft/commit/1b18652)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **macos**: clear callback targets when destroying the primary window ([909d732](https://github.com/craft-native/craft/commit/909d732)) _(by Chris)_ ([#609](https://github.com/craft-native/craft/issues/609), [stacksjs/postline#287](https://github.com/stacksjs/postline/issues/287))
- **release**: correct native contract checks ([e5ba852](https://github.com/craft-native/craft/commit/e5ba852)) _(by Chris)_ ([#609](https://github.com/craft-native/craft/issues/609), [stacksjs/postline#287](https://github.com/stacksjs/postline/issues/287))
- **release**: target Ventura for Apple Silicon webviews ([2a38197](https://github.com/craft-native/craft/commit/2a38197)) _(by Chris)_ ([#609](https://github.com/craft-native/craft/issues/609), [stacksjs/postline#287](https://github.com/stacksjs/postline/issues/287))
- **android**: honour readRecording's since cursor ([2fff6f4](https://github.com/craft-native/craft/commit/2fff6f4)) _(by glennmichael123)_ ([#610](https://github.com/craft-native/craft/issues/610))
- **android**: say active again when a permission prompt closes ([a5ae3f6](https://github.com/craft-native/craft/commit/a5ae3f6)) _(by glennmichael123)_ ([#611](https://github.com/craft-native/craft/issues/611))

## 🧪 Tests

- **macos**: verify cross-origin preview element selection ([cc8caca](https://github.com/craft-native/craft/commit/cc8caca)) _(by Chris)_
- **macos**: verify webview cropping and child frame isolation ([fc9ed01](https://github.com/craft-native/craft/commit/fc9ed01)) _(by Chris)_
- **ios**: keep the main render page its old height ([dab79d8](https://github.com/craft-native/craft/commit/dab79d8)) _(by glennmichael123)_
- **android**: measure the under-bar layout from the root, not the window ([a04763f](https://github.com/craft-native/craft/commit/a04763f)) _(by glennmichael123)_
- **window**: allow cold WebKit launches in isolation checks ([f752c00](https://github.com/craft-native/craft/commit/f752c00)) _(by Chris)_

## 🧹 Chores

- release v0.0.556 ([76903d1](https://github.com/craft-native/craft/commit/76903d1)) _(by Chris)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.554...v0.0.555)

## 🚀 Features

- **ios**: a lingering end, a rating prompt and a detail accent for staged Live Activities ([28847a0](https://github.com/craft-native/craft/commit/28847a0)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- retry remote pages from bundled mobile fallbacks ([299d1df](https://github.com/craft-native/craft/commit/299d1df)) _(by Chris)_ ([#607](https://github.com/craft-native/craft/issues/607))

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.553...v0.0.554)

## 🚀 Features

- **ios**: staged progress, action links and push tokens for Live Activities ([121e451](https://github.com/craft-native/craft/commit/121e451)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.552...v0.0.553)

## 🐛 Bug Fixes

- **macos**: keep native sheets attached across appearance changes (#606) ([f6ad228](https://github.com/craft-native/craft/commit/f6ad228)) _(by Chris)_ ([#606](https://github.com/craft-native/craft/issues/606))

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.551...v0.0.552)

## 🐛 Bug Fixes

- **ios**: retire generated entry points after app renames ([29bc780](https://github.com/craft-native/craft/commit/29bc780)) _(by Chris Breuer)_ ([#605](https://github.com/craft-native/craft/issues/605))

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.550...v0.0.551)

## 🐛 Bug Fixes

- **ios**: expose durable storage to trusted web views ([f4f5111](https://github.com/craft-native/craft/commit/f4f5111)) _(by Chris Breuer)_ ([#602](https://github.com/craft-native/craft/issues/602))
- honor silent desktop notifications ([855afff](https://github.com/craft-native/craft/commit/855afff)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: verify replies from shared Swift bridge handlers ([22f4d5f](https://github.com/craft-native/craft/commit/22f4d5f)) _(by Chris Breuer)_ ([#602](https://github.com/craft-native/craft/issues/602))

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.549...v0.0.550)

## 🧪 Tests

- budget time for the release marker scan ([dc241d4](https://github.com/craft-native/craft/commit/dc241d4)) _(by Chris Breuer)_
- **macos**: wait for native scroll event delivery ([e574975](https://github.com/craft-native/craft/commit/e574975)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.548...v0.0.549)

## 🚀 Features

- **macos**: report and restore native scroll positions ([ceb94a8](https://github.com/craft-native/craft/commit/ceb94a8)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: allow isolated loopback previews from trusted local apps ([cdfe520](https://github.com/craft-native/craft/commit/cdfe520)) _(by Chris Breuer)_
- **ios**: report denied clipboard reads separately from empty text ([25c5515](https://github.com/craft-native/craft/commit/25c5515)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.547...v0.0.548)

## 🚀 Features

- **mobile**: a tab accessory's own accessibilityValue, read instead of its badge ([16d0003](https://github.com/craft-native/craft/commit/16d0003)) _(by glennmichael123)_
- **mobile**: a tab accessory beside the tab bar, in its own row ([b47725e](https://github.com/craft-native/craft/commit/b47725e)) _(by glennmichael123)_
- **mobile**: tab accessory menus with badges and cover, and an iOS top-edge fade ([89def9f](https://github.com/craft-native/craft/commit/89def9f)) _(by glennmichael123)_
- **sdk**: expose and verify named profile removal ([2ca48cd](https://github.com/craft-native/craft/commit/2ca48cd)) _(by Chris Breuer)_ ([#600](https://github.com/craft-native/craft/issues/600))
- **window**: remove named WebKit data stores on macOS ([0a6af42](https://github.com/craft-native/craft/commit/0a6af42)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **bridge**: keep drag-region measuring inert where there is no DOM ([85d9f71](https://github.com/craft-native/craft/commit/85d9f71)) _(by glennmichael123)_ ([#587](https://github.com/craft-native/craft/issues/587))

## 🧪 Tests

- **android**: record topEdge as iOS-only, and keep #451's stand-in retries out of CI annotations ([c2f8357](https://github.com/craft-native/craft/commit/c2f8357)) _(by glennmichael123)_ ([#451](https://github.com/craft-native/craft/issues/451))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.546...v0.0.547)

## 🐛 Bug Fixes

- **ios-testing**: tap the nested switch control in Settings ([1527958](https://github.com/craft-native/craft/commit/1527958)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.545...v0.0.546)

## 🚀 Features

- **sdk**: expose isolated external sessions ([533bc56](https://github.com/craft-native/craft/commit/533bc56)) _(by Chris Breuer)_ ([#599](https://github.com/craft-native/craft/issues/599))
- **window**: isolate external WebKit sessions from the app bridge ([b636b19](https://github.com/craft-native/craft/commit/b636b19)) _(by Chris Breuer)_
- **window**: drag a window by any element marked data-craft-drag ([204deb8](https://github.com/craft-native/craft/commit/204deb8)) _(by glennmichael123)_ ([#587](https://github.com/craft-native/craft/issues/587), [#155](https://github.com/craft-native/craft/issues/155), [#204](https://github.com/craft-native/craft/issues/204))
- **window**: open a hidden window on a persistent data store of its own ([4f0523c](https://github.com/craft-native/craft/commit/4f0523c)) _(by glennmichael123)_ ([#589](https://github.com/craft-native/craft/issues/589), [stacksjs/postline#118](https://github.com/stacksjs/postline/issues/118))

## 🧪 Tests

- **window**: await navigation before inspecting an external session ([5355dd9](https://github.com/craft-native/craft/commit/5355dd9)) _(by Chris Breuer)_
- update native window and bridge fixtures ([bc0ebcf](https://github.com/craft-native/craft/commit/bc0ebcf)) _(by Chris Breuer)_
- **ios**: start landscape form drags above the keyboard ([62a941c](https://github.com/craft-native/craft/commit/62a941c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.544...v0.0.545)

## 🚀 Features

- **ios-testing**: pickmedia chooses an item in the system Photos picker ([1a377f6](https://github.com/craft-native/craft/commit/1a377f6)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.543...v0.0.544)

## 🐛 Bug Fixes

- **ios**: share pull-to-refresh timing with recycling lists ([f68888f](https://github.com/craft-native/craft/commit/f68888f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.542...v0.0.543)

## 🐛 Bug Fixes

- **ios**: finish the first animated refresh cycle ([1f749f3](https://github.com/craft-native/craft/commit/1f749f3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.541...v0.0.542)

## 🚀 Features

- **packaging**: sharpen the default macOS disk image installer ([48e78cf](https://github.com/craft-native/craft/commit/48e78cf)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios-testing**: tap screen coordinates through SpringBoard so tapxy reaches the Photos picker ([51f98cf](https://github.com/craft-native/craft/commit/51f98cf)) _(by Chris Breuer)_
- **app**: serve login items through autoLaunch, so they settle ([a415779](https://github.com/craft-native/craft/commit/a415779)) _(by glennmichael123)_ ([#588](https://github.com/craft-native/craft/issues/588))
- **android**: retry an SDK download that arrives truncated, once and on record ([89a7571](https://github.com/craft-native/craft/commit/89a7571)) _(by glennmichael123)_ ([#451](https://github.com/craft-native/craft/issues/451))

## 🧪 Tests

- **android**: keep the fingerprint prompt test out of CI's no-skips suite ([08cc448](https://github.com/craft-native/craft/commit/08cc448)) _(by glennmichael123)_ ([#565](https://github.com/craft-native/craft/issues/565))
- **ios**: record what the simulator does not enforce for a biometric credential ([31c30bb](https://github.com/craft-native/craft/commit/31c30bb)) _(by glennmichael123)_ ([#564](https://github.com/craft-native/craft/issues/564), [#565](https://github.com/craft-native/craft/issues/565))
- **android**: read a biometric credential behind a real BiometricPrompt on the emulator ([c39667a](https://github.com/craft-native/craft/commit/c39667a)) _(by glennmichael123)_ ([#565](https://github.com/craft-native/craft/issues/565))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.540...v0.0.541)

## 🐛 Bug Fixes

- **release**: bound the changelog preview's git and logsmith calls ([0681fae](https://github.com/craft-native/craft/commit/0681fae)) _(by glennmichael123)_ ([#597](https://github.com/craft-native/craft/issues/597))
- **android**: a page sheet scrolls its own list, ignores a nudge, and clears the keyboard ([a2d917f](https://github.com/craft-native/craft/commit/a2d917f)) _(by glennmichael123)_ ([#577](https://github.com/craft-native/craft/issues/577))

## 🧪 Tests

- **release**: bound each git call in the Git preflight fixture ([abaab49](https://github.com/craft-native/craft/commit/abaab49)) _(by glennmichael123)_ ([#597](https://github.com/craft-native/craft/issues/597))
- **e2e**: name the touches the simulator dropped on the iOS UI legs ([eebaf83](https://github.com/craft-native/craft/commit/eebaf83)) _(by glennmichael123)_ ([#450](https://github.com/craft-native/craft/issues/450))
- **android**: bound a checkpoint UI dump by its 30 s window, not the 10 s command cap ([a41495d](https://github.com/craft-native/craft/commit/a41495d)) _(by glennmichael123)_ ([#596](https://github.com/craft-native/craft/issues/596))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.539...v0.0.540)

## 🚀 Features

- **android**: export a phone clip as an upright SDR H.264 MP4 and poster with enableVideoExport ([812c38b](https://github.com/craft-native/craft/commit/812c38b)) _(by glennmichael123)_ ([#595](https://github.com/craft-native/craft/issues/595))
- **ios**: export a phone clip as an upright SDR H.264 MP4 and poster before upload ([ecc6572](https://github.com/craft-native/craft/commit/ecc6572)) _(by glennmichael123)_ ([#595](https://github.com/craft-native/craft/issues/595))

## 🐛 Bug Fixes

- **window**: expose appearance in the desktop bridge ([99cb710](https://github.com/craft-native/craft/commit/99cb710)) _(by Chris Breuer)_
- **mobile-e2e**: keep the iOS media probe compiling and the Android export test's cache its own ([e55396f](https://github.com/craft-native/craft/commit/e55396f)) _(by glennmichael123)_ ([#595](https://github.com/craft-native/craft/issues/595))

## 🧪 Tests

- **android**: export a phone's portrait 4K60 clip on the emulator, and refuse HDR it can't tone-map ([0199adb](https://github.com/craft-native/craft/commit/0199adb)) _(by glennmichael123)_ ([#595](https://github.com/craft-native/craft/issues/595))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.538...v0.0.539)

## 🚀 Features

- **android**: keep a screen in its stack while it sets preventRemove ([eda775d](https://github.com/craft-native/craft/commit/eda775d)) _(by glennmichael123)_ ([#594](https://github.com/craft-native/craft/issues/594))
- **sdk**: ask the desktop host for notification permission, not the webview ([45e5aa2](https://github.com/craft-native/craft/commit/45e5aa2)) _(by glennmichael123)_ ([#590](https://github.com/craft-native/craft/issues/590))
- **ios**: keep a screen in its stack while it sets preventRemove ([17e0162](https://github.com/craft-native/craft/commit/17e0162)) _(by glennmichael123)_ ([#594](https://github.com/craft-native/craft/issues/594))

## 🧪 Tests

- **android**: stub the preventRemove guard in the navigation-replace fixture ([c09e1aa](https://github.com/craft-native/craft/commit/c09e1aa)) _(by glennmichael123)_ ([#594](https://github.com/craft-native/craft/issues/594))
- **e2e**: name the tap the simulator dropped before SpringBoard saw it ([316aab0](https://github.com/craft-native/craft/commit/316aab0)) _(by glennmichael123)_ ([#450](https://github.com/craft-native/craft/issues/450))
- **android**: Back, touch and TalkBack agree on the top layer of nested modals ([466b1b5](https://github.com/craft-native/craft/commit/466b1b5)) _(by glennmichael123)_ ([#576](https://github.com/craft-native/craft/issues/576))
- **android**: let a stock app's background broadcast ANR pass the checkpoint leg ([aedf882](https://github.com/craft-native/craft/commit/aedf882)) _(by glennmichael123)_ ([#593](https://github.com/craft-native/craft/issues/593))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.537...v0.0.538)

## 🐛 Bug Fixes

- give native input hints readable default colors ([9432746](https://github.com/craft-native/craft/commit/9432746)) _(by Chris Breuer)_

## 🧪 Tests

- verify default native hints and color overrides ([190a829](https://github.com/craft-native/craft/commit/190a829)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- name the Pantry publish token PANTRY_TOKEN ([085dd52](https://github.com/craft-native/craft/commit/085dd52)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.536...v0.0.537)

## 🐛 Bug Fixes

- **ios**: keep list scroll indicators in the viewport gutter ([ef51dd3](https://github.com/craft-native/craft/commit/ef51dd3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.535...v0.0.536)

## 🧪 Tests

- **android**: the refresh indicator in the hostile-number fixture and builder contract ([08e0538](https://github.com/craft-native/craft/commit/08e0538)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.534...v0.0.535)

## 🧪 Tests

- **ios**: draw the refresh indicator prop with hostile numbers too ([0a3c0d3](https://github.com/craft-native/craft/commit/0a3c0d3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.533...v0.0.534)

## 🚀 Features

- **native**: a screen's own pull-to-refresh figure ([082c5cc](https://github.com/craft-native/craft/commit/082c5cc)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.532...v0.0.533)

## 🚀 Features

- **ios**: advertise healthHeartRateErrors so a screen can trust onHeartRateError ([952590d](https://github.com/craft-native/craft/commit/952590d)) _(by glennmichael123)_ ([#580](https://github.com/craft-native/craft/issues/580))

## 🐛 Bug Fixes

- **ios**: keep branded glass tab captions readable ([2398d77](https://github.com/craft-native/craft/commit/2398d77)) _(by Chris Breuer)_
- **ios**: cancel an upload iOS stops in the background, answering BACKGROUND_EXPIRED ([fda7687](https://github.com/craft-native/craft/commit/fda7687)) _(by glennmichael123)_ ([#592](https://github.com/craft-native/craft/issues/592))
- **ios**: give a FormData upload hours, and background time through a lock ([bfce70a](https://github.com/craft-native/craft/commit/bfce70a)) _(by glennmichael123)_ ([#592](https://github.com/craft-native/craft/issues/592))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.531...v0.0.532)

## 🐛 Bug Fixes

- **ios**: cover the status bar on a bar-less screen while content scrolls under it ([a4bd607](https://github.com/craft-native/craft/commit/a4bd607)) _(by glennmichael123)_ ([#586](https://github.com/craft-native/craft/issues/586))

## 🧪 Tests

- **ios**: wait for the picker screen before reading its session ([d6b3209](https://github.com/craft-native/craft/commit/d6b3209)) _(by glennmichael123)_ ([#591](https://github.com/craft-native/craft/issues/591))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.530...v0.0.531)

## 🚀 Features

- **health**: hear why the heart-rate stream stopped, through health.onHeartRateError ([6e8f365](https://github.com/craft-native/craft/commit/6e8f365)) _(by glennmichael123)_ ([#580](https://github.com/craft-native/craft/issues/580))

## 🐛 Bug Fixes

- **ios**: keep other apps' music playing through cues, add edgeToEdge ([734bfc4](https://github.com/craft-native/craft/commit/734bfc4)) _(by Chris Breuer)_
- **ts-maps**: depend on ts-maps, which the adapter's public types re-export ([10a1fb6](https://github.com/craft-native/craft/commit/10a1fb6)) _(by glennmichael123)_ ([#455](https://github.com/craft-native/craft/issues/455), [#585](https://github.com/craft-native/craft/issues/585))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.529...v0.0.530)

## 🚀 Features

- **ios**: draw Display P3 colours, and ignore a colour function no host reads ([7eea7de](https://github.com/craft-native/craft/commit/7eea7de)) _(by glennmichael123 GIT_AUTHOR_EMAIL=gtorregosa@gmail.com GIT_COMMITTER_NAME=glennmichael123 GIT_COMMITTER_EMAIL=gtorregosa@gmail.com)_ ([#579](https://github.com/craft-native/craft/issues/579))
- **android**: tell a native screen where the floating tab actions are ([2f52056](https://github.com/craft-native/craft/commit/2f52056)) _(by glennmichael123)_ ([#523](https://github.com/craft-native/craft/issues/523))

## 🐛 Bug Fixes

- **ios**: show a large title inline at the accessibility text sizes ([e6a4497](https://github.com/craft-native/craft/commit/e6a4497)) _(by glennmichael123)_ ([#584](https://github.com/craft-native/craft/issues/584))
- **ios**: grow segment titles with the text size, and hyphenate long words at it ([ea2ab08](https://github.com/craft-native/craft/commit/ea2ab08)) _(by glennmichael123)_ ([#582](https://github.com/craft-native/craft/issues/582), [#583](https://github.com/craft-native/craft/issues/583))
- **ios**: give the HealthKit stub the heart-rate error sink too ([fab7fe4](https://github.com/craft-native/craft/commit/fab7fe4)) _(by glennmichael123)_ ([#580](https://github.com/craft-native/craft/issues/580))
- **types**: declare craftHealthHeartRateError, which iOS now dispatches ([fb06fb1](https://github.com/craft-native/craft/commit/fb06fb1)) _(by glennmichael123)_ ([#580](https://github.com/craft-native/craft/issues/580))
- **ios**: say why the live heart-rate stream stopped, and resume it after unlock ([2db2add](https://github.com/craft-native/craft/commit/2db2add)) _(by glennmichael123 GIT_AUTHOR_EMAIL=gtorregosa@gmail.com GIT_COMMITTER_NAME=glennmichael123 GIT_COMMITTER_EMAIL=gtorregosa@gmail.com)_ ([#580](https://github.com/craft-native/craft/issues/580))
- **native**: expose preferred device languages at startup ([fad781e](https://github.com/craft-native/craft/commit/fad781e)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: stop the recorder's anchor wait spending the screenshot's budget ([aef9dc2](https://github.com/craft-native/craft/commit/aef9dc2)) _(by glennmichael123)_ ([#581](https://github.com/craft-native/craft/issues/581))
- **ios**: pin the heart-rate stream's error event and its resume from an anchor ([4f20381](https://github.com/craft-native/craft/commit/4f20381)) _(by glennmichael123)_ ([#580](https://github.com/craft-native/craft/issues/580))
- **native**: check app-configured language preferences ([52f19f9](https://github.com/craft-native/craft/commit/52f19f9)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_
- _glennmichael123 GIT_AUTHOR_EMAIL=gtorregosa@gmail.com GIT_COMMITTER_NAME=glennmichael123 GIT_COMMITTER_EMAIL=gtorregosa@gmail.com_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.528...v0.0.529)

## 🐛 Bug Fixes

- **ci**: use Pantry with native Windows Zig archive support ([c1d374c](https://github.com/craft-native/craft/commit/c1d374c)) _(by Chris Breuer)_

## 🧪 Tests

- **native**: assert the video fixture stays idle ([789a0a5](https://github.com/craft-native/craft/commit/789a0a5)) _(by Chris Breuer)_
- **native**: declare the idle video fixture as a native player ([e0eec54](https://github.com/craft-native/craft/commit/e0eec54)) _(by Chris Breuer)_
- **native**: qualify swipe fixtures with the released stx compiler ([9e91970](https://github.com/craft-native/craft/commit/9e91970)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.527...v0.0.528)

## 🧪 Tests

- **native**: cover row swipe props in hostile inputs ([0a449cd](https://github.com/craft-native/craft/commit/0a449cd)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.526...v0.0.527)

## 🐛 Bug Fixes

- **native**: arbitrate row swipes with scrolling and tabs ([0556835](https://github.com/craft-native/craft/commit/0556835)) _(by Chris Breuer)_

## 🧪 Tests

- **native**: exercise a row swipe on both mobile hosts ([49ee454](https://github.com/craft-native/craft/commit/49ee454)) _(by Chris Breuer)_

## 🧹 Chores

- wip ([e286638](https://github.com/craft-native/craft/commit/e286638)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.525...v0.0.526)

## 🧪 Tests

- **android**: update the spoken language fixture ([84e759f](https://github.com/craft-native/craft/commit/84e759f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.524...v0.0.525)

## 🧪 Tests

- **ios**: verify hidden accessibility groups ([8983624](https://github.com/craft-native/craft/commit/8983624)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.523...v0.0.524)

## 🧪 Tests

- **android**: classify the host-owned biometric bridge ([b1d9031](https://github.com/craft-native/craft/commit/b1d9031)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.522...v0.0.523)

## 🐛 Bug Fixes

- **native**: respect hidden accessibility subtrees ([8a38814](https://github.com/craft-native/craft/commit/8a38814)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.521...v0.0.522)

## 🚀 Features

- **android**: keep a credential only a fingerprint or face releases ([97dcea2](https://github.com/craft-native/craft/commit/97dcea2)) _(by glennmichael123)_ ([#565](https://github.com/craft-native/craft/issues/565), [#564](https://github.com/craft-native/craft/issues/564))
- **ios**: tell a native screen where the floating tab actions are ([52397e5](https://github.com/craft-native/craft/commit/52397e5)) _(by glennmichael123 GIT_AUTHOR_EMAIL=gtorregosa@gmail.com GIT_COMMITTER_NAME=glennmichael123 GIT_COMMITTER_EMAIL=gtorregosa@gmail.com)_ ([#523](https://github.com/craft-native/craft/issues/523))
- **ios**: a RenderSurface node that shared TypeScript draws into ([1e56e70](https://github.com/craft-native/craft/commit/1e56e70)) _(by glennmichael123)_ ([#578](https://github.com/craft-native/craft/issues/578), [#392](https://github.com/craft-native/craft/issues/392), [#393](https://github.com/craft-native/craft/issues/393), [stacksjs/stx#2108](https://github.com/stacksjs/stx/issues/2108), [#2109](https://github.com/craft-native/craft/issues/2109))
- **macos**: stage, scan and quarantine web-view downloads ([41b9a77](https://github.com/craft-native/craft/commit/41b9a77)) _(by glennmichael123)_ ([#567](https://github.com/craft-native/craft/issues/567))
- **ios**: tell a web page how far the floating tab actions reach into it ([c8a89d6](https://github.com/craft-native/craft/commit/c8a89d6)) _(by glennmichael123)_ ([#523](https://github.com/craft-native/craft/issues/523))

## 🐛 Bug Fixes

- **ios**: require network control to confirm driver changes ([eb2fade](https://github.com/craft-native/craft/commit/eb2fade)) _(by Chris Breuer)_
- **ios**: leave a RenderSurface's drawables alone while it is off screen ([f849e12](https://github.com/craft-native/craft/commit/f849e12)) _(by glennmichael123 GIT_AUTHOR_EMAIL=gtorregosa@gmail.com GIT_COMMITTER_NAME=glennmichael123 GIT_COMMITTER_EMAIL=gtorregosa@gmail.com)_ ([#578](https://github.com/craft-native/craft/issues/578))
- **types**: declare craft.renderSurface, which iOS native screens now install ([950a126](https://github.com/craft-native/craft/commit/950a126)) _(by glennmichael123)_ ([#578](https://github.com/craft-native/craft/issues/578))

## 🧪 Tests

- **ios**: draw a RenderSurface and its props with hostile numbers ([0292a64](https://github.com/craft-native/craft/commit/0292a64)) _(by glennmichael123)_ ([#578](https://github.com/craft-native/craft/issues/578))
- **ios**: a RenderSurface on a host without a GPU says so once and never draws ([1c8b1bd](https://github.com/craft-native/craft/commit/1c8b1bd)) _(by glennmichael123)_ ([#578](https://github.com/craft-native/craft/issues/578))

## Contributors

- _Chris Breuer_
- _glennmichael123_
- _glennmichael123 GIT_AUTHOR_EMAIL=gtorregosa@gmail.com GIT_COMMITTER_NAME=glennmichael123 GIT_COMMITTER_EMAIL=gtorregosa@gmail.com_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.520...v0.0.521)

## 🐛 Bug Fixes

- **ios**: update cold-link extraction fixtures for native gating ([e54d1c5](https://github.com/craft-native/craft/commit/e54d1c5)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.519...v0.0.520)

## 🚀 Features

- **native**: define protected link admission in the gate config ([1cb75bd](https://github.com/craft-native/craft/commit/1cb75bd)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: gate protected links before presenting screens ([024a0ed](https://github.com/craft-native/craft/commit/024a0ed)) _(by Chris Breuer)_
- **android**: admit guest links before opening protected routes ([4619bc5](https://github.com/craft-native/craft/commit/4619bc5)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.518...v0.0.519)

## 🧪 Tests

- **svelte**: build the SDK before checking packed declarations ([478d7e6](https://github.com/craft-native/craft/commit/478d7e6)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.517...v0.0.518)

## 🧪 Tests

- **ios**: honor the requested held-viewer duration ([cade5de](https://github.com/craft-native/craft/commit/cade5de)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.516...v0.0.517)

## 🧪 Tests

- **android**: exercise current overlay and tab contracts ([bdf9ad2](https://github.com/craft-native/craft/commit/bdf9ad2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.515...v0.0.516)

## 🐛 Bug Fixes

- **android**: coordinate native sheets, overlay dismissal, and tab entry ([c30fee2](https://github.com/craft-native/craft/commit/c30fee2)) _(by Chris Breuer)_ ([#571](https://github.com/craft-native/craft/issues/571), [#575](https://github.com/craft-native/craft/issues/575), [#576](https://github.com/craft-native/craft/issues/576), [#577](https://github.com/craft-native/craft/issues/577))
- **ios**: complete modal dismissal after UIKit releases the layer ([2a4f068](https://github.com/craft-native/craft/commit/2a4f068)) _(by Chris Breuer)_
- **ios**: handle deferred password prompts in the native test driver ([1759203](https://github.com/craft-native/craft/commit/1759203)) _(by Chris Breuer)_
- **ios**: leave a switch's colours alone when a render does not change them ([7b95b70](https://github.com/craft-native/craft/commit/7b95b70)) _(by glennmichael123)_ ([#574](https://github.com/craft-native/craft/issues/574))
- **ios**: a drag from an unfocused text field scrolls instead of focusing it ([e5b163e](https://github.com/craft-native/craft/commit/e5b163e)) _(by glennmichael123)_ ([#573](https://github.com/craft-native/craft/issues/573), [#562](https://github.com/craft-native/craft/issues/562))
- **ios**: never leave a sheet up empty ([480eb06](https://github.com/craft-native/craft/commit/480eb06)) _(by glennmichael123)_ ([#572](https://github.com/craft-native/craft/issues/572))

## 🧪 Tests

- **native**: verify modal release and overlay ordering ([afdc804](https://github.com/craft-native/craft/commit/afdc804)) _(by Chris Breuer)_
- **ios**: hold the large content viewer longer than a slow recorder's bracket ([24c07aa](https://github.com/craft-native/craft/commit/24c07aa)) _(by glennmichael123)_ ([#563](https://github.com/craft-native/craft/issues/563))
- **ios**: page the pager with drags past half its width ([bfe8eec](https://github.com/craft-native/craft/commit/bfe8eec)) _(by glennmichael123)_ ([#559](https://github.com/craft-native/craft/issues/559))
- **ios**: log what is still animating when a refresh never goes idle ([abcc495](https://github.com/craft-native/craft/commit/abcc495)) _(by glennmichael123)_ ([#522](https://github.com/craft-native/craft/issues/522))

## 🤖 Continuous Integration

- stop Spotlight indexing on the macOS simulator runners ([977b9ed](https://github.com/craft-native/craft/commit/977b9ed)) _(by glennmichael123)_ ([#560](https://github.com/craft-native/craft/issues/560))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.514...v0.0.515)

## 🐛 Bug Fixes

- **ios**: show a tab's own screen when its stack started elsewhere ([03f2f9a](https://github.com/craft-native/craft/commit/03f2f9a)) _(by glennmichael123)_ ([#571](https://github.com/craft-native/craft/issues/571))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.513...v0.0.514)

## 🐛 Bug Fixes

- **android**: preserve independent app launch-link claims ([717c727](https://github.com/craft-native/craft/commit/717c727)) _(by Chris Breuer)_
- **ios**: isolate app and navigator launch-link claims ([6c5443a](https://github.com/craft-native/craft/commit/6c5443a)) _(by Chris Breuer)_
- **ios**: dim a text link instead of greying a box ([f7b5610](https://github.com/craft-native/craft/commit/f7b5610)) _(by glennmichael123)_ ([#570](https://github.com/craft-native/craft/issues/570))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.512...v0.0.513)

## 🐛 Bug Fixes

- **build**: replace vulnerable adapter bundler with Bun ([98905eb](https://github.com/craft-native/craft/commit/98905eb)) _(by Chris Breuer)_
- **ios**: tap the inner control of a labelled switch row ([2980787](https://github.com/craft-native/craft/commit/2980787)) _(by Chris Breuer)_
- **ios**: dim an icon button's glyph instead of greying a square ([cc4bd1c](https://github.com/craft-native/craft/commit/cc4bd1c)) _(by glennmichael123)_ ([#566](https://github.com/craft-native/craft/issues/566), [#538](https://github.com/craft-native/craft/issues/538))

## 🧪 Tests

- allow a clean advisory report without exceptions ([42a084f](https://github.com/craft-native/craft/commit/42a084f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.511...v0.0.512)

## 🐛 Bug Fixes

- **ios**: present a sheet opened sideways with room beside it ([55a24c0](https://github.com/craft-native/craft/commit/55a24c0)) _(by glennmichael123)_ ([#561](https://github.com/craft-native/craft/issues/561))

## 📚 Documentation

- **biometrics**: say what Face ID credentials are for, and when a passkey is ([fdd6a59](https://github.com/craft-native/craft/commit/fdd6a59)) _(by glennmichael123)_ ([#564](https://github.com/craft-native/craft/issues/564))

## 🧪 Tests

- **ios**: close nested sideways sheets with a tap beside them ([43d9198](https://github.com/craft-native/craft/commit/43d9198)) _(by glennmichael123)_ ([#561](https://github.com/craft-native/craft/issues/561))
- **macos**: read the install's steps from its first download ([d5d2866](https://github.com/craft-native/craft/commit/d5d2866)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.510...v0.0.511)

## 🚀 Features

- **macos**: keep folder access for sandboxed apps and hand it to the backend ([0496f22](https://github.com/craft-native/craft/commit/0496f22)) _(by Chris)_
- **ios**: credentials only Face ID or Touch ID can release ([94f9c6c](https://github.com/craft-native/craft/commit/94f9c6c)) _(by glennmichael123)_ ([#564](https://github.com/craft-native/craft/issues/564))

## 🐛 Bug Fixes

- **ios**: keep a page sheet a sheet, with room beside it, on a phone held sideways ([93bd553](https://github.com/craft-native/craft/commit/93bd553)) _(by glennmichael123)_ ([#561](https://github.com/craft-native/craft/issues/561))

## 🧪 Tests

- **ci**: take the Linux window list again after a BadWindow ([a9efbc2](https://github.com/craft-native/craft/commit/a9efbc2)) _(by glennmichael123)_
- **zig**: count biometricCredential as a Swift-owned action ([4740c62](https://github.com/craft-native/craft/commit/4740c62)) _(by glennmichael123)_ ([#564](https://github.com/craft-native/craft/issues/564))
- **ios**: drag and reach the end of a sideways form with the keyboard up ([063067d](https://github.com/craft-native/craft/commit/063067d)) _(by glennmichael123)_ ([#562](https://github.com/craft-native/craft/issues/562))

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.509...v0.0.510)

## 🐛 Bug Fixes

- **ios**: wait for the script to answer a native refresh ([6f66b6c](https://github.com/craft-native/craft/commit/6f66b6c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.508...v0.0.509)

## 🐛 Bug Fixes

- **ios**: wait for exact system choices throughout alert arrival ([df7f382](https://github.com/craft-native/craft/commit/df7f382)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.507...v0.0.508)

## 🐛 Bug Fixes

- **ios**: target exact system choices and reject offscreen taps ([6c79377](https://github.com/craft-native/craft/commit/6c79377)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.506...v0.0.507)

## 🚀 Features

- publish the window.craft declarations as craft-native/window ([fa2a100](https://github.com/craft-native/craft/commit/fa2a100)) _(by glennmichael123)_ ([#554](https://github.com/craft-native/craft/issues/554))
- let a screen's backButton take a colour or the neutral variant ([91882f6](https://github.com/craft-native/craft/commit/91882f6)) _(by glennmichael123)_ ([#545](https://github.com/craft-native/craft/issues/545))
- list the phone's preferred languages in device info ([d004170](https://github.com/craft-native/craft/commit/d004170)) _(by glennmichael123)_ ([#551](https://github.com/craft-native/craft/issues/551))

## 🐛 Bug Fixes

- **release**: count a Zig upload whose reply was lost when the registry published it ([20d6842](https://github.com/craft-native/craft/commit/20d6842)) _(by glennmichael123)_ ([#524](https://github.com/craft-native/craft/issues/524), [#454](https://github.com/craft-native/craft/issues/454))
- **testing**: type mediaCommandFailure's limit for isolated declarations ([85e8d5f](https://github.com/craft-native/craft/commit/85e8d5f)) _(by glennmichael123)_ ([#549](https://github.com/craft-native/craft/issues/549))
- **ios**: wait for the tab bar before placing timed touches on a tab ([ff54792](https://github.com/craft-native/craft/commit/ff54792)) _(by glennmichael123)_ ([#548](https://github.com/craft-native/craft/issues/548))
- **ci**: give the Metal leg's first CoreSimulator query a 300 s hang guard ([24dd466](https://github.com/craft-native/craft/commit/24dd466)) _(by glennmichael123)_ ([#509](https://github.com/craft-native/craft/issues/509), [#447](https://github.com/craft-native/craft/issues/447), [#556](https://github.com/craft-native/craft/issues/556))
- **testing**: say when the media-cache limit stopped a command, and time hdiutil ([0ed7148](https://github.com/craft-native/craft/commit/0ed7148)) _(by glennmichael123)_ ([#549](https://github.com/craft-native/craft/issues/549))
- **ci**: give the Metal harnesses' result summary read its own 120 s limit ([c33f2a7](https://github.com/craft-native/craft/commit/c33f2a7)) _(by glennmichael123)_ ([#556](https://github.com/craft-native/craft/issues/556))
- give craft-native/window an empty module so it resolves at runtime ([35190dc](https://github.com/craft-native/craft/commit/35190dc)) _(by glennmichael123)_ ([#554](https://github.com/craft-native/craft/issues/554))
- **ios**: give an app that can be light a light background when it names none ([9444252](https://github.com/craft-native/craft/commit/9444252)) _(by glennmichael123)_ ([#531](https://github.com/craft-native/craft/issues/531))
- **ios**: answer languages from Zig's getDeviceInfo as the Swift spec does ([682a117](https://github.com/craft-native/craft/commit/682a117)) _(by glennmichael123)_ ([#551](https://github.com/craft-native/craft/issues/551))
- hand WebSocketClient handlers falsy payloads and keep reconnecting after disconnect() ([11c9451](https://github.com/craft-native/craft/commit/11c9451)) _(by glennmichael123)_ ([#552](https://github.com/craft-native/craft/issues/552))
- **ios**: put the bars and the floating actions behind a blocking Modal ([3ed0909](https://github.com/craft-native/craft/commit/3ed0909)) _(by glennmichael123)_ ([#547](https://github.com/craft-native/craft/issues/547), [#541](https://github.com/craft-native/craft/issues/541))

## 🧪 Tests

- **ios**: pin that a Button's title follows Dynamic Type as a Text does ([642ddd8](https://github.com/craft-native/craft/commit/642ddd8)) _(by glennmichael123)_ ([#558](https://github.com/craft-native/craft/issues/558))
- **ios**: wait for the hybrid home page's first paint before the push ([2e0ebec](https://github.com/craft-native/craft/commit/2e0ebec)) _(by glennmichael123)_ ([#550](https://github.com/craft-native/craft/issues/550))
- **android**: wait for the fixture's pid, not just its pid file ([0c44a27](https://github.com/craft-native/craft/commit/0c44a27)) _(by glennmichael123)_ ([#534](https://github.com/craft-native/craft/issues/534))
- **ios**: let the autoFocus case wait 10 s for the main queue, not 2 ([17a3d37](https://github.com/craft-native/craft/commit/17a3d37)) _(by glennmichael123)_ ([#557](https://github.com/craft-native/craft/issues/557))
- **ios**: accept SpringBoard's home screen when XCTest's app state lags ([b8392d1](https://github.com/craft-native/craft/commit/b8392d1)) _(by glennmichael123)_ ([#555](https://github.com/craft-native/craft/issues/555))
- **ios**: leave a blocking modal by navigation.back(), not the bar it covers ([ad06a14](https://github.com/craft-native/craft/commit/ad06a14)) _(by glennmichael123)_ ([#547](https://github.com/craft-native/craft/issues/547))
- **macos**: wait for the check's events before counting install steps ([86c0a93](https://github.com/craft-native/craft/commit/86c0a93)) _(by glennmichael123)_ ([#553](https://github.com/craft-native/craft/issues/553))

## 🤖 Continuous Integration

- **ios**: keep each app's launch window in the simulator log, with WebKit's processes ([77a2e2a](https://github.com/craft-native/craft/commit/77a2e2a)) _(by glennmichael123)_ ([#533](https://github.com/craft-native/craft/issues/533), [#450](https://github.com/craft-native/craft/issues/450))
- **ios**: record when the driver-text step's XCTest began, and the host's load ([f698cd2](https://github.com/craft-native/craft/commit/f698cd2)) _(by glennmichael123)_ ([#542](https://github.com/craft-native/craft/issues/542))
- run the iOS navigation UI cases as four legs, not two ([8cf37e3](https://github.com/craft-native/craft/commit/8cf37e3)) _(by glennmichael123)_ ([#508](https://github.com/craft-native/craft/issues/508))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.505...v0.0.506)

## 🚀 Features

- open a path as a cover, over the tabs, in a stack of its own ([6eb24a8](https://github.com/craft-native/craft/commit/6eb24a8)) _(by glennmichael123)_ ([#526](https://github.com/craft-native/craft/issues/526))
- let a DatePicker write its dates in a locale it is given ([13c7037](https://github.com/craft-native/craft/commit/13c7037)) _(by glennmichael123)_ ([#546](https://github.com/craft-native/craft/issues/546))

## 🐛 Bug Fixes

- **android**: put the bars and the floating actions behind a blocking Modal ([7804f32](https://github.com/craft-native/craft/commit/7804f32)) _(by glennmichael123)_ ([#541](https://github.com/craft-native/craft/issues/541), [#547](https://github.com/craft-native/craft/issues/547))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.504...v0.0.505)

## 🚀 Features

- show a press under the finger for anything that can be pressed ([624785d](https://github.com/craft-native/craft/commit/624785d)) _(by glennmichael123)_ ([#538](https://github.com/craft-native/craft/issues/538))
- **macos**: fetch honours credentials: 'omit' ([394cb84](https://github.com/craft-native/craft/commit/394cb84)) _(by Chris)_
- **macos**: in-app updater for the AppKit host (craft.updater) ([454eb53](https://github.com/craft-native/craft/commit/454eb53)) _(by Chris)_
- **macos**: fold a markdown heading's marks off the caret line ([002743e](https://github.com/craft-native/craft/commit/002743e)) _(by Chris)_
- **macos**: sidebar label weight, selection and content insets ([5d9d786](https://github.com/craft-native/craft/commit/5d9d786)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: make a labelled view that holds controls a named group ([e1fd748](https://github.com/craft-native/craft/commit/e1fd748)) _(by glennmichael123)_ ([#536](https://github.com/craft-native/craft/issues/536))
- **ios**: pad a placeholder once, scale a Picker's default font once, name a presented sheet ([ee7ad7c](https://github.com/craft-native/craft/commit/ee7ad7c)) _(by glennmichael123)_ ([#540](https://github.com/craft-native/craft/issues/540), [#537](https://github.com/craft-native/craft/issues/537), [#535](https://github.com/craft-native/craft/issues/535))
- **ios**: keep the back button's item when setOptions names the same one again ([2fcfe68](https://github.com/craft-native/craft/commit/2fcfe68)) _(by glennmichael123)_ ([#527](https://github.com/craft-native/craft/issues/527))
- **ios**: do not bring the tab bar back on the way to a screen that hides it ([3b47bd1](https://github.com/craft-native/craft/commit/3b47bd1)) _(by glennmichael123)_ ([#530](https://github.com/craft-native/craft/issues/530))
- **macos**: a selected sidebar row keeps its label and icon colours ([a8ef1fd](https://github.com/craft-native/craft/commit/a8ef1fd)) _(by Chris)_

## 🧪 Tests

- **macos**: give the updater test's cleanup hook a spawn budget ([da867bf](https://github.com/craft-native/craft/commit/da867bf)) _(by Chris)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.503...v0.0.504)

## 🐛 Bug Fixes

- **ios**: keep an empty SafeAreaView above the leading scroll view empty ([e8e745c](https://github.com/craft-native/craft/commit/e8e745c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.502...v0.0.503)

## 🐛 Bug Fixes

- **ios**: preserve font metrics when text leading is shorter ([b2fa217](https://github.com/craft-native/craft/commit/b2fa217)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.500...v0.0.502)

## 🚀 Features

- **android**: let an app set the native chrome's tint (tintColor) ([f92d15f](https://github.com/craft-native/craft/commit/f92d15f)) _(by Chris)_
- let a screen draw its Back as its own symbol (backButton) ([d35a4ac](https://github.com/craft-native/craft/commit/d35a4ac)) _(by glennmichael123)_ ([#527](https://github.com/craft-native/craft/issues/527))

## 🐛 Bug Fixes

- let a position place an image without choosing its fit ([7580fcc](https://github.com/craft-native/craft/commit/7580fcc)) _(by glennmichael123)_ ([#532](https://github.com/craft-native/craft/issues/532))
- **android**: send the long press when a finger is held on a pressable ([dbc31c1](https://github.com/craft-native/craft/commit/dbc31c1)) _(by glennmichael123)_ ([#529](https://github.com/craft-native/craft/issues/529))
- **android**: draw every component with hostile numbers, and survive them ([da313f8](https://github.com/craft-native/craft/commit/da313f8)) _(by glennmichael123)_ ([#528](https://github.com/craft-native/craft/issues/528), [#510](https://github.com/craft-native/craft/issues/510), [#518](https://github.com/craft-native/craft/issues/518))
- **ios**: count a grid no more tracks than a screen could show ([d217338](https://github.com/craft-native/craft/commit/d217338)) _(by glennmichael123)_ ([#528](https://github.com/craft-native/craft/issues/528))
- keep the floating-actions room for what is behind the actions ([b25d9ba](https://github.com/craft-native/craft/commit/b25d9ba)) _(by glennmichael123)_ ([#525](https://github.com/craft-native/craft/issues/525), [#523](https://github.com/craft-native/craft/issues/523))

## 🧹 Chores

- release v0.0.501 ([7c76b5b](https://github.com/craft-native/craft/commit/7c76b5b)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.500...v0.0.501)

## 🚀 Features

- let a screen draw its Back as its own symbol (backButton) ([d35a4ac](https://github.com/craft-native/craft/commit/d35a4ac)) _(by glennmichael123)_ ([#527](https://github.com/craft-native/craft/issues/527))

## 🐛 Bug Fixes

- let a position place an image without choosing its fit ([7580fcc](https://github.com/craft-native/craft/commit/7580fcc)) _(by glennmichael123)_ ([#532](https://github.com/craft-native/craft/issues/532))
- **android**: send the long press when a finger is held on a pressable ([dbc31c1](https://github.com/craft-native/craft/commit/dbc31c1)) _(by glennmichael123)_ ([#529](https://github.com/craft-native/craft/issues/529))
- **android**: draw every component with hostile numbers, and survive them ([da313f8](https://github.com/craft-native/craft/commit/da313f8)) _(by glennmichael123)_ ([#528](https://github.com/craft-native/craft/issues/528), [#510](https://github.com/craft-native/craft/issues/510), [#518](https://github.com/craft-native/craft/issues/518))
- **ios**: count a grid no more tracks than a screen could show ([d217338](https://github.com/craft-native/craft/commit/d217338)) _(by glennmichael123)_ ([#528](https://github.com/craft-native/craft/issues/528))
- keep the floating-actions room for what is behind the actions ([b25d9ba](https://github.com/craft-native/craft/commit/b25d9ba)) _(by glennmichael123)_ ([#525](https://github.com/craft-native/craft/issues/525), [#523](https://github.com/craft-native/craft/issues/523))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.499...v0.0.500)

## 🚀 Features

- **android**: give a scroll view behind the grouped tab actions room at its end ([0d7a148](https://github.com/craft-native/craft/commit/0d7a148)) _(by glennmichael123)_ ([#523](https://github.com/craft-native/craft/issues/523))
- **ios**: give a scroll view behind the floating tab actions room at its end ([a405a41](https://github.com/craft-native/craft/commit/a405a41)) _(by glennmichael123)_ ([#523](https://github.com/craft-native/craft/issues/523))
- **desktop**: hand a second launch to the running instance, and relaunch ([ea426c9](https://github.com/craft-native/craft/commit/ea426c9)) _(by Chris Breuer)_
- **windows**: application menu, context menus, dialogs, file drop and single instance ([406ba2f](https://github.com/craft-native/craft/commit/406ba2f)) _(by Chris Breuer)_
- **linux**: application menu, context menus, dialogs, file drop and single instance ([3ad2f45](https://github.com/craft-native/craft/commit/3ad2f45)) _(by Chris Breuer)_
- **bridge**: page API for relaunch, second launches, and desktop context menus ([7573034](https://github.com/craft-native/craft/commit/7573034)) _(by Chris Breuer)_
- **desktop**: menu, dialog and single-instance contracts for Windows and Linux ([ebc4d39](https://github.com/craft-native/craft/commit/ebc4d39)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **package**: an rpm that builds, and rpmbuild's own words when it does not ([eacc06d](https://github.com/craft-native/craft/commit/eacc06d)) _(by Chris)_
- **ios**: hold every style number to what layout can use ([07ae52f](https://github.com/craft-native/craft/commit/07ae52f)) _(by glennmichael123)_ ([#518](https://github.com/craft-native/craft/issues/518), [#510](https://github.com/craft-native/craft/issues/510))
- **ios**: play a buffer source at a rate the audio engine can hold ([3ed45c4](https://github.com/craft-native/craft/commit/3ed45c4)) _(by glennmichael123)_ ([#517](https://github.com/craft-native/craft/issues/517), [#510](https://github.com/craft-native/craft/issues/510))
- **native**: give every list row an identity of its own, whatever its key ([fdee0f7](https://github.com/craft-native/craft/commit/fdee0f7)) _(by glennmichael123)_ ([#516](https://github.com/craft-native/craft/issues/516))
- **ios**: answer for a system picker that went without telling its delegate ([ebd5724](https://github.com/craft-native/craft/commit/ebd5724)) _(by glennmichael123)_ ([#515](https://github.com/craft-native/craft/issues/515))
- **ios**: clamp a prop number no Int holds instead of trapping on it ([16cbc06](https://github.com/craft-native/craft/commit/16cbc06)) _(by glennmichael123)_ ([#510](https://github.com/craft-native/craft/issues/510))
- **native**: autoFocus takes focus when it mounts or turns on, not on every render ([8015a75](https://github.com/craft-native/craft/commit/8015a75)) _(by glennmichael123)_ ([#511](https://github.com/craft-native/craft/issues/511), [#497](https://github.com/craft-native/craft/issues/497))
- **linux**: match menu accelerators on the window's key press ([614a928](https://github.com/craft-native/craft/commit/614a928)) _(by Chris Breuer)_
- **sdk**: reach native through the injected bridge, and drop the process API nothing backed ([ba677ee](https://github.com/craft-native/craft/commit/ba677ee)) _(by Chris Breuer)_

## 📚 Documentation

- state what each platform's bridge serves, and what CI has seen work ([13be364](https://github.com/craft-native/craft/commit/13be364)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: date the start of a hosted unit run by its first suite ([6956df3](https://github.com/craft-native/craft/commit/6956df3)) _(by glennmichael123)_ ([#508](https://github.com/craft-native/craft/issues/508))
- **ios**: fail a case at once when the app has not settled after a pull to refresh ([46e9c41](https://github.com/craft-native/craft/commit/46e9c41)) _(by glennmichael123)_ ([#522](https://github.com/craft-native/craft/issues/522))
- **ios**: suspend the simulator's push daemon on a virtual host ([66461a6](https://github.com/craft-native/craft/commit/66461a6)) _(by glennmichael123)_ ([#521](https://github.com/craft-native/craft/issues/521), [#508](https://github.com/craft-native/craft/issues/508))
- **ios**: write the launch wait down while the test command runs ([d6c04f2](https://github.com/craft-native/craft/commit/d6c04f2)) _(by glennmichael123)_ ([#508](https://github.com/craft-native/craft/issues/508))
- **ios**: read the app's state directly when waiting for it to background ([af50ec9](https://github.com/craft-native/craft/commit/af50ec9)) _(by glennmichael123)_ ([#520](https://github.com/craft-native/craft/issues/520))
- **ios**: say how long XCTest took to begin, and keep the simulator's log for a long wait ([a3357f4](https://github.com/craft-native/craft/commit/a3357f4)) _(by glennmichael123)_ ([#508](https://github.com/craft-native/craft/issues/508))
- **ios**: build the navigation fixtures while the simulator boots ([cdb1ef8](https://github.com/craft-native/craft/commit/cdb1ef8)) _(by glennmichael123)_ ([#508](https://github.com/craft-native/craft/issues/508))
- **desktop**: keep the smoke page loaded after a drop, and compare long paths ([c39ee4d](https://github.com/craft-native/craft/commit/c39ee4d)) _(by Chris Breuer)_
- **desktop**: count menu actions before triggering them ([b1f7bf6](https://github.com/craft-native/craft/commit/b1f7bf6)) _(by Chris Breuer)_
- **release**: give the missing-signing test a spawn budget ([796a345](https://github.com/craft-native/craft/commit/796a345)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- **release**: fail when macOS signing material is missing ([6bec0dd](https://github.com/craft-native/craft/commit/6bec0dd)) _(by Chris Breuer)_
- smoke the Windows and Linux desktop bridge on real windows ([c3e0de0](https://github.com/craft-native/craft/commit/c3e0de0)) _(by Chris Breuer)_
- cancel a superseded push's run, and build release binaries beside the gates ([27d5fb0](https://github.com/craft-native/craft/commit/27d5fb0)) _(by Chris Breuer)_

## ⏪ Reverts

- "test(ios): suspend the simulator's push daemon on a virtual host" ([339eb09](https://github.com/craft-native/craft/commit/339eb09)) _(by glennmichael123)_ ([#521](https://github.com/craft-native/craft/issues/521), [#508](https://github.com/craft-native/craft/issues/508))

## Contributors

- _Chris_
- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.498...v0.0.499)

## 🐛 Bug Fixes

- **shell**: open URLs on Windows without cmd parsing them ([8d65620](https://github.com/craft-native/craft/commit/8d65620)) _(by Chris Breuer)_
- **shell**: open settings and mail URLs and reject a refused open ([b40de6a](https://github.com/craft-native/craft/commit/b40de6a)) _(by Chris Breuer)_
- **ios**: a drag that scrolls the page does not also press what it began on ([cd5ae30](https://github.com/craft-native/craft/commit/cd5ae30)) _(by glennmichael123)_
- **ios**: a screen that is leaving does not take the keyboard back ([358a5e3](https://github.com/craft-native/craft/commit/358a5e3)) _(by glennmichael123)_ ([#497](https://github.com/craft-native/craft/issues/497))
- **android**: do not call a notification scheduled or cancelled when its write failed ([6bbd4ab](https://github.com/craft-native/craft/commit/6bbd4ab)) _(by glennmichael123)_
- **ios**: keep storage listing and clearing when one stored value is damaged ([8e6dafc](https://github.com/craft-native/craft/commit/8e6dafc)) _(by glennmichael123)_
- **android**: stop a sound whatever fade audio.stop was given ([ba1f67d](https://github.com/craft-native/craft/commit/ba1f67d)) _(by glennmichael123)_
- refuse a files.write whose name or contents are not strings, on every host ([741b069](https://github.com/craft-native/craft/commit/741b069)) _(by glennmichael123)_
- describe a link whatever its sender wrote, instead of closing the app ([b4207c2](https://github.com/craft-native/craft/commit/b4207c2)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: split the 697-line navigation UI case into the five journeys it contained ([2e913a4](https://github.com/craft-native/craft/commit/2e913a4)) _(by glennmichael123)_ ([#505](https://github.com/craft-native/craft/issues/505))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.497...v0.0.498)

## 🚀 Features

- **ios**: give grouped floating actions Maps' spacing and an on state ([2f16b71](https://github.com/craft-native/craft/commit/2f16b71)) _(by Chris Breuer)_
- **ios**: draw grouped floating-action symbols at 15 points ([d2de2bd](https://github.com/craft-native/craft/commit/d2de2bd)) _(by glennmichael123)_
- **ios**: draw grouped floating-action symbols at 17 points ([4e89506](https://github.com/craft-native/craft/commit/4e89506)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **android**: roll back a host's open transaction when the host closes ([8a5ede8](https://github.com/craft-native/craft/commit/8a5ede8)) _(by glennmichael123)_
- **android**: count a background script's frames from its own first frame ([b32a3de](https://github.com/craft-native/craft/commit/b32a3de)) _(by glennmichael123)_ ([#395](https://github.com/craft-native/craft/issues/395))
- roll back a transaction whose screen closed before finishing it ([ff8b589](https://github.com/craft-native/craft/commit/ff8b589)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **svelte**: build the adapter against a floor with no known advisory ([9d321a1](https://github.com/craft-native/craft/commit/9d321a1)) _(by glennmichael123)_ ([#399](https://github.com/craft-native/craft/issues/399))
- **android**: keep what is broadcast to an isolate before its prelude runs ([ec7fea7](https://github.com/craft-native/craft/commit/ec7fea7)) _(by glennmichael123)_ ([#507](https://github.com/craft-native/craft/issues/507))

## 🧪 Tests

- **android**: broadcast into the window before a new screen's prelude runs ([20c6722](https://github.com/craft-native/craft/commit/20c6722)) _(by glennmichael123)_
- **android**: stall the readiness probe by count, not by a file the emulator is racing to create ([7e802f4](https://github.com/craft-native/craft/commit/7e802f4)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.496...v0.0.497)

## 🚀 Features

- **ios**: draw grouped floating actions as one glass control ([04a865e](https://github.com/craft-native/craft/commit/04a865e)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.492...v0.0.496)

## 🐛 Bug Fixes

- **toolchain**: prefer locked local Zig on every host ([b71af5b](https://github.com/craft-native/craft/commit/b71af5b)) _(by Chris Breuer)_
- **release**: preserve version and preview arguments in the runner ([029fbac](https://github.com/craft-native/craft/commit/029fbac)) _(by Chris Breuer)_
- **release**: rehearse CI deadline guards before tagging ([e71e1a5](https://github.com/craft-native/craft/commit/e71e1a5)) _(by Chris Breuer)_
- **release**: wait for verified publication from release commands ([d2f2a6e](https://github.com/craft-native/craft/commit/d2f2a6e)) _(by Chris Breuer)_
- **release**: verify public npm archives after upload acceptance ([d60edfe](https://github.com/craft-native/craft/commit/d60edfe)) _(by Chris Breuer)_

## 🧹 Chores

- release v0.0.495 ([ffa2bfc](https://github.com/craft-native/craft/commit/ffa2bfc)) _(by Chris Breuer)_
- release v0.0.494 ([28e1eda](https://github.com/craft-native/craft/commit/28e1eda)) _(by Chris Breuer)_
- release v0.0.493 ([13c381a](https://github.com/craft-native/craft/commit/13c381a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.492...v0.0.495)

## 🐛 Bug Fixes

- **release**: preserve version and preview arguments in the runner ([029fbac](https://github.com/craft-native/craft/commit/029fbac)) _(by Chris Breuer)_
- **release**: rehearse CI deadline guards before tagging ([e71e1a5](https://github.com/craft-native/craft/commit/e71e1a5)) _(by Chris Breuer)_
- **release**: wait for verified publication from release commands ([d2f2a6e](https://github.com/craft-native/craft/commit/d2f2a6e)) _(by Chris Breuer)_
- **release**: verify public npm archives after upload acceptance ([d60edfe](https://github.com/craft-native/craft/commit/d60edfe)) _(by Chris Breuer)_

## 🧹 Chores

- release v0.0.494 ([28e1eda](https://github.com/craft-native/craft/commit/28e1eda)) _(by Chris Breuer)_
- release v0.0.493 ([13c381a](https://github.com/craft-native/craft/commit/13c381a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.492...v0.0.494)

## 🐛 Bug Fixes

- **release**: rehearse CI deadline guards before tagging ([e71e1a5](https://github.com/craft-native/craft/commit/e71e1a5)) _(by Chris Breuer)_
- **release**: wait for verified publication from release commands ([d2f2a6e](https://github.com/craft-native/craft/commit/d2f2a6e)) _(by Chris Breuer)_
- **release**: verify public npm archives after upload acceptance ([d60edfe](https://github.com/craft-native/craft/commit/d60edfe)) _(by Chris Breuer)_

## 🧹 Chores

- release v0.0.493 ([13c381a](https://github.com/craft-native/craft/commit/13c381a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.492...v0.0.493)

## 🐛 Bug Fixes

- **release**: wait for verified publication from release commands ([d2f2a6e](https://github.com/craft-native/craft/commit/d2f2a6e)) _(by Chris Breuer)_
- **release**: verify public npm archives after upload acceptance ([d60edfe](https://github.com/craft-native/craft/commit/d60edfe)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.491...v0.0.492)

## 🚀 Features

- **ios**: share native glass across floating action groups ([829862a](https://github.com/craft-native/craft/commit/829862a)) _(by Chris Breuer)_
- **android**: group floating actions above native tabs ([4f90c9f](https://github.com/craft-native/craft/commit/4f90c9f)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: keep floating buttons out of the system accessory shelf ([54d3235](https://github.com/craft-native/craft/commit/54d3235)) _(by Chris Breuer)_
- **ios**: use a visible messaging symbol in floating chrome ([07fcfc5](https://github.com/craft-native/craft/commit/07fcfc5)) _(by Chris Breuer)_
- **ci**: bootstrap the Pantry availability receipt job ([9b88ac1](https://github.com/craft-native/craft/commit/9b88ac1)) _(by Chris Breuer)_ ([#454](https://github.com/craft-native/craft/issues/454))
- **android**: refuse a secure-storage write that did not reach the disk ([e6d60ed](https://github.com/craft-native/craft/commit/e6d60ed)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **android**: check a download's length instead of trusting the connection ([5ae7045](https://github.com/craft-native/craft/commit/5ae7045)) _(by glennmichael123)_ ([#397](https://github.com/craft-native/craft/issues/397))
- hold the Electron benchmark to a clean floor instead of a literal ([be806b6](https://github.com/craft-native/craft/commit/be806b6)) _(by glennmichael123)_ ([#399](https://github.com/craft-native/craft/issues/399))
- **android**: seed a new screen with a checkpoint that is not on disk yet ([cd67475](https://github.com/craft-native/craft/commit/cd67475)) _(by glennmichael123)_ ([#507](https://github.com/craft-native/craft/issues/507), [#396](https://github.com/craft-native/craft/issues/396))
- read files.write base64 as atob does on both native hosts ([cbb9d91](https://github.com/craft-native/craft/commit/cbb9d91)) _(by glennmichael123)_ ([#397](https://github.com/craft-native/craft/issues/397))
- **android**: answer a kept download with ok, as the other hosts do ([6f1ea30](https://github.com/craft-native/craft/commit/6f1ea30)) _(by glennmichael123)_ ([#397](https://github.com/craft-native/craft/issues/397))
- **android**: resume a sound at the volume that was asked for ([019e5ed](https://github.com/craft-native/craft/commit/019e5ed)) _(by glennmichael123)_ ([#397](https://github.com/craft-native/craft/issues/397))
- require a budget on tests that spawn through an imported function ([37c47fb](https://github.com/craft-native/craft/commit/37c47fb)) _(by glennmichael123)_ ([#506](https://github.com/craft-native/craft/issues/506))
- **benchmarks**: declare the electron floor the lockfile already resolves ([56e0f8d](https://github.com/craft-native/craft/commit/56e0f8d)) _(by glennmichael123)_ ([#399](https://github.com/craft-native/craft/issues/399))
- **ios**: settle every driver tap, not only the boolean tapid branch ([b147390](https://github.com/craft-native/craft/commit/b147390)) _(by glennmichael123)_ ([#449](https://github.com/craft-native/craft/issues/449))
- **ios**: stop the upload cancellation test racing loopback buffering ([44379ef](https://github.com/craft-native/craft/commit/44379ef)) _(by glennmichael123)_ ([#506](https://github.com/craft-native/craft/issues/506))

## 🧪 Tests

- declare a budget on package tests that spawn through an imported function ([938c25b](https://github.com/craft-native/craft/commit/938c25b)) _(by glennmichael123)_ ([#506](https://github.com/craft-native/craft/issues/506))

## 🤖 Continuous Integration

- cap the release jobs and put release.yml under the hang-guard rule ([b76b600](https://github.com/craft-native/craft/commit/b76b600)) _(by glennmichael123)_ ([#504](https://github.com/craft-native/craft/issues/504))
- cap the remaining workflows and derive the hang-guard rule from the directory ([7b60c75](https://github.com/craft-native/craft/commit/7b60c75)) _(by glennmichael123)_ ([#504](https://github.com/craft-native/craft/issues/504))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.490...v0.0.491)

## 🐛 Bug Fixes

- **ios**: stop re-querying the Metal status element while waiting on it ([0b28dc2](https://github.com/craft-native/craft/commit/0b28dc2)) _(by glennmichael123)_ ([#452](https://github.com/craft-native/craft/issues/452))
- derive a spawning test from its imports instead of a list of names ([4f725dd](https://github.com/craft-native/craft/commit/4f725dd)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))
- **svelte**: build the adapter against the major its peer range offers ([beb761d](https://github.com/craft-native/craft/commit/beb761d)) _(by glennmichael123)_
- keep test files out of the published declaration builds ([c08554d](https://github.com/craft-native/craft/commit/c08554d)) _(by glennmichael123)_
- **ios**: recover the audio the media server takes away when it restarts ([b617543](https://github.com/craft-native/craft/commit/b617543)) _(by glennmichael123)_
- **ios**: say where a slow voice-file deletion spent its wait ([829a7e7](https://github.com/craft-native/craft/commit/829a7e7)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))
- **svelte**: let consumers reach the Svelte majors that carry the fixes ([ba5cb82](https://github.com/craft-native/craft/commit/ba5cb82)) _(by glennmichael123)_ ([#399](https://github.com/craft-native/craft/issues/399))
- **android**: refuse the snapshot payloads UIKit refuses ([5a14a17](https://github.com/craft-native/craft/commit/5a14a17)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **android**: start a multiline field's text at the top of its box ([45a749d](https://github.com/craft-native/craft/commit/45a749d)) _(by glennmichael123)_ ([#502](https://github.com/craft-native/craft/issues/502), [#501](https://github.com/craft-native/craft/issues/501))
- **ios**: aim the switch gesture at a control that has stopped moving ([d024df0](https://github.com/craft-native/craft/commit/d024df0)) _(by glennmichael123)_ ([#449](https://github.com/craft-native/craft/issues/449))
- **mobile-e2e**: keep the launch log while the window still exists ([0e7a796](https://github.com/craft-native/craft/commit/0e7a796)) _(by glennmichael123)_ ([#450](https://github.com/craft-native/craft/issues/450))
- **package**: eject the installer image by its device, not its mount point ([0fd6185](https://github.com/craft-native/craft/commit/0fd6185)) _(by Chris Breuer)_
- **ios**: delete a cancelled recording at user-initiated priority ([7036d78](https://github.com/craft-native/craft/commit/7036d78)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: say what was observed when the voice removal misses its bound ([0fd35fc](https://github.com/craft-native/craft/commit/0fd35fc)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))
- run the snapshot JSON contract where CI can actually reach it ([e02fd3f](https://github.com/craft-native/craft/commit/e02fd3f)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396), [#450](https://github.com/craft-native/craft/issues/450), [#494](https://github.com/craft-native/craft/issues/494))

## 🤖 Continuous Integration

- give every gate job a hang guard so one wedged job cannot hold main ([239fd82](https://github.com/craft-native/craft/commit/239fd82)) _(by glennmichael123)_ ([#447](https://github.com/craft-native/craft/issues/447))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.489...v0.0.490)

## 🚀 Features

- **native**: let a navigation bar button open a native menu ([e082553](https://github.com/craft-native/craft/commit/e082553)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **native**: let a chart reading always be put away ([6a45ad9](https://github.com/craft-native/craft/commit/6a45ad9)) _(by Chris Breuer)_
- **ios**: do not force the controller's view while it is being deallocated ([833f794](https://github.com/craft-native/craft/commit/833f794)) _(by glennmichael123)_ ([#497](https://github.com/craft-native/craft/issues/497))
- **scripts**: bind registry bytes to the release's own, and correct how they get there ([dbb0789](https://github.com/craft-native/craft/commit/dbb0789)) _(by glennmichael123)_ ([#454](https://github.com/craft-native/craft/issues/454))
- **ios**: start a multiline placeholder at the top of its field ([260fe7d](https://github.com/craft-native/craft/commit/260fe7d)) _(by glennmichael123)_ ([#501](https://github.com/craft-native/craft/issues/501))

## 🧪 Tests

- **android**: prove a rejected SDK download is actually described ([477c871](https://github.com/craft-native/craft/commit/477c871)) _(by glennmichael123)_ ([#451](https://github.com/craft-native/craft/issues/451))
- **ios**: report the status label a failed Metal acknowledgement read ([44b4b89](https://github.com/craft-native/craft/commit/44b4b89)) _(by glennmichael123)_ ([#452](https://github.com/craft-native/craft/issues/452))

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.488...v0.0.489)

## 🚀 Features

- **android**: resolve the auth gate before the first screen is built ([289961d](https://github.com/craft-native/craft/commit/289961d)) _(by glennmichael123)_ ([#499](https://github.com/craft-native/craft/issues/499))

## 🐛 Bug Fixes

- **ios**: let a configured fontFamily reach a screen's own text ([0b52362](https://github.com/craft-native/craft/commit/0b52362)) _(by glennmichael123)_ ([#500](https://github.com/craft-native/craft/issues/500))
- **zig**: mirror nativeGate into the iOS config validator ([fddea11](https://github.com/craft-native/craft/commit/fddea11)) _(by glennmichael123)_

## 📚 Documentation

- **zig**: record what the Vulkan extent policy is a policy against ([75978ff](https://github.com/craft-native/craft/commit/75978ff)) _(by glennmichael123)_ ([#435](https://github.com/craft-native/craft/issues/435))

## 🧪 Tests

- hold the two builders to the same nativeGate rules ([7523991](https://github.com/craft-native/craft/commit/7523991)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.487...v0.0.488)

## 🚀 Features

- **ios**: resolve an auth gate before the first frame is built ([b6593fe](https://github.com/craft-native/craft/commit/b6593fe)) _(by glennmichael123)_ ([#499](https://github.com/craft-native/craft/issues/499))
- **types**: declare craft.navigation.setOptions and its options ([dbe5d5e](https://github.com/craft-native/craft/commit/dbe5d5e)) _(by glennmichael123)_ ([#493](https://github.com/craft-native/craft/issues/493), [#489](https://github.com/craft-native/craft/issues/489))

## 🐛 Bug Fixes

- **ios**: draw the solid switch thumb as the pill iOS 26 draws ([1bbd8a0](https://github.com/craft-native/craft/commit/1bbd8a0)) _(by glennmichael123)_ ([#498](https://github.com/craft-native/craft/issues/498), [#416](https://github.com/craft-native/craft/issues/416))
- **ios**: let a screen's keyboard go when the screen does ([cff004f](https://github.com/craft-native/craft/commit/cff004f)) _(by glennmichael123)_ ([#497](https://github.com/craft-native/craft/issues/497))
- **android**: tell an empty recording apart from one that could not be read ([6c05be5](https://github.com/craft-native/craft/commit/6c05be5)) _(by glennmichael123)_ ([#496](https://github.com/craft-native/craft/issues/496))
- **ios**: hide the tab bar on push, as Android already did ([d4badd3](https://github.com/craft-native/craft/commit/d4badd3)) _(by glennmichael123)_ ([#493](https://github.com/craft-native/craft/issues/493))
- **types**: declare the craft.* members the native shims install ([cafebdb](https://github.com/craft-native/craft/commit/cafebdb)) _(by glennmichael123)_ ([#489](https://github.com/craft-native/craft/issues/489), [#396](https://github.com/craft-native/craft/issues/396))
- let the colon reach the host that already accepted it ([30b2688](https://github.com/craft-native/craft/commit/30b2688)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **types**: declare the error codes the native hosts actually emit ([3e59e59](https://github.com/craft-native/craft/commit/3e59e59)) _(by glennmichael123)_ ([#397](https://github.com/craft-native/craft/issues/397))
- **ios**: tell readers to re-read after a failed checkpoint write ([7230353](https://github.com/craft-native/craft/commit/7230353)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **android**: accept the same snapshot names UIKit does ([264859d](https://github.com/craft-native/craft/commit/264859d)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **android**: report scroll geometry in the same units as iOS ([acb96ca](https://github.com/craft-native/craft/commit/acb96ca)) _(by glennmichael123)_ ([#395](https://github.com/craft-native/craft/issues/395))
- **android**: give requestAnimationFrame the same epoch as iOS and the web ([a0733d3](https://github.com/craft-native/craft/commit/a0733d3)) _(by glennmichael123)_ ([#395](https://github.com/craft-native/craft/issues/395))
- **ios**: let the Swift hybrid probe compile, recovering seven dead tests ([ee613b0](https://github.com/craft-native/craft/commit/ee613b0)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))
- **types**: say that the chrome surface is iOS only ([d9d8f2d](https://github.com/craft-native/craft/commit/d9d8f2d)) _(by glennmichael123)_
- make the starved-versus-stalled evidence work where it is used ([d4e9707](https://github.com/craft-native/craft/commit/d4e9707)) _(by glennmichael123)_ ([#447](https://github.com/craft-native/craft/issues/447), [#490](https://github.com/craft-native/craft/issues/490))
- **android**: document every navigation option the chrome actually reads ([b8d11e3](https://github.com/craft-native/craft/commit/b8d11e3)) _(by glennmichael123)_ ([#489](https://github.com/craft-native/craft/issues/489), [#493](https://github.com/craft-native/craft/issues/493))

## 🧪 Tests

- **android**: check the tab bar actually moves on push ([5d4821a](https://github.com/craft-native/craft/commit/5d4821a)) _(by glennmichael123)_ ([#493](https://github.com/craft-native/craft/issues/493))
- **ios**: guard the video fixture on silence rather than a wall clock ([745aaa5](https://github.com/craft-native/craft/commit/745aaa5)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490), [#447](https://github.com/craft-native/craft/issues/447))
- **android**: check the snapshot name rule in Kotlin's own regex engine ([1e858e6](https://github.com/craft-native/craft/commit/1e858e6)) _(by glennmichael123)_ ([#396](https://github.com/craft-native/craft/issues/396))
- let the orphan and provenance globs see nested files ([b7898a1](https://github.com/craft-native/craft/commit/b7898a1)) _(by glennmichael123)_
- derive the rule that a spawning test or hook declares its budget ([027c30b](https://github.com/craft-native/craft/commit/027c30b)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))
- give the scripts tests that spawn real processes a budget ([a764d18](https://github.com/craft-native/craft/commit/a764d18)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))
- keep sliced regions bounded instead of running to the end of the file ([2fb38f0](https://github.com/craft-native/craft/commit/2fb38f0)) _(by glennmichael123)_
- **android**: make the diagnostic reaping test say what it saw ([863a7e7](https://github.com/craft-native/craft/commit/863a7e7)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490))
- stop pinning the Android navigation option list's wording ([60a9a61](https://github.com/craft-native/craft/commit/60a9a61)) _(by glennmichael123)_
- **release**: read the published Pantry platforms off the job that publishes them ([f4c49ed](https://github.com/craft-native/craft/commit/f4c49ed)) _(by glennmichael123)_ ([#454](https://github.com/craft-native/craft/issues/454))
- derive the rule that a test must outlast its own deadlines ([dda9e9b](https://github.com/craft-native/craft/commit/dda9e9b)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490), [#447](https://github.com/craft-native/craft/issues/447))
- let bounded commands outlive the tests that assert them ([d7987c1](https://github.com/craft-native/craft/commit/d7987c1)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490), [#447](https://github.com/craft-native/craft/issues/447))

## 🤖 Continuous Integration

- move the last workflow off the Pantry CLI that loses releases ([56cba8a](https://github.com/craft-native/craft/commit/56cba8a)) _(by glennmichael123)_ ([#491](https://github.com/craft-native/craft/issues/491), [#454](https://github.com/craft-native/craft/issues/454), [#489](https://github.com/craft-native/craft/issues/489), [#493](https://github.com/craft-native/craft/issues/493), [#494](https://github.com/craft-native/craft/issues/494), [#488](https://github.com/craft-native/craft/issues/488))
- run the Darwin-gated tests on a Mac ([0f6d7a1](https://github.com/craft-native/craft/commit/0f6d7a1)) _(by glennmichael123)_ ([#494](https://github.com/craft-native/craft/issues/494))

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.486...v0.0.487)

## 🐛 Bug Fixes

- preserve scalar values in Android selectors ([7e355a0](https://github.com/craft-native/craft/commit/7e355a0)) _(by Chris Breuer)_
- render shared iOS selectors as compact native menus ([e5b609d](https://github.com/craft-native/craft/commit/e5b609d)) _(by Chris Breuer)_

## 🧪 Tests

- cover compact selector menus across native hosts ([2f5c97b](https://github.com/craft-native/craft/commit/2f5c97b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.485...v0.0.486)

## 🐛 Bug Fixes

- improve native chart readout contrast across appearances ([0a812f4](https://github.com/craft-native/craft/commit/0a812f4)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.484...v0.0.485)

## 🚀 Features

- inspect native charts with touch and accessible reading controls ([b6ed769](https://github.com/craft-native/craft/commit/b6ed769)) _(by Chris Breuer)_

## 🧪 Tests

- verify native chart scrubbing and page scroll gestures ([557e0be](https://github.com/craft-native/craft/commit/557e0be)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.483...v0.0.484)

## 🐛 Bug Fixes

- resolve action sheet cancel controls outside the sheet node ([06361d1](https://github.com/craft-native/craft/commit/06361d1)) _(by Chris Breuer)_
- dismiss native prompts without activating body controls ([df9c30d](https://github.com/craft-native/craft/commit/df9c30d)) _(by Chris Breuer)_

## 🧪 Tests

- verify actionable prompt dismissal without body fallback ([270b90f](https://github.com/craft-native/craft/commit/270b90f)) _(by Chris Breuer)_
- stress picker retries across three screen replacements ([9de6b00](https://github.com/craft-native/craft/commit/9de6b00)) _(by Chris Breuer)_
- identify the document picker retry event boundary ([54d3229](https://github.com/craft-native/craft/commit/54d3229)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.482...v0.0.483)

## 🐛 Bug Fixes

- compose solid navigation with native scroll edge on iOS 26 ([3d07141](https://github.com/craft-native/craft/commit/3d07141)) _(by Chris Breuer)_
- avoid duplicate scroll-edge backdrops under opaque bars ([0973bc1](https://github.com/craft-native/craft/commit/0973bc1)) _(by Chris Breuer)_
- create complete appearances for solid navigation bars ([a09d3e2](https://github.com/craft-native/craft/commit/a09d3e2)) _(by Chris Breuer)_
- preserve navigation appearance when copying bar styles ([593cad1](https://github.com/craft-native/craft/commit/593cad1)) _(by Chris Breuer)_
- synchronize expanded navigation title strings ([96e7aa5](https://github.com/craft-native/craft/commit/96e7aa5)) _(by Chris Breuer)_

## 🧪 Tests

- verify platform-native solid navigation backgrounds ([153f13d](https://github.com/craft-native/craft/commit/153f13d)) _(by Chris Breuer)_
- isolate refresh and material title painting ([f082b06](https://github.com/craft-native/craft/commit/f082b06)) _(by Chris Breuer)_
- replace the bare title probe with hosted compositor coverage ([7b046d5](https://github.com/craft-native/craft/commit/7b046d5)) _(by Chris Breuer)_
- capture solid large titles through the actual hosted shell ([0d90884](https://github.com/craft-native/craft/commit/0d90884)) _(by Chris Breuer)_
- use current Swift heading diagnostics before first render ([f93d109](https://github.com/craft-native/craft/commit/f93d109)) _(by Chris Breuer)_
- keep heading pixel coverage scoped to navigation ([4b40053](https://github.com/craft-native/craft/commit/4b40053)) _(by Chris Breuer)_
- make heading pixel byte order explicit ([a80667f](https://github.com/craft-native/craft/commit/a80667f)) _(by Chris Breuer)_
- verify solid navigation titles paint visible text ([42afe3e](https://github.com/craft-native/craft/commit/42afe3e)) _(by Chris Breuer)_

## 🧹 Chores

- align release gates with the published Pantry installer ([8993ee4](https://github.com/craft-native/craft/commit/8993ee4)) _(by Chris Breuer)_
- adopt the verified public POSIX Git toolchain ([d86a27f](https://github.com/craft-native/craft/commit/d86a27f)) _(by Chris Breuer)_

## ⏪ Reverts

- remove unproven expanded title synchronization ([3c2def4](https://github.com/craft-native/craft/commit/3c2def4)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.481...v0.0.482)

## 🐛 Bug Fixes

- preserve native accessibility container identity and children ([c0ea16f](https://github.com/craft-native/craft/commit/c0ea16f)) _(by Chris Breuer)_
- retain visible native leaf views beside overflow controls ([a50a39b](https://github.com/craft-native/craft/commit/a50a39b)) _(by Chris Breuer)_
- preserve native segmented option accessibility identities ([a2df9d8](https://github.com/craft-native/craft/commit/a2df9d8)) _(by Chris Breuer)_
- expose real accessibility descendants through overflow wrappers ([1bd870a](https://github.com/craft-native/craft/commit/1bd870a)) _(by Chris Breuer)_
- retain ordinary accessibility containers beside overflow actions ([73b299e](https://github.com/craft-native/craft/commit/73b299e)) _(by Chris Breuer)_
- preserve real controls across empty accessibility wrappers ([0d98ea0](https://github.com/craft-native/craft/commit/0d98ea0)) _(by Chris Breuer)_
- expose floating actions through empty native wrappers ([648bdee](https://github.com/craft-native/craft/commit/648bdee)) _(by Chris Breuer)_

## 🧪 Tests

- cover accessibility of floating overflow actions ([e4b6422](https://github.com/craft-native/craft/commit/e4b6422)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.480...v0.0.481)

## 🐛 Bug Fixes

- preserve directory space in the floating menu fixture ([f1ba650](https://github.com/craft-native/craft/commit/f1ba650)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.475...v0.0.480)

## 🚀 Features

- open compact menus from floating companion actions ([e3c120a](https://github.com/craft-native/craft/commit/e3c120a)) _(by Chris Breuer)_
- **android**: report progress for native multipart uploads ([fae87f4](https://github.com/craft-native/craft/commit/fae87f4)) _(by Chris Breuer)_
- **ios**: report upload bytes and cancel owned transfers ([35bf6bb](https://github.com/craft-native/craft/commit/35bf6bb)) _(by Chris Breuer)_
- **fixtures**: tell a starved command apart from a stalled one ([d0a978c](https://github.com/craft-native/craft/commit/d0a978c)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490), [#447](https://github.com/craft-native/craft/issues/447))
- **android**: identify what the vendor sent when provisioning rejects it ([6530c6d](https://github.com/craft-native/craft/commit/6530c6d)) _(by glennmichael123)_ ([#451](https://github.com/craft-native/craft/issues/451))
- **android**: keep branded navigation titles readable per screen ([d8acd5b](https://github.com/craft-native/craft/commit/d8acd5b)) _(by Chris Breuer)_
- **ios**: support per-screen navigation title contrast ([a70709e](https://github.com/craft-native/craft/commit/a70709e)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **android**: preserve trailing completion callbacks ([ec52e9e](https://github.com/craft-native/craft/commit/ec52e9e)) _(by Chris Breuer)_
- **test**: check the documented option list by membership, not wording ([76f0933](https://github.com/craft-native/craft/commit/76f0933)) _(by glennmichael123)_
- **android**: keep the cancellation reason when cleanup also fails ([6a836b6](https://github.com/craft-native/craft/commit/6a836b6)) _(by glennmichael123)_

## 📚 Documentation

- **ios**: name every navigation option the bridge actually accepts ([9cafe06](https://github.com/craft-native/craft/commit/9cafe06)) _(by glennmichael123)_ ([#489](https://github.com/craft-native/craft/issues/489))

## 🧪 Tests

- exercise floating menus on both native hosts ([b0100ae](https://github.com/craft-native/craft/commit/b0100ae)) _(by Chris Breuer)_
- **ios**: stop pinning explanatory comments that code already proves ([15be601](https://github.com/craft-native/craft/commit/15be601)) _(by glennmichael123)_
- align native upload and navigation capability contracts ([afb485d](https://github.com/craft-native/craft/commit/afb485d)) _(by Chris Breuer)_
- **ci**: derive the gate coverage checks instead of spot-checking them ([ecc1524](https://github.com/craft-native/craft/commit/ecc1524)) _(by glennmichael123)_

## 🤖 Continuous Integration

- run each action at one major version, and keep it that way ([f33fffb](https://github.com/craft-native/craft/commit/f33fffb)) _(by glennmichael123)_
- ask Pantry for the declared Bun, not the one left behind ([e17771e](https://github.com/craft-native/craft/commit/e17771e)) _(by glennmichael123)_
- run the three scripts tests that ran nowhere ([b58d243](https://github.com/craft-native/craft/commit/b58d243)) _(by glennmichael123)_
- pin every setup-bun step, not the five the contract listed ([f3248d1](https://github.com/craft-native/craft/commit/f3248d1)) _(by glennmichael123)_

## 🧹 Chores

- release v0.0.479 ([e9a9668](https://github.com/craft-native/craft/commit/e9a9668)) _(by Chris Breuer)_
- release v0.0.478 ([c5967d8](https://github.com/craft-native/craft/commit/c5967d8)) _(by Chris Breuer)_
- release v0.0.477 ([e9a4c0f](https://github.com/craft-native/craft/commit/e9a4c0f)) _(by glennmichael123)_
- release v0.0.476 ([6102074](https://github.com/craft-native/craft/commit/6102074)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.478...v0.0.479)

## 🐛 Bug Fixes

- **android**: preserve trailing completion callbacks ([ec52e9e](https://github.com/craft-native/craft/commit/ec52e9e)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.477...v0.0.478)

## 🚀 Features

- **android**: report progress for native multipart uploads ([fae87f4](https://github.com/craft-native/craft/commit/fae87f4)) _(by Chris Breuer)_
- **ios**: report upload bytes and cancel owned transfers ([35bf6bb](https://github.com/craft-native/craft/commit/35bf6bb)) _(by Chris Breuer)_

## 🧪 Tests

- align native upload and navigation capability contracts ([afb485d](https://github.com/craft-native/craft/commit/afb485d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.476...v0.0.477)

## 🚀 Features

- **fixtures**: tell a starved command apart from a stalled one ([d0a978c](https://github.com/craft-native/craft/commit/d0a978c)) _(by glennmichael123)_ ([#490](https://github.com/craft-native/craft/issues/490), [#447](https://github.com/craft-native/craft/issues/447))
- **android**: identify what the vendor sent when provisioning rejects it ([6530c6d](https://github.com/craft-native/craft/commit/6530c6d)) _(by glennmichael123)_ ([#451](https://github.com/craft-native/craft/issues/451))

## 🐛 Bug Fixes

- **test**: check the documented option list by membership, not wording ([76f0933](https://github.com/craft-native/craft/commit/76f0933)) _(by glennmichael123)_
- **android**: keep the cancellation reason when cleanup also fails ([6a836b6](https://github.com/craft-native/craft/commit/6a836b6)) _(by glennmichael123)_

## 📚 Documentation

- **ios**: name every navigation option the bridge actually accepts ([9cafe06](https://github.com/craft-native/craft/commit/9cafe06)) _(by glennmichael123)_ ([#489](https://github.com/craft-native/craft/issues/489))

## 🧪 Tests

- **ci**: derive the gate coverage checks instead of spot-checking them ([ecc1524](https://github.com/craft-native/craft/commit/ecc1524)) _(by glennmichael123)_

## 🤖 Continuous Integration

- run each action at one major version, and keep it that way ([f33fffb](https://github.com/craft-native/craft/commit/f33fffb)) _(by glennmichael123)_
- ask Pantry for the declared Bun, not the one left behind ([e17771e](https://github.com/craft-native/craft/commit/e17771e)) _(by glennmichael123)_
- run the three scripts tests that ran nowhere ([b58d243](https://github.com/craft-native/craft/commit/b58d243)) _(by glennmichael123)_
- pin every setup-bun step, not the five the contract listed ([f3248d1](https://github.com/craft-native/craft/commit/f3248d1)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.475...v0.0.476)

## 🚀 Features

- **android**: keep branded navigation titles readable per screen ([d8acd5b](https://github.com/craft-native/craft/commit/d8acd5b)) _(by Chris Breuer)_
- **ios**: support per-screen navigation title contrast ([a70709e](https://github.com/craft-native/craft/commit/a70709e)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.471...v0.0.475)

## 🚀 Features

- **mobile**: render companion actions beside the floating inbox ([80dabad](https://github.com/craft-native/craft/commit/80dabad)) _(by Chris Breuer)_
- **release**: record what the binaries registry actually serves ([9cc2c26](https://github.com/craft-native/craft/commit/9cc2c26)) _(by glennmichael123)_ ([#454](https://github.com/craft-native/craft/issues/454))

## 🐛 Bug Fixes

- **ios**: stop refusing anchors the real hold would have contained ([29746b8](https://github.com/craft-native/craft/commit/29746b8)) _(by glennmichael123)_
- **ios**: keep a destructive sheet's Cancel on the phone ([5f8bd67](https://github.com/craft-native/craft/commit/5f8bd67)) _(by glennmichael123)_
- **ios**: stop the baseline screenshot widening the first-frame bracket ([dd329a2](https://github.com/craft-native/craft/commit/dd329a2)) _(by glennmichael123)_
- **ios**: reject a first-frame anchor no hold could contain ([9398606](https://github.com/craft-native/craft/commit/9398606)) _(by glennmichael123)_ ([#486](https://github.com/craft-native/craft/issues/486))
- **ios**: publish a native switch value every reader can read ([793b648](https://github.com/craft-native/craft/commit/793b648)) _(by glennmichael123)_ ([#464](https://github.com/craft-native/craft/issues/464))
- **packaging**: retain disk-image lifecycle failure evidence ([94cd39e](https://github.com/craft-native/craft/commit/94cd39e)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: tap a system picker's Cancel once it can take the tap ([fcd0909](https://github.com/craft-native/craft/commit/fcd0909)) _(by glennmichael123)_

## 🤖 Continuous Integration

- make a pinned installer's version comment answerable ([f353b22](https://github.com/craft-native/craft/commit/f353b22)) _(by glennmichael123)_
- take the released Pantry installer in every workflow ([5e57b60](https://github.com/craft-native/craft/commit/5e57b60)) _(by glennmichael123)_

## 🧹 Chores

- release v0.0.474 ([23f4385](https://github.com/craft-native/craft/commit/23f4385)) _(by glennmichael123)_
- release v0.0.473 ([137fee4](https://github.com/craft-native/craft/commit/137fee4)) _(by glennmichael123)_
- release v0.0.472 ([b36c52c](https://github.com/craft-native/craft/commit/b36c52c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.473...v0.0.474)

## 🚀 Features

- **release**: record what the binaries registry actually serves ([9cc2c26](https://github.com/craft-native/craft/commit/9cc2c26)) _(by glennmichael123)_ ([#454](https://github.com/craft-native/craft/issues/454))

## 🐛 Bug Fixes

- **ios**: stop refusing anchors the real hold would have contained ([29746b8](https://github.com/craft-native/craft/commit/29746b8)) _(by glennmichael123)_
- **ios**: keep a destructive sheet's Cancel on the phone ([5f8bd67](https://github.com/craft-native/craft/commit/5f8bd67)) _(by glennmichael123)_
- **ios**: stop the baseline screenshot widening the first-frame bracket ([dd329a2](https://github.com/craft-native/craft/commit/dd329a2)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.472...v0.0.473)

## 🐛 Bug Fixes

- **ios**: reject a first-frame anchor no hold could contain ([9398606](https://github.com/craft-native/craft/commit/9398606)) _(by glennmichael123)_ ([#486](https://github.com/craft-native/craft/issues/486))
- **ios**: publish a native switch value every reader can read ([793b648](https://github.com/craft-native/craft/commit/793b648)) _(by glennmichael123)_ ([#464](https://github.com/craft-native/craft/issues/464))

## 🧪 Tests

- **ios**: tap a system picker's Cancel once it can take the tap ([fcd0909](https://github.com/craft-native/craft/commit/fcd0909)) _(by glennmichael123)_

## 🤖 Continuous Integration

- make a pinned installer's version comment answerable ([f353b22](https://github.com/craft-native/craft/commit/f353b22)) _(by glennmichael123)_
- take the released Pantry installer in every workflow ([5e57b60](https://github.com/craft-native/craft/commit/5e57b60)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.471...v0.0.472)

## 🐛 Bug Fixes

- **packaging**: retain disk-image lifecycle failure evidence ([94cd39e](https://github.com/craft-native/craft/commit/94cd39e)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.470...v0.0.471)

## 🐛 Bug Fixes

- **ios**: preserve the single-line input clipping viewport ([2230624](https://github.com/craft-native/craft/commit/2230624)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: observe consent values within their existing deadline ([e97d701](https://github.com/craft-native/craft/commit/e97d701)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.469...v0.0.470)

## 🧪 Tests

- **ios**: defer skipped Swift probes until suite setup ([aca5e4a](https://github.com/craft-native/craft/commit/aca5e4a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.468...v0.0.469)

## 🐛 Bug Fixes

- **ios**: keep browser test gestures inside page content ([df43b8a](https://github.com/craft-native/craft/commit/df43b8a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.467...v0.0.468)

## 🐛 Bug Fixes

- **ios**: open frame traces in fresh cache directories ([504c622](https://github.com/craft-native/craft/commit/504c622)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.466...v0.0.467)

## 🧪 Tests

- **ios**: grant cache ownership before marker photo rendering ([dc6fe24](https://github.com/craft-native/craft/commit/dc6fe24)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.465...v0.0.466)

## 🐛 Bug Fixes

- **ios**: keep long input values on a single line ([a9a45b3](https://github.com/craft-native/craft/commit/a9a45b3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.464...v0.0.465)

## 🚀 Features

- **android**: retire individual offline media and durable workers ([724b84d](https://github.com/craft-native/craft/commit/724b84d)) _(by Chris Breuer)_
- **ios**: revoke one media identity and retire stale transfers ([63db3f3](https://github.com/craft-native/craft/commit/63db3f3)) _(by Chris Breuer)_
- **ios**: persist offline media ownership across launches ([ce44e97](https://github.com/craft-native/craft/commit/ce44e97)) _(by Chris Breuer)_

## 🧪 Tests

- **mobile**: verify selective media retirement across process restart ([9c9400a](https://github.com/craft-native/craft/commit/9c9400a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.463...v0.0.464)

## 🐛 Bug Fixes

- **ios**: capture scene launch links before activation ([9552790](https://github.com/craft-native/craft/commit/9552790)) _(by Chris Breuer)_
- **test**: resolve iOS notification permission snapshots ([3a75860](https://github.com/craft-native/craft/commit/3a75860)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.462...v0.0.463)

## 🐛 Bug Fixes

- **ci**: consume repeatable native toolchain materialization ([7c8f3ce](https://github.com/craft-native/craft/commit/7c8f3ce)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.461...v0.0.462)

## 🚀 Features

- **media**: add stable private cache identity and refreshed authorization ([ae061e6](https://github.com/craft-native/craft/commit/ae061e6)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: invalidate deferred native context menus ([e37a995](https://github.com/craft-native/craft/commit/e37a995)) _(by glennmichael123)_ ([#460](https://github.com/craft-native/craft/issues/460))

## 🧪 Tests

- **media**: cover signed source rotation and private cache lifetimes ([da61d2f](https://github.com/craft-native/craft/commit/da61d2f)) _(by Chris Breuer)_
- **ios**: start viewer recording alongside its screenshot control ([f2ec2b8](https://github.com/craft-native/craft/commit/f2ec2b8)) _(by Chris Breuer)_
- **ios**: observe completed values in focus regression ([0c959ba](https://github.com/craft-native/craft/commit/0c959ba)) _(by glennmichael123)_ ([#475](https://github.com/craft-native/craft/issues/475))

## 🧹 Chores

- integrate focus regression with upstream main ([0eede2f](https://github.com/craft-native/craft/commit/0eede2f)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.460...v0.0.461)

## 🧪 Tests

- **android**: retire checkpoint app with its owned guest storage ([dfcd6ee](https://github.com/craft-native/craft/commit/dfcd6ee)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.459...v0.0.460)

## 🐛 Bug Fixes

- **ios**: reject unreadable switch tap results ([f02709f](https://github.com/craft-native/craft/commit/f02709f)) _(by glennmichael123)_ ([#464](https://github.com/craft-native/craft/issues/464))

## 🧪 Tests

- **android**: isolate pointer fixture window ownership ([2f18247](https://github.com/craft-native/craft/commit/2f18247)) _(by Chris Breuer)_
- **android**: observe notification cancellation after queued publication ([31c0850](https://github.com/craft-native/craft/commit/31c0850)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.458...v0.0.459)

## 🚀 Features

- **ios**: generate and embed notification service extensions ([ca616e2](https://github.com/craft-native/craft/commit/ca616e2)) _(by glennmichael123)_ ([#461](https://github.com/craft-native/craft/issues/461))
- **ios**: download bounded remote notification attachments ([0ee30a5](https://github.com/craft-native/craft/commit/0ee30a5)) _(by glennmichael123)_ ([#461](https://github.com/craft-native/craft/issues/461))

## 🐛 Bug Fixes

- **android**: compile Firebase shells and await notification removal ([3fdfd2c](https://github.com/craft-native/craft/commit/3fdfd2c)) _(by Chris Breuer)_
- **android**: preserve component root layout through native scopes ([dd8683c](https://github.com/craft-native/craft/commit/dd8683c)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' ([73b9648](https://github.com/craft-native/craft/commit/73b9648)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.457...v0.0.458)

## 🚀 Features

- **ios**: attach owned media to native local notifications ([d0e1a70](https://github.com/craft-native/craft/commit/d0e1a70)) _(by glennmichael123)_ ([#461](https://github.com/craft-native/craft/issues/461))

## 🐛 Bug Fixes

- **android**: retain notification group ownership during cancellation ([f9dd89d](https://github.com/craft-native/craft/commit/f9dd89d)) _(by Chris Breuer)_
- **ios**: observe Metal readiness in one accessibility query ([c32f031](https://github.com/craft-native/craft/commit/c32f031)) _(by glennmichael123)_ ([#452](https://github.com/craft-native/craft/issues/452))

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' ([0b8552b](https://github.com/craft-native/craft/commit/0b8552b)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.456...v0.0.457)

## 🐛 Bug Fixes

- **android**: declare notification permission for local-only apps ([f398b22](https://github.com/craft-native/craft/commit/f398b22)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: record enabled state around boolean taps ([1ada6c9](https://github.com/craft-native/craft/commit/1ada6c9)) _(by glennmichael123)_
- **ios**: retain notification banner target and foreground evidence ([2273833](https://github.com/craft-native/craft/commit/2273833)) _(by glennmichael123)_
- **ios**: retain cancellation file removal evidence ([3c7a6f6](https://github.com/craft-native/craft/commit/3c7a6f6)) _(by glennmichael123)_
- **ios**: exercise single consent taps through the shared driver ([c924922](https://github.com/craft-native/craft/commit/c924922)) _(by glennmichael123)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' ([fe5a7fd](https://github.com/craft-native/craft/commit/fe5a7fd)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.455...v0.0.456)

## 🚀 Features

- **android**: deliver registered notification actions and replies ([9c8f9e1](https://github.com/craft-native/craft/commit/9c8f9e1)) _(by glennmichael123)_
- **android**: retain background action payloads through retries ([3467ab2](https://github.com/craft-native/craft/commit/3467ab2)) _(by glennmichael123)_
- **native**: validate notification categories before generation ([2fe1fa3](https://github.com/craft-native/craft/commit/2fe1fa3)) _(by glennmichael123)_
- **ios**: deliver notification actions and inline replies ([77b5b92](https://github.com/craft-native/craft/commit/77b5b92)) _(by glennmichael123)_
- **native**: expose typed context menu actions ([104f9a3](https://github.com/craft-native/craft/commit/104f9a3)) _(by glennmichael123)_
- **android**: anchor context menus to retained native views ([05a4156](https://github.com/craft-native/craft/commit/05a4156)) _(by glennmichael123)_
- **ios**: anchor context menus to native views ([3845aab](https://github.com/craft-native/craft/commit/3845aab)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: observe the tapped input taking keyboard focus before typing ([867303d](https://github.com/craft-native/craft/commit/867303d)) _(by Chris Breuer)_
- **native**: accept context menus from ordinary stx templates ([da19d7b](https://github.com/craft-native/craft/commit/da19d7b)) _(by glennmichael123)_
- **native**: preserve open menus across unrelated renders ([49af51e](https://github.com/craft-native/craft/commit/49af51e)) _(by glennmichael123)_
- **native**: invalidate stale accessibility actions on reconciliation ([e756e1b](https://github.com/craft-native/craft/commit/e756e1b)) _(by glennmichael123)_
- **android**: revoke notification actions and empty groups on dismissal ([6921c82](https://github.com/craft-native/craft/commit/6921c82)) _(by glennmichael123)_
- **native**: require an action listener for notification categories ([0a7cfc4](https://github.com/craft-native/craft/commit/0a7cfc4)) _(by glennmichael123)_
- **native**: acknowledge local notification actions without push ([f5a422f](https://github.com/craft-native/craft/commit/f5a422f)) _(by glennmichael123)_
- **android**: attach speech accessibility fixture to its native window ([2dc513d](https://github.com/craft-native/craft/commit/2dc513d)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: exercise notification replies through a headless app ([9d4d3ff](https://github.com/craft-native/craft/commit/9d4d3ff)) _(by glennmichael123)_
- **android**: diagnose authored speech locale failures ([92e1276](https://github.com/craft-native/craft/commit/92e1276)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' ([f8bb748](https://github.com/craft-native/craft/commit/f8bb748)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.454...v0.0.455)

## 🚀 Features

- **android**: bridge native accessibility announcements ([02a5bb3](https://github.com/craft-native/craft/commit/02a5bb3)) _(by glennmichael123)_
- **ios**: announce native status without moving focus ([803d0e5](https://github.com/craft-native/craft/commit/803d0e5)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: validate native normalization in the Zig decoder ([f0d088b](https://github.com/craft-native/craft/commit/f0d088b)) _(by Chris Breuer)_
- **android**: apply explicit native parameter normalization ([39168c7](https://github.com/craft-native/craft/commit/39168c7)) _(by Chris Breuer)_
- **native**: normalize parameters before case-sensitive validation ([37f85d9](https://github.com/craft-native/craft/commit/37f85d9)) _(by Chris Breuer)_
- **android**: preserve modal accessibility and speech language ([1cf5bbd](https://github.com/craft-native/craft/commit/1cf5bbd)) _(by glennmichael123)_
- **ios**: contain modal accessibility and honor text language ([71d5a1a](https://github.com/craft-native/craft/commit/71d5a1a)) _(by glennmichael123)_
- **ios**: verify boolean controls after driver taps ([67ac7c7](https://github.com/craft-native/craft/commit/67ac7c7)) _(by glennmichael123)_

## 📚 Documentation

- **native**: expose the accessibility speech contract ([2c9ebe2](https://github.com/craft-native/craft/commit/2c9ebe2)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.453...v0.0.454)

## 🐛 Bug Fixes

- **android**: align native route exclusion case folding ([6508847](https://github.com/craft-native/craft/commit/6508847)) _(by glennmichael123)_ ([#471](https://github.com/craft-native/craft/issues/471))

## 🧪 Tests

- **android**: retain bounded display diagnostics after native failure ([a0d8ca1](https://github.com/craft-native/craft/commit/a0d8ca1)) _(by Chris Breuer)_

## 🧹 Chores

- **release**: consume recoverable release transactions ([7573a63](https://github.com/craft-native/craft/commit/7573a63)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.452...v0.0.453)

## 🐛 Bug Fixes

- **ios**: mirror native route constraint decoding in Zig ([ddc4e49](https://github.com/craft-native/craft/commit/ddc4e49)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.451...v0.0.452)

## 🚀 Features

- **android**: enforce constrained native route parameters ([43e2fcd](https://github.com/craft-native/craft/commit/43e2fcd)) _(by Chris Breuer)_
- **ios**: enforce native path parameter constraints ([ad5abc2](https://github.com/craft-native/craft/commit/ad5abc2)) _(by Chris Breuer)_
- **mobile**: share constrained native route matching ([6752d53](https://github.com/craft-native/craft/commit/6752d53)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.450...v0.0.451)

## 🐛 Bug Fixes

- **ios**: preserve focused text selections in the native driver ([e6f6363](https://github.com/craft-native/craft/commit/e6f6363)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: keep lifecycle fixtures in valid native host states ([44010da](https://github.com/craft-native/craft/commit/44010da)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.449...v0.0.450)

## 🐛 Bug Fixes

- **ios**: honor HTTP-success simulator control hooks ([f67947c](https://github.com/craft-native/craft/commit/f67947c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.448...v0.0.449)

## ⚡ Performance Improvements

- **macos**: keep each screen bundle's parsed tree between launches ([5a7cef4](https://github.com/craft-native/craft/commit/5a7cef4)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.447...v0.0.448)

## 🧪 Tests

- **vue**: build craft-native before checking the packed Vue package's types ([fbd02ee](https://github.com/craft-native/craft/commit/fbd02ee)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.446...v0.0.447)

## ⚡ Performance Improvements

- **macos**: zig-js with property caches, cheaper calls and fewer allocations ([fb6a208](https://github.com/craft-native/craft/commit/fb6a208)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.445...v0.0.446)

## 🐛 Bug Fixes

- **ios**: reach a button the keyboard leaves in view ([29de719](https://github.com/craft-native/craft/commit/29de719)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.444...v0.0.445)

## 🐛 Bug Fixes

- **ios**: fail a driver exec whose hook exited non-zero ([b33ba80](https://github.com/craft-native/craft/commit/b33ba80)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.443...v0.0.444)

## 🐛 Bug Fixes

- **updater**: own background update policy and lifecycle ([ae53913](https://github.com/craft-native/craft/commit/ae53913)) _(by Chris Breuer)_
- **ios**: tolerate disappearing notification permission prompts ([65536c5](https://github.com/craft-native/craft/commit/65536c5)) _(by glennmichael123)_ ([#466](https://github.com/craft-native/craft/issues/466))
- **ci**: run Darwin SDK tests on source pushes and pull requests ([5f3dd0a](https://github.com/craft-native/craft/commit/5f3dd0a)) _(by glennmichael123)_ ([#465](https://github.com/craft-native/craft/issues/465))
- **ios**: animate solid switches without fading the thumb ([1595167](https://github.com/craft-native/craft/commit/1595167)) _(by glennmichael123)_ ([#467](https://github.com/craft-native/craft/issues/467))

## ⚡ Performance Improvements

- **macos**: decode the screen's posts off its thread, and trace what a post costs it ([7ff75e2](https://github.com/craft-native/craft/commit/7ff75e2)) _(by Chris)_
- **macos**: keep a component wrapper's merged layout style, and ask the cell only when it decides ([17bd101](https://github.com/craft-native/craft/commit/17bd101)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.442...v0.0.443)

## 🚀 Features

- **splash**: scaled iOS launch images and an Android 12 splash ([fb3e90b](https://github.com/craft-native/craft/commit/fb3e90b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.440...v0.0.442)

## 🚀 Features

- **native**: let a screen reader perform what a hold offers (#463) ([4eb7e59](https://github.com/craft-native/craft/commit/4eb7e59)) _(by Glenn Michael Torregosa)_ ([#463](https://github.com/craft-native/craft/issues/463), [#460](https://github.com/craft-native/craft/issues/460))
- **android**: advertise pressure recording and verify failure cleanup ([0a29ea8](https://github.com/craft-native/craft/commit/0a29ea8)) _(by glennmichael123)_
- **android**: persist pressure samples with background route recordings ([59d28db](https://github.com/craft-native/craft/commit/59d28db)) _(by glennmichael123)_
- **android**: retain passive Health Services daily steps across app restarts ([feb4a5a](https://github.com/craft-native/craft/commit/feb4a5a)) _(by glennmichael123)_
- **ios**: register background health delivery at launch and expose durable batches ([1d13b6d](https://github.com/craft-native/craft/commit/1d13b6d)) _(by glennmichael123)_
- **mobile**: advertise supported native sensor build capabilities ([c4fbd77](https://github.com/craft-native/craft/commit/c4fbd77)) _(by glennmichael123)_
- **ios**: persist anchored HealthKit deltas before acknowledging wakes ([793f357](https://github.com/craft-native/craft/commit/793f357)) _(by glennmichael123)_
- **android**: route pedometer permissions and lifecycle cleanup ([502515a](https://github.com/craft-native/craft/commit/502515a)) _(by glennmichael123)_
- **ios**: declare background HealthKit types and entitlement ([49c2d8b](https://github.com/craft-native/craft/commit/49c2d8b)) _(by glennmichael123)_
- **ios**: route pedometer calls and cancel departed screen requests ([5a4e088](https://github.com/craft-native/craft/commit/5a4e088)) _(by glennmichael123)_
- **android**: expose permission-gated step counter and detector ([0cfe32f](https://github.com/craft-native/craft/commit/0cfe32f)) _(by glennmichael123)_
- **ios**: expose interval pedometer history and live cadence ([ebb5285](https://github.com/craft-native/craft/commit/ebb5285)) _(by glennmichael123)_
- **ios**: declare pedometer access and motion purpose ([af671c4](https://github.com/craft-native/craft/commit/af671c4)) _(by glennmichael123)_
- **ios**: expose authorized route-owned barometer samples ([290001d](https://github.com/craft-native/craft/commit/290001d)) _(by glennmichael123)_
- **android**: expose barometer samples and explicit recording gaps ([3a0dd12](https://github.com/craft-native/craft/commit/3a0dd12)) _(by glennmichael123)_
- **ios**: gate barometer access with motion authorization ([1dbbf06](https://github.com/craft-native/craft/commit/1dbbf06)) _(by glennmichael123)_
- **android**: expose route-owned raw motion sensors ([0fa4c17](https://github.com/craft-native/craft/commit/0fa4c17)) _(by glennmichael123)_
- **types**: export the framework bindings bridge contract ([31217ad](https://github.com/craft-native/craft/commit/31217ad)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **packaging**: retry a disk image eject that Spotlight is still holding ([9545a67](https://github.com/craft-native/craft/commit/9545a67)) _(by glennmichael123)_
- **release**: resolve sibling packages from the packed archives, not the registry ([e604c86](https://github.com/craft-native/craft/commit/e604c86)) _(by glennmichael123)_
- **ci**: install managed Git before Windows Vulkan acceptance ([88941d5](https://github.com/craft-native/craft/commit/88941d5)) _(by glennmichael123)_
- **ios**: mirror native sensor configuration and health delivery events ([dc35096](https://github.com/craft-native/craft/commit/dc35096)) _(by glennmichael123)_
- **mobile**: preserve background sensor intent and acknowledge stalled reads ([01a6e44](https://github.com/craft-native/craft/commit/01a6e44)) _(by glennmichael123)_
- **bindings**: share core-owned bridge types across UI adapters ([614d6f9](https://github.com/craft-native/craft/commit/614d6f9)) _(by glennmichael123)_
- **packaging**: declare core dependency for UI bindings ([6ad3517](https://github.com/craft-native/craft/commit/6ad3517)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: give every system picker appearance the same patience ([ddfa91f](https://github.com/craft-native/craft/commit/ddfa91f)) _(by glennmichael123)_
- **android**: exercise passive step persistence in the native fixture ([33599e7](https://github.com/craft-native/craft/commit/33599e7)) _(by glennmichael123)_
- **packaging**: install core when checking binding declarations ([726dde5](https://github.com/craft-native/craft/commit/726dde5)) _(by glennmichael123)_

## 🧹 Chores

- release v0.0.441 ([1f5a45d](https://github.com/craft-native/craft/commit/1f5a45d)) _(by glennmichael123)_

## Contributors

- _Glenn Michael Torregosa_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.440...v0.0.441)

## 🚀 Features

- **native**: let a screen reader perform what a hold offers (#463) ([4eb7e59](https://github.com/craft-native/craft/commit/4eb7e59)) _(by Glenn Michael Torregosa)_ ([#463](https://github.com/craft-native/craft/issues/463), [#460](https://github.com/craft-native/craft/issues/460))
- **android**: advertise pressure recording and verify failure cleanup ([0a29ea8](https://github.com/craft-native/craft/commit/0a29ea8)) _(by glennmichael123)_
- **android**: persist pressure samples with background route recordings ([59d28db](https://github.com/craft-native/craft/commit/59d28db)) _(by glennmichael123)_
- **android**: retain passive Health Services daily steps across app restarts ([feb4a5a](https://github.com/craft-native/craft/commit/feb4a5a)) _(by glennmichael123)_
- **ios**: register background health delivery at launch and expose durable batches ([1d13b6d](https://github.com/craft-native/craft/commit/1d13b6d)) _(by glennmichael123)_
- **mobile**: advertise supported native sensor build capabilities ([c4fbd77](https://github.com/craft-native/craft/commit/c4fbd77)) _(by glennmichael123)_
- **ios**: persist anchored HealthKit deltas before acknowledging wakes ([793f357](https://github.com/craft-native/craft/commit/793f357)) _(by glennmichael123)_
- **android**: route pedometer permissions and lifecycle cleanup ([502515a](https://github.com/craft-native/craft/commit/502515a)) _(by glennmichael123)_
- **ios**: declare background HealthKit types and entitlement ([49c2d8b](https://github.com/craft-native/craft/commit/49c2d8b)) _(by glennmichael123)_
- **ios**: route pedometer calls and cancel departed screen requests ([5a4e088](https://github.com/craft-native/craft/commit/5a4e088)) _(by glennmichael123)_
- **android**: expose permission-gated step counter and detector ([0cfe32f](https://github.com/craft-native/craft/commit/0cfe32f)) _(by glennmichael123)_
- **ios**: expose interval pedometer history and live cadence ([ebb5285](https://github.com/craft-native/craft/commit/ebb5285)) _(by glennmichael123)_
- **ios**: declare pedometer access and motion purpose ([af671c4](https://github.com/craft-native/craft/commit/af671c4)) _(by glennmichael123)_
- **ios**: expose authorized route-owned barometer samples ([290001d](https://github.com/craft-native/craft/commit/290001d)) _(by glennmichael123)_
- **android**: expose barometer samples and explicit recording gaps ([3a0dd12](https://github.com/craft-native/craft/commit/3a0dd12)) _(by glennmichael123)_
- **ios**: gate barometer access with motion authorization ([1dbbf06](https://github.com/craft-native/craft/commit/1dbbf06)) _(by glennmichael123)_
- **android**: expose route-owned raw motion sensors ([0fa4c17](https://github.com/craft-native/craft/commit/0fa4c17)) _(by glennmichael123)_
- **types**: export the framework bindings bridge contract ([31217ad](https://github.com/craft-native/craft/commit/31217ad)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ci**: install managed Git before Windows Vulkan acceptance ([88941d5](https://github.com/craft-native/craft/commit/88941d5)) _(by glennmichael123)_
- **ios**: mirror native sensor configuration and health delivery events ([dc35096](https://github.com/craft-native/craft/commit/dc35096)) _(by glennmichael123)_
- **mobile**: preserve background sensor intent and acknowledge stalled reads ([01a6e44](https://github.com/craft-native/craft/commit/01a6e44)) _(by glennmichael123)_
- **bindings**: share core-owned bridge types across UI adapters ([614d6f9](https://github.com/craft-native/craft/commit/614d6f9)) _(by glennmichael123)_
- **packaging**: declare core dependency for UI bindings ([6ad3517](https://github.com/craft-native/craft/commit/6ad3517)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: give every system picker appearance the same patience ([ddfa91f](https://github.com/craft-native/craft/commit/ddfa91f)) _(by glennmichael123)_
- **android**: exercise passive step persistence in the native fixture ([33599e7](https://github.com/craft-native/craft/commit/33599e7)) _(by glennmichael123)_
- **packaging**: install core when checking binding declarations ([726dde5](https://github.com/craft-native/craft/commit/726dde5)) _(by glennmichael123)_

## Contributors

- _Glenn Michael Torregosa_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.438...v0.0.440)

## 🚀 Features

- **macos**: CRAFT_TRACE prints launch and render phases ([1d127e3](https://github.com/craft-native/craft/commit/1d127e3)) _(by Chris)_

## 🐛 Bug Fixes

- **packaging**: retain installer layout notices in published packages ([e6e8b4a](https://github.com/craft-native/craft/commit/e6e8b4a)) _(by Chris Breuer)_

## ⚡ Performance Improvements

- **macos**: run screens without zig-js's JIT ([5e22008](https://github.com/craft-native/craft/commit/5e22008)) _(by Chris)_
- **macos**: open a window with its first tree, made deferred and without the zoom ([610086d](https://github.com/craft-native/craft/commit/610086d)) _(by Chris)_
- **macos**: take dropped views out of the window after the batch is drawn ([1e088a5](https://github.com/craft-native/craft/commit/1e088a5)) _(by Chris)_
- **macos**: ask for the native session while the window opens, not before ([2f43757](https://github.com/craft-native/craft/commit/2f43757)) _(by Chris)_
- **macos**: run each screen's JavaScript on its own thread, started before AppKit launches ([77efb7c](https://github.com/craft-native/craft/commit/77efb7c)) _(by Chris)_

## 🧹 Chores

- release v0.0.439 ([e2cfd49](https://github.com/craft-native/craft/commit/e2cfd49)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.438...v0.0.439)

## 🚀 Features

- **macos**: CRAFT_TRACE prints launch and render phases ([1d127e3](https://github.com/craft-native/craft/commit/1d127e3)) _(by Chris)_

## ⚡ Performance Improvements

- **macos**: open a window with its first tree, made deferred and without the zoom ([610086d](https://github.com/craft-native/craft/commit/610086d)) _(by Chris)_
- **macos**: take dropped views out of the window after the batch is drawn ([1e088a5](https://github.com/craft-native/craft/commit/1e088a5)) _(by Chris)_
- **macos**: ask for the native session while the window opens, not before ([2f43757](https://github.com/craft-native/craft/commit/2f43757)) _(by Chris)_
- **macos**: run each screen's JavaScript on its own thread, started before AppKit launches ([77efb7c](https://github.com/craft-native/craft/commit/77efb7c)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.437...v0.0.438)

## 🚀 Features

- **packaging**: build drag-to-Applications installer disk images ([260405d](https://github.com/craft-native/craft/commit/260405d)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **updater**: extract applications from zipped installer images ([2a285b1](https://github.com/craft-native/craft/commit/2a285b1)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: retain encoder progress before fixture deadlines ([a679a3d](https://github.com/craft-native/craft/commit/a679a3d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.436...v0.0.437)

## ⚡ Performance Improvements

- **macos**: zig-js that compiles less and rescans fewer functions ([cfc43bc](https://github.com/craft-native/craft/commit/cfc43bc)) _(by Chris)_
- **macos**: make edge-border layers when they first show ([9ff2ff5](https://github.com/craft-native/craft/commit/9ff2ff5)) _(by Chris)_
- **macos**: attach new views to the window top down ([baac54b](https://github.com/craft-native/craft/commit/baac54b)) _(by Chris)_
- **macos**: ask a control its natural size once per pass ([af81637](https://github.com/craft-native/craft/commit/af81637)) _(by Chris)_
- **macos**: share SF Symbol images by name ([5b398f8](https://github.com/craft-native/craft/commit/5b398f8)) _(by Chris)_
- **macos**: make buttons without sizeToFit ([8f04095](https://github.com/craft-native/craft/commit/8f04095)) _(by Chris)_
- **macos**: lay out nested flows in AppKit's one pass ([194aa6a](https://github.com/craft-native/craft/commit/194aa6a)) _(by Chris)_

## 🧪 Tests

- **ios**: retain each mobile UI result bundle ([aaf84cc](https://github.com/craft-native/craft/commit/aaf84cc)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.435...v0.0.436)

## 🚀 Features

- **macos**: CRAFT_JS_PROFILE writes a screen's JavaScript profile ([7398181](https://github.com/craft-native/craft/commit/7398181)) _(by Chris)_

## 🐛 Bug Fixes

- **ios-driver**: observe one switch gesture without retapping ([5c40d9a](https://github.com/craft-native/craft/commit/5c40d9a)) _(by Chris Breuer)_
- **ios-driver**: count a switch tap only once the switch has flipped ([6d3b72d](https://github.com/craft-native/craft/commit/6d3b72d)) _(by Chris Breuer)_

## ⚡ Performance Improvements

- **macos**: draw a mutation batch where it changed ([961bcd0](https://github.com/craft-native/craft/commit/961bcd0)) _(by Chris)_

## 📚 Documentation

- **macos**: profiling a screen's JavaScript ([8e7d543](https://github.com/craft-native/craft/commit/8e7d543)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.434...v0.0.435)

## ⚡ Performance Improvements

- **macos**: zig-js with minor collections proportional to the nursery ([f56023f](https://github.com/craft-native/craft/commit/f56023f)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.433...v0.0.434)

## 🐛 Bug Fixes

- **ios**: find a label in the presented alert or sheet before the screen behind it ([35798dc](https://github.com/craft-native/craft/commit/35798dc)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.432...v0.0.433)

## 🚀 Features

- **macos**: tell the screen its width, at start and when the window resizes ([bfc44c0](https://github.com/craft-native/craft/commit/bfc44c0)) _(by Chris)_

## 🐛 Bug Fixes

- **macos**: traffic lights keep their inset when the appearance changes ([00a63f9](https://github.com/craft-native/craft/commit/00a63f9)) _(by Chris)_
- **macos**: a Switch is a toggle, not a checkbox ([c0e8619](https://github.com/craft-native/craft/commit/c0e8619)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.431...v0.0.432)

## 🐛 Bug Fixes

- **ios**: retain the timed receiver after delivery acknowledgement ([ee1f6af](https://github.com/craft-native/craft/commit/ee1f6af)) _(by Chris Breuer)_
- **android**: distinguish a pending UI root from a failed capture ([d1d66ba](https://github.com/craft-native/craft/commit/d1d66ba)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.430...v0.0.431)

## 🐛 Bug Fixes

- **ios**: release the voice audio session off the recording queue ([3cf6e52](https://github.com/craft-native/craft/commit/3cf6e52)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.429...v0.0.430)

## 🐛 Bug Fixes

- **android**: keep native readiness inside one owned UI phase ([5bbceec](https://github.com/craft-native/craft/commit/5bbceec)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.428...v0.0.429)

## 🐛 Bug Fixes

- **ios**: bound voice stop with a deadline and answer before releasing the audio session ([9d38bc9](https://github.com/craft-native/craft/commit/9d38bc9)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.427...v0.0.428)

## 🐛 Bug Fixes

- **ios**: mirror shake gesture configuration validation in Zig ([a597075](https://github.com/craft-native/craft/commit/a597075)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.426...v0.0.427)

## 🚀 Features

- **native**: raise a shake event for a report-a-problem gesture ([46437b6](https://github.com/craft-native/craft/commit/46437b6)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: reveal scroll targets inside their native viewport ([addccb9](https://github.com/craft-native/craft/commit/addccb9)) _(by Chris Breuer)_
- **browser**: retry failed account cleanup without exposing stale saves ([685f820](https://github.com/craft-native/craft/commit/685f820)) _(by glennmichael123)_
- **android**: preserve sounds when replacement options are invalid ([2b80e36](https://github.com/craft-native/craft/commit/2b80e36)) _(by glennmichael123)_

## 🧪 Tests

- **android**: exercise system audio focus interruption and recovery ([309f8ab](https://github.com/craft-native/craft/commit/309f8ab)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.425...v0.0.426)

## 🐛 Bug Fixes

- **ios**: preserve image background accessibility identity ([6a24ec5](https://github.com/craft-native/craft/commit/6a24ec5)) _(by glennmichael123)_
- **native**: let authored press handlers own link navigation ([78eeae3](https://github.com/craft-native/craft/commit/78eeae3)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.424...v0.0.425)

## 🐛 Bug Fixes

- **ios**: paint positioned images only through their fitted child ([30b4613](https://github.com/craft-native/craft/commit/30b4613)) _(by glennmichael123)_
- **ios**: let a switch draw its thumb before the script runs ([2140bc7](https://github.com/craft-native/craft/commit/2140bc7)) _(by glennmichael123)_
- **android**: preserve sibling files during import cleanup ([e288cf7](https://github.com/craft-native/craft/commit/e288cf7)) _(by glennmichael123)_
- **ios**: preserve idle intervals in timed native taps ([1e141f1](https://github.com/craft-native/craft/commit/1e141f1)) _(by glennmichael123)_ ([#432](https://github.com/craft-native/craft/issues/432))

## 🧪 Tests

- **ios**: verify switch callback scheduling and captured values ([c7984f0](https://github.com/craft-native/craft/commit/c7984f0)) _(by glennmichael123)_
- **android**: verify diagnostic cleanup with launched process IDs ([26dd2f8](https://github.com/craft-native/craft/commit/26dd2f8)) _(by glennmichael123)_
- **android**: verify checkpoint recovery across process interruption ([3fccd06](https://github.com/craft-native/craft/commit/3fccd06)) _(by Chris)_ ([#440](https://github.com/craft-native/craft/issues/440))
- **android**: add native checkpoint interruption fixture ([9ae225e](https://github.com/craft-native/craft/commit/9ae225e)) _(by Chris)_ ([#440](https://github.com/craft-native/craft/issues/440))

## 🤖 Continuous Integration

- **android**: require checkpoint interruption acceptance ([eca85e8](https://github.com/craft-native/craft/commit/eca85e8)) _(by Chris)_ ([#440](https://github.com/craft-native/craft/issues/440))

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.423...v0.0.424)

## ⚡ Performance Improvements

- **macos**: build screens on zig-js a6739721, which compiles each regexp once ([273e841](https://github.com/craft-native/craft/commit/273e841)) _(by Chris)_
- **macos**: remember each box's measurements through a layout pass ([d7cb624](https://github.com/craft-native/craft/commit/d7cb624)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.422...v0.0.423)

## 🐛 Bug Fixes

- **android**: query emulator identity through its headless frontend ([2ce8af3](https://github.com/craft-native/craft/commit/2ce8af3)) _(by Chris)_ ([#435](https://github.com/craft-native/craft/issues/435))
- **android**: retain native failure evidence before teardown ([9551b38](https://github.com/craft-native/craft/commit/9551b38)) _(by Chris)_ ([#438](https://github.com/craft-native/craft/issues/438))
- **android**: type native database and notification opt-ins ([21d9607](https://github.com/craft-native/craft/commit/21d9607)) _(by Chris)_ ([#439](https://github.com/craft-native/craft/issues/439))

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.421...v0.0.422)

## 🚀 Features

- **macos**: user scripts can post to the app and get its answer ([4f002f7](https://github.com/craft-native/craft/commit/4f002f7)) _(by Chris)_

## 🐛 Bug Fixes

- **vulkan**: honor requested extents within native image bounds ([cf8b31f](https://github.com/craft-native/craft/commit/cf8b31f)) _(by Chris)_ ([#435](https://github.com/craft-native/craft/issues/435))
- **ci**: preserve mobile acceptance for each release commit ([c93d348](https://github.com/craft-native/craft/commit/c93d348)) _(by Chris)_ ([#436](https://github.com/craft-native/craft/issues/436))

## 🧪 Tests

- **android**: qualify Vulkan frames and surface lifecycle ([fd55fd1](https://github.com/craft-native/craft/commit/fd55fd1)) _(by Chris)_ ([#435](https://github.com/craft-native/craft/issues/435), [#437](https://github.com/craft-native/craft/issues/437))

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.420...v0.0.421)

## 🐛 Bug Fixes

- **macos**: build screens on zig-js 8caf8881, so closures keep reading their own variables ([426c56c](https://github.com/craft-native/craft/commit/426c56c)) _(by Chris)_
- **android**: own emulator cancellation through complete cleanup ([31d8891](https://github.com/craft-native/craft/commit/31d8891)) _(by Chris)_ ([#434](https://github.com/craft-native/craft/issues/434))

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.419...v0.0.420)

## 🚀 Features

- **macos**: screens run on zig-js's precise collector, at zig-js fef92e7f ([312c48d](https://github.com/craft-native/craft/commit/312c48d)) _(by Chris)_
- **macos**: a web test action runs script in a tab's page ([96e593f](https://github.com/craft-native/craft/commit/96e593f)) _(by Chris)_
- **macos**: tell the other windows when one closes ([4f960f2](https://github.com/craft-native/craft/commit/4f960f2)) _(by Chris)_

## 🐛 Bug Fixes

- **macos**: creating a tab that exists answers it, instead of reloading it ([cff762d](https://github.com/craft-native/craft/commit/cff762d)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.418...v0.0.419)

## 🚀 Features

- **macos**: craft.web.setCookies, and one store per private profile ([29df7c3](https://github.com/craft-native/craft/commit/29df7c3)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.417...v0.0.418)

## ⚡ Performance Improvements

- **macos**: build screens on zig-js a9f246db, which parses a bundle in milliseconds ([ed3168f](https://github.com/craft-native/craft/commit/ed3168f)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.416...v0.0.417)

## 🚀 Features

- **ios**: guard a simulator step on text shown, for web content without identifiers ([1a7614d](https://github.com/craft-native/craft/commit/1a7614d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.415...v0.0.416)

## 🐛 Bug Fixes

- **macos**: a wrapped Text is as tall as its field needs, so the last line is drawn ([2553c3a](https://github.com/craft-native/craft/commit/2553c3a)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.414...v0.0.415)

## 🐛 Bug Fixes

- **ios**: the test driver's dismiss waits for the prompt to go ([bc3b985](https://github.com/craft-native/craft/commit/bc3b985)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.413...v0.0.414)

## 🚀 Features

- **macos**: Desktop.post sends a message to the app's other windows ([42c2667](https://github.com/craft-native/craft/commit/42c2667)) _(by Chris)_

## 🐛 Bug Fixes

- **macos**: a menu command goes to the window it was chosen in ([3dd7be4](https://github.com/craft-native/craft/commit/3dd7be4)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.412...v0.0.413)

## 🚀 Features

- **macos**: user scripts in the page's own world, at document start, on every site ([2c02b69](https://github.com/craft-native/craft/commit/2c02b69)) _(by Chris)_
- **macos**: zIndex raises a view over its siblings, and the test driver answers context menus ([163d938](https://github.com/craft-native/craft/commit/163d938)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.411...v0.0.412)

## 🚀 Features

- **macos**: content blockers, user scripts, permission prompts and links from other apps ([8ec292b](https://github.com/craft-native/craft/commit/8ec292b)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.410...v0.0.411)

## 🚀 Features

- **macos**: let screens finish their work before the app quits ([a810205](https://github.com/craft-native/craft/commit/a810205)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: keep the caret in view when the keyboard finishes appearing after an edit ([9017c5e](https://github.com/craft-native/craft/commit/9017c5e)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: allow the out-of-process photo picker its observed appearance time ([6b8ef47](https://github.com/craft-native/craft/commit/6b8ef47)) _(by Chris Breuer)_
- **ios**: give the Metal fixture's GPU completion the surface's full budget ([a6b1316](https://github.com/craft-native/craft/commit/a6b1316)) _(by Chris Breuer)_
- **android**: wait for the celebration to end on its own instead of sleeping ([70fff6a](https://github.com/craft-native/craft/commit/70fff6a)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- **windows**: key the Vulkan driver cache on the toolchain, not the image ([516de1a](https://github.com/craft-native/craft/commit/516de1a)) _(by Chris Breuer)_
- **windows**: keep the source-built Vulkan driver between runs ([19a02a6](https://github.com/craft-native/craft/commit/19a02a6)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.409...v0.0.410)

## 🐛 Bug Fixes

- **macos**: fail the host build if any script would run on the system JavaScriptCore instead of zig-js ([235cbc3](https://github.com/craft-native/craft/commit/235cbc3)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.408...v0.0.409)

## 🚀 Features

- **macos**: place the traffic lights, and colour fields from their style ([4ccf6c1](https://github.com/craft-native/craft/commit/4ccf6c1)) _(by Chris Breuer)_
- **macos**: field keys, autofocus and floating-surface materials ([a82c49d](https://github.com/craft-native/craft/commit/a82c49d)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ci**: a release commit keeps the acceptance run its Releaser waits for ([16169be](https://github.com/craft-native/craft/commit/16169be)) _(by Chris Breuer)_
- **macos**: tell screens the appearance changed, and drive controls in --test-dir ([6f12335](https://github.com/craft-native/craft/commit/6f12335)) _(by Chris Breuer)_
- **macos**: menu shortcuts that name a key, such as ctrl+tab and cmd+escape ([e9359b3](https://github.com/craft-native/craft/commit/e9359b3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.407...v0.0.408)

## 🚀 Features

- **macos**: drag and drop, and hover events, for native screens ([62065f8](https://github.com/craft-native/craft/commit/62065f8)) _(by Chris Breuer)_
- **macos**: gradients, hover and press styles, eased changes, clipped shadowed cards ([6b05d80](https://github.com/craft-native/craft/commit/6b05d80)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- **windows**: give vswhere time to enumerate on a cold runner ([1b5d330](https://github.com/craft-native/craft/commit/1b5d330)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.406...v0.0.407)

## 🚀 Features

- **macos**: web pages in a WebView, tabs through craft.web ([749ad92](https://github.com/craft-native/craft/commit/749ad92)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **macos**: import the toolchain with its extension ([09b33ed](https://github.com/craft-native/craft/commit/09b33ed)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.405...v0.0.406)

## 🚀 Features

- **macos**: Escape as a desktop command and full-size content under a transparent title bar ([6837d00](https://github.com/craft-native/craft/commit/6837d00)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.404...v0.0.405)

## 🚀 Features

- **macos**: caret and selection events, markdown styling, sidebar sizing, shadows, a key driver action and a Keychain read that never prompts ([17519cc](https://github.com/craft-native/craft/commit/17519cc)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.403...v0.0.404)

## 🐛 Bug Fixes

- **macos**: turn Keychain interaction off for reads so an untrusted item fails instead of prompting ([6eda0ec](https://github.com/craft-native/craft/commit/6eda0ec)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.402...v0.0.403)

## 🚀 Features

- **location**: change a recording's power mode while it runs and follow the device with auto ([105b5f2](https://github.com/craft-native/craft/commit/105b5f2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.401...v0.0.402)

## 🐛 Bug Fixes

- **macos**: a Keychain read never waits on a permission prompt ([8cae64d](https://github.com/craft-native/craft/commit/8cae64d)) _(by Chris Breuer)_
- **macos**: cross-axis margins, wider text measure and sheets that follow their content ([0efdc1a](https://github.com/craft-native/craft/commit/0efdc1a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.400...v0.0.401)

## 🚀 Features

- **macos**: read the host's settings from the bundle when launched without arguments ([7c19af8](https://github.com/craft-native/craft/commit/7c19af8)) _(by Chris Breuer)_
- **macos**: resolve the pinned Zig and zig-js toolchain through Pantry ([8f40f74](https://github.com/craft-native/craft/commit/8f40f74)) _(by Chris Breuer)_
- **macos**: hosted-API apps, Keychain secure storage, submit and blur events, ghost text completions ([9b2a9f8](https://github.com/craft-native/craft/commit/9b2a9f8)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.399...v0.0.400)

## 🚀 Features

- **location**: a power-saving mode for long route recordings ([a366c8e](https://github.com/craft-native/craft/commit/a366c8e)) _(by Chris)_

## 🐛 Bug Fixes

- **zig**: mirror the chrome font keys in ios_config ([92be5a0](https://github.com/craft-native/craft/commit/92be5a0)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.398...v0.0.399)

## ⚡ Performance Improvements

- **ios**: read only a route's new fixes with readRecording({ since }) ([1a7b871](https://github.com/craft-native/craft/commit/1a7b871)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.397...v0.0.398)

## 🚀 Features

- **native**: draw the chrome in the app's own fonts ([78afa88](https://github.com/craft-native/craft/commit/78afa88)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.396...v0.0.397)

## 🐛 Bug Fixes

- **bridge**: report why an AppleScript failed and escape every control character ([013cd6d](https://github.com/craft-native/craft/commit/013cd6d)) _(by Chris Breuer)_
- **testing**: enumerate native Windows windows in the compiled probe ([6987b7e](https://github.com/craft-native/craft/commit/6987b7e)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: detect compressed timed input receipts ([eb234b6](https://github.com/craft-native/craft/commit/eb234b6)) _(by glennmichael123)_
- **ios**: retain delivered events in timed input acceptance ([cce5890](https://github.com/craft-native/craft/commit/cce5890)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.395...v0.0.396)

## 🚀 Features

- **android**: honor explicit native image fit and position ([4202419](https://github.com/craft-native/craft/commit/4202419)) _(by glennmichael123)_
- **types**: expose native image fit and position contracts ([b5c1438](https://github.com/craft-native/craft/commit/b5c1438)) _(by glennmichael123)_
- **ios**: add explicit image fit and positioning ([cb95ae0](https://github.com/craft-native/craft/commit/cb95ae0)) _(by glennmichael123)_
- **types**: expose native pointer policies on shared props and styles ([4a91668](https://github.com/craft-native/craft/commit/4a91668)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **android**: apply pointer policies to both native map adapters ([3303f52](https://github.com/craft-native/craft/commit/3303f52)) _(by glennmichael123)_
- **android**: route native pointer policies without disabling controls ([0610709](https://github.com/craft-native/craft/commit/0610709)) _(by glennmichael123)_
- **ios**: honor pointer targeting at native component boundaries ([5acda37](https://github.com/craft-native/craft/commit/5acda37)) _(by glennmichael123)_
- **ios**: render committed identities from the first frame ([cd191ea](https://github.com/craft-native/craft/commit/cd191ea)) _(by glennmichael123)_
- **ios**: restore soft separation behind floating navigation ([baf99c8](https://github.com/craft-native/craft/commit/baf99c8)) _(by glennmichael123)_

## 🧪 Tests

- **mobile**: align builder contracts with native subclasses ([6d942b5](https://github.com/craft-native/craft/commit/6d942b5)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.394...v0.0.395)

## 🚀 Features

- **android**: inherit fontFamily from ancestors in native screens ([1597f79](https://github.com/craft-native/craft/commit/1597f79)) _(by Chris Breuer)_
- **ios**: inherit fontFamily from ancestors in native screens ([ce3a01e](https://github.com/craft-native/craft/commit/ce3a01e)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **android**: pass the inherited font family by name on targeted updates ([4fbc2ed](https://github.com/craft-native/craft/commit/4fbc2ed)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: give the targeted-update fixture the inherited font family ([305083c](https://github.com/craft-native/craft/commit/305083c)) _(by Chris Breuer)_
- pin the Android targeted update's inherited font family ([386b704](https://github.com/craft-native/craft/commit/386b704)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.393...v0.0.394)

## 🐛 Bug Fixes

- **release**: pin Zig publisher with registry upload diagnostics ([21a1517](https://github.com/craft-native/craft/commit/21a1517)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.392...v0.0.393)

## 🐛 Bug Fixes

- **updater**: support native release feeds and pin bundle identity ([66bf2e7](https://github.com/craft-native/craft/commit/66bf2e7)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.391...v0.0.392)

## 🐛 Bug Fixes

- **ios**: animate system tab selection after page swipes ([7b9d385](https://github.com/craft-native/craft/commit/7b9d385)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.390...v0.0.391)

## 🐛 Bug Fixes

- **ios**: defer tab preparation during scroll deceleration ([725ebd1](https://github.com/craft-native/craft/commit/725ebd1)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.389...v0.0.390)

## 🧪 Tests

- **ios**: allow cold WebKit startup before inset assertions ([7721eab](https://github.com/craft-native/craft/commit/7721eab)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.388...v0.0.389)

## 🧪 Tests

- **ios**: verify layout after committed screen rendering ([9d7cbb6](https://github.com/craft-native/craft/commit/9d7cbb6)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.387...v0.0.388)

## 🐛 Bug Fixes

- **macos**: place menu bar spacers beside the live boundary ([7916757](https://github.com/craft-native/craft/commit/7916757)) _(by Chris)_
- **ios**: reveal content behind floating chrome edge effects ([c649fef](https://github.com/craft-native/craft/commit/c649fef)) _(by glennmichael123)_
- **ios**: extend nested tab scrollers to the display bottom ([05986c5](https://github.com/craft-native/craft/commit/05986c5)) _(by glennmichael123)_
- **browser**: commit checkpoints through IndexedDB transactions ([b9770ee](https://github.com/craft-native/craft/commit/b9770ee)) _(by glennmichael123)_
- **android**: isolate cancelled picker requests from late results ([62bc177](https://github.com/craft-native/craft/commit/62bc177)) _(by glennmichael123)_
- **ios**: cancel camera capture requests and clean up late results ([c909293](https://github.com/craft-native/craft/commit/c909293)) _(by glennmichael123)_
- **ios**: cancel library pickers and discard late imports ([7d40451](https://github.com/craft-native/craft/commit/7d40451)) _(by glennmichael123)_
- **ios**: dismiss document pickers on request cancellation ([3078fa8](https://github.com/craft-native/craft/commit/3078fa8)) _(by glennmichael123)_
- **browser**: retain checkpoint locks through storage publication ([35714ce](https://github.com/craft-native/craft/commit/35714ce)) _(by glennmichael123)_

## 🧪 Tests

- **menubar**: verify stable transitions after command drag ([f018512](https://github.com/craft-native/craft/commit/f018512)) _(by Chris)_
- **ios**: synchronize picker cancellation with observed lifecycle ([b49aa1e](https://github.com/craft-native/craft/commit/b49aa1e)) _(by glennmichael123)_
- **mobile**: fix Swift fixture compilation and retain inset failures ([f4ac4fa](https://github.com/craft-native/craft/commit/f4ac4fa)) _(by glennmichael123)_
- **ios**: cover library picker cancellation and provider cleanup ([aef58d9](https://github.com/craft-native/craft/commit/aef58d9)) _(by glennmichael123)_
- **ios**: exercise document picker cancellation and retry ([d62660f](https://github.com/craft-native/craft/commit/d62660f)) _(by glennmichael123)_
- **browser**: verify checkpoint recovery and competing tabs ([d929f2a](https://github.com/craft-native/craft/commit/d929f2a)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.386...v0.0.387)

## 🐛 Bug Fixes

- **menubar**: distinguish Command-clicks from native reordering ([67242a9](https://github.com/craft-native/craft/commit/67242a9)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.385...v0.0.386)

## 🐛 Bug Fixes

- **menubar**: retain the classic spacer settling delay ([2ac91eb](https://github.com/craft-native/craft/commit/2ac91eb)) _(by Chris)_
- **menubar**: preserve grouping after native reordering ([e12956f](https://github.com/craft-native/craft/commit/e12956f)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.384...v0.0.385)

## 🐛 Bug Fixes

- **menubar**: restore spacing across reveal and classic status bars ([cc36675](https://github.com/craft-native/craft/commit/cc36675)) _(by Chris)_
- **menubar**: preserve the reveal control across displays ([31e10c3](https://github.com/craft-native/craft/commit/31e10c3)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.383...v0.0.384)

## 🐛 Bug Fixes

- **menubar**: retain the native spacer between toggles ([f1fd2ef](https://github.com/craft-native/craft/commit/f1fd2ef)) _(by Chris)_
- **menubar**: anchor repeated collapse to the settled layout ([9b5223f](https://github.com/craft-native/craft/commit/9b5223f)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.382...v0.0.383)

## 🐛 Bug Fixes

- **menubar**: verify spacer placement before hiding the group ([2d3cfe4](https://github.com/craft-native/craft/commit/2d3cfe4)) _(by Chris)_
- **packaging**: retain the stable native agent executable path ([a2aa1bb](https://github.com/craft-native/craft/commit/a2aa1bb)) _(by Chris)_
- **packaging**: give the native GUI agent a distinct executable ([3adc56a](https://github.com/craft-native/craft/commit/3adc56a)) _(by Chris)_
- **menubar**: keep the reveal arrow separate from reserved space ([26c685b](https://github.com/craft-native/craft/commit/26c685b)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.381...v0.0.382)

## 🧪 Tests

- **menubar**: preserve piped subprocess types in native fixture ([f574921](https://github.com/craft-native/craft/commit/f574921)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.380...v0.0.381)

## 🐛 Bug Fixes

- **menubar**: keep positional groups collapsed and reverse arrows ([b5235f7](https://github.com/craft-native/craft/commit/b5235f7)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.379...v0.0.380)

## 🐛 Bug Fixes

- **ios**: mirror the native tint setting in Zig config validation ([b8cd402](https://github.com/craft-native/craft/commit/b8cd402)) _(by Chris Breuer)_ ([#341](https://github.com/craft-native/craft/issues/341))

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.378...v0.0.379)

## 🚀 Features

- **ios**: configure native tint independently of page chrome ([cdacea6](https://github.com/craft-native/craft/commit/cdacea6)) _(by Chris Breuer)_ ([#341](https://github.com/craft-native/craft/issues/341))

## 🐛 Bug Fixes

- **ci**: place Android temporary data on checked runner disk ([13b8014](https://github.com/craft-native/craft/commit/13b8014)) _(by glennmichael123)_
- **browser**: capture checkpoint JSON before queued writes ([ec2f74a](https://github.com/craft-native/craft/commit/ec2f74a)) _(by glennmichael123)_
- **ci**: reserve disk space for stock Android emulators ([98f5b81](https://github.com/craft-native/craft/commit/98f5b81)) _(by glennmichael123)_
- **ios**: extend tabbed scroll content behind the tab bar ([30db7c6](https://github.com/craft-native/craft/commit/30db7c6)) _(by glennmichael123)_
- **ios**: reject stale startup frame timestamps ([ce7c0e2](https://github.com/craft-native/craft/commit/ce7c0e2)) _(by glennmichael123)_
- **ios**: bound and cancel native file imports ([2a27861](https://github.com/craft-native/craft/commit/2a27861)) _(by glennmichael123)_
- **ios**: bound file removal and report deletion failures ([98a704c](https://github.com/craft-native/craft/commit/98a704c)) _(by glennmichael123)_ ([#397](https://github.com/craft-native/craft/issues/397))
- **ios**: preserve native frame timing and cancellation ([5396e66](https://github.com/craft-native/craft/commit/5396e66)) _(by glennmichael123)_
- **ios**: share sound interruption state across screens ([b77e4a3](https://github.com/craft-native/craft/commit/b77e4a3)) _(by glennmichael123)_
- **ios**: gate sound playback during active interruptions ([7f452c5](https://github.com/craft-native/craft/commit/7f452c5)) _(by glennmichael123)_
- **ios**: serialize snapshot admission with disk queue submission ([979b8cd](https://github.com/craft-native/craft/commit/979b8cd)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: verify interrupted checkpoint recovery ([83ba2fe](https://github.com/craft-native/craft/commit/83ba2fe)) _(by glennmichael123)_
- **ios**: add atomic checkpoint interruption harness ([13b9f61](https://github.com/craft-native/craft/commit/13b9f61)) _(by glennmichael123)_
- **ios**: verify checkpoint recovery across app relaunch ([de6a439](https://github.com/craft-native/craft/commit/de6a439)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.377...v0.0.378)

## 🐛 Bug Fixes

- **ios**: stop reserving space for compact tab accessories ([6d6c3dc](https://github.com/craft-native/craft/commit/6d6c3dc)) _(by glennmichael123)_
- **ios**: reject snapshot access after screen disposal ([47c416c](https://github.com/craft-native/craft/commit/47c416c)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.376...v0.0.377)

## 🐛 Bug Fixes

- honor backend shutdown deadlines on macOS ([3892dc7](https://github.com/craft-native/craft/commit/3892dc7)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.375...v0.0.376)

## 🐛 Bug Fixes

- **heart-rate**: retain recordings through multi-day ultras ([437dea3](https://github.com/craft-native/craft/commit/437dea3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.374...v0.0.375)

## 🐛 Bug Fixes

- **ios**: keep countdown visible in every Live Activity presentation ([bac8d53](https://github.com/craft-native/craft/commit/bac8d53)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.373...v0.0.374)

## 🐛 Bug Fixes

- **ios**: preserve speech cleanup in restricted runtimes ([58a322f](https://github.com/craft-native/craft/commit/58a322f)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.372...v0.0.373)

## 🧪 Tests

- **ios**: enforce expanded tabs throughout native scrolling ([32d5d9b](https://github.com/craft-native/craft/commit/32d5d9b)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.371...v0.0.372)

## 🐛 Bug Fixes

- **ci**: verify expanded tabs and bound native test workers ([11a608e](https://github.com/craft-native/craft/commit/11a608e)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.370...v0.0.371)

## 🚀 Features

- **ios**: preserve incremental builds with per-app runtime sources ([fc8f9b7](https://github.com/craft-native/craft/commit/fc8f9b7)) _(by glennmichael123)_
- **ios**: build and verify app-specific Zig runtime archives ([8e476e3](https://github.com/craft-native/craft/commit/8e476e3)) _(by glennmichael123)_
- **ios**: compile Zig runtimes with per-app permission profiles ([883d75b](https://github.com/craft-native/craft/commit/883d75b)) _(by glennmichael123)_
- **sdk**: type and test live workout discard ([cfa68bd](https://github.com/craft-native/craft/commit/cfa68bd)) _(by glennmichael123)_
- **ios**: expose non-saving live workout discard ([dcfa35f](https://github.com/craft-native/craft/commit/dcfa35f)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: keep tabs expanded with compact message accessories ([70ea0a6](https://github.com/craft-native/craft/commit/70ea0a6)) _(by Chris Breuer)_
- **ios**: synchronize permission metadata with verified app runtimes ([13686a5](https://github.com/craft-native/craft/commit/13686a5)) _(by glennmichael123)_
- **ios**: gate Bluetooth and HealthKit services at build time ([e14e671](https://github.com/craft-native/craft/commit/e14e671)) _(by glennmichael123)_
- **ios**: compile disabled permission APIs out of native and web hosts ([39067b0](https://github.com/craft-native/craft/commit/39067b0)) _(by glennmichael123)_
- **ios**: compile out disabled Apple Music permission APIs ([acc8eca](https://github.com/craft-native/craft/commit/acc8eca)) _(by glennmichael123)_
- **ios**: deliver workout callbacks through the owning main queue ([06b723b](https://github.com/craft-native/craft/commit/06b723b)) _(by glennmichael123)_
- **ios**: preserve native workout discard through bundle bootstrap ([5430c64](https://github.com/craft-native/craft/commit/5430c64)) _(by glennmichael123)_

## 🧪 Tests

- **macos**: cover HTTP tray callbacks through menu tracking ([aac551a](https://github.com/craft-native/craft/commit/aac551a)) _(by glennmichael123)_
- **ios**: verify permission APIs in linked runtime binaries ([629d585](https://github.com/craft-native/craft/commit/629d585)) _(by glennmichael123)_

## 🤖 Continuous Integration

- **ios**: validate matching permission profiles in both runtime legs ([2d9a119](https://github.com/craft-native/craft/commit/2d9a119)) _(by glennmichael123)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' ([8a59fd9](https://github.com/craft-native/craft/commit/8a59fd9)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.369...v0.0.370)

## 🚀 Features

- **ios**: add opt-in solid native switches ([bfe5af0](https://github.com/craft-native/craft/commit/bfe5af0)) _(by glennmichael123)_

## 🐛 Bug Fixes

- allow managed backends to flush state on shutdown ([f8005eb](https://github.com/craft-native/craft/commit/f8005eb)) _(by Chris Breuer)_
- **runtime**: retain safe native eval exception details ([c120294](https://github.com/craft-native/craft/commit/c120294)) _(by glennmichael123)_
- **ios**: preserve native shortcuts during bundle bootstrap ([0dc4936](https://github.com/craft-native/craft/commit/0dc4936)) _(by glennmichael123)_
- **android**: discard cancelled native file imports ([288a42f](https://github.com/craft-native/craft/commit/288a42f)) _(by glennmichael123)_
- **android**: retain audio focus state across volume changes ([d28e116](https://github.com/craft-native/craft/commit/d28e116)) _(by glennmichael123)_
- **ios**: restore the native screen shortcuts module, and pin it ([01b7bbd](https://github.com/craft-native/craft/commit/01b7bbd)) _(by glennmichael123)_ ([#415](https://github.com/craft-native/craft/issues/415), [#412](https://github.com/craft-native/craft/issues/412))
- **ios**: discard undelivered native file imports ([d49fde7](https://github.com/craft-native/craft/commit/d49fde7)) _(by glennmichael123)_
- **ios**: settle cancelled native audio loads ([3edd036](https://github.com/craft-native/craft/commit/3edd036)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: cover solid switch taps drags and native fallback ([e0a3fc4](https://github.com/craft-native/craft/commit/e0a3fc4)) _(by glennmichael123)_
- **cli**: enforce native eval diagnostic regressions ([6d3bdc5](https://github.com/craft-native/craft/commit/6d3bdc5)) _(by glennmichael123)_

## 📄 Miscellaneous

- Merge pull request #423 from craft-native/fix/native-screen-shortcuts-module ([0da4ba7](https://github.com/craft-native/craft/commit/0da4ba7)) _(by Glenn Michael Torregosa)_ ([#423](https://github.com/craft-native/craft/issues/423))

## Contributors

- _Chris Breuer_
- _Glenn Michael Torregosa_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.368...v0.0.369)

## 🐛 Bug Fixes

- **android**: remove owned emulator state after reaping its process ([9b18051](https://github.com/craft-native/craft/commit/9b18051)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.367...v0.0.368)

## 🐛 Bug Fixes

- **android**: preserve native text field accessibility metadata ([4c6bc18](https://github.com/craft-native/craft/commit/4c6bc18)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.366...v0.0.367)

## 🐛 Bug Fixes

- **keychain**: wait for interactive authentication decisions ([3a90d44](https://github.com/craft-native/craft/commit/3a90d44)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.365...v0.0.366)

## 🐛 Bug Fixes

- **keychain**: run credential operations off the main thread ([3395ead](https://github.com/craft-native/craft/commit/3395ead)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.364...v0.0.365)

## 🐛 Bug Fixes

- **bridge**: await native Keychain mutations ([e0fc436](https://github.com/craft-native/craft/commit/e0fc436)) _(by Chris Breuer)_
- **keychain**: persist native Apple credentials securely ([d430345](https://github.com/craft-native/craft/commit/d430345)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.363...v0.0.364)

## 🚀 Features

- **window**: support rounded corners using public AppKit APIs ([24a5925](https://github.com/craft-native/craft/commit/24a5925)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **window**: activate accessory apps before focusing WebViews ([f0c6950](https://github.com/craft-native/craft/commit/f0c6950)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.362...v0.0.363)

## 🐛 Bug Fixes

- **clipboard**: honor declared pasteboard source identity ([a2e3470](https://github.com/craft-native/craft/commit/a2e3470)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.361...v0.0.362)

## 🐛 Bug Fixes

- **native**: avoid reaping a bundled helper twice ([a724934](https://github.com/craft-native/craft/commit/a724934)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.360...v0.0.361)

## 🚀 Features

- **macos**: add real app icons and protected clipboard snapshots ([c801930](https://github.com/craft-native/craft/commit/c801930)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.355...v0.0.360)

## 🚀 Features

- **ios**: register native home-screen quick actions ([0dd6c64](https://github.com/craft-native/craft/commit/0dd6c64)) _(by glennmichael123)_
- **ios**: host native route tabs in UITabBarController ([864d43a](https://github.com/craft-native/craft/commit/864d43a)) _(by glennmichael123)_
- **vulkan**: add Android native-window surface adapter ([2e71b04](https://github.com/craft-native/craft/commit/2e71b04)) _(by glennmichael123)_
- **android**: share marker photos across native map providers ([d5ac78f](https://github.com/craft-native/craft/commit/d5ac78f)) _(by glennmichael123)_
- **ios**: render custom map marker photos ([aa11b43](https://github.com/craft-native/craft/commit/aa11b43)) _(by glennmichael123)_
- **android**: handle native audio focus ([677444c](https://github.com/craft-native/craft/commit/677444c)) _(by glennmichael123)_
- **android**: support native document imports ([6783c11](https://github.com/craft-native/craft/commit/6783c11)) _(by glennmichael123)_
- **android**: add native screen audio playback ([acbe714](https://github.com/craft-native/craft/commit/acbe714)) _(by glennmichael123)_
- **js**: add persistent typed host handles ([398d9b8](https://github.com/craft-native/craft/commit/398d9b8)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: discover system-connected Bluetooth peripherals ([146096d](https://github.com/craft-native/craft/commit/146096d)) _(by Chris)_
- **macos**: activate visible windows in tray apps ([8694a21](https://github.com/craft-native/craft/commit/8694a21)) _(by glennmichael123)_
- **ios**: retain system tab items and track scroll chrome ([714c555](https://github.com/craft-native/craft/commit/714c555)) _(by glennmichael123)_
- **ios**: break snapshot host callback retain cycles ([67f221d](https://github.com/craft-native/craft/commit/67f221d)) _(by glennmichael123)_
- **ios**: keep interrupted audio explicitly resumable ([7b77ee0](https://github.com/craft-native/craft/commit/7b77ee0)) _(by glennmichael123)_
- **android**: scope audio cancellation and preserve playback state ([6499cbf](https://github.com/craft-native/craft/commit/6499cbf)) _(by glennmichael123)_
- **native**: accept STX marker photo prop spellings ([59e705f](https://github.com/craft-native/craft/commit/59e705f)) _(by glennmichael123)_
- **android**: load kept images before network requests ([1e866bb](https://github.com/craft-native/craft/commit/1e866bb)) _(by glennmichael123)_
- **ios**: display private images from kept media ([22afd64](https://github.com/craft-native/craft/commit/22afd64)) _(by glennmichael123)_
- recompute Android safe-area padding when edges change ([9b8d314](https://github.com/craft-native/craft/commit/9b8d314)) _(by Chris Breuer)_
- refresh Android traits from the committed screen root ([69ac6f5](https://github.com/craft-native/craft/commit/69ac6f5)) _(by Chris Breuer)_
- apply live Android status bar properties ([3cb92a3](https://github.com/craft-native/craft/commit/3cb92a3)) _(by Chris Breuer)_
- **ios**: reject checkpoints after screen deallocation ([85f2189](https://github.com/craft-native/craft/commit/85f2189)) _(by glennmichael123)_
- **ios**: clean failed photo imports ([c880b08](https://github.com/craft-native/craft/commit/c880b08)) _(by glennmichael123)_
- **ios**: reject checkpoint completions after disposal ([d56c95d](https://github.com/craft-native/craft/commit/d56c95d)) _(by glennmichael123)_
- **android**: reject pending checkpoints on screen close ([86baf40](https://github.com/craft-native/craft/commit/86baf40)) _(by glennmichael123)_
- **ios**: report missing native audio handles ([47715ec](https://github.com/craft-native/craft/commit/47715ec)) _(by glennmichael123)_
- **android**: clean up cancelled media imports ([8d164c6](https://github.com/craft-native/craft/commit/8d164c6)) _(by glennmichael123)_
- **ios**: restore nested press gesture delegation ([d7f56af](https://github.com/craft-native/craft/commit/d7f56af)) _(by glennmichael123)_
- **ios**: resume native audio after interruption ([f47f796](https://github.com/craft-native/craft/commit/f47f796)) _(by glennmichael123)_
- **android**: validate native checkpoints ([266540d](https://github.com/craft-native/craft/commit/266540d)) _(by glennmichael123)_
- **ios**: close native interaction capability gaps ([17e09f4](https://github.com/craft-native/craft/commit/17e09f4)) _(by glennmichael123)_

## 🧪 Tests

- **macos**: verify native tray callback delivery ([fcf20ea](https://github.com/craft-native/craft/commit/fcf20ea)) _(by glennmichael123)_
- **native**: verify and document the shortcuts bridge contract ([be0f625](https://github.com/craft-native/craft/commit/be0f625)) _(by glennmichael123)_
- **android**: isolate kept image document from home updates ([7151c36](https://github.com/craft-native/craft/commit/7151c36)) _(by glennmichael123)_
- **ios**: compare controlled switch taps with unmodified UIKit ([198add5](https://github.com/craft-native/craft/commit/198add5)) _(by glennmichael123)_
- **android**: exercise kept image source mutations on mounted views ([2107ffe](https://github.com/craft-native/craft/commit/2107ffe)) _(by glennmichael123)_
- **native**: the writeImage contract matches the signature it now has ([795137d](https://github.com/craft-native/craft/commit/795137d)) _(by glennmichael123)_
- verify live system appearance with the corrected STX compiler ([f018781](https://github.com/craft-native/craft/commit/f018781)) _(by Chris Breuer)_
- exercise live Android status bar contrast on device ([e1f3cdc](https://github.com/craft-native/craft/commit/e1f3cdc)) _(by Chris Breuer)_
- **native**: pin frame clock host contracts ([9409e61](https://github.com/craft-native/craft/commit/9409e61)) _(by glennmichael123)_

## 🧹 Chores

- release v0.0.359 ([3c34c8a](https://github.com/craft-native/craft/commit/3c34c8a)) _(by glennmichael123)_
- release v0.0.358 ([fd85cd1](https://github.com/craft-native/craft/commit/fd85cd1)) _(by Chris)_
- release v0.0.357 ([8d52975](https://github.com/craft-native/craft/commit/8d52975)) _(by Chris)_
- release v0.0.356 ([0a609bd](https://github.com/craft-native/craft/commit/0a609bd)) _(by Chris)_

## 📄 Miscellaneous

- Merge pull request #415 from craft-native/codex/issues-388-400-344 ([f28fc0b](https://github.com/craft-native/craft/commit/f28fc0b)) _(by Glenn Michael Torregosa)_ ([#415](https://github.com/craft-native/craft/issues/415), [#401](https://github.com/craft-native/craft/issues/401))
- Merge remote-tracking branch 'origin/main' into codex/issues-388-400-344 ([7a7075d](https://github.com/craft-native/craft/commit/7a7075d)) _(by glennmichael123)_
- Merge remote-tracking branch 'origin/main' into codex/issues-388-400-344 ([b1f3247](https://github.com/craft-native/craft/commit/b1f3247)) _(by glennmichael123)_
- Merge remote-tracking branch 'origin/main' into codex/issues-388-400-344 ([f6929b7](https://github.com/craft-native/craft/commit/f6929b7)) _(by glennmichael123)_
- Revert "feat(js): add persistent typed host handles" ([36b1777](https://github.com/craft-native/craft/commit/36b1777)) _(by glennmichael123)_

## Contributors

- _Chris_
- _Chris Breuer_
- _Glenn Michael Torregosa_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.358...v0.0.359)

## 🚀 Features

- **vulkan**: add Android native-window surface adapter ([2e71b04](https://github.com/craft-native/craft/commit/2e71b04)) _(by glennmichael123)_
- **android**: share marker photos across native map providers ([d5ac78f](https://github.com/craft-native/craft/commit/d5ac78f)) _(by glennmichael123)_
- **ios**: render custom map marker photos ([aa11b43](https://github.com/craft-native/craft/commit/aa11b43)) _(by glennmichael123)_
- **android**: handle native audio focus ([677444c](https://github.com/craft-native/craft/commit/677444c)) _(by glennmichael123)_
- **android**: support native document imports ([6783c11](https://github.com/craft-native/craft/commit/6783c11)) _(by glennmichael123)_
- **android**: add native screen audio playback ([acbe714](https://github.com/craft-native/craft/commit/acbe714)) _(by glennmichael123)_
- **js**: add persistent typed host handles ([398d9b8](https://github.com/craft-native/craft/commit/398d9b8)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: break snapshot host callback retain cycles ([67f221d](https://github.com/craft-native/craft/commit/67f221d)) _(by glennmichael123)_
- **ios**: keep interrupted audio explicitly resumable ([7b77ee0](https://github.com/craft-native/craft/commit/7b77ee0)) _(by glennmichael123)_
- **android**: scope audio cancellation and preserve playback state ([6499cbf](https://github.com/craft-native/craft/commit/6499cbf)) _(by glennmichael123)_
- **native**: accept STX marker photo prop spellings ([59e705f](https://github.com/craft-native/craft/commit/59e705f)) _(by glennmichael123)_
- **android**: load kept images before network requests ([1e866bb](https://github.com/craft-native/craft/commit/1e866bb)) _(by glennmichael123)_
- **ios**: display private images from kept media ([22afd64](https://github.com/craft-native/craft/commit/22afd64)) _(by glennmichael123)_
- **ios**: reject checkpoints after screen deallocation ([85f2189](https://github.com/craft-native/craft/commit/85f2189)) _(by glennmichael123)_
- **ios**: clean failed photo imports ([c880b08](https://github.com/craft-native/craft/commit/c880b08)) _(by glennmichael123)_
- **ios**: reject checkpoint completions after disposal ([d56c95d](https://github.com/craft-native/craft/commit/d56c95d)) _(by glennmichael123)_
- **android**: reject pending checkpoints on screen close ([86baf40](https://github.com/craft-native/craft/commit/86baf40)) _(by glennmichael123)_
- **ios**: report missing native audio handles ([47715ec](https://github.com/craft-native/craft/commit/47715ec)) _(by glennmichael123)_
- **android**: clean up cancelled media imports ([8d164c6](https://github.com/craft-native/craft/commit/8d164c6)) _(by glennmichael123)_
- **ios**: restore nested press gesture delegation ([d7f56af](https://github.com/craft-native/craft/commit/d7f56af)) _(by glennmichael123)_
- **ios**: resume native audio after interruption ([f47f796](https://github.com/craft-native/craft/commit/f47f796)) _(by glennmichael123)_
- **android**: validate native checkpoints ([266540d](https://github.com/craft-native/craft/commit/266540d)) _(by glennmichael123)_
- **ios**: close native interaction capability gaps ([17e09f4](https://github.com/craft-native/craft/commit/17e09f4)) _(by glennmichael123)_

## 🧪 Tests

- **android**: isolate kept image document from home updates ([7151c36](https://github.com/craft-native/craft/commit/7151c36)) _(by glennmichael123)_
- **ios**: compare controlled switch taps with unmodified UIKit ([198add5](https://github.com/craft-native/craft/commit/198add5)) _(by glennmichael123)_
- **android**: exercise kept image source mutations on mounted views ([2107ffe](https://github.com/craft-native/craft/commit/2107ffe)) _(by glennmichael123)_
- **native**: the writeImage contract matches the signature it now has ([795137d](https://github.com/craft-native/craft/commit/795137d)) _(by glennmichael123)_
- **native**: pin frame clock host contracts ([9409e61](https://github.com/craft-native/craft/commit/9409e61)) _(by glennmichael123)_

## 📄 Miscellaneous

- Merge pull request #415 from craft-native/codex/issues-388-400-344 ([f28fc0b](https://github.com/craft-native/craft/commit/f28fc0b)) _(by Glenn Michael Torregosa)_ ([#415](https://github.com/craft-native/craft/issues/415), [#401](https://github.com/craft-native/craft/issues/401))
- Merge remote-tracking branch 'origin/main' into codex/issues-388-400-344 ([7a7075d](https://github.com/craft-native/craft/commit/7a7075d)) _(by glennmichael123)_
- Merge remote-tracking branch 'origin/main' into codex/issues-388-400-344 ([b1f3247](https://github.com/craft-native/craft/commit/b1f3247)) _(by glennmichael123)_
- Merge remote-tracking branch 'origin/main' into codex/issues-388-400-344 ([f6929b7](https://github.com/craft-native/craft/commit/f6929b7)) _(by glennmichael123)_
- Revert "feat(js): add persistent typed host handles" ([36b1777](https://github.com/craft-native/craft/commit/36b1777)) _(by glennmichael123)_

## Contributors

- _Glenn Michael Torregosa_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.357...v0.0.358)

## 🐛 Bug Fixes

- recompute Android safe-area padding when edges change ([9b8d314](https://github.com/craft-native/craft/commit/9b8d314)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.356...v0.0.357)

## 🐛 Bug Fixes

- refresh Android traits from the committed screen root ([69ac6f5](https://github.com/craft-native/craft/commit/69ac6f5)) _(by Chris Breuer)_

## 🧪 Tests

- verify live system appearance with the corrected STX compiler ([f018781](https://github.com/craft-native/craft/commit/f018781)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.355...v0.0.356)

## 🐛 Bug Fixes

- apply live Android status bar properties ([3cb92a3](https://github.com/craft-native/craft/commit/3cb92a3)) _(by Chris Breuer)_

## 🧪 Tests

- exercise live Android status bar contrast on device ([e1f3cdc](https://github.com/craft-native/craft/commit/e1f3cdc)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.354...v0.0.355)

## 🐛 Bug Fixes

- preserve native sharing evidence across accessibility updates ([d728b6b](https://github.com/craft-native/craft/commit/d728b6b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.353...v0.0.354)

## 🐛 Bug Fixes

- **ios**: persist account-scoped snapshot names ([d3a5c9c](https://github.com/craft-native/craft/commit/d3a5c9c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.352...v0.0.353)

## 🚀 Features

- add bounded native Bluetooth notification streams ([0055562](https://github.com/craft-native/craft/commit/0055562)) _(by Chris Breuer)_

## 🧪 Tests

- retain nested conversation viewport through style updates ([4a98721](https://github.com/craft-native/craft/commit/4a98721)) _(by Chris Breuer)_
- await Android system bar inset delivery ([bdc4c8b](https://github.com/craft-native/craft/commit/bdc4c8b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.351...v0.0.352)

## 🐛 Bug Fixes

- keep Android screen roots sized to their viewport ([9fff34b](https://github.com/craft-native/craft/commit/9fff34b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.350...v0.0.351)

## 🐛 Bug Fixes

- sign disk image containers before notarization ([901c984](https://github.com/craft-native/craft/commit/901c984)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.349...v0.0.350)

## 🐛 Bug Fixes

- keep native dialogs pending until the user responds ([9c2c568](https://github.com/craft-native/craft/commit/9c2c568)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.348...v0.0.349)

## 🚀 Features

- expose the webview runtime profile in the SDK ([aef9c7a](https://github.com/craft-native/craft/commit/aef9c7a)) _(by Chris Breuer)_
- publish compact macOS webview runtime profiles ([329d465](https://github.com/craft-native/craft/commit/329d465)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- select public runtimes for prebuilt App Store bundles ([7e452ff](https://github.com/craft-native/craft/commit/7e452ff)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.347...v0.0.348)

## 🐛 Bug Fixes

- retain stretched component roots during deferred AppKit layout ([0b7c829](https://github.com/craft-native/craft/commit/0b7c829)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.346...v0.0.347)

## 🚀 Features

- configure native window chrome and inspect visible layout ([388f266](https://github.com/craft-native/craft/commit/388f266)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- preserve native component layout and drawing bounds ([443875d](https://github.com/craft-native/craft/commit/443875d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.345...v0.0.346)

## 🐛 Bug Fixes

- **mobile**: deliver network status and changes to native screens ([d600c3b](https://github.com/craft-native/craft/commit/d600c3b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.344...v0.0.345)

## 🐛 Bug Fixes

- expire Android voice captures independently of uploads ([4f6c0ca](https://github.com/craft-native/craft/commit/4f6c0ca)) _(by Chris Breuer)_
- erase interrupted native voice captures promptly ([e23c92f](https://github.com/craft-native/craft/commit/e23c92f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.343...v0.0.344)

## 🐛 Bug Fixes

- stop native journeys when setup hooks fail ([5e59da2](https://github.com/craft-native/craft/commit/5e59da2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.342...v0.0.343)

## 🐛 Bug Fixes

- keep native voice startup responsive and cancellable ([08d840d](https://github.com/craft-native/craft/commit/08d840d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.341...v0.0.342)

## 🐛 Bug Fixes

- preserve native tab return parameters ([266f31a](https://github.com/craft-native/craft/commit/266f31a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.340...v0.0.341)

## 🐛 Bug Fixes

- close synchronous storage with its native screen ([05635c6](https://github.com/craft-native/craft/commit/05635c6)) _(by Chris)_
- record native teardown markers before their bridge closes ([78ad3b5](https://github.com/craft-native/craft/commit/78ad3b5)) _(by Chris)_
- register the original Windows Vulkan test driver ([d412bb0](https://github.com/craft-native/craft/commit/d412bb0)) _(by Chris Breuer)_
- cancel native requests when retained screens dispose ([604c518](https://github.com/craft-native/craft/commit/604c518)) _(by Chris Breuer)_
- cancel queued iOS storage before it commits ([3ffde4f](https://github.com/craft-native/craft/commit/3ffde4f)) _(by Chris Breuer)_
- stop queued storage work when the native host closes ([0a775b5](https://github.com/craft-native/craft/commit/0a775b5)) _(by Chris Breuer)_
- cancel queued Android storage before it commits ([6142858](https://github.com/craft-native/craft/commit/6142858)) _(by Chris Breuer)_

## 🧪 Tests

- require guarded storage in the iOS unmount contract ([447e6ed](https://github.com/craft-native/craft/commit/447e6ed)) _(by Chris)_
- verify native teardown and cancellation on both Android APIs ([a630c96](https://github.com/craft-native/craft/commit/a630c96)) _(by Chris)_
- isolate native preference domains across parallel executables ([d626732](https://github.com/craft-native/craft/commit/d626732)) _(by Chris Breuer)_
- reject synchronous checkpoint writes after native screen disposal ([120b13b](https://github.com/craft-native/craft/commit/120b13b)) _(by Chris Breuer)_
- retain the closed screen through late request verification ([c54b3de](https://github.com/craft-native/craft/commit/c54b3de)) _(by Chris Breuer)_
- focus native checkpoint diagnostics while preserving release gates ([a43484f](https://github.com/craft-native/craft/commit/a43484f)) _(by Chris Breuer)_
- keep queued checkpoints unchanged when native screens close ([34c8527](https://github.com/craft-native/craft/commit/34c8527)) _(by Chris Breuer)_
- preserve checkpoints after native host disposal ([39c272f](https://github.com/craft-native/craft/commit/39c272f)) _(by Chris Breuer)_
- exercise queued storage cancellation on Android ([cd92cfb](https://github.com/craft-native/craft/commit/cd92cfb)) _(by Chris Breuer)_
- preserve checkpoints when queued native storage is cancelled ([a617378](https://github.com/craft-native/craft/commit/a617378)) _(by Chris Breuer)_

## 🧹 Chores

- integrate current Craft 340 release metadata ([6fdd8eb](https://github.com/craft-native/craft/commit/6fdd8eb)) _(by Chris)_
- integrate current Craft Store runtime fixes ([4bbe926](https://github.com/craft-native/craft/commit/4bbe926)) _(by Chris)_
- integrate upstream Craft 339 before native verification ([6fab4a1](https://github.com/craft-native/craft/commit/6fab4a1)) _(by Chris)_
- integrate upstream Craft 338 and native driver registration ([0344e57](https://github.com/craft-native/craft/commit/0344e57)) _(by Chris Breuer)_
- integrate current Craft source changes ([e1c7171](https://github.com/craft-native/craft/commit/e1c7171)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.339...v0.0.340)

## 🐛 Bug Fixes

- **packaging**: reject private API markers in Store providers ([1fe5672](https://github.com/craft-native/craft/commit/1fe5672)) _(by Chris Breuer)_
- **macos**: enforce public WebKit capabilities in Store runtimes ([a92d89e](https://github.com/craft-native/craft/commit/a92d89e)) _(by Chris Breuer)_

## 🧪 Tests

- **sdk**: budget the isolated compiler integration explicitly ([7cb3695](https://github.com/craft-native/craft/commit/7cb3695)) _(by Chris Breuer)_
- **macos**: verify WebKit rendering across distribution variants ([b4ac284](https://github.com/craft-native/craft/commit/b4ac284)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.338...v0.0.339)

## 🐛 Bug Fixes

- clear stale native rows when recycled lists rebind empty ([a3f82dd](https://github.com/craft-native/craft/commit/a3f82dd)) _(by Chris Breuer)_
- keep native list rows visible and avoid redundant layout work ([bbfd559](https://github.com/craft-native/craft/commit/bbfd559)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.337...v0.0.338)

## 🐛 Bug Fixes

- **ci**: register the Vulkan driver for elevated Windows acceptance ([58a0d6c](https://github.com/craft-native/craft/commit/58a0d6c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.336...v0.0.337)

## 🧪 Tests

- **release**: bound process integration checks independently ([a174472](https://github.com/craft-native/craft/commit/a174472)) _(by Chris Breuer)_
- **menubar**: await native activation state instead of a fixed sleep ([29df4e0](https://github.com/craft-native/craft/commit/29df4e0)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.335...v0.0.336)

## 🐛 Bug Fixes

- **ci**: budget cold native fixture provisioning ([300bb8b](https://github.com/craft-native/craft/commit/300bb8b)) _(by Chris Breuer)_
- report native Vulkan initialization failure stages ([2236633](https://github.com/craft-native/craft/commit/2236633)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.334...v0.0.335)

## 🐛 Bug Fixes

- **packaging**: expose native host window appearance options ([9fa520b](https://github.com/craft-native/craft/commit/9fa520b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.333...v0.0.334)

## 🐛 Bug Fixes

- **menubar**: verify hidden owners using displayed native slots ([efdd014](https://github.com/craft-native/craft/commit/efdd014)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.332...v0.0.333)

## 🐛 Bug Fixes

- **ci**: discover the installed Visual Studio C++ generator ([9b23a61](https://github.com/craft-native/craft/commit/9b23a61)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.331...v0.0.332)

## 🚀 Features

- **packaging**: run sandboxed server apps under the public native host ([8a62555](https://github.com/craft-native/craft/commit/8a62555)) _(by Chris Breuer)_
- **macos**: publish a public-only Craft runtime for App Store apps ([49fcb0b](https://github.com/craft-native/craft/commit/49fcb0b)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- use native Win32 waits in Vulkan acceptance host ([a63d755](https://github.com/craft-native/craft/commit/a63d755)) _(by Chris)_

## 🧹 Chores

- **deps**: upgrade Bumpx to preserve ignored dependency caches ([1b47783](https://github.com/craft-native/craft/commit/1b47783)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.330...v0.0.331)

## 🚀 Features

- present shared Vulkan frames on owned Win32 windows ([7fb8a24](https://github.com/craft-native/craft/commit/7fb8a24)) _(by Chris)_
- own native Windows command trees with Job Objects ([ff375b0](https://github.com/craft-native/craft/commit/ff375b0)) _(by Chris)_
- present native Xlib frames with bounded Vulkan ownership ([e08f9d4](https://github.com/craft-native/craft/commit/e08f9d4)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: preserve foreground chrome during background tab updates ([fcbab7f](https://github.com/craft-native/craft/commit/fcbab7f)) _(by Chris Breuer)_
- retain native fixture state until every command confirms disposal ([6035c11](https://github.com/craft-native/craft/commit/6035c11)) _(by Chris)_
- support caller-owned native graphics consumers ([cadec95](https://github.com/craft-native/craft/commit/cadec95)) _(by Chris)_
- isolate GPU runtime dependencies and update clock calls ([34f9e2f](https://github.com/craft-native/craft/commit/34f9e2f)) _(by Chris)_

## 🧪 Tests

- capture native Win32 frames with pinned Vulkan sources ([67f3245](https://github.com/craft-native/craft/commit/67f3245)) _(by Chris)_
- verify Vulkan pixels in an owned native Xlib window ([de9437f](https://github.com/craft-native/craft/commit/de9437f)) _(by Chris)_

## 🤖 Continuous Integration

- require native Win32 Vulkan display and ownership checks ([5d8c4c2](https://github.com/craft-native/craft/commit/5d8c4c2)) _(by Chris)_
- require native Linux Vulkan presentation evidence ([32573e8](https://github.com/craft-native/craft/commit/32573e8)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.329...v0.0.330)

## 🧪 Tests

- verify displayed macOS Metal frames and disposal ([354d8c9](https://github.com/craft-native/craft/commit/354d8c9)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.328...v0.0.329)

## 🐛 Bug Fixes

- **ci**: wait for KVM device permission updates ([26efe04](https://github.com/craft-native/craft/commit/26efe04)) _(by Chris)_
- require healthy accelerated Android SDK acceptance ([1ee5523](https://github.com/craft-native/craft/commit/1ee5523)) _(by Chris)_

## 🧪 Tests

- **menubar**: retain native lifecycle failure diagnostics ([fc7debc](https://github.com/craft-native/craft/commit/fc7debc)) _(by Chris Breuer)_

## 🧹 Chores

- **ci**: retain failed Pantry toolchain state ([e311629](https://github.com/craft-native/craft/commit/e311629)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.327...v0.0.328)

## 🧪 Tests

- **ios**: stream native video fixtures with encoder backpressure ([63e9a27](https://github.com/craft-native/craft/commit/63e9a27)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.326...v0.0.327)

## 🧪 Tests

- **ios**: generate dense video fixtures with software encoding ([d8c13fd](https://github.com/craft-native/craft/commit/d8c13fd)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.325...v0.0.326)

## ⚡ Performance Improvements

- **ios**: read held-frame timing from native sample cursors ([13c6616](https://github.com/craft-native/craft/commit/13c6616)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.324...v0.0.325)

## 🚀 Features

- **menubar**: group native Apple controls by position ([b73034a](https://github.com/craft-native/craft/commit/b73034a)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **menubar**: scope grouping to the arrow display ([dba5a33](https://github.com/craft-native/craft/commit/dba5a33)) _(by Chris Breuer)_
- **packaging**: staple app tickets before creating installers ([e7262ad](https://github.com/craft-native/craft/commit/e7262ad)) _(by Chris Breuer)_
- **updater**: retry downloads after cached manifest responses ([f6c9851](https://github.com/craft-native/craft/commit/f6c9851)) _(by Chris Breuer)_
- **menubar**: group from the native arrow and displayed owners ([704d338](https://github.com/craft-native/craft/commit/704d338)) _(by Chris Breuer)_

## ⚡ Performance Improvements

- **menubar**: stop inventory at native status entries ([de39c1b](https://github.com/craft-native/craft/commit/de39c1b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.323...v0.0.324)

## 🐛 Bug Fixes

- bind microphone capture to the native screen lifetime ([61aca0f](https://github.com/craft-native/craft/commit/61aca0f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.322...v0.0.323)

## 🚀 Features

- record owned voice messages on Android ([ec8a511](https://github.com/craft-native/craft/commit/ec8a511)) _(by Chris Breuer)_
- record bounded private voice messages on iOS ([01934f1](https://github.com/craft-native/craft/commit/01934f1)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- allow for audio encoder padding within recording limits ([dfbc9da](https://github.com/craft-native/craft/commit/dfbc9da)) _(by Chris Breuer)_
- report emulator exits before boot accurately ([15f8203](https://github.com/craft-native/craft/commit/15f8203)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.321...v0.0.322)

## 🐛 Bug Fixes

- retain complete workout timelines outside activity payloads ([7a6ed0d](https://github.com/craft-native/craft/commit/7a6ed0d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.320...v0.0.321)

## 🐛 Bug Fixes

- close native activity runtimes and await switch updates ([69afbf5](https://github.com/craft-native/craft/commit/69afbf5)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.319...v0.0.320)

## 🚀 Features

- advance timed live activities with native workouts ([d1bdac9](https://github.com/craft-native/craft/commit/d1bdac9)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- connect native workout activity lifecycles ([d823280](https://github.com/craft-native/craft/commit/d823280)) _(by Chris Breuer)_

## ⚡ Performance Improvements

- pack native sources and optimise release binaries ([39d9d99](https://github.com/craft-native/craft/commit/39d9d99)) _(by Chris Breuer)_
- omit unused ML models from native Android builds ([6ecee9a](https://github.com/craft-native/craft/commit/6ecee9a)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: retain UIKit results outside temporary projects ([16f8363](https://github.com/craft-native/craft/commit/16f8363)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.304...v0.0.319)

## 🚀 Features

- **sdk**: expose native menu bar system-item policy ([f615fb2](https://github.com/craft-native/craft/commit/f615fb2)) _(by Chris Breuer)_
- **menubar**: make system-item verification configurable ([41ccbd4](https://github.com/craft-native/craft/commit/41ccbd4)) _(by Chris Breuer)_
- **native**: add controlled paging and platform font stacks ([26be292](https://github.com/craft-native/craft/commit/26be292)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- animate Android tabs and select accessory routes ([6765f96](https://github.com/craft-native/craft/commit/6765f96)) _(by Chris Breuer)_
- animate tab chrome and select accessory destinations ([04b5148](https://github.com/craft-native/craft/commit/04b5148)) _(by Chris Breuer)_
- **ios**: integrate verified extractor build admission ([c41ddf6](https://github.com/craft-native/craft/commit/c41ddf6)) _(by Chris)_
- **ios**: build capture tools before starting live setup ([a3c12a5](https://github.com/craft-native/craft/commit/a3c12a5)) _(by Chris)_
- **menubar**: verify native status items without scanning app windows ([16e7e54](https://github.com/craft-native/craft/commit/16e7e54)) _(by Chris Breuer)_
- **menubar**: keep unbundled native helpers visible ([ae553e3](https://github.com/craft-native/craft/commit/ae553e3)) _(by Chris Breuer)_
- **menubar**: preserve visible apps by native signing identity ([ce4df3b](https://github.com/craft-native/craft/commit/ce4df3b)) _(by Chris Breuer)_
- adopt upstream compiler-cache and publisher corrections ([e116e12](https://github.com/craft-native/craft/commit/e116e12)) _(by Chris)_
- **ios**: retain accessibility size for tab content viewers ([cb84784](https://github.com/craft-native/craft/commit/cb84784)) _(by Chris Breuer)_
- **ios**: align sticky headers with retargeted scroll offsets ([fa33362](https://github.com/craft-native/craft/commit/fa33362)) _(by Chris Breuer)_
- **ios**: cap tab chrome before resolving Dynamic Type metrics ([c194017](https://github.com/craft-native/craft/commit/c194017)) _(by Chris Breuer)_
- **menubar**: verify unlabeled icons by native accessibility identity ([cd5118c](https://github.com/craft-native/craft/commit/cd5118c)) _(by Chris Breuer)_
- **ci**: exclude downloaded Zig package caches from source lint ([ab73bf3](https://github.com/craft-native/craft/commit/ab73bf3)) _(by Chris Breuer)_
- **android**: finish native page snapping before reporting selection ([9d7986f](https://github.com/craft-native/craft/commit/9d7986f)) _(by Chris Breuer)_
- **ios**: preserve authored bounce options when restoring scroll axis ([d5de31d](https://github.com/craft-native/craft/commit/d5de31d)) _(by Chris Breuer)_
- **packaging**: give bundled native runtimes an agent app identity ([2c925f1](https://github.com/craft-native/craft/commit/2c925f1)) _(by Chris Breuer)_
- **menubar**: restore icons when native visibility changes the wrong group ([09e86f9](https://github.com/craft-native/craft/commit/09e86f9)) _(by Chris Breuer)_
- **ios**: retain paging axis and custom font weight ([4eb6256](https://github.com/craft-native/craft/commit/4eb6256)) _(by Chris Breuer)_
- **native**: initialize pager gesture tracking with its host ([e16dea0](https://github.com/craft-native/craft/commit/e16dea0)) _(by Chris Breuer)_
- **ci**: use the native Windows source archiver ([47ca70f](https://github.com/craft-native/craft/commit/47ca70f)) _(by Chris)_
- **ci**: resolve Zig packages through their native manifest ([b5770e3](https://github.com/craft-native/craft/commit/b5770e3)) _(by Chris)_
- **zig**: ship portable dependencies and complete native sources ([7ca7646](https://github.com/craft-native/craft/commit/7ca7646)) _(by Chris)_

## 📚 Documentation

- **menubar**: explain native system-module visibility policy ([e6cff24](https://github.com/craft-native/craft/commit/e6cff24)) _(by Chris Breuer)_
- describe portable Zig package verification ([621bf49](https://github.com/craft-native/craft/commit/621bf49)) _(by Chris)_

## 🧪 Tests

- rehearse every native mobile acceptance scope before release ([506ba93](https://github.com/craft-native/craft/commit/506ba93)) _(by Chris Breuer)_
- **ci**: cover Metal and hybrid acceptance scopes ([6d3d300](https://github.com/craft-native/craft/commit/6d3d300)) _(by Chris)_
- **ios**: give compositor heartbeat a native sized slot ([5b3e464](https://github.com/craft-native/craft/commit/5b3e464)) _(by Chris Breuer)_
- **ios**: retain hybrid HTTP startup diagnostics ([276433f](https://github.com/craft-native/craft/commit/276433f)) _(by Chris)_
- **ios**: align hybrid fixture request with startup budget ([6ab7afe](https://github.com/craft-native/craft/commit/6ab7afe)) _(by Chris Breuer)_
- **ios**: call fixture signal in legacy native conditions ([734c84f](https://github.com/craft-native/craft/commit/734c84f)) _(by Chris Breuer)_
- **ios**: capture held fixture without display RPC mutations ([44b7278](https://github.com/craft-native/craft/commit/44b7278)) _(by Chris Breuer)_
- **ios**: record live compositor frames for held system viewer ([1fa4e06](https://github.com/craft-native/craft/commit/1fa4e06)) _(by Chris Breuer)_
- **ios**: await complete native multiline edit delivery ([024439a](https://github.com/craft-native/craft/commit/024439a)) _(by Chris Breuer)_
- use fixture build deadline for native extractor compilation ([ddaa2f9](https://github.com/craft-native/craft/commit/ddaa2f9)) _(by Chris Breuer)_
- **ios**: cover viewer holds late in long recordings ([de6e01d](https://github.com/craft-native/craft/commit/de6e01d)) _(by Chris)_
- **ios**: decode held frames from original sample timestamps ([0786b0b](https://github.com/craft-native/craft/commit/0786b0b)) _(by Chris Breuer)_
- **ios**: suspend the main actor while awaiting queued layout ([27ff22a](https://github.com/craft-native/craft/commit/27ff22a)) _(by Chris)_
- **ios**: give each Metal suite its own execution lifecycle ([a141b01](https://github.com/craft-native/craft/commit/a141b01)) _(by Chris Breuer)_
- build native frame extractor before capture admission ([3b4d7f5](https://github.com/craft-native/craft/commit/3b4d7f5)) _(by Chris Breuer)_
- **ios**: prebuild and verify held-frame extractor provenance ([fd083ca](https://github.com/craft-native/craft/commit/fd083ca)) _(by Chris Breuer)_
- retain static native viewer frames during held input ([9df77bc](https://github.com/craft-native/craft/commit/9df77bc)) _(by Chris Breuer)_
- **ios**: retain original video sample timestamps ([586ab26](https://github.com/craft-native/craft/commit/586ab26)) _(by Chris Breuer)_
- **ios**: compile held-frame extractor against the macOS SDK ([0ebb073](https://github.com/craft-native/craft/commit/0ebb073)) _(by Chris Breuer)_
- **ios**: verify actual recorded frames during held tab gestures ([8e8ab58](https://github.com/craft-native/craft/commit/8e8ab58)) _(by Chris Breuer)_
- **ios**: own public screen recording through movie finalization ([6e51192](https://github.com/craft-native/craft/commit/6e51192)) _(by Chris Breuer)_
- **ios**: qualify actual recorded frames within native holds ([0e69abd](https://github.com/craft-native/craft/commit/0e69abd)) _(by Chris Breuer)_
- **ios**: reuse verified simctl for held screenshots ([e4c8217](https://github.com/craft-native/craft/commit/e4c8217)) _(by Chris Breuer)_
- **ios**: qualify public driver held-tab capture markers ([a8201ed](https://github.com/craft-native/craft/commit/a8201ed)) _(by Chris Breuer)_
- **ios**: share screenshot preflight command deadline ([5631427](https://github.com/craft-native/craft/commit/5631427)) _(by Chris Breuer)_
- **ios**: wait for screenshot control before viewer gesture ([00e2a54](https://github.com/craft-native/craft/commit/00e2a54)) _(by Chris Breuer)_
- **ios**: verify screenshot positive control before held capture ([c9d6e1a](https://github.com/craft-native/craft/commit/c9d6e1a)) _(by Chris Breuer)_
- retain the verified Craft tooling adoption ([e4d96e1](https://github.com/craft-native/craft/commit/e4d96e1)) _(by Chris)_
- **ios**: retain bounded viewer screenshot failure details ([1778c09](https://github.com/craft-native/craft/commit/1778c09)) _(by Chris Breuer)_
- **ios**: capture tab content viewer during native hold ([b92159d](https://github.com/craft-native/craft/commit/b92159d)) _(by Chris Breuer)_
- **ios**: hold native tab for independent content viewer capture ([657c2b4](https://github.com/craft-native/craft/commit/657c2b4)) _(by Chris Breuer)_
- support bounded standard XCTest holds on native tabs ([8a1a975](https://github.com/craft-native/craft/commit/8a1a975)) _(by Chris Breuer)_
- **ios**: retain sticky header geometry across day retargets ([8d7cf02](https://github.com/craft-native/craft/commit/8d7cf02)) _(by Chris Breuer)_
- **ios**: verify tab chrome at maximum accessibility text size ([06c7c48](https://github.com/craft-native/craft/commit/06c7c48)) _(by Chris Breuer)_
- align native scroll contract with paging host visibility ([9e86890](https://github.com/craft-native/craft/commit/9e86890)) _(by Chris Breuer)_
- await native pager settlement between geometry commands ([ed2c365](https://github.com/craft-native/craft/commit/ed2c365)) _(by Chris Breuer)_
- preserve pager bounce options and custom input font traits ([f7ba8d3](https://github.com/craft-native/craft/commit/f7ba8d3)) _(by Chris Breuer)_
- retain pager selection through held and locked gestures ([9cf0747](https://github.com/craft-native/craft/commit/9cf0747)) _(by Chris Breuer)_
- exercise native pager geometry gestures and font families ([9e7c53b](https://github.com/craft-native/craft/commit/9e7c53b)) _(by Chris Breuer)_

## 🧹 Chores

- **android**: retain verbose SDK provisioning errors ([8208daf](https://github.com/craft-native/craft/commit/8208daf)) _(by Chris)_
- release v0.0.318 ([fee8a08](https://github.com/craft-native/craft/commit/fee8a08)) _(by Chris Breuer)_
- preserve upstream compositor fixture sizing ([95b4325](https://github.com/craft-native/craft/commit/95b4325)) _(by Chris)_
- integrate upstream hybrid startup and dependency fixes ([aac46c0](https://github.com/craft-native/craft/commit/aac46c0)) _(by Chris)_
- release v0.0.317 ([3601d33](https://github.com/craft-native/craft/commit/3601d33)) _(by Chris Breuer)_
- **deps**: update fast-uri to patched 3.1.9 ([4476207](https://github.com/craft-native/craft/commit/4476207)) _(by Chris Breuer)_
- release v0.0.316 ([ab3dc55](https://github.com/craft-native/craft/commit/ab3dc55)) _(by Chris Breuer)_
- release v0.0.315 ([f6b1417](https://github.com/craft-native/craft/commit/f6b1417)) _(by Chris Breuer)_
- release v0.0.314 ([da9761f](https://github.com/craft-native/craft/commit/da9761f)) _(by Chris Breuer)_
- release v0.0.313 ([1ab173b](https://github.com/craft-native/craft/commit/1ab173b)) _(by Chris Breuer)_
- release v0.0.312 ([6571233](https://github.com/craft-native/craft/commit/6571233)) _(by Chris Breuer)_
- release v0.0.311 ([d47f4c0](https://github.com/craft-native/craft/commit/d47f4c0)) _(by Chris Breuer)_
- preserve v0.0.310 release metadata with host SDK checks ([91b4011](https://github.com/craft-native/craft/commit/91b4011)) _(by Chris Breuer)_
- release v0.0.310 ([7601def](https://github.com/craft-native/craft/commit/7601def)) _(by Chris Breuer)_
- integrate current Craft release metadata ([9e390f2](https://github.com/craft-native/craft/commit/9e390f2)) _(by Chris Breuer)_
- release v0.0.309 ([e4e92a1](https://github.com/craft-native/craft/commit/e4e92a1)) _(by Chris)_
- release v0.0.308 ([35cebb2](https://github.com/craft-native/craft/commit/35cebb2)) _(by Chris Breuer)_
- release v0.0.307 ([281c47d](https://github.com/craft-native/craft/commit/281c47d)) _(by Chris Breuer)_
- release v0.0.306 ([4ac50d7](https://github.com/craft-native/craft/commit/4ac50d7)) _(by Chris Breuer)_
- release v0.0.305 ([25e15e2](https://github.com/craft-native/craft/commit/25e15e2)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/settlers-metal-surface ([3c2bdb8](https://github.com/craft-native/craft/commit/3c2bdb8)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.304...v0.0.318)

## 🚀 Features

- **sdk**: expose native menu bar system-item policy ([f615fb2](https://github.com/craft-native/craft/commit/f615fb2)) _(by Chris Breuer)_
- **menubar**: make system-item verification configurable ([41ccbd4](https://github.com/craft-native/craft/commit/41ccbd4)) _(by Chris Breuer)_
- **native**: add controlled paging and platform font stacks ([26be292](https://github.com/craft-native/craft/commit/26be292)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- animate Android tabs and select accessory routes ([6765f96](https://github.com/craft-native/craft/commit/6765f96)) _(by Chris Breuer)_
- animate tab chrome and select accessory destinations ([04b5148](https://github.com/craft-native/craft/commit/04b5148)) _(by Chris Breuer)_
- **ios**: integrate verified extractor build admission ([c41ddf6](https://github.com/craft-native/craft/commit/c41ddf6)) _(by Chris)_
- **ios**: build capture tools before starting live setup ([a3c12a5](https://github.com/craft-native/craft/commit/a3c12a5)) _(by Chris)_
- **menubar**: verify native status items without scanning app windows ([16e7e54](https://github.com/craft-native/craft/commit/16e7e54)) _(by Chris Breuer)_
- **menubar**: keep unbundled native helpers visible ([ae553e3](https://github.com/craft-native/craft/commit/ae553e3)) _(by Chris Breuer)_
- **menubar**: preserve visible apps by native signing identity ([ce4df3b](https://github.com/craft-native/craft/commit/ce4df3b)) _(by Chris Breuer)_
- adopt upstream compiler-cache and publisher corrections ([e116e12](https://github.com/craft-native/craft/commit/e116e12)) _(by Chris)_
- **ios**: retain accessibility size for tab content viewers ([cb84784](https://github.com/craft-native/craft/commit/cb84784)) _(by Chris Breuer)_
- **ios**: align sticky headers with retargeted scroll offsets ([fa33362](https://github.com/craft-native/craft/commit/fa33362)) _(by Chris Breuer)_
- **ios**: cap tab chrome before resolving Dynamic Type metrics ([c194017](https://github.com/craft-native/craft/commit/c194017)) _(by Chris Breuer)_
- **menubar**: verify unlabeled icons by native accessibility identity ([cd5118c](https://github.com/craft-native/craft/commit/cd5118c)) _(by Chris Breuer)_
- **ci**: exclude downloaded Zig package caches from source lint ([ab73bf3](https://github.com/craft-native/craft/commit/ab73bf3)) _(by Chris Breuer)_
- **android**: finish native page snapping before reporting selection ([9d7986f](https://github.com/craft-native/craft/commit/9d7986f)) _(by Chris Breuer)_
- **ios**: preserve authored bounce options when restoring scroll axis ([d5de31d](https://github.com/craft-native/craft/commit/d5de31d)) _(by Chris Breuer)_
- **packaging**: give bundled native runtimes an agent app identity ([2c925f1](https://github.com/craft-native/craft/commit/2c925f1)) _(by Chris Breuer)_
- **menubar**: restore icons when native visibility changes the wrong group ([09e86f9](https://github.com/craft-native/craft/commit/09e86f9)) _(by Chris Breuer)_
- **ios**: retain paging axis and custom font weight ([4eb6256](https://github.com/craft-native/craft/commit/4eb6256)) _(by Chris Breuer)_
- **native**: initialize pager gesture tracking with its host ([e16dea0](https://github.com/craft-native/craft/commit/e16dea0)) _(by Chris Breuer)_
- **ci**: use the native Windows source archiver ([47ca70f](https://github.com/craft-native/craft/commit/47ca70f)) _(by Chris)_
- **ci**: resolve Zig packages through their native manifest ([b5770e3](https://github.com/craft-native/craft/commit/b5770e3)) _(by Chris)_
- **zig**: ship portable dependencies and complete native sources ([7ca7646](https://github.com/craft-native/craft/commit/7ca7646)) _(by Chris)_

## 📚 Documentation

- **menubar**: explain native system-module visibility policy ([e6cff24](https://github.com/craft-native/craft/commit/e6cff24)) _(by Chris Breuer)_
- describe portable Zig package verification ([621bf49](https://github.com/craft-native/craft/commit/621bf49)) _(by Chris)_

## 🧪 Tests

- **ios**: give compositor heartbeat a native sized slot ([5b3e464](https://github.com/craft-native/craft/commit/5b3e464)) _(by Chris Breuer)_
- **ios**: retain hybrid HTTP startup diagnostics ([276433f](https://github.com/craft-native/craft/commit/276433f)) _(by Chris)_
- **ios**: align hybrid fixture request with startup budget ([6ab7afe](https://github.com/craft-native/craft/commit/6ab7afe)) _(by Chris Breuer)_
- **ios**: call fixture signal in legacy native conditions ([734c84f](https://github.com/craft-native/craft/commit/734c84f)) _(by Chris Breuer)_
- **ios**: capture held fixture without display RPC mutations ([44b7278](https://github.com/craft-native/craft/commit/44b7278)) _(by Chris Breuer)_
- **ios**: record live compositor frames for held system viewer ([1fa4e06](https://github.com/craft-native/craft/commit/1fa4e06)) _(by Chris Breuer)_
- **ios**: await complete native multiline edit delivery ([024439a](https://github.com/craft-native/craft/commit/024439a)) _(by Chris Breuer)_
- use fixture build deadline for native extractor compilation ([ddaa2f9](https://github.com/craft-native/craft/commit/ddaa2f9)) _(by Chris Breuer)_
- **ios**: cover viewer holds late in long recordings ([de6e01d](https://github.com/craft-native/craft/commit/de6e01d)) _(by Chris)_
- **ios**: decode held frames from original sample timestamps ([0786b0b](https://github.com/craft-native/craft/commit/0786b0b)) _(by Chris Breuer)_
- **ios**: suspend the main actor while awaiting queued layout ([27ff22a](https://github.com/craft-native/craft/commit/27ff22a)) _(by Chris)_
- **ios**: give each Metal suite its own execution lifecycle ([a141b01](https://github.com/craft-native/craft/commit/a141b01)) _(by Chris Breuer)_
- build native frame extractor before capture admission ([3b4d7f5](https://github.com/craft-native/craft/commit/3b4d7f5)) _(by Chris Breuer)_
- **ios**: prebuild and verify held-frame extractor provenance ([fd083ca](https://github.com/craft-native/craft/commit/fd083ca)) _(by Chris Breuer)_
- retain static native viewer frames during held input ([9df77bc](https://github.com/craft-native/craft/commit/9df77bc)) _(by Chris Breuer)_
- **ios**: retain original video sample timestamps ([586ab26](https://github.com/craft-native/craft/commit/586ab26)) _(by Chris Breuer)_
- **ios**: compile held-frame extractor against the macOS SDK ([0ebb073](https://github.com/craft-native/craft/commit/0ebb073)) _(by Chris Breuer)_
- **ios**: verify actual recorded frames during held tab gestures ([8e8ab58](https://github.com/craft-native/craft/commit/8e8ab58)) _(by Chris Breuer)_
- **ios**: own public screen recording through movie finalization ([6e51192](https://github.com/craft-native/craft/commit/6e51192)) _(by Chris Breuer)_
- **ios**: qualify actual recorded frames within native holds ([0e69abd](https://github.com/craft-native/craft/commit/0e69abd)) _(by Chris Breuer)_
- **ios**: reuse verified simctl for held screenshots ([e4c8217](https://github.com/craft-native/craft/commit/e4c8217)) _(by Chris Breuer)_
- **ios**: qualify public driver held-tab capture markers ([a8201ed](https://github.com/craft-native/craft/commit/a8201ed)) _(by Chris Breuer)_
- **ios**: share screenshot preflight command deadline ([5631427](https://github.com/craft-native/craft/commit/5631427)) _(by Chris Breuer)_
- **ios**: wait for screenshot control before viewer gesture ([00e2a54](https://github.com/craft-native/craft/commit/00e2a54)) _(by Chris Breuer)_
- **ios**: verify screenshot positive control before held capture ([c9d6e1a](https://github.com/craft-native/craft/commit/c9d6e1a)) _(by Chris Breuer)_
- retain the verified Craft tooling adoption ([e4d96e1](https://github.com/craft-native/craft/commit/e4d96e1)) _(by Chris)_
- **ios**: retain bounded viewer screenshot failure details ([1778c09](https://github.com/craft-native/craft/commit/1778c09)) _(by Chris Breuer)_
- **ios**: capture tab content viewer during native hold ([b92159d](https://github.com/craft-native/craft/commit/b92159d)) _(by Chris Breuer)_
- **ios**: hold native tab for independent content viewer capture ([657c2b4](https://github.com/craft-native/craft/commit/657c2b4)) _(by Chris Breuer)_
- support bounded standard XCTest holds on native tabs ([8a1a975](https://github.com/craft-native/craft/commit/8a1a975)) _(by Chris Breuer)_
- **ios**: retain sticky header geometry across day retargets ([8d7cf02](https://github.com/craft-native/craft/commit/8d7cf02)) _(by Chris Breuer)_
- **ios**: verify tab chrome at maximum accessibility text size ([06c7c48](https://github.com/craft-native/craft/commit/06c7c48)) _(by Chris Breuer)_
- align native scroll contract with paging host visibility ([9e86890](https://github.com/craft-native/craft/commit/9e86890)) _(by Chris Breuer)_
- await native pager settlement between geometry commands ([ed2c365](https://github.com/craft-native/craft/commit/ed2c365)) _(by Chris Breuer)_
- preserve pager bounce options and custom input font traits ([f7ba8d3](https://github.com/craft-native/craft/commit/f7ba8d3)) _(by Chris Breuer)_
- retain pager selection through held and locked gestures ([9cf0747](https://github.com/craft-native/craft/commit/9cf0747)) _(by Chris Breuer)_
- exercise native pager geometry gestures and font families ([9e7c53b](https://github.com/craft-native/craft/commit/9e7c53b)) _(by Chris Breuer)_

## 🧹 Chores

- preserve upstream compositor fixture sizing ([95b4325](https://github.com/craft-native/craft/commit/95b4325)) _(by Chris)_
- integrate upstream hybrid startup and dependency fixes ([aac46c0](https://github.com/craft-native/craft/commit/aac46c0)) _(by Chris)_
- release v0.0.317 ([3601d33](https://github.com/craft-native/craft/commit/3601d33)) _(by Chris Breuer)_
- **deps**: update fast-uri to patched 3.1.9 ([4476207](https://github.com/craft-native/craft/commit/4476207)) _(by Chris Breuer)_
- release v0.0.316 ([ab3dc55](https://github.com/craft-native/craft/commit/ab3dc55)) _(by Chris Breuer)_
- release v0.0.315 ([f6b1417](https://github.com/craft-native/craft/commit/f6b1417)) _(by Chris Breuer)_
- release v0.0.314 ([da9761f](https://github.com/craft-native/craft/commit/da9761f)) _(by Chris Breuer)_
- release v0.0.313 ([1ab173b](https://github.com/craft-native/craft/commit/1ab173b)) _(by Chris Breuer)_
- release v0.0.312 ([6571233](https://github.com/craft-native/craft/commit/6571233)) _(by Chris Breuer)_
- release v0.0.311 ([d47f4c0](https://github.com/craft-native/craft/commit/d47f4c0)) _(by Chris Breuer)_
- preserve v0.0.310 release metadata with host SDK checks ([91b4011](https://github.com/craft-native/craft/commit/91b4011)) _(by Chris Breuer)_
- release v0.0.310 ([7601def](https://github.com/craft-native/craft/commit/7601def)) _(by Chris Breuer)_
- integrate current Craft release metadata ([9e390f2](https://github.com/craft-native/craft/commit/9e390f2)) _(by Chris Breuer)_
- release v0.0.309 ([e4e92a1](https://github.com/craft-native/craft/commit/e4e92a1)) _(by Chris)_
- release v0.0.308 ([35cebb2](https://github.com/craft-native/craft/commit/35cebb2)) _(by Chris Breuer)_
- release v0.0.307 ([281c47d](https://github.com/craft-native/craft/commit/281c47d)) _(by Chris Breuer)_
- release v0.0.306 ([4ac50d7](https://github.com/craft-native/craft/commit/4ac50d7)) _(by Chris Breuer)_
- release v0.0.305 ([25e15e2](https://github.com/craft-native/craft/commit/25e15e2)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/settlers-metal-surface ([3c2bdb8](https://github.com/craft-native/craft/commit/3c2bdb8)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.316...v0.0.317)

## 🧹 Chores

- **deps**: update fast-uri to patched 3.1.9 ([4476207](https://github.com/craft-native/craft/commit/4476207)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.315...v0.0.316)

## 🧪 Tests

- **ios**: align hybrid fixture request with startup budget ([6ab7afe](https://github.com/craft-native/craft/commit/6ab7afe)) _(by Chris Breuer)_
- **ios**: call fixture signal in legacy native conditions ([734c84f](https://github.com/craft-native/craft/commit/734c84f)) _(by Chris Breuer)_
- **ios**: capture held fixture without display RPC mutations ([44b7278](https://github.com/craft-native/craft/commit/44b7278)) _(by Chris Breuer)_
- **ios**: record live compositor frames for held system viewer ([1fa4e06](https://github.com/craft-native/craft/commit/1fa4e06)) _(by Chris Breuer)_
- **ios**: await complete native multiline edit delivery ([024439a](https://github.com/craft-native/craft/commit/024439a)) _(by Chris Breuer)_
- use fixture build deadline for native extractor compilation ([ddaa2f9](https://github.com/craft-native/craft/commit/ddaa2f9)) _(by Chris Breuer)_
- **ios**: cover viewer holds late in long recordings ([de6e01d](https://github.com/craft-native/craft/commit/de6e01d)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.314...v0.0.315)

## 🧪 Tests

- **ios**: decode held frames from original sample timestamps ([0786b0b](https://github.com/craft-native/craft/commit/0786b0b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.313...v0.0.314)

## 🐛 Bug Fixes

- animate Android tabs and select accessory routes ([6765f96](https://github.com/craft-native/craft/commit/6765f96)) _(by Chris Breuer)_
- animate tab chrome and select accessory destinations ([04b5148](https://github.com/craft-native/craft/commit/04b5148)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: suspend the main actor while awaiting queued layout ([27ff22a](https://github.com/craft-native/craft/commit/27ff22a)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.312...v0.0.313)

## 🧪 Tests

- **ios**: give each Metal suite its own execution lifecycle ([a141b01](https://github.com/craft-native/craft/commit/a141b01)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.311...v0.0.312)

## 🚀 Features

- **sdk**: expose native menu bar system-item policy ([f615fb2](https://github.com/craft-native/craft/commit/f615fb2)) _(by Chris Breuer)_
- **menubar**: make system-item verification configurable ([41ccbd4](https://github.com/craft-native/craft/commit/41ccbd4)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: integrate verified extractor build admission ([c41ddf6](https://github.com/craft-native/craft/commit/c41ddf6)) _(by Chris)_
- **ios**: build capture tools before starting live setup ([a3c12a5](https://github.com/craft-native/craft/commit/a3c12a5)) _(by Chris)_

## 📚 Documentation

- **menubar**: explain native system-module visibility policy ([e6cff24](https://github.com/craft-native/craft/commit/e6cff24)) _(by Chris Breuer)_

## 🧪 Tests

- build native frame extractor before capture admission ([3b4d7f5](https://github.com/craft-native/craft/commit/3b4d7f5)) _(by Chris Breuer)_
- **ios**: prebuild and verify held-frame extractor provenance ([fd083ca](https://github.com/craft-native/craft/commit/fd083ca)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.304...v0.0.311)

## 🚀 Features

- **native**: add controlled paging and platform font stacks ([26be292](https://github.com/craft-native/craft/commit/26be292)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **menubar**: verify native status items without scanning app windows ([16e7e54](https://github.com/craft-native/craft/commit/16e7e54)) _(by Chris Breuer)_
- **menubar**: keep unbundled native helpers visible ([ae553e3](https://github.com/craft-native/craft/commit/ae553e3)) _(by Chris Breuer)_
- **menubar**: preserve visible apps by native signing identity ([ce4df3b](https://github.com/craft-native/craft/commit/ce4df3b)) _(by Chris Breuer)_
- adopt upstream compiler-cache and publisher corrections ([e116e12](https://github.com/craft-native/craft/commit/e116e12)) _(by Chris)_
- **ios**: retain accessibility size for tab content viewers ([cb84784](https://github.com/craft-native/craft/commit/cb84784)) _(by Chris Breuer)_
- **ios**: align sticky headers with retargeted scroll offsets ([fa33362](https://github.com/craft-native/craft/commit/fa33362)) _(by Chris Breuer)_
- **ios**: cap tab chrome before resolving Dynamic Type metrics ([c194017](https://github.com/craft-native/craft/commit/c194017)) _(by Chris Breuer)_
- **menubar**: verify unlabeled icons by native accessibility identity ([cd5118c](https://github.com/craft-native/craft/commit/cd5118c)) _(by Chris Breuer)_
- **ci**: exclude downloaded Zig package caches from source lint ([ab73bf3](https://github.com/craft-native/craft/commit/ab73bf3)) _(by Chris Breuer)_
- **android**: finish native page snapping before reporting selection ([9d7986f](https://github.com/craft-native/craft/commit/9d7986f)) _(by Chris Breuer)_
- **ios**: preserve authored bounce options when restoring scroll axis ([d5de31d](https://github.com/craft-native/craft/commit/d5de31d)) _(by Chris Breuer)_
- **packaging**: give bundled native runtimes an agent app identity ([2c925f1](https://github.com/craft-native/craft/commit/2c925f1)) _(by Chris Breuer)_
- **menubar**: restore icons when native visibility changes the wrong group ([09e86f9](https://github.com/craft-native/craft/commit/09e86f9)) _(by Chris Breuer)_
- **ios**: retain paging axis and custom font weight ([4eb6256](https://github.com/craft-native/craft/commit/4eb6256)) _(by Chris Breuer)_
- **native**: initialize pager gesture tracking with its host ([e16dea0](https://github.com/craft-native/craft/commit/e16dea0)) _(by Chris Breuer)_
- **ci**: use the native Windows source archiver ([47ca70f](https://github.com/craft-native/craft/commit/47ca70f)) _(by Chris)_
- **ci**: resolve Zig packages through their native manifest ([b5770e3](https://github.com/craft-native/craft/commit/b5770e3)) _(by Chris)_
- **zig**: ship portable dependencies and complete native sources ([7ca7646](https://github.com/craft-native/craft/commit/7ca7646)) _(by Chris)_

## 📚 Documentation

- describe portable Zig package verification ([621bf49](https://github.com/craft-native/craft/commit/621bf49)) _(by Chris)_

## 🧪 Tests

- retain static native viewer frames during held input ([9df77bc](https://github.com/craft-native/craft/commit/9df77bc)) _(by Chris Breuer)_
- **ios**: retain original video sample timestamps ([586ab26](https://github.com/craft-native/craft/commit/586ab26)) _(by Chris Breuer)_
- **ios**: compile held-frame extractor against the macOS SDK ([0ebb073](https://github.com/craft-native/craft/commit/0ebb073)) _(by Chris Breuer)_
- **ios**: verify actual recorded frames during held tab gestures ([8e8ab58](https://github.com/craft-native/craft/commit/8e8ab58)) _(by Chris Breuer)_
- **ios**: own public screen recording through movie finalization ([6e51192](https://github.com/craft-native/craft/commit/6e51192)) _(by Chris Breuer)_
- **ios**: qualify actual recorded frames within native holds ([0e69abd](https://github.com/craft-native/craft/commit/0e69abd)) _(by Chris Breuer)_
- **ios**: reuse verified simctl for held screenshots ([e4c8217](https://github.com/craft-native/craft/commit/e4c8217)) _(by Chris Breuer)_
- **ios**: qualify public driver held-tab capture markers ([a8201ed](https://github.com/craft-native/craft/commit/a8201ed)) _(by Chris Breuer)_
- **ios**: share screenshot preflight command deadline ([5631427](https://github.com/craft-native/craft/commit/5631427)) _(by Chris Breuer)_
- **ios**: wait for screenshot control before viewer gesture ([00e2a54](https://github.com/craft-native/craft/commit/00e2a54)) _(by Chris Breuer)_
- **ios**: verify screenshot positive control before held capture ([c9d6e1a](https://github.com/craft-native/craft/commit/c9d6e1a)) _(by Chris Breuer)_
- retain the verified Craft tooling adoption ([e4d96e1](https://github.com/craft-native/craft/commit/e4d96e1)) _(by Chris)_
- **ios**: retain bounded viewer screenshot failure details ([1778c09](https://github.com/craft-native/craft/commit/1778c09)) _(by Chris Breuer)_
- **ios**: capture tab content viewer during native hold ([b92159d](https://github.com/craft-native/craft/commit/b92159d)) _(by Chris Breuer)_
- **ios**: hold native tab for independent content viewer capture ([657c2b4](https://github.com/craft-native/craft/commit/657c2b4)) _(by Chris Breuer)_
- support bounded standard XCTest holds on native tabs ([8a1a975](https://github.com/craft-native/craft/commit/8a1a975)) _(by Chris Breuer)_
- **ios**: retain sticky header geometry across day retargets ([8d7cf02](https://github.com/craft-native/craft/commit/8d7cf02)) _(by Chris Breuer)_
- **ios**: verify tab chrome at maximum accessibility text size ([06c7c48](https://github.com/craft-native/craft/commit/06c7c48)) _(by Chris Breuer)_
- align native scroll contract with paging host visibility ([9e86890](https://github.com/craft-native/craft/commit/9e86890)) _(by Chris Breuer)_
- await native pager settlement between geometry commands ([ed2c365](https://github.com/craft-native/craft/commit/ed2c365)) _(by Chris Breuer)_
- preserve pager bounce options and custom input font traits ([f7ba8d3](https://github.com/craft-native/craft/commit/f7ba8d3)) _(by Chris Breuer)_
- retain pager selection through held and locked gestures ([9cf0747](https://github.com/craft-native/craft/commit/9cf0747)) _(by Chris Breuer)_
- exercise native pager geometry gestures and font families ([9e7c53b](https://github.com/craft-native/craft/commit/9e7c53b)) _(by Chris Breuer)_

## 🧹 Chores

- preserve v0.0.310 release metadata with host SDK checks ([91b4011](https://github.com/craft-native/craft/commit/91b4011)) _(by Chris Breuer)_
- release v0.0.310 ([7601def](https://github.com/craft-native/craft/commit/7601def)) _(by Chris Breuer)_
- integrate current Craft release metadata ([9e390f2](https://github.com/craft-native/craft/commit/9e390f2)) _(by Chris Breuer)_
- release v0.0.309 ([e4e92a1](https://github.com/craft-native/craft/commit/e4e92a1)) _(by Chris)_
- release v0.0.308 ([35cebb2](https://github.com/craft-native/craft/commit/35cebb2)) _(by Chris Breuer)_
- release v0.0.307 ([281c47d](https://github.com/craft-native/craft/commit/281c47d)) _(by Chris Breuer)_
- release v0.0.306 ([4ac50d7](https://github.com/craft-native/craft/commit/4ac50d7)) _(by Chris Breuer)_
- release v0.0.305 ([25e15e2](https://github.com/craft-native/craft/commit/25e15e2)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/settlers-metal-surface ([3c2bdb8](https://github.com/craft-native/craft/commit/3c2bdb8)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.309...v0.0.310)

## 🐛 Bug Fixes

- **menubar**: verify native status items without scanning app windows ([16e7e54](https://github.com/craft-native/craft/commit/16e7e54)) _(by Chris Breuer)_
- **menubar**: keep unbundled native helpers visible ([ae553e3](https://github.com/craft-native/craft/commit/ae553e3)) _(by Chris Breuer)_
- **menubar**: preserve visible apps by native signing identity ([ce4df3b](https://github.com/craft-native/craft/commit/ce4df3b)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: verify actual recorded frames during held tab gestures ([8e8ab58](https://github.com/craft-native/craft/commit/8e8ab58)) _(by Chris Breuer)_
- **ios**: own public screen recording through movie finalization ([6e51192](https://github.com/craft-native/craft/commit/6e51192)) _(by Chris Breuer)_
- **ios**: qualify actual recorded frames within native holds ([0e69abd](https://github.com/craft-native/craft/commit/0e69abd)) _(by Chris Breuer)_
- **ios**: reuse verified simctl for held screenshots ([e4c8217](https://github.com/craft-native/craft/commit/e4c8217)) _(by Chris Breuer)_
- **ios**: qualify public driver held-tab capture markers ([a8201ed](https://github.com/craft-native/craft/commit/a8201ed)) _(by Chris Breuer)_
- **ios**: share screenshot preflight command deadline ([5631427](https://github.com/craft-native/craft/commit/5631427)) _(by Chris Breuer)_
- **ios**: wait for screenshot control before viewer gesture ([00e2a54](https://github.com/craft-native/craft/commit/00e2a54)) _(by Chris Breuer)_
- **ios**: verify screenshot positive control before held capture ([c9d6e1a](https://github.com/craft-native/craft/commit/c9d6e1a)) _(by Chris Breuer)_

## 🧹 Chores

- integrate current Craft release metadata ([9e390f2](https://github.com/craft-native/craft/commit/9e390f2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.308...v0.0.309)

## 🐛 Bug Fixes

- adopt upstream compiler-cache and publisher corrections ([e116e12](https://github.com/craft-native/craft/commit/e116e12)) _(by Chris)_
- **ios**: retain accessibility size for tab content viewers ([cb84784](https://github.com/craft-native/craft/commit/cb84784)) _(by Chris Breuer)_
- **ios**: align sticky headers with retargeted scroll offsets ([fa33362](https://github.com/craft-native/craft/commit/fa33362)) _(by Chris Breuer)_
- **ios**: cap tab chrome before resolving Dynamic Type metrics ([c194017](https://github.com/craft-native/craft/commit/c194017)) _(by Chris Breuer)_

## 🧪 Tests

- retain the verified Craft tooling adoption ([e4d96e1](https://github.com/craft-native/craft/commit/e4d96e1)) _(by Chris)_
- **ios**: retain bounded viewer screenshot failure details ([1778c09](https://github.com/craft-native/craft/commit/1778c09)) _(by Chris Breuer)_
- **ios**: capture tab content viewer during native hold ([b92159d](https://github.com/craft-native/craft/commit/b92159d)) _(by Chris Breuer)_
- **ios**: hold native tab for independent content viewer capture ([657c2b4](https://github.com/craft-native/craft/commit/657c2b4)) _(by Chris Breuer)_
- support bounded standard XCTest holds on native tabs ([8a1a975](https://github.com/craft-native/craft/commit/8a1a975)) _(by Chris Breuer)_
- **ios**: retain sticky header geometry across day retargets ([8d7cf02](https://github.com/craft-native/craft/commit/8d7cf02)) _(by Chris Breuer)_
- **ios**: verify tab chrome at maximum accessibility text size ([06c7c48](https://github.com/craft-native/craft/commit/06c7c48)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/settlers-metal-surface ([3c2bdb8](https://github.com/craft-native/craft/commit/3c2bdb8)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.307...v0.0.308)

## 🐛 Bug Fixes

- **menubar**: verify unlabeled icons by native accessibility identity ([cd5118c](https://github.com/craft-native/craft/commit/cd5118c)) _(by Chris Breuer)_
- **ci**: exclude downloaded Zig package caches from source lint ([ab73bf3](https://github.com/craft-native/craft/commit/ab73bf3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.306...v0.0.307)

## 🐛 Bug Fixes

- **android**: finish native page snapping before reporting selection ([9d7986f](https://github.com/craft-native/craft/commit/9d7986f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.305...v0.0.306)

## 🐛 Bug Fixes

- **ios**: preserve authored bounce options when restoring scroll axis ([d5de31d](https://github.com/craft-native/craft/commit/d5de31d)) _(by Chris Breuer)_

## 🧪 Tests

- align native scroll contract with paging host visibility ([9e86890](https://github.com/craft-native/craft/commit/9e86890)) _(by Chris Breuer)_
- await native pager settlement between geometry commands ([ed2c365](https://github.com/craft-native/craft/commit/ed2c365)) _(by Chris Breuer)_
- preserve pager bounce options and custom input font traits ([f7ba8d3](https://github.com/craft-native/craft/commit/f7ba8d3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.304...v0.0.305)

## 🚀 Features

- **native**: add controlled paging and platform font stacks ([26be292](https://github.com/craft-native/craft/commit/26be292)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **packaging**: give bundled native runtimes an agent app identity ([2c925f1](https://github.com/craft-native/craft/commit/2c925f1)) _(by Chris Breuer)_
- **menubar**: restore icons when native visibility changes the wrong group ([09e86f9](https://github.com/craft-native/craft/commit/09e86f9)) _(by Chris Breuer)_
- **ios**: retain paging axis and custom font weight ([4eb6256](https://github.com/craft-native/craft/commit/4eb6256)) _(by Chris Breuer)_
- **native**: initialize pager gesture tracking with its host ([e16dea0](https://github.com/craft-native/craft/commit/e16dea0)) _(by Chris Breuer)_
- **ci**: use the native Windows source archiver ([47ca70f](https://github.com/craft-native/craft/commit/47ca70f)) _(by Chris)_
- **ci**: resolve Zig packages through their native manifest ([b5770e3](https://github.com/craft-native/craft/commit/b5770e3)) _(by Chris)_
- **zig**: ship portable dependencies and complete native sources ([7ca7646](https://github.com/craft-native/craft/commit/7ca7646)) _(by Chris)_

## 📚 Documentation

- describe portable Zig package verification ([621bf49](https://github.com/craft-native/craft/commit/621bf49)) _(by Chris)_

## 🧪 Tests

- retain pager selection through held and locked gestures ([9cf0747](https://github.com/craft-native/craft/commit/9cf0747)) _(by Chris Breuer)_
- exercise native pager geometry gestures and font families ([9e7c53b](https://github.com/craft-native/craft/commit/9e7c53b)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.303...v0.0.304)

## 🐛 Bug Fixes

- **bridge**: reject empty menu bar backend selections ([acb2a30](https://github.com/craft-native/craft/commit/acb2a30)) _(by Chris Breuer)_
- **build**: link native visibility in every host test consumer ([1f12f39](https://github.com/craft-native/craft/commit/1f12f39)) _(by Chris Breuer)_
- **macos**: protect controller identities and unknown menu bar items ([ac55211](https://github.com/craft-native/craft/commit/ac55211)) _(by Chris Breuer)_

## 🧪 Tests

- **macos**: verify packaged native group assertions ([e636743](https://github.com/craft-native/craft/commit/e636743)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.302...v0.0.303)

## 🐛 Bug Fixes

- **ci**: qualify Pantry across required mobile acceptance ([9d5abe7](https://github.com/craft-native/craft/commit/9d5abe7)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.301...v0.0.302)

## 🚀 Features

- **sdk**: type native visibility capabilities and lifecycle ([6ff06cf](https://github.com/craft-native/craft/commit/6ff06cf)) _(by Chris Breuer)_
- **bridge**: expose explicit native menu bar grouping ([d803a3d](https://github.com/craft-native/craft/commit/d803a3d)) _(by Chris Breuer)_
- **macos**: add native menu bar visibility engine ([739365d](https://github.com/craft-native/craft/commit/739365d)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **e2e**: retain simulator pasteboard command failures ([a4a9804](https://github.com/craft-native/craft/commit/a4a9804)) _(by Chris)_

## 🧪 Tests

- **macos**: verify native visibility cancellation and recovery ([6b81d28](https://github.com/craft-native/craft/commit/6b81d28)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.299...v0.0.301)

## 🐛 Bug Fixes

- **ios**: preserve system text input placeholders ([b219fa3](https://github.com/craft-native/craft/commit/b219fa3)) _(by Chris Breuer)_
- **ci**: verify managed Git with native filesystem path rules ([2aa3d83](https://github.com/craft-native/craft/commit/2aa3d83)) _(by Chris)_

## 🧹 Chores

- release v0.0.300 ([0296d9d](https://github.com/craft-native/craft/commit/0296d9d)) _(by Chris)_
- **ci**: adopt qualified Pantry 0.11.119 in source and release jobs ([7605dc8](https://github.com/craft-native/craft/commit/7605dc8)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.299...v0.0.300)

## 🐛 Bug Fixes

- **ci**: verify managed Git with native filesystem path rules ([2aa3d83](https://github.com/craft-native/craft/commit/2aa3d83)) _(by Chris)_

## 🧹 Chores

- **ci**: adopt qualified Pantry 0.11.119 in source and release jobs ([7605dc8](https://github.com/craft-native/craft/commit/7605dc8)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.296...v0.0.299)

## 🚀 Features

- **native**: add platform segments, clear fields and sheet detents ([d698e7d](https://github.com/craft-native/craft/commit/d698e7d)) _(by Chris Breuer)_
- **graphics**: establish the private Vulkan ABI boundary ([f0e1917](https://github.com/craft-native/craft/commit/f0e1917)) _(by Chris)_
- **graphics**: present bounded frames through native Metal surfaces ([29bff73](https://github.com/craft-native/craft/commit/29bff73)) _(by Chris)_

## 🐛 Bug Fixes

- **ci**: execute the declared Git provider across ABI dependencies ([6b8f3e8](https://github.com/craft-native/craft/commit/6b8f3e8)) _(by Chris Breuer)_
- **ci**: require the verified Pantry Git provider on Windows ([d711fb5](https://github.com/craft-native/craft/commit/d711fb5)) _(by Chris)_
- **ci**: bound software emulator contention and separate native test budgets ([cb788b2](https://github.com/craft-native/craft/commit/cb788b2)) _(by Chris Breuer)_
- **native**: reject controlled text echoes older than accepted edits ([b618bae](https://github.com/craft-native/craft/commit/b618bae)) _(by Chris Breuer)_
- separate Metal compilation and XCTest deadlines ([6e2a7de](https://github.com/craft-native/craft/commit/6e2a7de)) _(by Chris Breuer)_
- **ci**: use runner Git for the Windows ABI toolchain ([e14181c](https://github.com/craft-native/craft/commit/e14181c)) _(by Chris Breuer)_
- **native**: preserve individual segment accessibility ([44ea4aa](https://github.com/craft-native/craft/commit/44ea4aa)) _(by Chris Breuer)_
- **zig**: export the documented Craft module with native dependencies ([38681f2](https://github.com/craft-native/craft/commit/38681f2)) _(by Chris)_
- **ci**: match the native cache archive path identity ([413f797](https://github.com/craft-native/craft/commit/413f797)) _(by Chris)_
- **ios**: own native acceptance command groups ([f56d93f](https://github.com/craft-native/craft/commit/f56d93f)) _(by Chris)_
- **build**: resolve each iOS archive against its complete SDK ([8437e35](https://github.com/craft-native/craft/commit/8437e35)) _(by Chris)_
- **sharing**: detect Chrome capture while Meet is selected ([d675077](https://github.com/craft-native/craft/commit/d675077)) _(by Chris Breuer)_

## 📚 Documentation

- retain the unresolved native cache failure and exact replays ([06e9063](https://github.com/craft-native/craft/commit/06e9063)) _(by Chris)_
- **graphics**: retain verified UIKit Metal screen evidence ([99d87ff](https://github.com/craft-native/craft/commit/99d87ff)) _(by Chris)_
- **graphics**: retain native Metal execution evidence ([44fac13](https://github.com/craft-native/craft/commit/44fac13)) _(by Chris)_

## 🧪 Tests

- **release**: isolate rehearsal changelog ranges from the caller ([b32b72e](https://github.com/craft-native/craft/commit/b32b72e)) _(by Chris Breuer)_
- **graphics**: execute terrain and glyphs through the public module ([a3deabe](https://github.com/craft-native/craft/commit/a3deabe)) _(by Chris)_
- **native**: retain uncontrolled defaults with edit acknowledgements ([935ad66](https://github.com/craft-native/craft/commit/935ad66)) _(by Chris Breuer)_
- **native**: cover platform control contracts and document host behavior ([1c68055](https://github.com/craft-native/craft/commit/1c68055)) _(by Chris Breuer)_
- **graphics**: execute Vulkan SDK ABI checks on each desktop host ([4241d2c](https://github.com/craft-native/craft/commit/4241d2c)) _(by Chris)_
- **ios**: exercise Metal surfaces through native UIKit hosts ([c140991](https://github.com/craft-native/craft/commit/c140991)) _(by Chris)_
- **android**: isolate software provisioning CPU diagnostics ([a301dfd](https://github.com/craft-native/craft/commit/a301dfd)) _(by Chris)_

## 🤖 Continuous Integration

- **ios**: require native Metal pixel and screen acceptance ([13b412c](https://github.com/craft-native/craft/commit/13b412c)) _(by Chris)_

## 🧹 Chores

- release v0.0.298 ([ea68da9](https://github.com/craft-native/craft/commit/ea68da9)) _(by Chris Breuer)_
- adopt the verified Bumpx 0.2.26 release ([5678b40](https://github.com/craft-native/craft/commit/5678b40)) _(by Chris)_
- **ci**: repeat original native installs without timing diagnostics ([d5adb6b](https://github.com/craft-native/craft/commit/d5adb6b)) _(by Chris)_
- **ci**: replay the complete cached native tool setup ([e9c3e3c](https://github.com/craft-native/craft/commit/e9c3e3c)) _(by Chris)_
- **ci**: retain exact native cache provisioning diagnostics ([ff543f0](https://github.com/craft-native/craft/commit/ff543f0)) _(by Chris)_
- release v0.0.297 ([18ddc37](https://github.com/craft-native/craft/commit/18ddc37)) _(by Chris)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/hush-chrome-background-capture ([42b89d4](https://github.com/craft-native/craft/commit/42b89d4)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.296...v0.0.298)

## 🚀 Features

- **native**: add platform segments, clear fields and sheet detents ([d698e7d](https://github.com/craft-native/craft/commit/d698e7d)) _(by Chris Breuer)_
- **graphics**: establish the private Vulkan ABI boundary ([f0e1917](https://github.com/craft-native/craft/commit/f0e1917)) _(by Chris)_
- **graphics**: present bounded frames through native Metal surfaces ([29bff73](https://github.com/craft-native/craft/commit/29bff73)) _(by Chris)_

## 🐛 Bug Fixes

- **ci**: require the verified Pantry Git provider on Windows ([d711fb5](https://github.com/craft-native/craft/commit/d711fb5)) _(by Chris)_
- **ci**: bound software emulator contention and separate native test budgets ([cb788b2](https://github.com/craft-native/craft/commit/cb788b2)) _(by Chris Breuer)_
- **native**: reject controlled text echoes older than accepted edits ([b618bae](https://github.com/craft-native/craft/commit/b618bae)) _(by Chris Breuer)_
- separate Metal compilation and XCTest deadlines ([6e2a7de](https://github.com/craft-native/craft/commit/6e2a7de)) _(by Chris Breuer)_
- **ci**: use runner Git for the Windows ABI toolchain ([e14181c](https://github.com/craft-native/craft/commit/e14181c)) _(by Chris Breuer)_
- **native**: preserve individual segment accessibility ([44ea4aa](https://github.com/craft-native/craft/commit/44ea4aa)) _(by Chris Breuer)_
- **zig**: export the documented Craft module with native dependencies ([38681f2](https://github.com/craft-native/craft/commit/38681f2)) _(by Chris)_
- **ci**: match the native cache archive path identity ([413f797](https://github.com/craft-native/craft/commit/413f797)) _(by Chris)_
- **ios**: own native acceptance command groups ([f56d93f](https://github.com/craft-native/craft/commit/f56d93f)) _(by Chris)_
- **build**: resolve each iOS archive against its complete SDK ([8437e35](https://github.com/craft-native/craft/commit/8437e35)) _(by Chris)_
- **sharing**: detect Chrome capture while Meet is selected ([d675077](https://github.com/craft-native/craft/commit/d675077)) _(by Chris Breuer)_

## 📚 Documentation

- retain the unresolved native cache failure and exact replays ([06e9063](https://github.com/craft-native/craft/commit/06e9063)) _(by Chris)_
- **graphics**: retain verified UIKit Metal screen evidence ([99d87ff](https://github.com/craft-native/craft/commit/99d87ff)) _(by Chris)_
- **graphics**: retain native Metal execution evidence ([44fac13](https://github.com/craft-native/craft/commit/44fac13)) _(by Chris)_

## 🧪 Tests

- **release**: isolate rehearsal changelog ranges from the caller ([b32b72e](https://github.com/craft-native/craft/commit/b32b72e)) _(by Chris Breuer)_
- **graphics**: execute terrain and glyphs through the public module ([a3deabe](https://github.com/craft-native/craft/commit/a3deabe)) _(by Chris)_
- **native**: retain uncontrolled defaults with edit acknowledgements ([935ad66](https://github.com/craft-native/craft/commit/935ad66)) _(by Chris Breuer)_
- **native**: cover platform control contracts and document host behavior ([1c68055](https://github.com/craft-native/craft/commit/1c68055)) _(by Chris Breuer)_
- **graphics**: execute Vulkan SDK ABI checks on each desktop host ([4241d2c](https://github.com/craft-native/craft/commit/4241d2c)) _(by Chris)_
- **ios**: exercise Metal surfaces through native UIKit hosts ([c140991](https://github.com/craft-native/craft/commit/c140991)) _(by Chris)_
- **android**: isolate software provisioning CPU diagnostics ([a301dfd](https://github.com/craft-native/craft/commit/a301dfd)) _(by Chris)_

## 🤖 Continuous Integration

- **ios**: require native Metal pixel and screen acceptance ([13b412c](https://github.com/craft-native/craft/commit/13b412c)) _(by Chris)_

## 🧹 Chores

- adopt the verified Bumpx 0.2.26 release ([5678b40](https://github.com/craft-native/craft/commit/5678b40)) _(by Chris)_
- **ci**: repeat original native installs without timing diagnostics ([d5adb6b](https://github.com/craft-native/craft/commit/d5adb6b)) _(by Chris)_
- **ci**: replay the complete cached native tool setup ([e9c3e3c](https://github.com/craft-native/craft/commit/e9c3e3c)) _(by Chris)_
- **ci**: retain exact native cache provisioning diagnostics ([ff543f0](https://github.com/craft-native/craft/commit/ff543f0)) _(by Chris)_
- release v0.0.297 ([18ddc37](https://github.com/craft-native/craft/commit/18ddc37)) _(by Chris)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/hush-chrome-background-capture ([42b89d4](https://github.com/craft-native/craft/commit/42b89d4)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.296...v0.0.297)

## 🚀 Features

- **graphics**: present bounded frames through native Metal surfaces ([29bff73](https://github.com/craft-native/craft/commit/29bff73)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: own native acceptance command groups ([f56d93f](https://github.com/craft-native/craft/commit/f56d93f)) _(by Chris)_
- **build**: resolve each iOS archive against its complete SDK ([8437e35](https://github.com/craft-native/craft/commit/8437e35)) _(by Chris)_
- **sharing**: detect Chrome capture while Meet is selected ([d675077](https://github.com/craft-native/craft/commit/d675077)) _(by Chris Breuer)_

## 📚 Documentation

- **graphics**: retain verified UIKit Metal screen evidence ([99d87ff](https://github.com/craft-native/craft/commit/99d87ff)) _(by Chris)_
- **graphics**: retain native Metal execution evidence ([44fac13](https://github.com/craft-native/craft/commit/44fac13)) _(by Chris)_

## 🧪 Tests

- **ios**: exercise Metal surfaces through native UIKit hosts ([c140991](https://github.com/craft-native/craft/commit/c140991)) _(by Chris)_
- **android**: isolate software provisioning CPU diagnostics ([a301dfd](https://github.com/craft-native/craft/commit/a301dfd)) _(by Chris)_

## 🤖 Continuous Integration

- **ios**: require native Metal pixel and screen acceptance ([13b412c](https://github.com/craft-native/craft/commit/13b412c)) _(by Chris)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/hush-chrome-background-capture ([42b89d4](https://github.com/craft-native/craft/commit/42b89d4)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.295...v0.0.296)

## 🚀 Features

- **runtime**: expose retained hosting through Craft ([676e773](https://github.com/craft-native/craft/commit/676e773)) _(by Chris)_
- **runtime**: add bounded persistent JavaScript host backends ([59af5ed](https://github.com/craft-native/craft/commit/59af5ed)) _(by Chris)_
- **tray**: expose rendered native status item state ([b6cc99c](https://github.com/craft-native/craft/commit/b6cc99c)) _(by Chris Breuer)_
- **types**: expose app appearance controls ([f40f6f4](https://github.com/craft-native/craft/commit/f40f6f4)) _(by glennmichael123)_
- **android**: configure tab selection appearance ([ed6fbb3](https://github.com/craft-native/craft/commit/ed6fbb3)) _(by glennmichael123)_
- **ios**: configure tab selection appearance ([e2ecbea](https://github.com/craft-native/craft/commit/e2ecbea)) _(by glennmichael123)_
- add native post-generate hooks ([8ac6505](https://github.com/craft-native/craft/commit/8ac6505)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **runtime**: adopt the verified stopped-mutator admission fix ([3ff3d47](https://github.com/craft-native/craft/commit/3ff3d47)) _(by Chris)_
- **ios**: update SwiftUI appearance at runtime ([b29e09d](https://github.com/craft-native/craft/commit/b29e09d)) _(by glennmichael123)_
- **ios**: preserve native screen appearance config ([d831ee6](https://github.com/craft-native/craft/commit/d831ee6)) _(by glennmichael123)_
- **ios**: let native screens control interface appearance ([341823a](https://github.com/craft-native/craft/commit/341823a)) _(by glennmichael123)_
- **ios**: retain tab chrome in selection indicator ([00e99d0](https://github.com/craft-native/craft/commit/00e99d0)) _(by glennmichael123)_
- **ios**: mirror nested tab bar config ([f8e8e2c](https://github.com/craft-native/craft/commit/f8e8e2c)) _(by glennmichael123)_
- **macos**: open file inputs through WKWebView ([dd55dad](https://github.com/craft-native/craft/commit/dd55dad)) _(by glennmichael123)_
- **ios**: ignore stale watch state updates ([e7be262](https://github.com/craft-native/craft/commit/e7be262)) _(by glennmichael123)_

## 📚 Documentation

- describe native project customization ([0438102](https://github.com/craft-native/craft/commit/0438102)) _(by glennmichael123)_

## 🧪 Tests

- **runtime**: verify persistent hosting through the public API ([21b084c](https://github.com/craft-native/craft/commit/21b084c)) _(by Chris)_
- **tray**: keep typed bridge fixtures aligned with native state ([d420b7e](https://github.com/craft-native/craft/commit/d420b7e)) _(by Chris Breuer)_
- **ios**: preserve nested config conformance ([45a3363](https://github.com/craft-native/craft/commit/45a3363)) _(by glennmichael123)_
- **ios**: ratchet appearance actions ([56dac5b](https://github.com/craft-native/craft/commit/56dac5b)) _(by glennmichael123)_
- **ios**: advance appearance action ratchet ([33853c5](https://github.com/craft-native/craft/commit/33853c5)) _(by glennmichael123)_
- cover native post-generate build hooks ([71169f9](https://github.com/craft-native/craft/commit/71169f9)) _(by glennmichael123)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into HEAD ([76d4f9d](https://github.com/craft-native/craft/commit/76d4f9d)) _(by Chris Breuer)_
- Merge pull request #401 from craft-native/codex/issues-388-400-344 ([fa64e64](https://github.com/craft-native/craft/commit/fa64e64)) _(by Glenn Michael Torregosa)_ ([#401](https://github.com/craft-native/craft/issues/401))
- Merge remote-tracking branch 'origin/main' into HEAD ([125135b](https://github.com/craft-native/craft/commit/125135b)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_
- _Glenn Michael Torregosa_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.294...v0.0.295)

## 🧪 Tests

- **ios**: wait for the keyboard inset refresh before checking it ([1206133](https://github.com/craft-native/craft/commit/1206133)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.293...v0.0.294)

## 🐛 Bug Fixes

- **ios**: keep keyboard insets and a growing input's caret current ([0c0fc17](https://github.com/craft-native/craft/commit/0c0fc17)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.292...v0.0.293)

## 🐛 Bug Fixes

- **macos**: align the reveal control on both native ABIs ([a8864f6](https://github.com/craft-native/craft/commit/a8864f6)) _(by Chris Breuer)_
- **macos**: retain tray popover presentation when reopening ([f6c8086](https://github.com/craft-native/craft/commit/f6c8086)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into HEAD ([00e4b56](https://github.com/craft-native/craft/commit/00e4b56)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.291...v0.0.292)

## 🐛 Bug Fixes

- **macos**: preserve app menus when grouped icons overflow ([f63983f](https://github.com/craft-native/craft/commit/f63983f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.290...v0.0.291)

## 🚀 Features

- **health**: read glucose, insulin and carbs one sample at a time ([127d69d](https://github.com/craft-native/craft/commit/127d69d)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **apple**: dispatch structure returns through the native ABI ([3672635](https://github.com/craft-native/craft/commit/3672635)) _(by Chris)_

## ♻️ Code Refactoring

- **apple**: share native geometry and motion dispatch ([1b25bd9](https://github.com/craft-native/craft/commit/1b25bd9)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.289...v0.0.290)

## 🚀 Features

- **native**: tell a screen its width for width classes ([78ad661](https://github.com/craft-native/craft/commit/78ad661)) _(by Chris Breuer)_
- **android**: configure owned emulator guest memory ([b714154](https://github.com/craft-native/craft/commit/b714154)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ci**: reject failed advisory scanner results ([7c4a1cc](https://github.com/craft-native/craft/commit/7c4a1cc)) _(by Chris)_
- detect compact Slack sharing without starving other apps ([80cd889](https://github.com/craft-native/craft/commit/80cd889)) _(by Chris Breuer)_
- **ci**: keep create-craft smoke installs production-only ([da72db4](https://github.com/craft-native/craft/commit/da72db4)) _(by glennmichael123)_
- **android**: scale software emulator guest CPUs ([3083dc4](https://github.com/craft-native/craft/commit/3083dc4)) _(by glennmichael123)_
- **ci**: align release pantry pin with main ([67bcaaa](https://github.com/craft-native/craft/commit/67bcaaa)) _(by glennmichael123)_
- **ios**: ignore invalid accessibility frames ([66f61f6](https://github.com/craft-native/craft/commit/66f61f6)) _(by glennmichael123)_
- **android**: generate compatible live health projects ([3c67096](https://github.com/craft-native/craft/commit/3c67096)) _(by Chris Breuer)_
- **android**: deduplicate shared location permissions ([de6c0e9](https://github.com/craft-native/craft/commit/de6c0e9)) _(by Chris Breuer)_
- **ci**: resolve the public align-content compiler revision ([92dd53d](https://github.com/craft-native/craft/commit/92dd53d)) _(by Chris Breuer)_
- **ci**: pin the exact public native compiler commit ([6e12f92](https://github.com/craft-native/craft/commit/6e12f92)) _(by Chris Breuer)_
- **android**: retain popup viewport and ordering during updates ([881f33c](https://github.com/craft-native/craft/commit/881f33c)) _(by Chris Breuer)_
- **android**: wait for complete native startup handoff ([48e54c6](https://github.com/craft-native/craft/commit/48e54c6)) _(by Chris Breuer)_
- **test**: account for compiled screen wrappers in popup assertions ([cfda4f3](https://github.com/craft-native/craft/commit/cfda4f3)) _(by Chris Breuer)_
- **test**: synchronize native UIKit layout and input acknowledgement ([78db7dc](https://github.com/craft-native/craft/commit/78db7dc)) _(by Chris Breuer)_
- **test**: dispatch popup touches through the native viewport ([a8ea254](https://github.com/craft-native/craft/commit/a8ea254)) _(by Chris Breuer)_
- **test**: avoid duplicate Android popup root declaration ([8eb3a6a](https://github.com/craft-native/craft/commit/8eb3a6a)) _(by Chris Breuer)_
- **build**: pin source-preserving Pantry installer ([8af6d3e](https://github.com/craft-native/craft/commit/8af6d3e)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: follow current keyboard geometry in caret checks ([56af35d](https://github.com/craft-native/craft/commit/56af35d)) _(by Chris)_
- bind release source pins to rehearsal checkouts ([1c1b334](https://github.com/craft-native/craft/commit/1c1b334)) _(by Chris)_
- **ios**: harden native and notification waits ([4c1fa41](https://github.com/craft-native/craft/commit/4c1fa41)) _(by glennmichael123)_
- **ios**: track native control status nodes ([f3da00f](https://github.com/craft-native/craft/commit/f3da00f)) _(by glennmichael123)_
- **ios**: expose native control state assertions ([aa723c4](https://github.com/craft-native/craft/commit/aa723c4)) _(by glennmichael123)_
- **android**: follow modal overlay ordering contract ([6e5fb7f](https://github.com/craft-native/craft/commit/6e5fb7f)) _(by glennmichael123)_
- **ci**: match workflow pantry pins ([b4b7993](https://github.com/craft-native/craft/commit/b4b7993)) _(by glennmichael123)_
- **native**: ignore Markdown wrapping in capability docs ([66f65e3](https://github.com/craft-native/craft/commit/66f65e3)) _(by Chris Breuer)_
- **ios**: compile switch fixture and retain timeout evidence ([4aab134](https://github.com/craft-native/craft/commit/4aab134)) _(by Chris Breuer)_
- **ios**: track modal exclusion in ordered flow ([4b0e338](https://github.com/craft-native/craft/commit/4b0e338)) _(by Chris Breuer)_
- **ios**: snapshot scroll geometry once per gesture ([e6a8700](https://github.com/craft-native/craft/commit/e6a8700)) _(by Chris Breuer)_
- **android**: await native popup presentation before outside touches ([f8869b6](https://github.com/craft-native/craft/commit/f8869b6)) _(by Chris Breuer)_
- **android**: compare popup offsets in physical pixels ([bb2b5ef](https://github.com/craft-native/craft/commit/bb2b5ef)) _(by Chris Breuer)_
- **android**: keep native carousel scrolling on the UI thread ([1a9e557](https://github.com/craft-native/craft/commit/1a9e557)) _(by Chris Breuer)_
- **native**: exercise primitive checked control change flows ([16d76dd](https://github.com/craft-native/craft/commit/16d76dd)) _(by Chris Breuer)_
- **windows**: guard tracked sources during workspace relinking ([811da8a](https://github.com/craft-native/craft/commit/811da8a)) _(by Chris Breuer)_
- isolate Windows workspace source removal ([c506363](https://github.com/craft-native/craft/commit/c506363)) _(by Chris Breuer)_
- **build**: reproduce the release reusable source workflow ([23ff8a8](https://github.com/craft-native/craft/commit/23ff8a8)) _(by Chris Breuer)_
- **build**: keep source inspection after the original cold build ([fdb007b](https://github.com/craft-native/craft/commit/fdb007b)) _(by Chris Breuer)_
- **build**: inspect tracked source immediately after compilation ([ceb6cfb](https://github.com/craft-native/craft/commit/ceb6cfb)) _(by Chris Breuer)_
- **build**: trace tracked source presence across Windows setup ([a4061e7](https://github.com/craft-native/craft/commit/a4061e7)) _(by Chris Breuer)_
- **build**: expose native Windows source cache failures ([8aa8936](https://github.com/craft-native/craft/commit/8aa8936)) _(by Chris Breuer)_

## 🧹 Chores

- integrate current Craft source ([fae1f50](https://github.com/craft-native/craft/commit/fae1f50)) _(by Chris)_
- integrate current Craft source ([f58e9bc](https://github.com/craft-native/craft/commit/f58e9bc)) _(by Chris)_
- integrate current Craft source ([2592d86](https://github.com/craft-native/craft/commit/2592d86)) _(by Chris Breuer)_
- integrate current Craft source ([a8824f7](https://github.com/craft-native/craft/commit/a8824f7)) _(by Chris)_
- **ci**: align managed installer source and public CLI ([4f60d39](https://github.com/craft-native/craft/commit/4f60d39)) _(by Chris Breuer)_
- **build**: remove completed Windows source diagnostics ([b0fe069](https://github.com/craft-native/craft/commit/b0fe069)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge pull request #384 from craft-native/codex/windows-zig-cache-diagnostics ([9025327](https://github.com/craft-native/craft/commit/9025327)) _(by Glenn Michael Torregosa)_ ([#384](https://github.com/craft-native/craft/issues/384))
- Merge remote-tracking branch 'origin/main' into HEAD ([8d2a820](https://github.com/craft-native/craft/commit/8d2a820)) _(by glennmichael123)_
- Merge commit '604ff804cceb5b05a7b453d9387f468ddda6a8c2' into codex/windows-zig-cache-diagnostics ([d1f5b6f](https://github.com/craft-native/craft/commit/d1f5b6f)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([49a56e2](https://github.com/craft-native/craft/commit/49a56e2)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([d9bc764](https://github.com/craft-native/craft/commit/d9bc764)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([4d89a6a](https://github.com/craft-native/craft/commit/4d89a6a)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([9053cc6](https://github.com/craft-native/craft/commit/9053cc6)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([386c562](https://github.com/craft-native/craft/commit/386c562)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([1e5d996](https://github.com/craft-native/craft/commit/1e5d996)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([13784a8](https://github.com/craft-native/craft/commit/13784a8)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([6d861d9](https://github.com/craft-native/craft/commit/6d861d9)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([3a28bdb](https://github.com/craft-native/craft/commit/3a28bdb)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([709e99d](https://github.com/craft-native/craft/commit/709e99d)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([208c0e4](https://github.com/craft-native/craft/commit/208c0e4)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/windows-zig-cache-diagnostics ([255a226](https://github.com/craft-native/craft/commit/255a226)) _(by Chris Breuer)_

## merge

- sync main into pr384 ([7e9dcbe](https://github.com/craft-native/craft/commit/7e9dcbe)) _(by glennmichael123)_
- sync main into pr384 ([72a3b42](https://github.com/craft-native/craft/commit/72a3b42)) _(by glennmichael123)_

## Contributors

- _Chris_
- _Chris Breuer_
- _Glenn Michael Torregosa_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.288...v0.0.289)

## 🐛 Bug Fixes

- **zig**: declare the timers bridge namespace ([38db64a](https://github.com/craft-native/craft/commit/38db64a)) _(by Chris)_
- declare native timer capabilities from dispatch actions ([548a4d0](https://github.com/craft-native/craft/commit/548a4d0)) _(by Chris)_

## ⏪ Reverts

- duplicate timers declaration ([3897525](https://github.com/craft-native/craft/commit/3897525)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/settlers-gold-hybrid-ci ([2b5cceb](https://github.com/craft-native/craft/commit/2b5cceb)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.287...v0.0.288)

## 🐛 Bug Fixes

- preflight permission before querying sharing window titles ([6969827](https://github.com/craft-native/craft/commit/6969827)) _(by Chris Breuer)_
- **bridge**: restore bound reply and option payload variables ([d8657e8](https://github.com/craft-native/craft/commit/d8657e8)) _(by Chris Breuer)_
- confirm native timer cancellation before settling ([8cb9dcb](https://github.com/craft-native/craft/commit/8cb9dcb)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/image-optimization-packaging ([b022ca1](https://github.com/craft-native/craft/commit/b022ca1)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/image-optimization-packaging ([d024e4d](https://github.com/craft-native/craft/commit/d024e4d)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into HEAD ([c0f8dde](https://github.com/craft-native/craft/commit/c0f8dde)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.286...v0.0.287)

## 🐛 Bug Fixes

- **ios**: the Me tab arrives cleanly on its first visit ([1623462](https://github.com/craft-native/craft/commit/1623462)) _(by Chris Breuer)_
- **ios**: put a navigation bar asked for before a screen appears in place ([e7f37fe](https://github.com/craft-native/craft/commit/e7f37fe)) _(by Chris Breuer)_
- **ios**: let a long multiline TextInput be edited to its last line ([52fe715](https://github.com/craft-native/craft/commit/52fe715)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.285...v0.0.286)

## 🐛 Bug Fixes

- **release**: keep version validation standalone and rehearse automation ([71b0214](https://github.com/craft-native/craft/commit/71b0214)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.284...v0.0.285)

## 🚀 Features

- expose cancellable native deadlines through the bridge ([5ae324b](https://github.com/craft-native/craft/commit/5ae324b)) _(by Chris Breuer)_
- schedule hidden app deadlines on the native run loop ([9ef142d](https://github.com/craft-native/craft/commit/9ef142d)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **release**: require pinned Zig formatting before tagging ([65b0db6](https://github.com/craft-native/craft/commit/65b0db6)) _(by Chris Breuer)_

## 📚 Documentation

- explain native background deadlines and lifecycle ([b6405dd](https://github.com/craft-native/craft/commit/b6405dd)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into HEAD ([393fafb](https://github.com/craft-native/craft/commit/393fafb)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into HEAD ([2a42d46](https://github.com/craft-native/craft/commit/2a42d46)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.283...v0.0.284)

## 🐛 Bug Fixes

- **android**: await committed grid snapshots in native acceptance ([c66ef04](https://github.com/craft-native/craft/commit/c66ef04)) _(by Chris Breuer)_
- **security**: restrict native bridge access to trusted main documents ([63afeaa](https://github.com/craft-native/craft/commit/63afeaa)) _(by Chris Breuer)_
- **macos**: keep requested sharing monitoring active in the background ([bb199b5](https://github.com/craft-native/craft/commit/bb199b5)) _(by Chris Breuer)_

## 🧪 Tests

- **security**: verify native bridge origin policy on macOS ([7f43423](https://github.com/craft-native/craft/commit/7f43423)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/native-bridge-origin-policy ([86fbd5a](https://github.com/craft-native/craft/commit/86fbd5a)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into HEAD ([648530d](https://github.com/craft-native/craft/commit/648530d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.281...v0.0.283)

## 🚀 Features

- **graphics**: render bounded textured scenes and bitmap text ([7a357cf](https://github.com/craft-native/craft/commit/7a357cf)) _(by Chris)_
- **macos**: detect Discord and Slack native sharing controls ([ee69d61](https://github.com/craft-native/craft/commit/ee69d61)) _(by Chris Breuer)_
- **macos**: detect Dia native tab sharing across tab switches ([e7df4ab](https://github.com/craft-native/craft/commit/e7df4ab)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: synchronize native fixture completion and loopback binding ([a18a8ae](https://github.com/craft-native/craft/commit/a18a8ae)) _(by Chris Breuer)_
- **graphics**: account shared scene asset views once ([614c555](https://github.com/craft-native/craft/commit/614c555)) _(by Chris Breuer)_
- **macos**: ignore hidden sharing windows after capture stops ([189980c](https://github.com/craft-native/craft/commit/189980c)) _(by Chris Breuer)_
- **macos**: preserve duplicate native sharing indicators in watcher digests ([8e3c4cc](https://github.com/craft-native/craft/commit/8e3c4cc)) _(by Chris Breuer)_
- **cli**: report the actual Zig compiler version ([7a86114](https://github.com/craft-native/craft/commit/7a86114)) _(by Chris)_
- **ci**: give hybrid iOS acceptance an independent budget ([a5f4e3e](https://github.com/craft-native/craft/commit/a5f4e3e)) _(by Chris Breuer)_
- **gpu**: preserve offscreen storage across allocation failures ([06e0cec](https://github.com/craft-native/craft/commit/06e0cec)) _(by Chris)_
- **gpu**: reject unavailable graphics execution paths ([a2d0fee](https://github.com/craft-native/craft/commit/a2d0fee)) _(by Chris)_
- **graphics**: extract a bounded standalone raster core ([9d9f331](https://github.com/craft-native/craft/commit/9d9f331)) _(by Chris)_
- **android**: preserve confirmed checkpoints on replacement failure ([5b899b0](https://github.com/craft-native/craft/commit/5b899b0)) _(by Chris)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **browser**: cancel queued checkpoint calls before persistence ([00751a4](https://github.com/craft-native/craft/commit/00751a4)) _(by Chris)_ ([#396](https://github.com/craft-native/craft/issues/396))

## 📚 Documentation

- **graphics**: document CPU scene contracts and budgets ([4bbbcc7](https://github.com/craft-native/craft/commit/4bbbcc7)) _(by Chris)_

## 🧪 Tests

- **android**: verify rejected checkpoint rollback across isolates ([7697c30](https://github.com/craft-native/craft/commit/7697c30)) _(by Chris)_ ([#396](https://github.com/craft-native/craft/issues/396))

## 🧹 Chores

- release v0.0.282 ([7c5602d](https://github.com/craft-native/craft/commit/7c5602d)) _(by Chris)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/image-optimization-packaging ([29b0405](https://github.com/craft-native/craft/commit/29b0405)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/settlers-gold-textured-graphics ([94fe67f](https://github.com/craft-native/craft/commit/94fe67f)) _(by Chris)_
- Merge remote-tracking branch 'origin/main' ([c4f4c32](https://github.com/craft-native/craft/commit/c4f4c32)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/settlers-gold-graphics-core ([f76a1ca](https://github.com/craft-native/craft/commit/f76a1ca)) _(by Chris)_
- Merge remote-tracking branch 'origin/main' into codex/settlers-render-truth ([907f92d](https://github.com/craft-native/craft/commit/907f92d)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.281...v0.0.282)

## 🚀 Features

- **macos**: detect Dia native tab sharing across tab switches ([e7df4ab](https://github.com/craft-native/craft/commit/e7df4ab)) _(by Chris)_

## 🐛 Bug Fixes

- **cli**: report the actual Zig compiler version ([7a86114](https://github.com/craft-native/craft/commit/7a86114)) _(by Chris)_
- **ci**: give hybrid iOS acceptance an independent budget ([a5f4e3e](https://github.com/craft-native/craft/commit/a5f4e3e)) _(by Chris Breuer)_
- **gpu**: preserve offscreen storage across allocation failures ([06e0cec](https://github.com/craft-native/craft/commit/06e0cec)) _(by Chris)_
- **gpu**: reject unavailable graphics execution paths ([a2d0fee](https://github.com/craft-native/craft/commit/a2d0fee)) _(by Chris)_
- **graphics**: extract a bounded standalone raster core ([9d9f331](https://github.com/craft-native/craft/commit/9d9f331)) _(by Chris)_
- **android**: preserve confirmed checkpoints on replacement failure ([5b899b0](https://github.com/craft-native/craft/commit/5b899b0)) _(by Chris)_ ([#396](https://github.com/craft-native/craft/issues/396))
- **browser**: cancel queued checkpoint calls before persistence ([00751a4](https://github.com/craft-native/craft/commit/00751a4)) _(by Chris)_ ([#396](https://github.com/craft-native/craft/issues/396))

## 🧪 Tests

- **android**: verify rejected checkpoint rollback across isolates ([7697c30](https://github.com/craft-native/craft/commit/7697c30)) _(by Chris)_ ([#396](https://github.com/craft-native/craft/issues/396))

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/settlers-gold-graphics-core ([f76a1ca](https://github.com/craft-native/craft/commit/f76a1ca)) _(by Chris)_
- Merge remote-tracking branch 'origin/main' into codex/settlers-render-truth ([907f92d](https://github.com/craft-native/craft/commit/907f92d)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.280...v0.0.281)

## 🚀 Features

- **macos**: detect Chrome tab sharing through authorized native accessibility ([bfbf7ba](https://github.com/craft-native/craft/commit/bfbf7ba)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **packaging**: make embedded provisioning profiles readable after installation ([13fa3b6](https://github.com/craft-native/craft/commit/13fa3b6)) _(by Chris Breuer)_

## 🧪 Tests

- **macos**: include native sharing indicators in the core CI suite ([04d2d45](https://github.com/craft-native/craft/commit/04d2d45)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/hush-sharing-timer ([2379be3](https://github.com/craft-native/craft/commit/2379be3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.279...v0.0.280)

## 🐛 Bug Fixes

- **packaging**: edit metadata only in prebuilt macOS bundles ([b319d25](https://github.com/craft-native/craft/commit/b319d25)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.278...v0.0.279)

## 🚀 Features

- **app**: report the native sandbox state ([1cacada](https://github.com/craft-native/craft/commit/1cacada)) _(by Chris Breuer)_
- **macos**: host bundled backends behind the native application ([78a81a7](https://github.com/craft-native/craft/commit/78a81a7)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **packaging**: sign sandbox helpers separately and preserve store assets ([0908699](https://github.com/craft-native/craft/commit/0908699)) _(by Chris Breuer)_
- **build**: retain native threading in WebKit-only runtimes ([d7b71bb](https://github.com/craft-native/craft/commit/d7b71bb)) _(by Chris Breuer)_
- **macos**: handle Focus asynchronously and report screen capture access ([8f52a11](https://github.com/craft-native/craft/commit/8f52a11)) _(by Chris Breuer)_

## 🧪 Tests

- **packaging**: make invalid macOS bundle fixture portable ([81e0361](https://github.com/craft-native/craft/commit/81e0361)) _(by Chris Breuer)_
- **ios**: snapshot manual-scroll blocker geometry ([2a500ff](https://github.com/craft-native/craft/commit/2a500ff)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/hush-sharing-timer ([79c91cb](https://github.com/craft-native/craft/commit/79c91cb)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.277...v0.0.278)

## 🚀 Features

- **packaging**: preserve prebuilt apps and support notarization API keys ([46ba751](https://github.com/craft-native/craft/commit/46ba751)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **build**: link macOS logger tests to their native dependencies ([1eae66d](https://github.com/craft-native/craft/commit/1eae66d)) _(by Chris)_
- **graphics**: reject unsupported drawing and composite atlas sprites ([86daaf5](https://github.com/craft-native/craft/commit/86daaf5)) _(by Chris)_
- **app**: pass the sender when terminating a macOS app ([b1f3a0e](https://github.com/craft-native/craft/commit/b1f3a0e)) _(by Chris Breuer)_
- **macos**: keep packaged tray popovers alive and detection running ([1c4c147](https://github.com/craft-native/craft/commit/1c4c147)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/settlers-render-truth ([f8ccf93](https://github.com/craft-native/craft/commit/f8ccf93)) _(by Chris)_
- Merge remote-tracking branch 'origin/main' into codex/settlers-render-truth ([ba2a7ee](https://github.com/craft-native/craft/commit/ba2a7ee)) _(by Chris)_
- Merge remote-tracking branch 'origin/main' into codex/hush-sharing-timer ([1bbd382](https://github.com/craft-native/craft/commit/1bbd382)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.276...v0.0.277)

## 🚀 Features

- **tray**: render embedded image data without temporary files ([fbe4352](https://github.com/craft-native/craft/commit/fbe4352)) _(by Chris Breuer)_
- **mobile**: expose typed file picker ([d7a68cd](https://github.com/craft-native/craft/commit/d7a68cd)) _(by glennmichael123)_
- **ios**: add general native file picker ([a3d4b5b](https://github.com/craft-native/craft/commit/a3d4b5b)) _(by glennmichael123)_
- **ios**: run watch workouts through HealthKit ([4fe0406](https://github.com/craft-native/craft/commit/4fe0406)) _(by glennmichael123)_
- **ios**: persist watch workout handoff state ([b7b5744](https://github.com/craft-native/craft/commit/b7b5744)) _(by glennmichael123)_
- **native**: add atomic list child snapshots ([05688c6](https://github.com/craft-native/craft/commit/05688c6)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **menubar**: schedule collapse on the native run loop ([12143cc](https://github.com/craft-native/craft/commit/12143cc)) _(by Chris Breuer)_
- **power**: release native activities on replacement stop and teardown ([4867f9f](https://github.com/craft-native/craft/commit/4867f9f)) _(by Chris Breuer)_
- **android**: wait for Google SDK setup to release HOME ([cfde9ae](https://github.com/craft-native/craft/commit/cfde9ae)) _(by Chris Breuer)_
- **ios**: preserve document MIME types ([f6f1818](https://github.com/craft-native/craft/commit/f6f1818)) _(by glennmichael123)_
- **native**: discard rows removed from list snapshots ([89d4449](https://github.com/craft-native/craft/commit/89d4449)) _(by glennmichael123)_
- **security**: update electron benchmark dependency ([1339fdb](https://github.com/craft-native/craft/commit/1339fdb)) _(by glennmichael123)_

## 📚 Documentation

- **ios**: document live workout sessions ([2b1d715](https://github.com/craft-native/craft/commit/2b1d715)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: await complete native input accessibility values ([5f0b0d0](https://github.com/craft-native/craft/commit/5f0b0d0)) _(by Chris Breuer)_
- **ios**: wait for a typed label's echo, check the typed value at once ([c322032](https://github.com/craft-native/craft/commit/c322032)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.275...v0.0.276)

## 🐛 Bug Fixes

- guard release descendants when acceptance suites are reused ([a2a751c](https://github.com/craft-native/craft/commit/a2a751c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.274...v0.0.275)

## 🐛 Bug Fixes

- **ios**: maps and wheel pickers take touches, and a pin is tappable over your location ([246a2d3](https://github.com/craft-native/craft/commit/246a2d3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.273...v0.0.274)

## ⚡ Performance Improvements

- **ios**: make JavaScriptCore's first machine on the script thread at launch ([b345f8f](https://github.com/craft-native/craft/commit/b345f8f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.272...v0.0.273)

## 🚀 Features

- **maps**: named basemaps drawn as well as each phone can, with cached tiles ([fff2fae](https://github.com/craft-native/craft/commit/fff2fae)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.271...v0.0.272)

## 🧪 Tests

- **ios**: each navigation test starts without the last test's accessory ([9189289](https://github.com/craft-native/craft/commit/9189289)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.270...v0.0.271)

## 🐛 Bug Fixes

- **browser**: own pending audio playback across replacement and disposal ([0493f04](https://github.com/craft-native/craft/commit/0493f04)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.269...v0.0.270)

## 🧪 Tests

- **ios**: accessory and Keychain tests follow their hosts' contracts ([b02a03c](https://github.com/craft-native/craft/commit/b02a03c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.268...v0.0.269)

## 🐛 Bug Fixes

- **browser**: deliver lifecycle transitions and release listeners ([a537f64](https://github.com/craft-native/craft/commit/a537f64)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.267...v0.0.268)

## 🧪 Tests

- **ios**: pin the labelled unmount on the script thread in the renderer contract ([a182587](https://github.com/craft-native/craft/commit/a182587)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.266...v0.0.267)

## 🐛 Bug Fixes

- **ios**: scroll a FlatList target to the real end of tall rows ([a1807d7](https://github.com/craft-native/craft/commit/a1807d7)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.265...v0.0.266)

## ⚡ Performance Improvements

- **ios**: remember Keychain reads and keep them off the main thread ([3e10a29](https://github.com/craft-native/craft/commit/3e10a29)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.264...v0.0.265)

## 🐛 Bug Fixes

- **native**: a shape holds its Animate child in a mutation on both hosts ([059f0ae](https://github.com/craft-native/craft/commit/059f0ae)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.263...v0.0.264)

## 🚀 Features

- **native**: play SVG path keyframes; list rows keep their margins ([b519e36](https://github.com/craft-native/craft/commit/b519e36)) _(by Chris Breuer)_

## 🧪 Tests

- expect the tab accessory release and unclaimed clear ([4ec032b](https://github.com/craft-native/craft/commit/4ec032b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.262...v0.0.263)

## 🐛 Bug Fixes

- **ios**: the tab accessory stays while the next screen starts ([e5ca6f7](https://github.com/craft-native/craft/commit/e5ca6f7)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.261...v0.0.262)

## 🧪 Tests

- **ios**: require cell ownership before releasing row views ([b0ad5b3](https://github.com/craft-native/craft/commit/b0ad5b3)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.260...v0.0.261)

## 🐛 Bug Fixes

- **ios**: handle the first movement of a tab swipe ([5be3e87](https://github.com/craft-native/craft/commit/5be3e87)) _(by Chris Breuer)_

## 🧪 Tests

- avoid blocking on unrelated native diagnostics ([97decf2](https://github.com/craft-native/craft/commit/97decf2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.259...v0.0.260)

## 🐛 Bug Fixes

- **ios**: a list row on screen keeps its view ([5e4b078](https://github.com/craft-native/craft/commit/5e4b078)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.258...v0.0.259)

## 🧪 Tests

- **ios**: lay out the mounted switch before hit testing ([44cc87c](https://github.com/craft-native/craft/commit/44cc87c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.257...v0.0.258)

## 🐛 Bug Fixes

- **android**: retain nested popup viewport after updates ([535c2b1](https://github.com/craft-native/craft/commit/535c2b1)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.256...v0.0.257)

## 🚀 Features

- **ios**: requestAnimationFrame at the display's rate, up to 120Hz ([98e2ce9](https://github.com/craft-native/craft/commit/98e2ce9)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.255...v0.0.256)

## 🐛 Bug Fixes

- **android**: generate compatible live health projects ([5082cb2](https://github.com/craft-native/craft/commit/5082cb2)) _(by Chris Breuer)_
- **ci**: preserve Windows sources with the published installer ([ce7addb](https://github.com/craft-native/craft/commit/ce7addb)) _(by Chris Breuer)_
- **layout**: share direct reverse flows across native hosts ([4ad5ced](https://github.com/craft-native/craft/commit/4ad5ced)) _(by glennmichael123)_

## 🧪 Tests

- **native**: select the legacy checked control protocol ([f07276a](https://github.com/craft-native/craft/commit/f07276a)) _(by Chris Breuer)_
- **ios**: retain modal filter coverage for ordered children ([043ab12](https://github.com/craft-native/craft/commit/043ab12)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.254...v0.0.255)

## 🚀 Features

- **android**: add native Google Wallet JWT saves ([42205cf](https://github.com/craft-native/craft/commit/42205cf)) _(by glennmichael123)_
- **ios**: configure native tab selection shape ([868d78a](https://github.com/craft-native/craft/commit/868d78a)) _(by glennmichael123)_
- **android**: persist health services workouts ([e944f22](https://github.com/craft-native/craft/commit/e944f22)) _(by glennmichael123)_
- **android**: retain Health Services workouts ([081a675](https://github.com/craft-native/craft/commit/081a675)) _(by glennmichael123)_
- **android**: add Health Services generator gate ([0efd52c](https://github.com/craft-native/craft/commit/0efd52c)) _(by glennmichael123)_
- **native**: honor flex order on mobile ([5eca88c](https://github.com/craft-native/craft/commit/5eca88c)) _(by glennmichael123)_
- **native**: expose video load lifecycle events ([7a3cc41](https://github.com/craft-native/craft/commit/7a3cc41)) _(by glennmichael123)_
- **native**: support controlled video seeking ([e39dbd5](https://github.com/craft-native/craft/commit/e39dbd5)) _(by glennmichael123)_
- **native**: advertise popup presentation capability ([42e58f2](https://github.com/craft-native/craft/commit/42e58f2)) _(by glennmichael123)_
- **ios**: emit live workout metrics ([dec6355](https://github.com/craft-native/craft/commit/dec6355)) _(by glennmichael123)_
- **native**: add dismissible non-modal popups ([68428f9](https://github.com/craft-native/craft/commit/68428f9)) _(by glennmichael123)_
- **android**: add native live workout lifecycle ([441a17d](https://github.com/craft-native/craft/commit/441a17d)) _(by glennmichael123)_
- **native**: allow non-modal overlay presentation ([24daedc](https://github.com/craft-native/craft/commit/24daedc)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **android**: advance tabs on the first intercepted swipe move ([928373b](https://github.com/craft-native/craft/commit/928373b)) _(by Chris Breuer)_
- **android**: pass health activity ids to writer ([604ff80](https://github.com/craft-native/craft/commit/604ff80)) _(by glennmichael123)_
- **android**: release ended health workouts ([0e8b3e8](https://github.com/craft-native/craft/commit/0e8b3e8)) _(by glennmichael123)_
- **android**: return health workout end results ([9da77b1](https://github.com/craft-native/craft/commit/9da77b1)) _(by glennmichael123)_
- **android**: complete health services fallback safely ([911cc9c](https://github.com/craft-native/craft/commit/911cc9c)) _(by glennmichael123)_
- **android**: keep Health Services disabled builds compilable ([074892f](https://github.com/craft-native/craft/commit/074892f)) _(by glennmichael123)_
- **android**: preflight Health Services capabilities ([c295660](https://github.com/craft-native/craft/commit/c295660)) _(by glennmichael123)_
- **android**: declare background workout permissions ([85d8d86](https://github.com/craft-native/craft/commit/85d8d86)) _(by glennmichael123)_
- **ios**: preserve controlled switch tap animation ([627fafa](https://github.com/craft-native/craft/commit/627fafa)) _(by glennmichael123)_
- **ci**: use full stx compiler revision ([b0e4877](https://github.com/craft-native/craft/commit/b0e4877)) _(by glennmichael123)_
- **native**: type list chrome slots ([e2b4044](https://github.com/craft-native/craft/commit/e2b4044)) _(by glennmichael123)_
- **native**: align list types with keyed protocol ([c2e0b54](https://github.com/craft-native/craft/commit/c2e0b54)) _(by glennmichael123)_
- **native**: align list accessibility roles ([d56f792](https://github.com/craft-native/craft/commit/d56f792)) _(by glennmichael123)_
- **native**: align popup viewport coordinates ([3f1d50e](https://github.com/craft-native/craft/commit/3f1d50e)) _(by glennmichael123)_
- **ios**: expose modal back handling to the shell ([d201ab4](https://github.com/craft-native/craft/commit/d201ab4)) _(by glennmichael123)_
- **ios**: dismiss native modals before route back ([00d74da](https://github.com/craft-native/craft/commit/00d74da)) _(by glennmichael123)_
- **ios**: route popup outside taps to dismissal ([c40f8c9](https://github.com/craft-native/craft/commit/c40f8c9)) _(by glennmichael123)_
- **native**: shield popups above modal scrims ([b183629](https://github.com/craft-native/craft/commit/b183629)) _(by glennmichael123)_
- **native**: place non-modal overlays in screen viewport ([646bb8a](https://github.com/craft-native/craft/commit/646bb8a)) _(by glennmichael123)_
- **native**: detach released modal overlays ([f94ab8b](https://github.com/craft-native/craft/commit/f94ab8b)) _(by glennmichael123)_

## 📚 Documentation

- **android**: document native Google Wallet saves ([47d18c5](https://github.com/craft-native/craft/commit/47d18c5)) _(by glennmichael123)_
- **android**: describe Health Services opt-in ([6228116](https://github.com/craft-native/craft/commit/6228116)) _(by glennmichael123)_
- **native**: mark section data deferred ([7b3a840](https://github.com/craft-native/craft/commit/7b3a840)) _(by glennmichael123)_
- **native**: document keyed list protocol ([14d0c45](https://github.com/craft-native/craft/commit/14d0c45)) _(by glennmichael123)_
- **android**: clarify live workout boundary ([0b02cac](https://github.com/craft-native/craft/commit/0b02cac)) _(by glennmichael123)_
- **native**: define popup placement invalidations ([1b39ba1](https://github.com/craft-native/craft/commit/1b39ba1)) _(by glennmichael123)_
- **native**: describe popup dismissal ([07d5c3c](https://github.com/craft-native/craft/commit/07d5c3c)) _(by glennmichael123)_

## 🧪 Tests

- **android**: compile Health Services templates in CI ([40b3b17](https://github.com/craft-native/craft/commit/40b3b17)) _(by glennmichael123)_
- **ios**: retain popup identity across reopen cycles ([adb7b8f](https://github.com/craft-native/craft/commit/adb7b8f)) _(by glennmichael123)_
- **android**: avoid duplicate popup root binding ([58ca10c](https://github.com/craft-native/craft/commit/58ca10c)) _(by glennmichael123)_
- **android**: pin popup protocol alias retention ([eb656b1](https://github.com/craft-native/craft/commit/eb656b1)) _(by glennmichael123)_
- **ios**: retain popup input identity across reparenting ([417a5ac](https://github.com/craft-native/craft/commit/417a5ac)) _(by glennmichael123)_
- **native**: verify popup viewport coordinates ([8393c40](https://github.com/craft-native/craft/commit/8393c40)) _(by glennmichael123)_
- **android**: cover modal back dismissal ([63fe0c0](https://github.com/craft-native/craft/commit/63fe0c0)) _(by glennmichael123)_
- **ios**: cover modal back dismissal ([b5d3956](https://github.com/craft-native/craft/commit/b5d3956)) _(by glennmichael123)_
- **ios**: refresh native capability expectations ([3d6b766](https://github.com/craft-native/craft/commit/3d6b766)) _(by glennmichael123)_
- **native**: cover nested popup dismissal ([e094f39](https://github.com/craft-native/craft/commit/e094f39)) _(by glennmichael123)_
- isolate Windows workspace source removal ([6f12f54](https://github.com/craft-native/craft/commit/6f12f54)) _(by Chris Breuer)_
- **build**: reproduce the release reusable source workflow ([0f2e521](https://github.com/craft-native/craft/commit/0f2e521)) _(by Chris Breuer)_
- **build**: keep source inspection after the original cold build ([b906339](https://github.com/craft-native/craft/commit/b906339)) _(by Chris Breuer)_
- **build**: inspect tracked source immediately after compilation ([8690aa9](https://github.com/craft-native/craft/commit/8690aa9)) _(by Chris Breuer)_
- **build**: trace tracked source presence across Windows setup ([c6a2428](https://github.com/craft-native/craft/commit/c6a2428)) _(by Chris Breuer)_
- **build**: expose native Windows source cache failures ([e2f4d6a](https://github.com/craft-native/craft/commit/e2f4d6a)) _(by Chris Breuer)_
- **native**: cover popup outside dismissal ([8457435](https://github.com/craft-native/craft/commit/8457435)) _(by glennmichael123)_
- **native**: refresh renderer contract expectations ([d98f2bd](https://github.com/craft-native/craft/commit/d98f2bd)) _(by glennmichael123)_

## 🤖 Continuous Integration

- **native**: pin released stx compiler ([4e21012](https://github.com/craft-native/craft/commit/4e21012)) _(by glennmichael123)_
- **native**: pin map overlay compiler ([5e1bd71](https://github.com/craft-native/craft/commit/5e1bd71)) _(by glennmichael123)_
- **native**: pin press alias compiler ([d68a0d0](https://github.com/craft-native/craft/commit/d68a0d0)) _(by glennmichael123)_
- **native**: qualify stx order compiler ([caaf6be](https://github.com/craft-native/craft/commit/caaf6be)) _(by glennmichael123)_
- **native**: centralize stx compiler pin ([04f6cf8](https://github.com/craft-native/craft/commit/04f6cf8)) _(by glennmichael123)_
- **native**: pin wallet bridge ([6ab4cbe](https://github.com/craft-native/craft/commit/6ab4cbe)) _(by glennmichael123)_
- **native**: pin live workout bridge ([4c9f5a4](https://github.com/craft-native/craft/commit/4c9f5a4)) _(by glennmichael123)_
- **native**: pin scroll event contract ([ceb7fad](https://github.com/craft-native/craft/commit/ceb7fad)) _(by glennmichael123)_
- **native**: pin status-bar contract ([f23bc43](https://github.com/craft-native/craft/commit/f23bc43)) _(by glennmichael123)_
- **native**: pin unsupported-prop contract ([c20b839](https://github.com/craft-native/craft/commit/c20b839)) _(by glennmichael123)_
- **native**: pin image contract compiler ([a3fe84d](https://github.com/craft-native/craft/commit/a3fe84d)) _(by glennmichael123)_
- **native**: pin stx release ([70a3977](https://github.com/craft-native/craft/commit/70a3977)) _(by glennmichael123)_
- **native**: pin upstream stx compiler ([0b8f381](https://github.com/craft-native/craft/commit/0b8f381)) _(by glennmichael123)_
- **native**: pin switch tint compiler ([3a24a8d](https://github.com/craft-native/craft/commit/3a24a8d)) _(by glennmichael123)_
- **native**: pin image source compiler ([97f1e63](https://github.com/craft-native/craft/commit/97f1e63)) _(by glennmichael123)_
- **native**: pin scroll compiler ([919d683](https://github.com/craft-native/craft/commit/919d683)) _(by glennmichael123)_
- **native**: pin video compiler ([d28d175](https://github.com/craft-native/craft/commit/d28d175)) _(by glennmichael123)_
- **native**: pin modal compiler ([4287212](https://github.com/craft-native/craft/commit/4287212)) _(by glennmichael123)_
- **native**: pin control vocabulary compiler ([7e3442d](https://github.com/craft-native/craft/commit/7e3442d)) _(by glennmichael123)_
- **native**: pin image mode compiler ([8479ec2](https://github.com/craft-native/craft/commit/8479ec2)) _(by glennmichael123)_
- **native**: pin image error compiler ([0a06ed1](https://github.com/craft-native/craft/commit/0a06ed1)) _(by glennmichael123)_
- **native**: pin control change compiler ([365e273](https://github.com/craft-native/craft/commit/365e273)) _(by glennmichael123)_
- **release**: reuse main's acceptance of the release commit ([b5cd40a](https://github.com/craft-native/craft/commit/b5cd40a)) _(by Chris Breuer)_
- **native**: pin final accessibility compiler ([70756ef](https://github.com/craft-native/craft/commit/70756ef)) _(by glennmichael123)_
- **native**: pin accessibility parity compiler ([6d64c97](https://github.com/craft-native/craft/commit/6d64c97)) _(by glennmichael123)_
- **native**: pin image accessibility compiler ([14bf813](https://github.com/craft-native/craft/commit/14bf813)) _(by glennmichael123)_
- **native**: pin text input compiler ([6599662](https://github.com/craft-native/craft/commit/6599662)) _(by glennmichael123)_
- **native**: pin flat list refresh compiler ([b065cac](https://github.com/craft-native/craft/commit/b065cac)) _(by glennmichael123)_
- **native**: pin list slot compiler ([3513f6e](https://github.com/craft-native/craft/commit/3513f6e)) _(by glennmichael123)_
- **native**: pin keyed list compiler ([4b18f63](https://github.com/craft-native/craft/commit/4b18f63)) _(by glennmichael123)_
- **native**: pin align-content compiler ([0777bc6](https://github.com/craft-native/craft/commit/0777bc6)) _(by glennmichael123)_
- **native**: pin video lifecycle compiler ([7720e79](https://github.com/craft-native/craft/commit/7720e79)) _(by glennmichael123)_
- **native**: pin controlled video compiler ([a3704a4](https://github.com/craft-native/craft/commit/a3704a4)) _(by glennmichael123)_
- **native**: pin mobile E2E to safe area shorthand ([da92950](https://github.com/craft-native/craft/commit/da92950)) _(by glennmichael123)_
- **native**: pin mobile E2E to safe areas ([1bb2be1](https://github.com/craft-native/craft/commit/1bb2be1)) _(by glennmichael123)_
- **native**: pin mobile E2E to parent measurements ([9a330b9](https://github.com/craft-native/craft/commit/9a330b9)) _(by glennmichael123)_
- **native**: pin mobile E2E to layout measurements ([838290d](https://github.com/craft-native/craft/commit/838290d)) _(by glennmichael123)_
- **native**: pin mobile E2E to browser-safe links ([2af349a](https://github.com/craft-native/craft/commit/2af349a)) _(by glennmichael123)_
- **native**: pin mobile E2E to rendered links ([6d33ee8](https://github.com/craft-native/craft/commit/6d33ee8)) _(by glennmichael123)_
- **native**: pin mobile E2E to typed links ([02ca149](https://github.com/craft-native/craft/commit/02ca149)) _(by glennmichael123)_
- **native**: pin mobile E2E to link-capable stx ([0b0ef27](https://github.com/craft-native/craft/commit/0b0ef27)) _(by glennmichael123)_
- **native**: pin mobile E2E to current stx ([ec37e35](https://github.com/craft-native/craft/commit/ec37e35)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.253...v0.0.254)

## 🐛 Bug Fixes

- **build**: select the core Zig project explicitly ([ed95d55](https://github.com/craft-native/craft/commit/ed95d55)) _(by Chris Breuer)_

## 🧪 Tests

- **build**: qualify the Windows build before the regression fixture ([eaddd66](https://github.com/craft-native/craft/commit/eaddd66)) _(by Chris Breuer)_
- **build**: reproduce the native checkout volume ([053882a](https://github.com/craft-native/craft/commit/053882a)) _(by Chris Breuer)_
- **build**: record native checkout project availability ([05facfd](https://github.com/craft-native/craft/commit/05facfd)) _(by Chris Breuer)_
- **build**: exercise core selection with the pinned Windows compiler ([171dd39](https://github.com/craft-native/craft/commit/171dd39)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge pull request #383 from craft-native/codex/zig-core-build-root ([775311e](https://github.com/craft-native/craft/commit/775311e)) _(by Chris)_ ([#383](https://github.com/craft-native/craft/issues/383))

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.252...v0.0.253)

## 🐛 Bug Fixes

- **testing**: ask the runner for the journey again on a slow first answer ([2bf4502](https://github.com/craft-native/craft/commit/2bf4502)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.251...v0.0.252)

## 🐛 Bug Fixes

- **android**: wait for bundled Play Store provisioning ([e7d069d](https://github.com/craft-native/craft/commit/e7d069d)) _(by Chris Breuer)_
- **android**: settle media work before retry callbacks ([d9fc1b1](https://github.com/craft-native/craft/commit/d9fc1b1)) _(by Chris Breuer)_
- **linux**: flush forwarded deep links before exiting ([e87bf92](https://github.com/craft-native/craft/commit/e87bf92)) _(by Chris Breuer)_
- integrate native readiness and keyboard-safe scroll tests ([fb026df](https://github.com/craft-native/craft/commit/fb026df)) _(by Chris Breuer)_
- **native**: integrate current media ownership and settled hit testing ([ce19677](https://github.com/craft-native/craft/commit/ce19677)) _(by Chris Breuer)_
- **ios**: let button drags scroll native lists ([1adcc44](https://github.com/craft-native/craft/commit/1adcc44)) _(by Chris Breuer)_
- **android**: round authored padding to physical pixels ([e7ca1bd](https://github.com/craft-native/craft/commit/e7ca1bd)) _(by Chris Breuer)_
- **android**: preserve integer defaults in direct layout payloads ([11662fd](https://github.com/craft-native/craft/commit/11662fd)) _(by Chris Breuer)_
- **android**: encode native grid counts as integer ABI fields ([889b220](https://github.com/craft-native/craft/commit/889b220)) _(by Chris Breuer)_
- **android**: size explicit grid row tracks with consistent units ([c980467](https://github.com/craft-native/craft/commit/c980467)) _(by Chris Breuer)_
- **tests**: pass native modal close details to the fixture handler ([e8abe43](https://github.com/craft-native/craft/commit/e8abe43)) _(by Chris Breuer)_
- **android**: use typed geometry when fitting Google map overlays ([76eedf7](https://github.com/craft-native/craft/commit/76eedf7)) _(by Chris Breuer)_
- **ios**: validate native script thread across both config readers ([a27a170](https://github.com/craft-native/craft/commit/a27a170)) _(by Chris Breuer)_
- **mobile**: reconcile native SDK fixes with Craft 0.0.247 ([1f16550](https://github.com/craft-native/craft/commit/1f16550)) _(by Chris Breuer)_
- **android**: preserve media requests across cache cleanup and worker completion ([c7c3968](https://github.com/craft-native/craft/commit/c7c3968)) _(by Chris Breuer)_
- **android**: refuse unsolicited partial media responses ([f4da503](https://github.com/craft-native/craft/commit/f4da503)) _(by Chris Breuer)_
- **android**: discard empty media parts and verify automatic recovery ([ddeeefc](https://github.com/craft-native/craft/commit/ddeeefc)) _(by Chris Breuer)_
- **android**: wait past fallback Home activities during emulator startup ([123d817](https://github.com/craft-native/craft/commit/123d817)) _(by Chris Breuer)_
- **android**: expose native tabs as accessible identified buttons ([fcfb16b](https://github.com/craft-native/craft/commit/fcfb16b)) _(by Chris Breuer)_
- **ios**: keep text editing active inside native scroll containers ([0937024](https://github.com/craft-native/craft/commit/0937024)) _(by Chris Breuer)_
- **ios**: preserve tab pans over vertical native lists ([38b02a8](https://github.com/craft-native/craft/commit/38b02a8)) _(by Chris Breuer)_

## 📚 Documentation

- align native compiler guide with qualified release pin ([6bfe7ed](https://github.com/craft-native/craft/commit/6bfe7ed)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: await native viewport scroll completion ([f770faf](https://github.com/craft-native/craft/commit/f770faf)) _(by Chris Breuer)_
- **ios**: align hybrid cold-start accessibility readiness ([adc59c0](https://github.com/craft-native/craft/commit/adc59c0)) _(by Chris Breuer)_
- **android**: inspect current settled-work replacement ([9fb0fad](https://github.com/craft-native/craft/commit/9fb0fad)) _(by Chris Breuer)_
- **ios**: align field drag coverage with native scrolling ([2b1a518](https://github.com/craft-native/craft/commit/2b1a518)) _(by Chris Breuer)_
- **ios**: diagnose retained button hits and preserve control gestures ([b15edd9](https://github.com/craft-native/craft/commit/b15edd9)) _(by Chris Breuer)_
- **ios**: require exact native UI coverage counts ([1c05acc](https://github.com/craft-native/craft/commit/1c05acc)) _(by Chris Breuer)_
- **ios**: scale native reveal gestures to target distance ([ae4e1ac](https://github.com/craft-native/craft/commit/ae4e1ac)) _(by Chris Breuer)_
- **ios**: distinguish typed text from bridge acknowledgements ([838ca1c](https://github.com/craft-native/craft/commit/838ca1c)) _(by Chris Breuer)_
- **android**: report sticky header scroll ownership ([0369aa2](https://github.com/craft-native/craft/commit/0369aa2)) _(by Chris Breuer)_
- **android**: observe mounted native views on the UI thread ([911c627](https://github.com/craft-native/craft/commit/911c627)) _(by Chris Breuer)_
- **android**: supply required row removal callbacks ([378a8d4](https://github.com/craft-native/craft/commit/378a8d4)) _(by Chris Breuer)_
- **ios**: align renderer lifecycle contracts with native ownership ([e31bedc](https://github.com/craft-native/craft/commit/e31bedc)) _(by Chris Breuer)_
- **ios**: select native review text explicitly before replacement ([e4fe6bf](https://github.com/craft-native/craft/commit/e4fe6bf)) _(by Chris Breuer)_
- **ios**: run native navigation targets in independent required jobs ([e121df7](https://github.com/craft-native/craft/commit/e121df7)) _(by Chris Breuer)_
- **android**: enable AndroidX in the durable media probe ([f3f8a06](https://github.com/craft-native/craft/commit/f3f8a06)) _(by Chris Breuer)_
- **android**: compile complete durable media probes with portable HTTP fixtures ([fd7be83](https://github.com/craft-native/craft/commit/fd7be83)) _(by Chris Breuer)_
- **android**: verify the generated WorkManager network policy ([b40f006](https://github.com/craft-native/craft/commit/b40f006)) _(by Chris Breuer)_
- settle bridge requests before leaving identity coverage ([889b506](https://github.com/craft-native/craft/commit/889b506)) _(by Chris Breuer)_
- **ios**: cover tab gestures inside native vertical lists ([92bfb1c](https://github.com/craft-native/craft/commit/92bfb1c)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- qualify every native UI case in bounded required suites ([e4a0a47](https://github.com/craft-native/craft/commit/e4a0a47)) _(by Chris Breuer)_
- qualify native fixtures with corrected compiler labels ([5325e80](https://github.com/craft-native/craft/commit/5325e80)) _(by Chris Breuer)_
- qualify exact SDK release tags before publication ([3c0e183](https://github.com/craft-native/craft/commit/3c0e183)) _(by Chris Breuer)_
- pin native fixtures to the explicit-grid-row compiler release ([9d28f2a](https://github.com/craft-native/craft/commit/9d28f2a)) _(by Chris Breuer)_
- install native compiler with its frozen supported toolchain ([3034603](https://github.com/craft-native/craft/commit/3034603)) _(by Chris Breuer)_

## 🧹 Chores

- integrate qualified Pantry toolchain and modal checks ([c719f84](https://github.com/craft-native/craft/commit/c719f84)) _(by Chris Breuer)_
- **native**: qualify the published stx 0.2.593 compiler ([ad8b090](https://github.com/craft-native/craft/commit/ad8b090)) _(by Chris Breuer)_
- integrate native focus and picker accessibility fixes ([72a29c2](https://github.com/craft-native/craft/commit/72a29c2)) _(by Chris Breuer)_
- integrate current native toolchain and accessibility fixes ([ea81312](https://github.com/craft-native/craft/commit/ea81312)) _(by Chris Breuer)_
- integrate native touchable accessibility improvements ([e1a9803](https://github.com/craft-native/craft/commit/e1a9803)) _(by Chris Breuer)_
- integrate current native runtime improvements ([8877be1](https://github.com/craft-native/craft/commit/8877be1)) _(by Chris Breuer)_
- integrate native live workout and popup retention updates ([974cff9](https://github.com/craft-native/craft/commit/974cff9)) _(by Chris Breuer)_
- integrate retained native view identity and capability updates ([8bcd3cb](https://github.com/craft-native/craft/commit/8bcd3cb)) _(by Chris Breuer)_
- integrate native pass capabilities and anchored layout fixes ([220b23e](https://github.com/craft-native/craft/commit/220b23e)) _(by Chris Breuer)_
- integrate qualified native text container access ([6f4fdaf](https://github.com/craft-native/craft/commit/6f4fdaf)) _(by Chris Breuer)_
- integrate native iOS shared grid row layout ([814eb74](https://github.com/craft-native/craft/commit/814eb74)) _(by Chris Breuer)_
- integrate shared explicit grid row layout ([6459ef3](https://github.com/craft-native/craft/commit/6459ef3)) _(by Chris Breuer)_
- integrate native control tracking and grid regression coverage ([7f338d6](https://github.com/craft-native/craft/commit/7f338d6)) _(by Chris Breuer)_
- integrate explicit native grid row tracks ([e1220e2](https://github.com/craft-native/craft/commit/e1220e2)) _(by Chris Breuer)_
- integrate native browser diagnostics coverage ([b10948b](https://github.com/craft-native/craft/commit/b10948b)) _(by Chris Breuer)_
- integrate native route props and selectable text ([507ff72](https://github.com/craft-native/craft/commit/507ff72)) _(by Chris Breuer)_
- integrate native scrolling and switch coverage ([99a6222](https://github.com/craft-native/craft/commit/99a6222)) _(by Chris Breuer)_
- integrate current native map and focus improvements ([a6054fd](https://github.com/craft-native/craft/commit/a6054fd)) _(by Chris Breuer)_
- integrate native switch regression coverage ([733ecef](https://github.com/craft-native/craft/commit/733ecef)) _(by Chris Breuer)_
- integrate current native lifecycle and control fixes ([be2b676](https://github.com/craft-native/craft/commit/be2b676)) _(by Chris Breuer)_
- integrate safe native picker teardown ([ebf1723](https://github.com/craft-native/craft/commit/ebf1723)) _(by Chris Breuer)_
- reconcile matching Android fixture fixes ([c381d20](https://github.com/craft-native/craft/commit/c381d20)) _(by Chris Breuer)_
- integrate current native renderer fixes ([603a38e](https://github.com/craft-native/craft/commit/603a38e)) _(by Chris Breuer)_
- integrate Craft 0.0.245 release ([807ae33](https://github.com/craft-native/craft/commit/807ae33)) _(by Chris Breuer)_
- integrate native Android media lifecycle updates ([7da6de4](https://github.com/craft-native/craft/commit/7da6de4)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge pull request #369 from craft-native/codex/native-vertical-scroll-tab-swipes ([299bce5](https://github.com/craft-native/craft/commit/299bce5)) _(by Chris)_ ([#369](https://github.com/craft-native/craft/issues/369))
- Merge remote-tracking branch 'origin/main' into codex/native-vertical-scroll-tab-swipes ([d570d81](https://github.com/craft-native/craft/commit/d570d81)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/native-vertical-scroll-tab-swipes ([eb407c0](https://github.com/craft-native/craft/commit/eb407c0)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/native-vertical-scroll-tab-swipes ([c184ea9](https://github.com/craft-native/craft/commit/c184ea9)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/native-vertical-scroll-tab-swipes ([36edf59](https://github.com/craft-native/craft/commit/36edf59)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.250...v0.0.251)

## 🐛 Bug Fixes

- **testing**: scroll to an element by held drags, not flicks ([47e57a5](https://github.com/craft-native/craft/commit/47e57a5)) _(by Chris Breuer)_
- **build**: resolve the native Pantry Zig installation on Windows ([4bb3fe5](https://github.com/craft-native/craft/commit/4bb3fe5)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.249...v0.0.250)

## 🐛 Bug Fixes

- **testing**: type into a field only once it holds the keyboard ([9a11f9a](https://github.com/craft-native/craft/commit/9a11f9a)) _(by Chris Breuer)_
- **ios**: copy a shared link as text ([1e4320f](https://github.com/craft-native/craft/commit/1e4320f)) _(by Chris Breuer)_
- **ios**: avoid sibling keyboard surfaces in scroll fixtures ([f32eb66](https://github.com/craft-native/craft/commit/f32eb66)) _(by Chris Breuer)_
- **ios**: retain native test evidence during cancellation ([42459e9](https://github.com/craft-native/craft/commit/42459e9)) _(by Chris Breuer)_
- **ios**: surface required simulator permission failures ([f292816](https://github.com/craft-native/craft/commit/f292816)) _(by Chris Breuer)_
- **ios**: derive manual scroll origins from visible geometry ([d05bd86](https://github.com/craft-native/craft/commit/d05bd86)) _(by Chris Breuer)_
- **ios**: keep manual scrolling off native value controls ([accdc85](https://github.com/craft-native/craft/commit/accdc85)) _(by Chris Breuer)_
- **android**: reconnect the owned stale emulator transport ([6dc1392](https://github.com/craft-native/craft/commit/6dc1392)) _(by Chris Breuer)_
- **android**: coalesce media work within its cache generation ([6c72442](https://github.com/craft-native/craft/commit/6c72442)) _(by Chris Breuer)_
- **native**: deliver modal dismissal after close requests ([86575e7](https://github.com/craft-native/craft/commit/86575e7)) _(by Chris Breuer)_
- **ios**: keep fields scrollable and honor hidden indicators ([36d8872](https://github.com/craft-native/craft/commit/36d8872)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: a drag from a button scrolls, a modal form clears the keyboard ([6a1ebd5](https://github.com/craft-native/craft/commit/6a1ebd5)) _(by Chris Breuer)_
- **ios**: require independent modal dismiss lifecycle ([ead0a6b](https://github.com/craft-native/craft/commit/ead0a6b)) _(by Chris Breuer)_
- **android**: verify replacement through its current work identity ([439b2a8](https://github.com/craft-native/craft/commit/439b2a8)) _(by Chris Breuer)_

## 🧹 Chores

- qualify mobile CI with the published Pantry 101 toolchain ([884ede5](https://github.com/craft-native/craft/commit/884ede5)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.248...v0.0.249)

## 🚀 Features

- **native**: a page can change a tab's symbol while it says so ([e5490bc](https://github.com/craft-native/craft/commit/e5490bc)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: keep swipe previews outside committed screen focus ([b626e5f](https://github.com/craft-native/craft/commit/b626e5f)) _(by Chris Breuer)_
- **ios**: preserve native picker accessibility wheels ([82c752b](https://github.com/craft-native/craft/commit/82c752b)) _(by Chris Breuer)_
- **ios**: let button drags scroll their native container ([21c7053](https://github.com/craft-native/craft/commit/21c7053)) _(by Chris Breuer)_
- **ios**: establish hidden focus before mounting tab roots ([1c4dfe8](https://github.com/craft-native/craft/commit/1c4dfe8)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: align accessibility contracts with native picker wheels ([c8a6727](https://github.com/craft-native/craft/commit/c8a6727)) _(by Chris Breuer)_
- **ios**: identify retained keyed row actions explicitly ([8c5e660](https://github.com/craft-native/craft/commit/8c5e660)) _(by Chris Breuer)_

## 🧹 Chores

- adopt qualified-source release guard ([6c9d44c](https://github.com/craft-native/craft/commit/6c9d44c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.247...v0.0.248)

## 🚀 Features

- **sdk**: expose live workout controls ([252ae30](https://github.com/craft-native/craft/commit/252ae30)) _(by glennmichael123)_
- **ios**: add live workout session lifecycle ([f48f116](https://github.com/craft-native/craft/commit/f48f116)) _(by glennmichael123)_
- **native**: advertise view reparent capability ([8004313](https://github.com/craft-native/craft/commit/8004313)) _(by glennmichael123)_
- **native**: add atomic cross-parent reparent mutations ([38fa17a](https://github.com/craft-native/craft/commit/38fa17a)) _(by glennmichael123)_
- **android**: hand wallet passes to Google Wallet ([395e99a](https://github.com/craft-native/craft/commit/395e99a)) _(by glennmichael123)_
- **ios**: add native wallet pass capability ([6748820](https://github.com/craft-native/craft/commit/6748820)) _(by glennmichael123)_
- **ios**: route explicit grid rows through shared layout ([c2a0eb6](https://github.com/craft-native/craft/commit/c2a0eb6)) _(by glennmichael123)_
- **android**: route explicit grid rows through shared layout ([f79c548](https://github.com/craft-native/craft/commit/f79c548)) _(by glennmichael123)_
- **layout**: carry explicit grid rows through shared ABI ([a1cce01](https://github.com/craft-native/craft/commit/a1cce01)) _(by glennmichael123)_
- **native**: support equal grid row tracks ([0b378c3](https://github.com/craft-native/craft/commit/0b378c3)) _(by glennmichael123)_
- **native**: support selectable text ([daceeb8](https://github.com/craft-native/craft/commit/daceeb8)) _(by glennmichael123)_
- **native**: carry route props through navigation ([4a128a5](https://github.com/craft-native/craft/commit/4a128a5)) _(by glennmichael123)_
- **native**: expose mounted view scrolling ([611cdac](https://github.com/craft-native/craft/commit/611cdac)) _(by glennmichael123)_
- **native**: expose mounted-view operations ([5c18c1f](https://github.com/craft-native/craft/commit/5c18c1f)) _(by glennmichael123)_
- **ios**: expose native view focus and measurement ([1c71095](https://github.com/craft-native/craft/commit/1c71095)) _(by glennmichael123)_
- **android**: report native modal dismissal reasons ([f1d2368](https://github.com/craft-native/craft/commit/f1d2368)) _(by glennmichael123)_
- **ios**: report native modal dismissal reasons ([95521bf](https://github.com/craft-native/craft/commit/95521bf)) _(by glennmichael123)_
- **android**: reconcile data-driven map overlays ([8e84945](https://github.com/craft-native/craft/commit/8e84945)) _(by glennmichael123)_
- **native**: accept data-driven map overlays ([f5c2bda](https://github.com/craft-native/craft/commit/f5c2bda)) _(by glennmichael123)_
- **types**: expose native map polygons ([b4455e7](https://github.com/craft-native/craft/commit/b4455e7)) _(by glennmichael123)_
- **native**: add map polygon overlays ([9f172be](https://github.com/craft-native/craft/commit/9f172be)) _(by glennmichael123)_
- **android**: size static FlatLists to content ([81cad67](https://github.com/craft-native/craft/commit/81cad67)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: tell a screen prepared out of sight that it is hidden ([fb80008](https://github.com/craft-native/craft/commit/fb80008)) _(by Chris)_
- **build**: accept upstream exact Zig revision pins ([03217cb](https://github.com/craft-native/craft/commit/03217cb)) _(by Chris Breuer)_
- **ci**: freeze compiler installs with compatible Bun ([3dabdcb](https://github.com/craft-native/craft/commit/3dabdcb)) _(by Chris Breuer)_
- **android**: align bundled R8 with Kotlin metadata ([2f6d175](https://github.com/craft-native/craft/commit/2f6d175)) _(by Chris Breuer)_
- **ci**: preserve the provisioned Android JDK ([9702f4c](https://github.com/craft-native/craft/commit/9702f4c)) _(by Chris Breuer)_
- **android**: round authored padding to physical pixels ([d70cef3](https://github.com/craft-native/craft/commit/d70cef3)) _(by Chris Breuer)_
- **native**: infer link and button roles for touchable controls ([da420b5](https://github.com/craft-native/craft/commit/da420b5)) _(by Chris Breuer)_
- **android**: retain keyed replacements alongside reparented views ([781b4aa](https://github.com/craft-native/craft/commit/781b4aa)) _(by Chris Breuer)_
- **ios**: type live workout bridge events ([3ff64b1](https://github.com/craft-native/craft/commit/3ff64b1)) _(by glennmichael123)_
- **android**: read typed Google overlay coordinates ([32d4426](https://github.com/craft-native/craft/commit/32d4426)) _(by Chris Breuer)_
- **native**: retain views when popups change parents ([c0a26c7](https://github.com/craft-native/craft/commit/c0a26c7)) _(by glennmichael123)_
- **ci**: let Main acceptance finish before queued revisions ([0386bf3](https://github.com/craft-native/craft/commit/0386bf3)) _(by Chris Breuer)_
- **ios**: mirror wallet config in Zig ([5c83563](https://github.com/craft-native/craft/commit/5c83563)) _(by glennmichael123)_
- **native**: derive absolute ratio width from height ([db608a4](https://github.com/craft-native/craft/commit/db608a4)) _(by glennmichael123)_
- **native**: remeasure anchored absolute children ([09a3d61](https://github.com/craft-native/craft/commit/09a3d61)) _(by glennmichael123)_
- **ios**: qualify text container access ([8c1f0bb](https://github.com/craft-native/craft/commit/8c1f0bb)) _(by glennmichael123)_
- **ios**: preserve control taps inside native scroll views ([dc2ed05](https://github.com/craft-native/craft/commit/dc2ed05)) _(by glennmichael123)_
- **android**: allocate explicit grid rows with fractional spacing ([95db435](https://github.com/craft-native/craft/commit/95db435)) _(by Chris Breuer)_
- **android**: clamp mounted view scroll offsets ([07e4926](https://github.com/craft-native/craft/commit/07e4926)) _(by glennmichael123)_
- **native**: restore focus after modal dismissal ([31e22b6](https://github.com/craft-native/craft/commit/31e22b6)) _(by glennmichael123)_
- **ios**: invalidate map fits for polygon changes ([6322912](https://github.com/craft-native/craft/commit/6322912)) _(by glennmichael123)_
- **native**: diagnose missing browser globals ([808ee52](https://github.com/craft-native/craft/commit/808ee52)) _(by glennmichael123)_
- **native**: resolve app-relative image sources ([7c07a18](https://github.com/craft-native/craft/commit/7c07a18)) _(by glennmichael123)_
- **android**: preserve uncontrolled switch state ([994c4d7](https://github.com/craft-native/craft/commit/994c4d7)) _(by glennmichael123)_
- **ios**: preserve uncontrolled switch state ([5467d07](https://github.com/craft-native/craft/commit/5467d07)) _(by glennmichael123)_
- **android**: marshal MapLibre updates to main ([397640f](https://github.com/craft-native/craft/commit/397640f)) _(by glennmichael123)_
- **android**: stabilize list measurement and sticky headers ([c7de020](https://github.com/craft-native/craft/commit/c7de020)) _(by glennmichael123)_
- **android**: detach picker listeners safely ([af44630](https://github.com/craft-native/craft/commit/af44630)) _(by glennmichael123)_
- **android**: align native fixture contracts ([b1be20b](https://github.com/craft-native/craft/commit/b1be20b)) _(by glennmichael123)_
- **android**: read mounted flatlist children correctly ([1d35b65](https://github.com/craft-native/craft/commit/1d35b65)) _(by glennmichael123)_
- **mobile**: surface native action sheet failures ([4e05659](https://github.com/craft-native/craft/commit/4e05659)) _(by glennmichael123)_
- **android**: refresh map overlays for appearance traits ([3e90325](https://github.com/craft-native/craft/commit/3e90325)) _(by glennmichael123)_
- **ios**: refresh map markers for appearance traits ([3b4b1ad](https://github.com/craft-native/craft/commit/3b4b1ad)) _(by glennmichael123)_
- **native**: restore stopped indicator visibility ([563af89](https://github.com/craft-native/craft/commit/563af89)) _(by glennmichael123)_
- **android**: refresh retained safe area insets ([3daaaf7](https://github.com/craft-native/craft/commit/3daaaf7)) _(by glennmichael123)_
- **android**: preserve MapLibre stroke width density ([1daf6ce](https://github.com/craft-native/craft/commit/1daf6ce)) _(by glennmichael123)_
- **android**: refresh map chrome for dark mode ([5d27432](https://github.com/craft-native/craft/commit/5d27432)) _(by glennmichael123)_
- **ios**: refresh map attribution for appearance traits ([811f0ad](https://github.com/craft-native/craft/commit/811f0ad)) _(by glennmichael123)_
- **native**: align linked pressable accessibility roles ([b752b01](https://github.com/craft-native/craft/commit/b752b01)) _(by glennmichael123)_
- **native**: rebind dialogs after bundle startup ([cc4dad9](https://github.com/craft-native/craft/commit/cc4dad9)) _(by glennmichael123)_
- **native**: prefer native dialogs over DOM fallbacks ([8976e14](https://github.com/craft-native/craft/commit/8976e14)) _(by glennmichael123)_
- **android**: invalidate static FlatList parents ([09c5086](https://github.com/craft-native/craft/commit/09c5086)) _(by glennmichael123)_
- **android**: clear video listeners on teardown ([a9534a7](https://github.com/craft-native/craft/commit/a9534a7)) _(by glennmichael123)_
- **android**: tear down FlatList scroll listeners ([4aa0418](https://github.com/craft-native/craft/commit/4aa0418)) _(by glennmichael123)_
- **android**: sweep text watchers during screen close ([58f03dd](https://github.com/craft-native/craft/commit/58f03dd)) _(by glennmichael123)_
- **android**: detach text watchers on native release ([23b79fd](https://github.com/craft-native/craft/commit/23b79fd)) _(by glennmichael123)_
- **ios**: release recycled rows on runtime disposal ([a4f792d](https://github.com/craft-native/craft/commit/a4f792d)) _(by glennmichael123)_
- **ios**: tear down native FlatList callbacks ([d6e97e9](https://github.com/craft-native/craft/commit/d6e97e9)) _(by glennmichael123)_
- **ios**: release UIKit hooks on native disposal ([669fafa](https://github.com/craft-native/craft/commit/669fafa)) _(by glennmichael123)_
- **android**: detach control listeners on release ([278c22e](https://github.com/craft-native/craft/commit/278c22e)) _(by glennmichael123)_
- **android**: release refreshable list callbacks ([d102471](https://github.com/craft-native/craft/commit/d102471)) _(by glennmichael123)_
- **android**: release date picker callbacks ([b5583ea](https://github.com/craft-native/craft/commit/b5583ea)) _(by glennmichael123)_
- **ios**: release map resources on teardown ([5cc56e7](https://github.com/craft-native/craft/commit/5cc56e7)) _(by glennmichael123)_
- **native**: release video event bridges ([828d663](https://github.com/craft-native/craft/commit/828d663)) _(by glennmichael123)_
- **android**: tear down recycled scroll callbacks ([558236a](https://github.com/craft-native/craft/commit/558236a)) _(by glennmichael123)_
- **ios**: scope keyed row descendants ([5598381](https://github.com/craft-native/craft/commit/5598381)) _(by glennmichael123)_
- **native**: clear deleted FlatList row state ([f6de49b](https://github.com/craft-native/craft/commit/f6de49b)) _(by glennmichael123)_
- **android**: detach listeners from recycled rows ([99780c4](https://github.com/craft-native/craft/commit/99780c4)) _(by glennmichael123)_
- **ios**: invalidate layout after clearing retained styles ([f0b4edd](https://github.com/craft-native/craft/commit/f0b4edd)) _(by glennmichael123)_
- **ios**: recompute image clipping on resize changes ([49271fb](https://github.com/craft-native/craft/commit/49271fb)) _(by glennmichael123)_
- **native**: expose picker value compatibility ([78d620b](https://github.com/craft-native/craft/commit/78d620b)) _(by glennmichael123)_
- **native**: expose switch checked compatibility ([0820541](https://github.com/craft-native/craft/commit/0820541)) _(by glennmichael123)_
- **types**: keep sticky headers on scroll views ([11b7200](https://github.com/craft-native/craft/commit/11b7200)) _(by glennmichael123)_
- **types**: scope inverted to flat lists ([3db5ae8](https://github.com/craft-native/craft/commit/3db5ae8)) _(by glennmichael123)_
- **types**: expose native map pitch control ([b4d5fd8](https://github.com/craft-native/craft/commit/b4d5fd8)) _(by glennmichael123)_
- **types**: expose native map marker colors ([b0d05eb](https://github.com/craft-native/craft/commit/b0d05eb)) _(by glennmichael123)_
- **ios**: validate heart rate filters ([28102ef](https://github.com/craft-native/craft/commit/28102ef)) _(by glennmichael123)_
- **ios**: validate live activity numbers ([daa7180](https://github.com/craft-native/craft/commit/daa7180)) _(by glennmichael123)_
- **ios**: validate native media limits ([4604e28](https://github.com/craft-native/craft/commit/4604e28)) _(by glennmichael123)_
- **ios**: validate native service numbers ([9906114](https://github.com/craft-native/craft/commit/9906114)) _(by glennmichael123)_
- **native**: reject boolean presenter geometry ([4cfcae9](https://github.com/craft-native/craft/commit/4cfcae9)) _(by glennmichael123)_
- **ios**: mirror script-thread validation and current native contracts ([128d7bf](https://github.com/craft-native/craft/commit/128d7bf)) _(by Chris Breuer)_
- **ios**: trigger universal links after the test host finishes launching ([ce707c7](https://github.com/craft-native/craft/commit/ce707c7)) _(by Chris Breuer)_
- **ios**: an unlabelled icon is decoration to VoiceOver ([3f36489](https://github.com/craft-native/craft/commit/3f36489)) _(by Chris Breuer)_

## 📚 Documentation

- **macos**: document pointer lock limitation ([565abc3](https://github.com/craft-native/craft/commit/565abc3)) _(by glennmichael123)_
- define multi-window event delivery policy ([6bdcc02](https://github.com/craft-native/craft/commit/6bdcc02)) _(by glennmichael123)_
- **native**: document dynamic map colors ([39fd35e](https://github.com/craft-native/craft/commit/39fd35e)) _(by glennmichael123)_
- **native**: document checkbox precedence ([fda1fb3](https://github.com/craft-native/craft/commit/fda1fb3)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: run a native screen on the script thread ([25b4aa9](https://github.com/craft-native/craft/commit/25b4aa9)) _(by Chris Breuer)_
- **ios**: require native touchable accessibility roles ([95a4893](https://github.com/craft-native/craft/commit/95a4893)) _(by Chris Breuer)_
- **android**: assert nearest-pixel authored padding ([357cc8d](https://github.com/craft-native/craft/commit/357cc8d)) _(by Chris Breuer)_
- **native**: forward modal close events in the navigation fixture ([3b734b2](https://github.com/craft-native/craft/commit/3b734b2)) _(by Chris Breuer)_
- **native**: cover clipped popup reparent retention ([ca20f1c](https://github.com/craft-native/craft/commit/ca20f1c)) _(by glennmichael123)_
- **ios**: cover live workout completion callbacks ([2ff7e13](https://github.com/craft-native/craft/commit/2ff7e13)) _(by Chris Breuer)_
- **ios**: verify reparented control identity ([28a3ec7](https://github.com/craft-native/craft/commit/28a3ec7)) _(by glennmichael123)_
- **android**: use consistent precision for anchored layout assertions ([0c9c1c8](https://github.com/craft-native/craft/commit/0c9c1c8)) _(by Chris Breuer)_
- **native**: cover explicit grid row tracks ([14cab56](https://github.com/craft-native/craft/commit/14cab56)) _(by glennmichael123)_
- **native**: document browser-global diagnostics ([0072aca](https://github.com/craft-native/craft/commit/0072aca)) _(by glennmichael123)_
- **android**: verify route props through navigation replacement ([7d4cd10](https://github.com/craft-native/craft/commit/7d4cd10)) _(by Chris Breuer)_
- **native**: cover selectable text fixtures ([87816fb](https://github.com/craft-native/craft/commit/87816fb)) _(by glennmichael123)_
- **native**: document route prop handoffs ([1ba3551](https://github.com/craft-native/craft/commit/1ba3551)) _(by glennmichael123)_
- **ios**: cover native switch interactions ([b83e451](https://github.com/craft-native/craft/commit/b83e451)) _(by glennmichael123)_
- **android**: align generated switch assertion with native state preservation ([c046426](https://github.com/craft-native/craft/commit/c046426)) _(by Chris Breuer)_
- **android**: attach native list fixtures and read maps on main ([ae0d807](https://github.com/craft-native/craft/commit/ae0d807)) _(by Chris Breuer)_
- **android**: supply required FlatList removal callbacks ([ec56982](https://github.com/craft-native/craft/commit/ec56982)) _(by Chris Breuer)_
- **android**: rasterize grouped svg fixtures ([9791f0c](https://github.com/craft-native/craft/commit/9791f0c)) _(by glennmichael123)_
- **native**: cover grouped svg text rendering ([71b069e](https://github.com/craft-native/craft/commit/71b069e)) _(by glennmichael123)_
- **ios**: restore native FlatList fixture callback contract ([a6b8ecb](https://github.com/craft-native/craft/commit/a6b8ecb)) _(by glennmichael123)_
- **ios**: cover solid navigation bar trait refresh ([e91d562](https://github.com/craft-native/craft/commit/e91d562)) _(by glennmichael123)_
- **ios**: verify accessibility state restoration ([4bde6fa](https://github.com/craft-native/craft/commit/4bde6fa)) _(by glennmichael123)_
- **native**: exercise dynamic image resize reconciliation ([a28cd7b](https://github.com/craft-native/craft/commit/a28cd7b)) _(by glennmichael123)_
- **native**: cover picker value precedence ([0090596](https://github.com/craft-native/craft/commit/0090596)) _(by glennmichael123)_
- **native**: cover checkbox prop precedence ([2cd2ca5](https://github.com/craft-native/craft/commit/2cd2ca5)) _(by glennmichael123)_
- **native**: cover switch prop precedence ([e3c6df0](https://github.com/craft-native/craft/commit/e3c6df0)) _(by glennmichael123)_
- **native**: cover sticky scroll headers ([42ae9a9](https://github.com/craft-native/craft/commit/42ae9a9)) _(by glennmichael123)_
- **android**: verify inverted flat list order ([d235690](https://github.com/craft-native/craft/commit/d235690)) _(by glennmichael123)_
- **native**: include Map in host parity contract ([b8188f3](https://github.com/craft-native/craft/commit/b8188f3)) _(by glennmichael123)_

## 🤖 Continuous Integration

- pin the qualified Pantry provisioning cohort ([245d98a](https://github.com/craft-native/craft/commit/245d98a)) _(by Chris Breuer)_
- qualify native touchable roles with the matching compiler ([1727372](https://github.com/craft-native/craft/commit/1727372)) _(by Chris Breuer)_
- qualify exact native button labels with the corrected compiler ([ec25b38](https://github.com/craft-native/craft/commit/ec25b38)) _(by Chris Breuer)_
- qualify native compiler with explicit grid rows ([2f6d58e](https://github.com/craft-native/craft/commit/2f6d58e)) _(by Chris Breuer)_
- test shared layout changes on mobile ([a3f43b5](https://github.com/craft-native/craft/commit/a3f43b5)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.246...v0.0.247)

## 🚀 Features

- **android**: Bluetooth heart-rate straps, and WorkManager keep fixes ([9c87b41](https://github.com/craft-native/craft/commit/9c87b41)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.245...v0.0.246)

## ⚡ Performance Improvements

- **native**: lighter screens, caught swipes, script thread ([256ed37](https://github.com/craft-native/craft/commit/256ed37)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.244...v0.0.245)

## 🚀 Features

- **android**: keep offline media on WorkManager, resumed after Android stops the app ([72a9f86](https://github.com/craft-native/craft/commit/72a9f86)) _(by Chris Breuer)_
- **ios**: report session changes to native screens and the page ([0153fcf](https://github.com/craft-native/craft/commit/0153fcf)) _(by Chris Breuer)_
- **android**: report session changes to native screens ([9155257](https://github.com/craft-native/craft/commit/9155257)) _(by Chris Breuer)_
- **sdk**: add craft.session and SESSION_CHANGED ([3fd36c5](https://github.com/craft-native/craft/commit/3fd36c5)) _(by Chris Breuer)_
- **android**: play every iOS haptic style on native screens ([c0a1c4c](https://github.com/craft-native/craft/commit/c0a1c4c)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **sdk**: keep craftsession out of the CraftApp event map ([1f88548](https://github.com/craft-native/craft/commit/1f88548)) _(by Chris Breuer)_
- **browser**: resolve haptics without the Vibration API ([dd43c66](https://github.com/craft-native/craft/commit/dd43c66)) _(by Chris Breuer)_

## 📚 Documentation

- document craft.session, background completion and Android haptics ([af16433](https://github.com/craft-native/craft/commit/af16433)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: follow offline media onto WorkManager ([85a2850](https://github.com/craft-native/craft/commit/85a2850)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.243...v0.0.244)

## 🐛 Bug Fixes

- **android**: wait for automatic SDK setup to release HOME ([35fc31a](https://github.com/craft-native/craft/commit/35fc31a)) _(by Chris Breuer)_
- **ios**: keep tab accessory cleanup scoped to its native owner ([f49d66e](https://github.com/craft-native/craft/commit/f49d66e)) _(by Chris Breuer)_
- **native**: preserve authored keys in mutation documents ([f4e09bf](https://github.com/craft-native/craft/commit/f4e09bf)) _(by Chris Breuer)_
- **ios**: scroll native test targets into view in either direction ([f39eb8a](https://github.com/craft-native/craft/commit/f39eb8a)) _(by Chris Breuer)_
- **ios**: retain protocol views and render contrasting native map signs ([e3a4e7b](https://github.com/craft-native/craft/commit/e3a4e7b)) _(by Chris Breuer)_
- **android**: reorder retained rows without detaching focused inputs ([4ae889e](https://github.com/craft-native/craft/commit/4ae889e)) _(by Chris Breuer)_
- **android**: keep test selectors queryable independently of view identity ([e13b2b1](https://github.com/craft-native/craft/commit/e13b2b1)) _(by Chris Breuer)_
- **android**: retain unique protocol identities before test selectors ([ce42e19](https://github.com/craft-native/craft/commit/ce42e19)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: reproduce boot readiness during automatic SDK setup ([f8cd4ef](https://github.com/craft-native/craft/commit/f8cd4ef)) _(by Chris Breuer)_
- **ios**: reproduce appearance from a tab without an accessory ([dbf1622](https://github.com/craft-native/craft/commit/dbf1622)) _(by Chris Breuer)_
- **ios**: reproduce delayed hidden tab appearance clearing chrome ([255df43](https://github.com/craft-native/craft/commit/255df43)) _(by Chris Breuer)_
- **ios**: trace native tab accessory during the compiled push flow ([eb09067](https://github.com/craft-native/craft/commit/eb09067)) _(by Chris Breuer)_
- **ios**: reproduce unrelated screen clearing active tab accessory ([490ce8d](https://github.com/craft-native/craft/commit/490ce8d)) _(by Chris Breuer)_
- **native**: qualify authored keys with the fixed shared compiler ([f007094](https://github.com/craft-native/craft/commit/f007094)) _(by Chris Breuer)_
- **native**: reproduce authored key loss in mutation documents ([e8b418a](https://github.com/craft-native/craft/commit/e8b418a)) _(by Chris Breuer)_
- **ios**: verify rendered route sign contrast and authored color ([b1642b4](https://github.com/craft-native/craft/commit/b1642b4)) _(by Chris Breuer)_
- **android**: await both compiled repeated rows before inspection ([094e3a9](https://github.com/craft-native/craft/commit/094e3a9)) _(by Chris Breuer)_
- **ios**: preserve protocol identity with repeated selectors ([56fd5e1](https://github.com/craft-native/craft/commit/56fd5e1)) _(by Chris Breuer)_
- **android**: reproduce repeated selector view aliasing ([6923c94](https://github.com/craft-native/craft/commit/6923c94)) _(by Chris Breuer)_

## 🧹 Chores

- **ios**: remove temporary native chrome diagnostics ([6ad9884](https://github.com/craft-native/craft/commit/6ad9884)) _(by Chris Breuer)_
- **ci**: qualify native builds with published STX and Pantry releases ([7899178](https://github.com/craft-native/craft/commit/7899178)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/native-repeated-selector-identity ([f02c388](https://github.com/craft-native/craft/commit/f02c388)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/native-repeated-selector-identity ([199b1c2](https://github.com/craft-native/craft/commit/199b1c2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.242...v0.0.243)

## 🐛 Bug Fixes

- **ios**: keep a prepared tab's screen out of the shell's chrome ([6678916](https://github.com/craft-native/craft/commit/6678916)) _(by Chris Breuer)_
- **ios**: keep the incoming tab as the swipe's selection preview ([2040a8a](https://github.com/craft-native/craft/commit/2040a8a)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.241...v0.0.242)

## 🚀 Features

- **ios**: keep offline media on a background URL session ([4ee95f2](https://github.com/craft-native/craft/commit/4ee95f2)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: retain links until a native screen is visible ([4ff57a1](https://github.com/craft-native/craft/commit/4ff57a1)) _(by Chris Breuer)_

## ⚡ Performance Improvements

- **native**: run each screen from its own route bundle ([8d9091d](https://github.com/craft-native/craft/commit/8d9091d)) _(by Chris Breuer)_

## 🧪 Tests

- use consistent budgets for real changelog commands ([e403a66](https://github.com/craft-native/craft/commit/e403a66)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge pull request #367 from craft-native/codex/native-changelog-command-budgets ([1bcec53](https://github.com/craft-native/craft/commit/1bcec53)) _(by Chris)_ ([#367](https://github.com/craft-native/craft/issues/367))

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.240...v0.0.241)

## 🚀 Features

- **android**: a white notification glyph instead of the launcher icon ([fa26d66](https://github.com/craft-native/craft/commit/fa26d66)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **native**: read align-content stretch and space-evenly the way hosts send them ([c51b88b](https://github.com/craft-native/craft/commit/c51b88b)) _(by Chris Breuer)_
- validate pending versions for interactive releases too ([2f51f8e](https://github.com/craft-native/craft/commit/2f51f8e)) _(by Chris Breuer)_
- retain workspace discovery when releasing native manifests ([741ff91](https://github.com/craft-native/craft/commit/741ff91)) _(by Chris Breuer)_

## 🧪 Tests

- align release rehearsal deadlines with subprocess budgets ([327e4e4](https://github.com/craft-native/craft/commit/327e4e4)) _(by Chris Breuer)_
- reject incomplete workspace versions before release tagging ([7ed8a55](https://github.com/craft-native/craft/commit/7ed8a55)) _(by Chris Breuer)_

## 🧹 Chores

- adopt the published native manifest release fix ([19301a8](https://github.com/craft-native/craft/commit/19301a8)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge pull request #366 from craft-native/codex/native-release-rehearsal-budget ([81e54db](https://github.com/craft-native/craft/commit/81e54db)) _(by Chris)_ ([#366](https://github.com/craft-native/craft/issues/366))
- Merge pull request #365 from craft-native/codex/native-sdk-workspace-release ([3921a4f](https://github.com/craft-native/craft/commit/3921a4f)) _(by Chris)_ ([#365](https://github.com/craft-native/craft/issues/365))

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.238...v0.0.240)

## 🚀 Features

- **maps**: add native map providers and controls ([a207001](https://github.com/craft-native/craft/commit/a207001)) _(by Chris)_
- **maps**: bind native marker colors on both platforms ([c7e68a4](https://github.com/craft-native/craft/commit/c7e68a4)) _(by Chris Breuer)_
- **maps**: expose native providers and consistent tilt gestures ([758d5b4](https://github.com/craft-native/craft/commit/758d5b4)) _(by Chris Breuer)_
- **android**: add a key-free native MapLibre map host ([d2c029e](https://github.com/craft-native/craft/commit/d2c029e)) _(by Chris Breuer)_
- **testing**: verify native paste through real edit menus ([0e20906](https://github.com/craft-native/craft/commit/0e20906)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- guard native SDK release transactions ([eb95b5e](https://github.com/craft-native/craft/commit/eb95b5e)) _(by Chris)_
- release native manifests in the same version transaction ([35c88d5](https://github.com/craft-native/craft/commit/35c88d5)) _(by Chris Breuer)_
- require project-owned release tool installations ([bdd91a2](https://github.com/craft-native/craft/commit/bdd91a2)) _(by Chris Breuer)_
- require a clean synchronized main before SDK releases ([fc6b3c8](https://github.com/craft-native/craft/commit/fc6b3c8)) _(by Chris Breuer)_
- support safe publication after an abandoned release tag ([d71a288](https://github.com/craft-native/craft/commit/d71a288)) _(by Chris Breuer)_
- validate release dependencies before changing versions ([1f113f1](https://github.com/craft-native/craft/commit/1f113f1)) _(by Chris Breuer)_
- **ios**: preserve authored map polyline draw order ([027f97b](https://github.com/craft-native/craft/commit/027f97b)) _(by Chris Breuer)_
- **android**: configure bounded emulator boot readiness waits ([99cd167](https://github.com/craft-native/craft/commit/99cd167)) _(by Chris Breuer)_
- **zig**: link Darwin UUID dependencies in Android host tests ([c28d11d](https://github.com/craft-native/craft/commit/c28d11d)) _(by Chris Breuer)_
- **ci**: report template XCTest failures before fixture cleanup ([7a52c19](https://github.com/craft-native/craft/commit/7a52c19)) _(by Chris Breuer)_
- **ci**: run native Android acceptance through the SDK-owned emulator ([e56a7ca](https://github.com/craft-native/craft/commit/e56a7ca)) _(by Chris Breuer)_
- use the upstream Zig iOS descriptor fix ([5c3d229](https://github.com/craft-native/craft/commit/5c3d229)) _(by Chris Breuer)_
- verify the emulator root identity after adbd restarts ([4e76cb2](https://github.com/craft-native/craft/commit/4e76cb2)) _(by Chris Breuer)_
- apply sandboxed Apple process policy to threaded I/O ([d848436](https://github.com/craft-native/craft/commit/d848436)) _(by Chris Breuer)_
- **android**: expose native STX test identities to accessibility tools ([a2b9025](https://github.com/craft-native/craft/commit/a2b9025)) _(by Chris Breuer)_
- emit the complete Zig 0.17 Android libc configuration ([6728933](https://github.com/craft-native/craft/commit/6728933)) _(by Chris Breuer)_
- **android**: follow the native map activity lifecycle ([0a933c7](https://github.com/craft-native/craft/commit/0a933c7)) _(by Chris Breuer)_
- **ci**: require verified public Pantry 0.11.92 for native SDK checks ([3c4d0fc](https://github.com/craft-native/craft/commit/3c4d0fc)) _(by Chris Breuer)_
- **android**: preserve native map gestures on controlled region echoes ([5e8a586](https://github.com/craft-native/craft/commit/5e8a586)) _(by Chris Breuer)_
- **android**: preserve Node-compatible map type exports ([a05b5f0](https://github.com/craft-native/craft/commit/a05b5f0)) _(by Chris Breuer)_
- **maps**: keep attribution above floating controls ([c77eac9](https://github.com/craft-native/craft/commit/c77eac9)) _(by Chris Breuer)_
- **android**: align Kotlin with native map SDK metadata ([c264a93](https://github.com/craft-native/craft/commit/c264a93)) _(by Chris Breuer)_
- **ios**: wait for foreground authorization before requesting location ([0a397ef](https://github.com/craft-native/craft/commit/0a397ef)) _(by Chris Breuer)_
- **ios**: preserve automatic aspect ratios when sizing overlays ([f27808d](https://github.com/craft-native/craft/commit/f27808d)) _(by Chris Breuer)_
- **ios**: honor bounds on absolutely positioned native views ([434f1c7](https://github.com/craft-native/craft/commit/434f1c7)) _(by Chris Breuer)_
- **ios**: release keyboard focus when native modals close ([a43d047](https://github.com/craft-native/craft/commit/a43d047)) _(by Chris Breuer)_
- **ios**: preserve compact direction marker colors ([7880430](https://github.com/craft-native/craft/commit/7880430)) _(by Chris Breuer)_

## ♻️ Code Refactoring

- **android**: isolate the native map host template ([dfa6ad3](https://github.com/craft-native/craft/commit/dfa6ad3)) _(by Chris Breuer)_

## 📚 Documentation

- align release guidance with verified publication gates ([6f648b6](https://github.com/craft-native/craft/commit/6f648b6)) _(by Chris Breuer)_
- **maps**: distinguish native hosts from the WebView adapter ([acfc579](https://github.com/craft-native/craft/commit/acfc579)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: await layout in native map fixture ([33ed27c](https://github.com/craft-native/craft/commit/33ed27c)) _(by Chris Breuer)_
- **ios**: cover native map polyline stacking across updates ([587cc81](https://github.com/craft-native/craft/commit/587cc81)) _(by Chris Breuer)_
- **ios**: follow canonical asynchronous layout readiness ([6032432](https://github.com/craft-native/craft/commit/6032432)) _(by Chris Breuer)_
- **ios**: await committed list content before measuring layout ([5d9ed28](https://github.com/craft-native/craft/commit/5d9ed28)) _(by Chris Breuer)_
- **android**: await the actual compositor frame before tapping a mutated pin ([2153c8a](https://github.com/craft-native/craft/commit/2153c8a)) _(by Chris Breuer)_
- **android**: query native test identities through accessibility node metadata ([20a7b14](https://github.com/craft-native/craft/commit/20a7b14)) _(by Chris Breuer)_
- **android**: wait for the real map background transition ([f76bd79](https://github.com/craft-native/craft/commit/f76bd79)) _(by Chris Breuer)_
- **android**: background native maps through the system Home action ([0595589](https://github.com/craft-native/craft/commit/0595589)) _(by Chris Breuer)_
- **android**: await retained map activity resumption ([06d8abe](https://github.com/craft-native/craft/commit/06d8abe)) _(by Chris Breuer)_
- **android**: retain new controlled map camera requests ([060af2e](https://github.com/craft-native/craft/commit/060af2e)) _(by Chris Breuer)_
- **android**: round-trip native map drag regions ([277dd2f](https://github.com/craft-native/craft/commit/277dd2f)) _(by Chris Breuer)_
- **android**: require visible native basemap tiles ([33d5606](https://github.com/craft-native/craft/commit/33d5606)) _(by Chris Breuer)_
- **android**: inspect native permission window through UI automation ([28d4e42](https://github.com/craft-native/craft/commit/28d4e42)) _(by Chris Breuer)_
- **android**: exercise real native map rendering and camera controls ([2fe919e](https://github.com/craft-native/craft/commit/2fe919e)) _(by Chris Breuer)_
- **android**: correct native map fixture package paths ([8a3c5b5](https://github.com/craft-native/craft/commit/8a3c5b5)) _(by Chris Breuer)_
- assemble native map contracts from provider templates ([e2b0d9b](https://github.com/craft-native/craft/commit/e2b0d9b)) _(by Chris Breuer)_
- **android**: compile and verify key-free native map projects ([e690218](https://github.com/craft-native/craft/commit/e690218)) _(by Chris Breuer)_
- **ios**: drive native sliders and verify app handoffs ([3fd7b45](https://github.com/craft-native/craft/commit/3fd7b45)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- preserve the canonical software emulator acceptance budget ([463daf7](https://github.com/craft-native/craft/commit/463daf7)) _(by Chris Breuer)_

## 🧹 Chores

- release v0.0.239 ([0eb9bf5](https://github.com/craft-native/craft/commit/0eb9bf5)) _(by Chris Breuer)_
- merge published Craft SDK baseline ([b36dc78](https://github.com/craft-native/craft/commit/b36dc78)) _(by Chris Breuer)_
- integrate bounded native software provisioning diagnostics ([6b1c1a5](https://github.com/craft-native/craft/commit/6b1c1a5)) _(by Chris Breuer)_
- follow canonical bounded emulator diagnostics ([ded1007](https://github.com/craft-native/craft/commit/ded1007)) _(by Chris Breuer)_
- integrate native event-log and asynchronous UIKit readiness ([2178e46](https://github.com/craft-native/craft/commit/2178e46)) _(by Chris Breuer)_
- integrate deterministic UIKit and retained XCTest evidence ([25703e8](https://github.com/craft-native/craft/commit/25703e8)) _(by Chris Breuer)_
- integrate verified native Android acceptance lifecycle ([8f048f0](https://github.com/craft-native/craft/commit/8f048f0)) _(by Chris Breuer)_
- integrate optional native event forwarding fix ([d76e27c](https://github.com/craft-native/craft/commit/d76e27c)) _(by Chris Breuer)_
- integrate verified Pantry toolchain and account guards ([c022121](https://github.com/craft-native/craft/commit/c022121)) _(by Chris Breuer)_
- integrate guarded recording and UUID SDK fixes ([668adbf](https://github.com/craft-native/craft/commit/668adbf)) _(by Chris Breuer)_
- integrate native recording ownership with trail maps ([0d3e448](https://github.com/craft-native/craft/commit/0d3e448)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge commit '554330dc9376bb4da88908832d549d90f6474426' into codex/wildloop-native-map-providers ([dc4b76b](https://github.com/craft-native/craft/commit/dc4b76b)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.237...v0.0.238)

## 🚀 Features

- serve secure UUIDs through the canonical Zig bridges ([9671ffb](https://github.com/craft-native/craft/commit/9671ffb)) _(by Chris Breuer)_
- expose secure planned recording starts through the SDK ([8ecdd0f](https://github.com/craft-native/craft/commit/8ecdd0f)) _(by Chris Breuer)_
- bind the canonical recorder to persisted intent identities ([fcc9124](https://github.com/craft-native/craft/commit/fcc9124)) _(by Chris Breuer)_
- provide native Android secure UUIDs and recovery checks ([4d33ae1](https://github.com/craft-native/craft/commit/4d33ae1)) _(by Chris Breuer)_
- preserve planned Android recording identities ([39f881e](https://github.com/craft-native/craft/commit/39f881e)) _(by Chris Breuer)_
- start iOS recordings with persisted caller identities ([4145180](https://github.com/craft-native/craft/commit/4145180)) _(by Chris Breuer)_
- expose atomic storage registration in the SDK ([adadbc1](https://github.com/craft-native/craft/commit/adadbc1)) _(by Chris Breuer)_
- atomically register Android storage values ([fd097cc](https://github.com/craft-native/craft/commit/fd097cc)) _(by Chris Breuer)_
- atomically register iOS storage values ([435f064](https://github.com/craft-native/craft/commit/435f064)) _(by Chris Breuer)_
- expose guarded atomic storage checkpoints in the SDK ([ed2b3f5](https://github.com/craft-native/craft/commit/ed2b3f5)) _(by Chris Breuer)_
- share native recording replies without a webview ([18e9934](https://github.com/craft-native/craft/commit/18e9934)) _(by Chris Breuer)_
- expose guarded recording recovery and acknowledgement ([b7e4d1a](https://github.com/craft-native/craft/commit/b7e4d1a)) _(by Chris Breuer)_
- expose selected tab icon configuration and compatibility contract ([9bd4fe3](https://github.com/craft-native/craft/commit/9bd4fe3)) _(by Chris Breuer)_
- style tab icons from native selection on iOS and Android ([a302119](https://github.com/craft-native/craft/commit/a302119)) _(by Chris Breuer)_
- **android**: own disposable emulator sessions for CI ([95b047f](https://github.com/craft-native/craft/commit/95b047f)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- require Android event log readiness before native acceptance ([00da9de](https://github.com/craft-native/craft/commit/00da9de)) _(by Chris Breuer)_
- probe optional iOS event forwarding before Objective-C dispatch ([02933dc](https://github.com/craft-native/craft/commit/02933dc)) _(by Chris Breuer)_
- fence browser credential operations to their captured account ([00c3ab5](https://github.com/craft-native/craft/commit/00c3ab5)) _(by Chris Breuer)_
- link Foundation for shared UUID tests on Darwin ([8a70f06](https://github.com/craft-native/craft/commit/8a70f06)) _(by Chris Breuer)_
- append the UUID binding without moving existing JNI entries ([17b8dc7](https://github.com/craft-native/craft/commit/17b8dc7)) _(by Chris Breuer)_
- import the canonical JNI runtime for platform UUIDs ([a17fe8d](https://github.com/craft-native/craft/commit/a17fe8d)) _(by Chris Breuer)_
- bind Android UUID calls through the verified JNI route ([12c1590](https://github.com/craft-native/craft/commit/12c1590)) _(by Chris Breuer)_
- retain legacy recording start arguments and isolated fixture state ([8c59830](https://github.com/craft-native/craft/commit/8c59830)) _(by Chris Breuer)_
- serialize browser storage within its captured account ([e0e17a2](https://github.com/craft-native/craft/commit/e0e17a2)) _(by Chris Breuer)_
- preserve typed JNI recording errors ([89572d2](https://github.com/craft-native/craft/commit/89572d2)) _(by Chris Breuer)_
- construct storage fixture identifiers from the UUID property ([9ed8fd9](https://github.com/craft-native/craft/commit/9ed8fd9)) _(by Chris Breuer)_
- advertise atomic checkpoint support alongside base storage capabilities ([1857b31](https://github.com/craft-native/craft/commit/1857b31)) _(by Chris Breuer)_
- keep recorder event forwarding independent of screen lifetime ([b711a1b](https://github.com/craft-native/craft/commit/b711a1b)) _(by Chris Breuer)_
- verify the direct recording JNI route without loosening conformance ([91343ff](https://github.com/craft-native/craft/commit/91343ff)) _(by Chris Breuer)_
- forward shared recorder events to page and native screens ([562792a](https://github.com/craft-native/craft/commit/562792a)) _(by Chris Breuer)_
- compare Android checkpoints inside the durable storage lock ([67d7cdf](https://github.com/craft-native/craft/commit/67d7cdf)) _(by Chris Breuer)_
- make iOS checkpoints atomic and preserve deleted drafts ([f188584](https://github.com/craft-native/craft/commit/f188584)) _(by Chris Breuer)_
- serialize checkpoint preload with durable storage writes ([a3ac048](https://github.com/craft-native/craft/commit/a3ac048)) _(by Chris Breuer)_
- preserve legacy checkpoints when migration cannot write ([2e1bda9](https://github.com/craft-native/craft/commit/2e1bda9)) _(by Chris Breuer)_
- roll back failed Android account checkpoints ([e675de5](https://github.com/craft-native/craft/commit/e675de5)) _(by Chris Breuer)_
- import the Android recording capability runtime ([7bd6285](https://github.com/craft-native/craft/commit/7bd6285)) _(by Chris Breuer)_
- validate recorder metadata without losing recovery state ([1d49ee4](https://github.com/craft-native/craft/commit/1d49ee4)) _(by Chris Breuer)_
- align recorder protocol declarations and generation checks ([ec1a4c5](https://github.com/craft-native/craft/commit/ec1a4c5)) _(by Chris Breuer)_
- fence late Android recorder listener attachment ([77bf1d5](https://github.com/craft-native/craft/commit/77bf1d5)) _(by Chris Breuer)_
- serialize Android recorder ownership and service recovery ([a663d17](https://github.com/craft-native/craft/commit/a663d17)) _(by Chris Breuer)_
- fence and archive the canonical iOS location recorder ([f4a78a1](https://github.com/craft-native/craft/commit/f4a78a1)) _(by Chris Breuer)_
- route iOS recording recovery through its native owner ([ccab6d5](https://github.com/craft-native/craft/commit/ccab6d5)) _(by Chris Breuer)_
- preserve completed recordings and durable account checkpoints ([2da7adb](https://github.com/craft-native/craft/commit/2da7adb)) _(by Chris Breuer)_
- resolve native test tabs by stable identifiers ([6fff79a](https://github.com/craft-native/craft/commit/6fff79a)) _(by Chris Breuer)_
- preserve recording ownership through the mobile SDK bridge ([cb067d4](https://github.com/craft-native/craft/commit/cb067d4)) _(by Chris Breuer)_
- **ios**: fence heart-rate recording reads and mutations by owner ([d73ddd5](https://github.com/craft-native/craft/commit/d73ddd5)) _(by Chris Breuer)_
- **ios**: retain input alignment without explicit line height ([883dfea](https://github.com/craft-native/craft/commit/883dfea)) _(by Chris Breuer)_
- use the upstream Zig iOS descriptor fix ([3ae105c](https://github.com/craft-native/craft/commit/3ae105c)) _(by Chris Breuer)_
- verify the emulator root identity after adbd restarts ([3fe8c5f](https://github.com/craft-native/craft/commit/3fe8c5f)) _(by Chris Breuer)_
- apply sandboxed Apple process policy to threaded I/O ([38e3f8f](https://github.com/craft-native/craft/commit/38e3f8f)) _(by Chris Breuer)_
- emit the complete Zig 0.17 Android libc configuration ([5fd67ed](https://github.com/craft-native/craft/commit/5fd67ed)) _(by Chris Breuer)_
- validate selected tab configuration in the native Zig host ([3fb2c5d](https://github.com/craft-native/craft/commit/3fb2c5d)) _(by Chris Breuer)_
- **ci**: require verified public Pantry 0.11.92 for native SDK checks ([88744fb](https://github.com/craft-native/craft/commit/88744fb)) _(by Chris Breuer)_
- retain native Android toolbar views during live tab updates ([ab094bd](https://github.com/craft-native/craft/commit/ab094bd)) _(by Chris Breuer)_
- normalize selected tab icon names consistently ([3d014b2](https://github.com/craft-native/craft/commit/3d014b2)) _(by Chris Breuer)_
- isolate tab swipe indicator rendering from native chrome ([d8a93a8](https://github.com/craft-native/craft/commit/d8a93a8)) _(by Chris Breuer)_
- publish live tab updates once per changed reading ([a67bdc2](https://github.com/craft-native/craft/commit/a67bdc2)) _(by Chris Breuer)_
- **ci**: use the repaired Pantry runtime on every platform ([0b574bc](https://github.com/craft-native/craft/commit/0b574bc)) _(by Chris Breuer)_
- **maps**: consume published source exports without a dependency patch ([5fbce54](https://github.com/craft-native/craft/commit/5fbce54)) _(by Chris Breuer)_
- **ci**: use the permanent Zig 0.17 toolchain on every platform ([9fe6b53](https://github.com/craft-native/craft/commit/9fe6b53)) _(by Chris Breuer)_
- **ios**: validate shortcut configuration consistently in Zig ([b4fbb2c](https://github.com/craft-native/craft/commit/b4fbb2c)) _(by Chris Breuer)_
- **android**: use the supported emulator software renderer ([ab6b18a](https://github.com/craft-native/craft/commit/ab6b18a)) _(by Chris Breuer)_
- retain emulator diagnostics in a single command trace ([e2ab9a2](https://github.com/craft-native/craft/commit/e2ab9a2)) _(by Chris Breuer)_

## ♻️ Code Refactoring

- share secure platform UUID primitives ([760a8cb](https://github.com/craft-native/craft/commit/760a8cb)) _(by Chris Breuer)_

## 📚 Documentation

- replace obsolete quick start with current build and renderer guidance ([dfa014a](https://github.com/craft-native/craft/commit/dfa014a)) _(by Chris Breuer)_
- distinguish native STX rendering from mobile web hosts ([fe96922](https://github.com/craft-native/craft/commit/fe96922)) _(by Chris Breuer)_
- describe atomic account checkpoints before native acknowledgement ([5f4458a](https://github.com/craft-native/craft/commit/5f4458a)) _(by Chris Breuer)_

## 💅 Styles

- normalize recorder source formatting ([271e139](https://github.com/craft-native/craft/commit/271e139)) _(by Chris Breuer)_
- format completed recording ownership checks ([281c179](https://github.com/craft-native/craft/commit/281c179)) _(by Chris Breuer)_

## 🧪 Tests

- keep hardware provisioning capped at ten minutes ([d78fe10](https://github.com/craft-native/craft/commit/d78fe10)) _(by Chris Breuer)_
- isolate bounded software cold provisioning diagnostics ([40b916a](https://github.com/craft-native/craft/commit/40b916a)) _(by Chris Breuer)_
- await actual UIKit layout completion on the main actor ([31ad585](https://github.com/craft-native/craft/commit/31ad585)) _(by Chris Breuer)_
- reject emulator handoff before event logging is ready ([a0a468c](https://github.com/craft-native/craft/commit/a0a468c)) _(by Chris Breuer)_
- retain Android failure state before emulator disposal ([8738c3b](https://github.com/craft-native/craft/commit/8738c3b)) _(by Chris Breuer)_
- settle native layout through synchronous UIKit passes ([1e93e84](https://github.com/craft-native/craft/commit/1e93e84)) _(by Chris Breuer)_
- preserve and verify hybrid XCTest acceptance evidence ([6d2861a](https://github.com/craft-native/craft/commit/6d2861a)) _(by Chris Breuer)_
- reject stale browser credentials across account changes ([21ec3d8](https://github.com/craft-native/craft/commit/21ec3d8)) _(by Chris Breuer)_
- require a nonempty passing timed-input XCTest result ([b7c45bf](https://github.com/craft-native/craft/commit/b7c45bf)) _(by Chris Breuer)_
- retain native template XCTest failure evidence ([f6398af](https://github.com/craft-native/craft/commit/f6398af)) _(by Chris Breuer)_
- require native UUID responses in both mobile runtime suites ([051a8f1](https://github.com/craft-native/craft/commit/051a8f1)) _(by Chris Breuer)_
- verify the selected native heart animation remains continuous ([ae53bd6](https://github.com/craft-native/craft/commit/ae53bd6)) _(by Chris Breuer)_
- recover planned recordings after lost native responses ([1ec8fbd](https://github.com/craft-native/craft/commit/1ec8fbd)) _(by Chris Breuer)_
- verify checkpoint preload uses the shared commit boundary ([2985c95](https://github.com/craft-native/craft/commit/2985c95)) _(by Chris Breuer)_
- exercise native recording handoff and archive failures ([739fa2c](https://github.com/craft-native/craft/commit/739fa2c)) _(by Chris Breuer)_
- reproduce dropped recording ownership guards in the SDK ([048e06c](https://github.com/craft-native/craft/commit/048e06c)) _(by Chris Breuer)_
- **ios**: preserve input alignment through controlled updates ([a55b37b](https://github.com/craft-native/craft/commit/a55b37b)) _(by Chris Breuer)_
- reproduce native heart-rate recording ownership races ([bfc5944](https://github.com/craft-native/craft/commit/bfc5944)) _(by Chris Breuer)_
- preserve hex color strings in the Swift tab fixture ([4fff2b2](https://github.com/craft-native/craft/commit/4fff2b2)) _(by Chris Breuer)_
- **ci**: require the published Pantry 0.11.91 cohort ([65bbab1](https://github.com/craft-native/craft/commit/65bbab1)) _(by Chris Breuer)_
- verify managed stock Android software emulation in CI ([ebf9894](https://github.com/craft-native/craft/commit/ebf9894)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- use measured stock Play software cold provisioning profile ([554330d](https://github.com/craft-native/craft/commit/554330d)) _(by Chris Breuer)_
- provision native Android acceptance through the Craft emulator lifecycle ([83d9552](https://github.com/craft-native/craft/commit/83d9552)) _(by Chris Breuer)_
- align benchmark and size jobs with published Pantry source ([21ba63f](https://github.com/craft-native/craft/commit/21ba63f)) _(by Chris Breuer)_
- consume the verified Pantry 0.11.93 native toolchain ([8e7f5f8](https://github.com/craft-native/craft/commit/8e7f5f8)) _(by Chris Breuer)_
- require consistent published Pantry toolchains ([fb9e322](https://github.com/craft-native/craft/commit/fb9e322)) _(by Chris Breuer)_
- pin published Pantry 0.11.88 in release workflows ([86a6d3d](https://github.com/craft-native/craft/commit/86a6d3d)) _(by Chris Breuer)_

## 🧹 Chores

- integrate published native SDK validation ([775ef66](https://github.com/craft-native/craft/commit/775ef66)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/linux-device-runner ([595f8ae](https://github.com/craft-native/craft/commit/595f8ae)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.236...v0.0.237)

## 🚀 Features

- **ios**: generate native app shortcuts from typed configuration ([2cc98a2](https://github.com/craft-native/craft/commit/2cc98a2)) _(by Chris Breuer)_
- **native**: add topographic map exploration and trip reminder permissions ([8ac3107](https://github.com/craft-native/craft/commit/8ac3107)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: exercise generated native app shortcuts ([272924c](https://github.com/craft-native/craft/commit/272924c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.235...v0.0.236)

## 🚀 Features

- add finite native card celebrations ([5374fb0](https://github.com/craft-native/craft/commit/5374fb0)) _(by Chris Breuer)_

## 🧪 Tests

- exercise native celebration props through mutations ([fad16c7](https://github.com/craft-native/craft/commit/fad16c7)) _(by Chris Breuer)_
- verify celebrations with system animations disabled ([fd8f4af](https://github.com/craft-native/craft/commit/fd8f4af)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- validate required mobile legs for every scope ([4a45317](https://github.com/craft-native/craft/commit/4a45317)) _(by Chris Breuer)_
- isolate Android motion acceptance from iOS runs ([5017329](https://github.com/craft-native/craft/commit/5017329)) _(by Chris Breuer)_

## 🧹 Chores

- merge accepted native contrast release ([bf325c6](https://github.com/craft-native/craft/commit/bf325c6)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.234...v0.0.235)

## 🐛 Bug Fixes

- **android**: protect native navigation buttons with the device palette ([79c0f39](https://github.com/craft-native/craft/commit/79c0f39)) _(by Chris Breuer)_

## 📚 Documentation

- **android**: explain protected native navigation surfaces ([f740469](https://github.com/craft-native/craft/commit/f740469)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: require readable native navigation in both system themes ([f536c35](https://github.com/craft-native/craft/commit/f536c35)) _(by Chris Breuer)_
- **android**: wait for reference window teardown to restore focus ([d4d4b49](https://github.com/craft-native/craft/commit/d4d4b49)) _(by Chris Breuer)_
- **ios**: compare slider tolerance in whole native steps ([ea31a3b](https://github.com/craft-native/craft/commit/ea31a3b)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- **ios**: run native fixture suites within separate bounded jobs ([b71d2e8](https://github.com/craft-native/craft/commit/b71d2e8)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.233...v0.0.234)

## 🐛 Bug Fixes

- **ios**: align restored runtime identity with Xcode Cloud build ([b67061f](https://github.com/craft-native/craft/commit/b67061f)) _(by Chris Breuer)_
- **android**: let native screen backgrounds paint button navigation ([61e323f](https://github.com/craft-native/craft/commit/61e323f)) _(by Chris Breuer)_
- **ios**: preserve native switch accessibility identity ([0f17fd1](https://github.com/craft-native/craft/commit/0f17fd1)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: require focused native windows for pixel acceptance ([194c1ca](https://github.com/craft-native/craft/commit/194c1ca)) _(by Chris Breuer)_
- **android**: compare low contrast system glyphs with stock native windows ([0a01b5f](https://github.com/craft-native/craft/commit/0a01b5f)) _(by Chris Breuer)_
- **android**: compare opaque and transparent native navigation ([330b86b](https://github.com/craft-native/craft/commit/330b86b)) _(by Chris Breuer)_
- **android**: match brightness in native bar comparisons ([dc39230](https://github.com/craft-native/craft/commit/dc39230)) _(by Chris Breuer)_
- **android**: preserve diagnostics through Gradle test cleanup ([262db95](https://github.com/craft-native/craft/commit/262db95)) _(by Chris Breuer)_
- **android**: compare failing bars with stock native windows ([97b5233](https://github.com/craft-native/craft/commit/97b5233)) _(by Chris Breuer)_
- **android**: record failing system bar pixel provenance ([9a75be9](https://github.com/craft-native/craft/commit/9a75be9)) _(by Chris Breuer)_
- **android**: retain composed system bar failure evidence ([bc8bd55](https://github.com/craft-native/craft/commit/bc8bd55)) _(by Chris Breuer)_
- **ios**: enforce the native switch accessibility baseline ([091f2a9](https://github.com/craft-native/craft/commit/091f2a9)) _(by Chris Breuer)_
- **android**: inspect native navigation glyph contrast ([b4e7291](https://github.com/craft-native/craft/commit/b4e7291)) _(by Chris Breuer)_
- **android**: verify composed system navigation backgrounds ([69d0a8e](https://github.com/craft-native/craft/commit/69d0a8e)) _(by Chris Breuer)_
- **ios**: compare switch accessibility with native UIKit ([6a0b380](https://github.com/craft-native/craft/commit/6a0b380)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- **android**: require full native navigation on modern and legacy APIs ([e6007a7](https://github.com/craft-native/craft/commit/e6007a7)) _(by Chris Breuer)_
- **android**: require fresh launcher readiness with portable checks ([c69580d](https://github.com/craft-native/craft/commit/c69580d)) _(by Chris Breuer)_
- **android**: compile before boot and reject unhealthy launchers ([06ac528](https://github.com/craft-native/craft/commit/06ac528)) _(by Chris Breuer)_
- **android**: isolate native system bar pixel diagnostics ([1cd6ee9](https://github.com/craft-native/craft/commit/1cd6ee9)) _(by Chris Breuer)_
- **android**: retain results for each navigation API level ([f79dad9](https://github.com/craft-native/craft/commit/f79dad9)) _(by Chris Breuer)_
- **android**: cover modern and legacy native system bars ([88e068e](https://github.com/craft-native/craft/commit/88e068e)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.232...v0.0.233)

## 🐛 Bug Fixes

- **android**: preserve navigation glyph contrast on dark screens ([6adf378](https://github.com/craft-native/craft/commit/6adf378)) _(by Chris Breuer)_
- **android**: synchronize legacy status bar backgrounds ([d2f181d](https://github.com/craft-native/craft/commit/d2f181d)) _(by Chris Breuer)_
- **android**: match system insets to the visible screen background ([1bf31e6](https://github.com/craft-native/craft/commit/1bf31e6)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: wait for appearance changes independently of app color ([e0fd69f](https://github.com/craft-native/craft/commit/e0fd69f)) _(by Chris Breuer)_
- **android**: cover screen backgrounds beneath system insets ([041f936](https://github.com/craft-native/craft/commit/041f936)) _(by Chris Breuer)_

## 🧹 Chores

- integrate current native input fixes ([b55533b](https://github.com/craft-native/craft/commit/b55533b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.231...v0.0.232)

## 🐛 Bug Fixes

- **ios**: preserve active multiline text composition ([619e432](https://github.com/craft-native/craft/commit/619e432)) _(by Chris Breuer)_
- **ios**: omit absent native font resources ([e775959](https://github.com/craft-native/craft/commit/e775959)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: preserve multiline composition across reactive renders ([b24af17](https://github.com/craft-native/craft/commit/b24af17)) _(by Chris Breuer)_

## 🧹 Chores

- integrate native SDK 231 ([47a2ee9](https://github.com/craft-native/craft/commit/47a2ee9)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/ios-multiline-composition ([b44cfd4](https://github.com/craft-native/craft/commit/b44cfd4)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.230...v0.0.231)

## 🚀 Features

- **ios**: support timed native input in installed-app tests ([52a16ed](https://github.com/craft-native/craft/commit/52a16ed)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: omit absent native font resources ([b909936](https://github.com/craft-native/craft/commit/b909936)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: verify timed touch delivery on the simulator ([8eb6548](https://github.com/craft-native/craft/commit/8eb6548)) _(by Chris Breuer)_
- **ios**: compile and validate the timed input driver ([fa42e87](https://github.com/craft-native/craft/commit/fa42e87)) _(by Chris Breuer)_

## 🧹 Chores

- integrate current native SDK sources ([626c814](https://github.com/craft-native/craft/commit/626c814)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.229...v0.0.230)

## 🐛 Bug Fixes

- **release**: reject incomplete sparse checkouts before bumping ([4ad038e](https://github.com/craft-native/craft/commit/4ad038e)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.228...v0.0.229)

## 🚀 Features

- **android**: render native text with bundled custom fonts ([8e282a1](https://github.com/craft-native/craft/commit/8e282a1)) _(by Chris Breuer)_
- **ios**: bundle custom native text fonts and licenses ([2406e70](https://github.com/craft-native/craft/commit/2406e70)) _(by Chris Breuer)_

## 📚 Documentation

- describe portable native font configuration ([89b471c](https://github.com/craft-native/craft/commit/89b471c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.227...v0.0.228)

## ⚡ Performance Improvements

- **ios**: track tab swipes continuously and prepare adjacent screens ([780543a](https://github.com/craft-native/craft/commit/780543a)) _(by Chris Breuer)_
- **ios**: retain snapshot and layout caches across tab visits ([2b3f53d](https://github.com/craft-native/craft/commit/2b3f53d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.226...v0.0.227)

## 🚀 Features

- **navigation**: support live tab captions and accessible icon pulses ([f05d680](https://github.com/craft-native/craft/commit/f05d680)) _(by Chris Breuer)_

## 🧪 Tests

- **navigation**: keep stable identifiers on tabs with live captions ([5af9ea8](https://github.com/craft-native/craft/commit/5af9ea8)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.225...v0.0.226)

## 🐛 Bug Fixes

- **browser**: invalidate pending cached video playback on clear ([6759dc4](https://github.com/craft-native/craft/commit/6759dc4)) _(by Chris Breuer)_
- **browser**: clear video downloads safely across account changes ([c62a8b2](https://github.com/craft-native/craft/commit/c62a8b2)) _(by Chris Breuer)_
- **ci**: derive Android acceptance counts from the selected tests ([0b51ebc](https://github.com/craft-native/craft/commit/0b51ebc)) _(by Chris Breuer)_
- **android**: isolate video transfers across cache clears ([8d4912d](https://github.com/craft-native/craft/commit/8d4912d)) _(by Chris Breuer)_
- **ios**: invalidate video downloads when clearing the cache ([bda169a](https://github.com/craft-native/craft/commit/bda169a)) _(by Chris Breuer)_
- **android**: normalize retained tab frames when displaying screens ([d751a98](https://github.com/craft-native/craft/commit/d751a98)) _(by Chris Breuer)_
- **ios**: preserve image corner clipping across resize modes ([98d8d14](https://github.com/craft-native/craft/commit/98d8d14)) _(by Chris Breuer)_
- **android**: preserve images when optional cache encoding exhausts memory ([2c2f856](https://github.com/craft-native/craft/commit/2c2f856)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: await bound native text before asserting routes ([d43bf56](https://github.com/craft-native/craft/commit/d43bf56)) _(by Chris Breuer)_
- **android**: verify image tint transitions in fixture order ([0ebdb18](https://github.com/craft-native/craft/commit/0ebdb18)) _(by Chris Breuer)_
- **ios**: track media transfer identities in builder contracts ([476e856](https://github.com/craft-native/craft/commit/476e856)) _(by Chris Breuer)_
- **android**: read transformed layout report labels ([bf92bd9](https://github.com/craft-native/craft/commit/bf92bd9)) _(by Chris)_
- **android**: assert native numeric picker serialization ([209251e](https://github.com/craft-native/craft/commit/209251e)) _(by Chris)_
- **native**: bind picker fixture items through stx ([fc0a387](https://github.com/craft-native/craft/commit/fc0a387)) _(by Chris)_
- **android**: await picker initialization before native selection ([c264b47](https://github.com/craft-native/craft/commit/c264b47)) _(by Chris)_
- **android**: cover retained tab visibility after swipe cleanup ([52e2905](https://github.com/craft-native/craft/commit/52e2905)) _(by Chris)_
- **android**: preserve the current status before picker changes ([b998637](https://github.com/craft-native/craft/commit/b998637)) _(by Chris)_
- **android**: preserve the current control status before picker checks ([990d54f](https://github.com/craft-native/craft/commit/990d54f)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.224...v0.0.225)

## 🚀 Features

- **android**: add bounded public image cache storage ([835bcdd](https://github.com/craft-native/craft/commit/835bcdd)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **navigation**: replace canonical paths atomically ([13f1cb4](https://github.com/craft-native/craft/commit/13f1cb4)) _(by Chris Breuer)_
- **native**: restore cached images and clip rounded avatars ([03c67d5](https://github.com/craft-native/craft/commit/03c67d5)) _(by Chris Breuer)_
- **ci**: select Android acceptance tests through the job environment ([78a07a9](https://github.com/craft-native/craft/commit/78a07a9)) _(by Chris Breuer)_

## 🧪 Tests

- **native**: cover rounded image rendering in shared fixtures ([5e73086](https://github.com/craft-native/craft/commit/5e73086)) _(by Chris Breuer)_
- **android**: pass the input assertion message in JUnit order ([6ffa78c](https://github.com/craft-native/craft/commit/6ffa78c)) _(by Chris Breuer)_
- **android**: compare safe-area restoration with the native window ([62b0e54](https://github.com/craft-native/craft/commit/62b0e54)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- **android**: run complete native acceptance independently ([f077707](https://github.com/craft-native/craft/commit/f077707)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.223...v0.0.224)

## 🐛 Bug Fixes

- **android**: route system Back through the native navigation stack ([e5163df](https://github.com/craft-native/craft/commit/e5163df)) _(by Chris Breuer)_

## 🧪 Tests

- **mobile**: keep native picker siblings in the compiled fixture ([da3164c](https://github.com/craft-native/craft/commit/da3164c)) _(by Chris Breuer)_
- **android**: check retained accessory visibility across navigation ([94db7be](https://github.com/craft-native/craft/commit/94db7be)) _(by Chris Breuer)_
- **android**: align native navigation and refresh checks with current fixtures ([0de06fa](https://github.com/craft-native/craft/commit/0de06fa)) _(by Chris Breuer)_
- **ios**: route focused renderer checks to their own harness ([967f7ba](https://github.com/craft-native/craft/commit/967f7ba)) _(by Chris)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.222...v0.0.223)

## 🐛 Bug Fixes

- **ci**: preserve native probe failures under the emulator shell ([4a4cf89](https://github.com/craft-native/craft/commit/4a4cf89)) _(by Chris Breuer)_
- **types**: retain resolvable testing helper declarations ([e68c85f](https://github.com/craft-native/craft/commit/e68c85f)) _(by Chris Breuer)_
- **media**: identify disk-full video download failures ([d31d0e3](https://github.com/craft-native/craft/commit/d31d0e3)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: confine storage pressure to a private cache filesystem ([88a96df](https://github.com/craft-native/craft/commit/88a96df)) _(by Chris Breuer)_
- **media**: diagnose the emulator storage fault precisely ([7e51907](https://github.com/craft-native/craft/commit/7e51907)) _(by Chris Breuer)_
- **ci**: dispatch packaged native media acceptance on this branch ([c6be576](https://github.com/craft-native/craft/commit/c6be576)) _(by Chris Breuer)_
- **media**: exercise packaged cache recovery on both platforms ([1eb00a4](https://github.com/craft-native/craft/commit/1eb00a4)) _(by Chris Breuer)_
- **mobile**: share native media cache fault verification ([980aba3](https://github.com/craft-native/craft/commit/980aba3)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- check final SDK packaging independently of device runs ([6530486](https://github.com/craft-native/craft/commit/6530486)) _(by Chris Breuer)_
- verify simulator testing helpers on the macOS runner ([c552ef3](https://github.com/craft-native/craft/commit/c552ef3)) _(by Chris Breuer)_
- enforce native media storage recovery coverage ([4a3495b](https://github.com/craft-native/craft/commit/4a3495b)) _(by Chris Breuer)_

## 🧹 Chores

- **ci**: restore standard Core checks after native acceptance ([249d029](https://github.com/craft-native/craft/commit/249d029)) _(by Chris Breuer)_
- preserve published heart-rate recovery and release 222 ([7ed7260](https://github.com/craft-native/craft/commit/7ed7260)) _(by Chris Breuer)_
- preserve verified Android navigation recovery ([7d7f1d6](https://github.com/craft-native/craft/commit/7d7f1d6)) _(by Chris Breuer)_
- **ci**: restore standard Core validation entrypoint ([abf2973](https://github.com/craft-native/craft/commit/abf2973)) _(by Chris Breuer)_
- preserve current native bridge contract checks ([a367d30](https://github.com/craft-native/craft/commit/a367d30)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.221...v0.0.222)

## 🐛 Bug Fixes

- **ios**: recover silent heart-rate broadcast subscriptions ([3e91f52](https://github.com/craft-native/craft/commit/3e91f52)) _(by Chris Breuer)_
- **android**: let newer native navigation interrupt tab swipe settling ([c040012](https://github.com/craft-native/craft/commit/c040012)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: repair stale fixture locals before navigation assertions ([c41c00f](https://github.com/craft-native/craft/commit/c41c00f)) _(by Chris Breuer)_
- **android**: run focused navigation with animations enabled ([0cfa0c0](https://github.com/craft-native/craft/commit/0cfa0c0)) _(by Chris Breuer)_
- **android**: reproduce tab taps interrupting native swipe completion ([fc5bae2](https://github.com/craft-native/craft/commit/fc5bae2)) _(by Chris Breuer)_
- **android**: verify every Kotlin JNI registration without stale counts ([1057417](https://github.com/craft-native/craft/commit/1057417)) _(by Chris Breuer)_
- **ios**: align navigation contract checks with native ownership ([fda4c58](https://github.com/craft-native/craft/commit/fda4c58)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.220...v0.0.221)

## 🐛 Bug Fixes

- **ios**: resolve cold launch links before returning initial intent ([6e35adc](https://github.com/craft-native/craft/commit/6e35adc)) _(by Chris Breuer)_
- **test**: validate native renderer arguments before device access ([497e177](https://github.com/craft-native/craft/commit/497e177)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.219...v0.0.220)

## 🐛 Bug Fixes

- **ios**: restore visible tab chrome after interrupted swipes ([63f69d7](https://github.com/craft-native/craft/commit/63f69d7)) _(by Chris Breuer)_
- **ios**: make the native tab accessory surface tappable ([e59d58e](https://github.com/craft-native/craft/commit/e59d58e)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: support controlled drags in installed-app journeys ([a38a44a](https://github.com/craft-native/craft/commit/a38a44a)) _(by Chris Breuer)_
- **ios**: keep component assertions scoped to their native controls ([f1d2f31](https://github.com/craft-native/craft/commit/f1d2f31)) _(by Chris Breuer)_
- **ios**: verify accessory ownership after cancelled transitions ([678f8eb](https://github.com/craft-native/craft/commit/678f8eb)) _(by Chris Breuer)_
- **ios**: use current native navigation controls in UI journeys ([f192088](https://github.com/craft-native/craft/commit/f192088)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.218...v0.0.219)

## 🐛 Bug Fixes

- **ios**: preserve newer input focus across delayed updates ([2bcd705](https://github.com/craft-native/craft/commit/2bcd705)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.217...v0.0.218)

## 🐛 Bug Fixes

- **test**: reject empty native renderer selections ([70a7a83](https://github.com/craft-native/craft/commit/70a7a83)) _(by Chris Breuer)_

## 🧪 Tests

- **mobile**: retain and finalize iOS simulator frame recordings ([a3d1609](https://github.com/craft-native/craft/commit/a3d1609)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.216...v0.0.217)

## 🐛 Bug Fixes

- **ios**: keep outgoing page reports from clearing swipe previews ([7236139](https://github.com/craft-native/craft/commit/7236139)) _(by Chris Breuer)_
- **ios**: preserve newer tab input across deferred page reports ([203c4cf](https://github.com/craft-native/craft/commit/203c4cf)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: preserve active swipe selection over page reports ([1b08944](https://github.com/craft-native/craft/commit/1b08944)) _(by Chris Breuer)_
- **ios**: cover stale incoming selection on swipe cancellation ([5dc2e85](https://github.com/craft-native/craft/commit/5dc2e85)) _(by Chris Breuer)_
- **ios**: reproduce stale tab selection after newer input ([a22d5cc](https://github.com/craft-native/craft/commit/a22d5cc)) _(by Chris Breuer)_
- **ios**: exercise accent badges and inherited tint reliably ([41a252b](https://github.com/craft-native/craft/commit/41a252b)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- retain navigation evidence when UIKit reconciliation fails ([8e03128](https://github.com/craft-native/craft/commit/8e03128)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.215...v0.0.216)

## 🐛 Bug Fixes

- **ios**: preserve numeric zero and one across the JSON bridge ([e7d4d0c](https://github.com/craft-native/craft/commit/e7d4d0c)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.214...v0.0.215)

## 🐛 Bug Fixes

- **ios**: wait for verified Universal Links in device journeys ([6c776b6](https://github.com/craft-native/craft/commit/6c776b6)) _(by Chris Breuer)_
- **test**: use typed view lookup in native SVG fixture ([e40bc05](https://github.com/craft-native/craft/commit/e40bc05)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.213...v0.0.214)

## 🚀 Features

- **ios**: route auto rows through shared layout ([55c503a](https://github.com/craft-native/craft/commit/55c503a)) _(by glennmichael123)_
- **android**: route auto rows through shared layout ([cac4e0b](https://github.com/craft-native/craft/commit/cac4e0b)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: preserve native switch animations after value changes ([f54a075](https://github.com/craft-native/craft/commit/f54a075)) _(by Chris Breuer)_
- **native**: reject boolean navigation badges ([d130dae](https://github.com/craft-native/craft/commit/d130dae)) _(by glennmichael123)_
- **native**: reject boolean picker values ([39c6e99](https://github.com/craft-native/craft/commit/39c6e99)) _(by glennmichael123)_
- **native**: reject boolean screen numbers ([0bc1912](https://github.com/craft-native/craft/commit/0bc1912)) _(by glennmichael123)_
- **native**: reject boolean FlatList insets ([9cfb7b4](https://github.com/craft-native/craft/commit/9cfb7b4)) _(by glennmichael123)_
- **native**: keep iOS integer props strict ([abdc4f6](https://github.com/craft-native/craft/commit/abdc4f6)) _(by glennmichael123)_
- **native**: route legacy dialogs through capability bridge ([7ccfacd](https://github.com/craft-native/craft/commit/7ccfacd)) _(by glennmichael123)_
- **native**: reject boolean svg numerics ([9369039](https://github.com/craft-native/craft/commit/9369039)) _(by glennmichael123)_
- **native**: reject boolean map numerics ([07f7f6e](https://github.com/craft-native/craft/commit/07f7f6e)) _(by glennmichael123)_
- **native**: keep multiline input limits strict ([fef7439](https://github.com/craft-native/craft/commit/fef7439)) _(by glennmichael123)_
- **native**: keep indicator sizes strict ([c58bf6b](https://github.com/craft-native/craft/commit/c58bf6b)) _(by glennmichael123)_
- **native**: keep input limits strict ([9d32545](https://github.com/craft-native/craft/commit/9d32545)) _(by glennmichael123)_
- **native**: keep text line limits strict ([7bb7d0b](https://github.com/craft-native/craft/commit/7bb7d0b)) _(by glennmichael123)_
- **native**: keep slider numerics strict ([5ccb361](https://github.com/craft-native/craft/commit/5ccb361)) _(by glennmichael123)_
- **native**: reject boolean style numerics ([427aec7](https://github.com/craft-native/craft/commit/427aec7)) _(by glennmichael123)_
- **native**: reject boolean layout lengths ([29d1e1c](https://github.com/craft-native/craft/commit/29d1e1c)) _(by glennmichael123)_
- **native**: align nested flex shrink defaults ([5538a1e](https://github.com/craft-native/craft/commit/5538a1e)) _(by glennmichael123)_

## 🧪 Tests

- **native**: cover nested shrink axes ([d2d39a2](https://github.com/craft-native/craft/commit/d2d39a2)) _(by glennmichael123)_
- **native**: cover nested grid auto rows ([253ed66](https://github.com/craft-native/craft/commit/253ed66)) _(by glennmichael123)_
- **native**: cover shared auto-row ABI ([9016faa](https://github.com/craft-native/craft/commit/9016faa)) _(by glennmichael123)_

## 🧹 Chores

- integrate current native layout changes ([ca93406](https://github.com/craft-native/craft/commit/ca93406)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.212...v0.0.213)

## 🚀 Features

- **native**: add shared grid auto-row tree ABI ([d7e295a](https://github.com/craft-native/craft/commit/d7e295a)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: stop simulator test ID queries at the first exact match ([06f58de](https://github.com/craft-native/craft/commit/06f58de)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.211...v0.0.212)

## 🧪 Tests

- **mobile**: add shared restart and in-place update controls ([91b128e](https://github.com/craft-native/craft/commit/91b128e)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.210...v0.0.211)

## 🐛 Bug Fixes

- **ios**: align timers and wrap long Live Activity titles ([6d20fa9](https://github.com/craft-native/craft/commit/6d20fa9)) _(by Chris Breuer)_
- **ios**: make physical Live Activity journeys fail safely ([ae6fdd1](https://github.com/craft-native/craft/commit/ae6fdd1)) _(by Chris Breuer)_
- **android**: restore generated native template compilation ([c60175f](https://github.com/craft-native/craft/commit/c60175f)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.209...v0.0.210)

## 🐛 Bug Fixes

- **ios**: preserve container fills and match tab accessory glass ([6995268](https://github.com/craft-native/craft/commit/6995268)) _(by glennmichael123)_
- **native**: expose window alias in host runtimes ([a0ae835](https://github.com/craft-native/craft/commit/a0ae835)) _(by glennmichael123)_
- **types**: type recursive native styles ([9274998](https://github.com/craft-native/craft/commit/9274998)) _(by glennmichael123)_
- **types**: allow native image source strings ([cc7a491](https://github.com/craft-native/craft/commit/cc7a491)) _(by glennmichael123)_
- **types**: align native image errors ([6f680f7](https://github.com/craft-native/craft/commit/6f680f7)) _(by glennmichael123)_
- **styles**: type recursive native style values ([4d23071](https://github.com/craft-native/craft/commit/4d23071)) _(by glennmichael123)_
- **types**: expose local date-time picker mode ([9906dff](https://github.com/craft-native/craft/commit/9906dff)) _(by glennmichael123)_
- **types**: expose text click alias ([a4a4f21](https://github.com/craft-native/craft/commit/a4a4f21)) _(by glennmichael123)_
- **styles**: flatten nested native style arrays ([385c1d2](https://github.com/craft-native/craft/commit/385c1d2)) _(by glennmichael123)_
- **types**: expose native control styles ([0365572](https://github.com/craft-native/craft/commit/0365572)) _(by glennmichael123)_
- **types**: expose native button styles ([fada15a](https://github.com/craft-native/craft/commit/fada15a)) _(by glennmichael123)_
- **ios**: preserve italic dynamic type scaling ([6284be3](https://github.com/craft-native/craft/commit/6284be3)) _(by glennmichael123)_
- **types**: allow numeric native text weights ([e648cc2](https://github.com/craft-native/craft/commit/e648cc2)) _(by glennmichael123)_
- **mobile**: normalize numeric text weights ([689595b](https://github.com/craft-native/craft/commit/689595b)) _(by glennmichael123)_
- **android**: preserve explicit map camera regions ([f29e244](https://github.com/craft-native/craft/commit/f29e244)) _(by glennmichael123)_
- **ios**: preserve native accessibility control traits ([4fa30e5](https://github.com/craft-native/craft/commit/4fa30e5)) _(by glennmichael123)_

## 📚 Documentation

- **native**: keep tab accessory host docs aligned ([98d53e6](https://github.com/craft-native/craft/commit/98d53e6)) _(by glennmichael123)_
- **native**: document tab accessories ([ef1cb26](https://github.com/craft-native/craft/commit/ef1cb26)) _(by glennmichael123)_
- **native**: explain dom-free bridge compatibility ([cb147e4](https://github.com/craft-native/craft/commit/cb147e4)) _(by glennmichael123)_
- **native**: list shared utility nodes ([e4faf6d](https://github.com/craft-native/craft/commit/e4faf6d)) _(by glennmichael123)_
- **native**: align style and image contracts ([6105d2f](https://github.com/craft-native/craft/commit/6105d2f)) _(by glennmichael123)_

## 🧪 Tests

- **native**: verify window alias on iOS ([50c3a14](https://github.com/craft-native/craft/commit/50c3a14)) _(by glennmichael123)_
- **crypto**: preserve X25519 identity rejection ([bf000ec](https://github.com/craft-native/craft/commit/bf000ec)) _(by glennmichael123)_
- **android**: align native shell start route ([8dd2c1f](https://github.com/craft-native/craft/commit/8dd2c1f)) _(by glennmichael123)_
- **android**: align numeric font weight contract ([1d118eb](https://github.com/craft-native/craft/commit/1d118eb)) _(by glennmichael123)_
- **ios**: cover navigation bar re-entry appearance ([13cfc27](https://github.com/craft-native/craft/commit/13cfc27)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.208...v0.0.209)

## 🐛 Bug Fixes

- **build**: restore the locked system toolchains ([fcd3fa8](https://github.com/craft-native/craft/commit/fcd3fa8)) _(by glennmichael123)_
- **ios**: scale native text with dynamic type ([739accb](https://github.com/craft-native/craft/commit/739accb)) _(by glennmichael123)_
- **android**: clear safe area on retained view changes ([fccfde9](https://github.com/craft-native/craft/commit/fccfde9)) _(by glennmichael123)_
- **ios**: clear stale tab accessories on screen exit ([a935e82](https://github.com/craft-native/craft/commit/a935e82)) _(by glennmichael123)_
- **crypto**: update Ed25519 bridge for Zig 0.18 ([6f17398](https://github.com/craft-native/craft/commit/6f17398)) _(by glennmichael123)_

## 🧪 Tests

- **mobile**: cover native tab accessories ([95b79b2](https://github.com/craft-native/craft/commit/95b79b2)) _(by glennmichael123)_
- **mobile**: cover retained safe-area type switches ([7468a97](https://github.com/craft-native/craft/commit/7468a97)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.207...v0.0.208)

## 🚀 Features

- **mobile**: add a destination beside the tab pill ([8fadbe9](https://github.com/craft-native/craft/commit/8fadbe9)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **crypto**: bridge Ed25519 APIs across Zig snapshots ([d1a34d8](https://github.com/craft-native/craft/commit/d1a34d8)) _(by glennmichael123)_
- **android**: keep layout alignment strings typed ([3fcaf15](https://github.com/craft-native/craft/commit/3fcaf15)) _(by glennmichael123)_
- **android**: keep view styles typed ([889df54](https://github.com/craft-native/craft/commit/889df54)) _(by glennmichael123)_
- **android**: keep svg paint strings typed ([069ef9e](https://github.com/craft-native/craft/commit/069ef9e)) _(by glennmichael123)_
- **android**: keep layout strings typed ([9212f95](https://github.com/craft-native/craft/commit/9212f95)) _(by glennmichael123)_
- **android**: keep text styles typed ([91bf37c](https://github.com/craft-native/craft/commit/91bf37c)) _(by glennmichael123)_
- **android**: keep scroll enum props typed ([4713f0c](https://github.com/craft-native/craft/commit/4713f0c)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.206...v0.0.207)

## 🐛 Bug Fixes

- **ios**: hold cold links until native stacks mount ([13f4903](https://github.com/craft-native/craft/commit/13f4903)) _(by Chris Breuer)_
- **ios**: scope native map marker handlers ([16ea4f7](https://github.com/craft-native/craft/commit/16ea4f7)) _(by Chris Breuer)_
- **android**: keep text input metadata typed ([03381f4](https://github.com/craft-native/craft/commit/03381f4)) _(by glennmichael123)_
- **android**: keep text input visuals typed ([b8ea329](https://github.com/craft-native/craft/commit/b8ea329)) _(by glennmichael123)_
- **android**: keep date picker modes typed ([9ff141d](https://github.com/craft-native/craft/commit/9ff141d)) _(by glennmichael123)_
- **android**: keep map marker titles typed ([cd9e278](https://github.com/craft-native/craft/commit/cd9e278)) _(by glennmichael123)_
- **android**: keep native labels string typed ([042d9ae](https://github.com/craft-native/craft/commit/042d9ae)) _(by glennmichael123)_
- **android**: keep picker item labels typed ([5b1e31b](https://github.com/craft-native/craft/commit/5b1e31b)) _(by glennmichael123)_
- **android**: keep picker labels string typed ([15a505c](https://github.com/craft-native/craft/commit/15a505c)) _(by glennmichael123)_
- **android**: keep text input values typed ([a1ea541](https://github.com/craft-native/craft/commit/a1ea541)) _(by glennmichael123)_
- **native**: normalize numeric icon weights ([943548a](https://github.com/craft-native/craft/commit/943548a)) _(by glennmichael123)_
- **android**: reject malformed text weights ([2d5555a](https://github.com/craft-native/craft/commit/2d5555a)) _(by glennmichael123)_
- **android**: preserve icon font weights ([b5fd680](https://github.com/craft-native/craft/commit/b5fd680)) _(by glennmichael123)_
- **android**: keep text metrics numeric ([a7fd868](https://github.com/craft-native/craft/commit/a7fd868)) _(by glennmichael123)_
- **android**: align SVG numeric parsing ([5c62475](https://github.com/craft-native/craft/commit/5c62475)) _(by glennmichael123)_
- **android**: reject malformed style numerics ([c8df728](https://github.com/craft-native/craft/commit/c8df728)) _(by glennmichael123)_
- **android**: keep layout numerics strict ([c9da45b](https://github.com/craft-native/craft/commit/c9da45b)) _(by glennmichael123)_
- **android**: align remaining boolean props ([36eea85](https://github.com/craft-native/craft/commit/36eea85)) _(by glennmichael123)_
- **android**: align map boolean props ([70907a1](https://github.com/craft-native/craft/commit/70907a1)) _(by glennmichael123)_
- **android**: reject malformed integer props ([1edecef](https://github.com/craft-native/craft/commit/1edecef)) _(by glennmichael123)_
- **android**: reject malformed text limits ([8446f7a](https://github.com/craft-native/craft/commit/8446f7a)) _(by glennmichael123)_
- **android**: reject malformed slider numbers ([d97b478](https://github.com/craft-native/craft/commit/d97b478)) _(by glennmichael123)_
- **android**: align media and input booleans ([cd9b7a9](https://github.com/craft-native/craft/commit/cd9b7a9)) _(by glennmichael123)_
- **android**: align scroll boolean defaults ([f93faaa](https://github.com/craft-native/craft/commit/f93faaa)) _(by glennmichael123)_
- **android**: keep native booleans strict ([1f2ec7d](https://github.com/craft-native/craft/commit/1f2ec7d)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: match site links by their full origin ([e0c14eb](https://github.com/craft-native/craft/commit/e0c14eb)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.205...v0.0.206)

## 🚀 Features

- **ios**: run bundled device journeys with XCTest evidence ([8911df8](https://github.com/craft-native/craft/commit/8911df8)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **android**: align checkbox indeterminate state ([e2e9781](https://github.com/craft-native/craft/commit/e2e9781)) _(by glennmichael123)_
- **android**: accept local fractional dates ([8e87985](https://github.com/craft-native/craft/commit/8e87985)) _(by glennmichael123)_
- **native**: reject invalid picker values ([820e4b0](https://github.com/craft-native/craft/commit/820e4b0)) _(by glennmichael123)_
- **native**: align malformed checkbox state ([8b2abd8](https://github.com/craft-native/craft/commit/8b2abd8)) _(by glennmichael123)_
- **native**: reject malformed switch state ([a73f710](https://github.com/craft-native/craft/commit/a73f710)) _(by glennmichael123)_
- **native**: align SVG text weight inheritance ([862902e](https://github.com/craft-native/craft/commit/862902e)) _(by glennmichael123)_
- **android**: inherit parent typography for raw text ([1a1926b](https://github.com/craft-native/craft/commit/1a1926b)) _(by glennmichael123)_
- **android**: ignore invalid switch colors ([6c37769](https://github.com/craft-native/craft/commit/6c37769)) _(by glennmichael123)_
- **android**: ignore invalid refresh colors ([8ce7c3e](https://github.com/craft-native/craft/commit/8ce7c3e)) _(by glennmichael123)_
- **android**: ignore invalid control colors ([3888b47](https://github.com/craft-native/craft/commit/3888b47)) _(by glennmichael123)_
- **android**: ignore invalid slider colors ([b832a85](https://github.com/craft-native/craft/commit/b832a85)) _(by glennmichael123)_
- **android**: ignore invalid input colors ([b58dd98](https://github.com/craft-native/craft/commit/b58dd98)) _(by glennmichael123)_
- **android**: clear invalid image tints ([49645b4](https://github.com/craft-native/craft/commit/49645b4)) _(by glennmichael123)_
- **ios**: honor ImageBackground tint styles ([f792538](https://github.com/craft-native/craft/commit/f792538)) _(by glennmichael123)_
- **android**: adapt refresh tint to screen theme ([26b35e9](https://github.com/craft-native/craft/commit/26b35e9)) _(by glennmichael123)_
- **android**: guard FlatList refresh colors ([6f11861](https://github.com/craft-native/craft/commit/6f11861)) _(by glennmichael123)_
- **native**: honor FlatList refresh control props ([51013fc](https://github.com/craft-native/craft/commit/51013fc)) _(by glennmichael123)_
- **android**: apply slider tint colors ([27727af](https://github.com/craft-native/craft/commit/27727af)) _(by glennmichael123)_
- **android**: apply activity indicator colors ([9d20fbf](https://github.com/craft-native/craft/commit/9d20fbf)) _(by glennmichael123)_
- **android**: reset removed button colors ([ceeb235](https://github.com/craft-native/craft/commit/ceeb235)) _(by glennmichael123)_

## 🧪 Tests

- **native**: cover FlatList refresh appearance ([daea603](https://github.com/craft-native/craft/commit/daea603)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.204...v0.0.205)

## 🚀 Features

- **native**: support map-level marker handlers ([cde3e22](https://github.com/craft-native/craft/commit/cde3e22)) _(by glennmichael123)_
- **native**: align svg paint semantics ([7a2ad45](https://github.com/craft-native/craft/commit/7a2ad45)) _(by glennmichael123)_
- **android**: support native scroll targeting ([7ff1544](https://github.com/craft-native/craft/commit/7ff1544)) _(by glennmichael123)_
- **native**: support touchable highlight underlays ([567915a](https://github.com/craft-native/craft/commit/567915a)) _(by glennmichael123)_
- **types**: expose native transition identity ([5c9c99e](https://github.com/craft-native/craft/commit/5c9c99e)) _(by glennmichael123)_
- **types**: expose native scroll controls ([e8666f1](https://github.com/craft-native/craft/commit/e8666f1)) _(by glennmichael123)_
- **types**: expose native SVG props ([6224a54](https://github.com/craft-native/craft/commit/6224a54)) _(by glennmichael123)_
- **types**: expose native utility node props ([ef5d98e](https://github.com/craft-native/craft/commit/ef5d98e)) _(by glennmichael123)_
- **types**: expose native gradient style controls ([7952802](https://github.com/craft-native/craft/commit/7952802)) _(by glennmichael123)_
- **types**: expose native grid style controls ([8b1e1d5](https://github.com/craft-native/craft/commit/8b1e1d5)) _(by glennmichael123)_
- **types**: expose native input autofill hints ([b4b7418](https://github.com/craft-native/craft/commit/b4b7418)) _(by glennmichael123)_
- **native**: support picker item props ([edb4745](https://github.com/craft-native/craft/commit/edb4745)) _(by glennmichael123)_
- **types**: expose initial map region ([1fb5701](https://github.com/craft-native/craft/commit/1fb5701)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: scope simulator prompts and test system activities ([46f0539](https://github.com/craft-native/craft/commit/46f0539)) _(by Chris Breuer)_
- **android**: align map numeric validation ([79c3f50](https://github.com/craft-native/craft/commit/79c3f50)) _(by glennmichael123)_
- **android**: reset retained shadow colors ([f2f61e5](https://github.com/craft-native/craft/commit/f2f61e5)) _(by glennmichael123)_
- **native**: retain pending FlatList targets ([7a0ae66](https://github.com/craft-native/craft/commit/7a0ae66)) _(by glennmichael123)_
- **native**: support FlatList scroll targets ([87991fb](https://github.com/craft-native/craft/commit/87991fb)) _(by glennmichael123)_
- **native**: honor FlatList paging ([215e726](https://github.com/craft-native/craft/commit/215e726)) _(by glennmichael123)_
- **android**: honor FlatList scrollEnabled ([6d9ab7a](https://github.com/craft-native/craft/commit/6d9ab7a)) _(by glennmichael123)_
- **native**: align FlatList scroll controls ([20eca21](https://github.com/craft-native/craft/commit/20eca21)) _(by glennmichael123)_
- **ios**: clear removed input accessibility values ([73aa0a1](https://github.com/craft-native/craft/commit/73aa0a1)) _(by glennmichael123)_
- **ios**: preserve native video playback intent ([1a3eb7b](https://github.com/craft-native/craft/commit/1a3eb7b)) _(by glennmichael123)_
- **android**: preserve native video playback intent ([4116975](https://github.com/craft-native/craft/commit/4116975)) _(by glennmichael123)_
- **ios**: retry map fits after layout ([a631c16](https://github.com/craft-native/craft/commit/a631c16)) _(by glennmichael123)_
- **native**: tint image backgrounds on Android ([0c7f4de](https://github.com/craft-native/craft/commit/0c7f4de)) _(by glennmichael123)_
- **ios**: restore recycled multiline input insets ([05ab101](https://github.com/craft-native/craft/commit/05ab101)) _(by glennmichael123)_
- **native**: clear recycled icon minimums ([388a7f0](https://github.com/craft-native/craft/commit/388a7f0)) _(by glennmichael123)_
- **native**: restore recycled input padding ([eb0b224](https://github.com/craft-native/craft/commit/eb0b224)) _(by glennmichael123)_
- **native**: reset recycled button padding ([7efa5d1](https://github.com/craft-native/craft/commit/7efa5d1)) _(by glennmichael123)_
- **android**: match chrome to screen backgrounds ([3d618f2](https://github.com/craft-native/craft/commit/3d618f2)) _(by glennmichael123)_
- **android**: honor native screen background options ([ddfa75b](https://github.com/craft-native/craft/commit/ddfa75b)) _(by glennmichael123)_
- **android**: preserve plus signs in native query keys ([1662cd6](https://github.com/craft-native/craft/commit/1662cd6)) _(by glennmichael123)_
- **android**: preserve plus signs in native path params ([c2ff5c6](https://github.com/craft-native/craft/commit/c2ff5c6)) _(by glennmichael123)_
- **android**: validate native route configuration ([32eb1e0](https://github.com/craft-native/craft/commit/32eb1e0)) _(by glennmichael123)_
- **android**: refresh navigation button theme colors ([fb7b422](https://github.com/craft-native/craft/commit/fb7b422)) _(by glennmichael123)_
- **native**: align deep link origin checks ([949af4d](https://github.com/craft-native/craft/commit/949af4d)) _(by glennmichael123)_
- **android**: preserve native launch query params ([dfa92a7](https://github.com/craft-native/craft/commit/dfa92a7)) _(by glennmichael123)_
- **ios**: honor hybrid web fallback without native bundle ([a60a98d](https://github.com/craft-native/craft/commit/a60a98d)) _(by glennmichael123)_
- **android**: defer video play events until playback ([adf5aa6](https://github.com/craft-native/craft/commit/adf5aa6)) _(by glennmichael123)_
- **android**: emit native video progress events ([a39a037](https://github.com/craft-native/craft/commit/a39a037)) _(by glennmichael123)_
- **android**: dispatch video picture in picture events ([e3245a4](https://github.com/craft-native/craft/commit/e3245a4)) _(by glennmichael123)_
- **native**: align map marker handler aliases ([26d4c91](https://github.com/craft-native/craft/commit/26d4c91)) _(by glennmichael123)_
- **native**: honor scroll refresh control props ([32671f3](https://github.com/craft-native/craft/commit/32671f3)) _(by glennmichael123)_
- **android**: retry map fitting after measurement ([c542144](https://github.com/craft-native/craft/commit/c542144)) _(by glennmichael123)_
- **types**: align native image backgrounds ([bd34675](https://github.com/craft-native/craft/commit/bd34675)) _(by glennmichael123)_
- **types**: align native image sources ([92909c7](https://github.com/craft-native/craft/commit/92909c7)) _(by glennmichael123)_
- **types**: align native text inputs ([aa110ba](https://github.com/craft-native/craft/commit/aa110ba)) _(by glennmichael123)_
- **types**: align native refresh controls ([03e2183](https://github.com/craft-native/craft/commit/03e2183)) _(by glennmichael123)_
- **types**: align native section lists ([53eabfe](https://github.com/craft-native/craft/commit/53eabfe)) _(by glennmichael123)_
- **types**: align native date pickers ([d7be367](https://github.com/craft-native/craft/commit/d7be367)) _(by glennmichael123)_
- **types**: align native flat lists ([ae6e0dc](https://github.com/craft-native/craft/commit/ae6e0dc)) _(by glennmichael123)_
- **types**: align native section lists ([87480b4](https://github.com/craft-native/craft/commit/87480b4)) _(by glennmichael123)_
- **types**: align native text options ([68900f6](https://github.com/craft-native/craft/commit/68900f6)) _(by glennmichael123)_
- **types**: align native view events ([87ff0fb](https://github.com/craft-native/craft/commit/87ff0fb)) _(by glennmichael123)_
- **types**: align native pressable options ([2de3571](https://github.com/craft-native/craft/commit/2de3571)) _(by glennmichael123)_
- **types**: align native map styles ([9493300](https://github.com/craft-native/craft/commit/9493300)) _(by glennmichael123)_
- **types**: remove unsupported image props ([2b4c4fa](https://github.com/craft-native/craft/commit/2b4c4fa)) _(by glennmichael123)_
- **types**: expose native event aliases ([5fbe2fd](https://github.com/craft-native/craft/commit/5fbe2fd)) _(by glennmichael123)_
- **types**: allow child-based native section lists ([007f199](https://github.com/craft-native/craft/commit/007f199)) _(by glennmichael123)_
- **types**: type native refresh controls ([d2092fa](https://github.com/craft-native/craft/commit/d2092fa)) _(by glennmichael123)_
- **types**: align native accessibility roles ([264b281](https://github.com/craft-native/craft/commit/264b281)) _(by glennmichael123)_
- **types**: allow child-only native pickers ([4d4dbce](https://github.com/craft-native/craft/commit/4d4dbce)) _(by glennmichael123)_
- **types**: align image resize modes with native hosts ([5401cc5](https://github.com/craft-native/craft/commit/5401cc5)) _(by glennmichael123)_
- **native**: normalize numeric picker values ([6cd2d07](https://github.com/craft-native/craft/commit/6cd2d07)) _(by glennmichael123)_
- **native**: forward image request headers ([fa6f2b7](https://github.com/craft-native/craft/commit/fa6f2b7)) _(by glennmichael123)_
- **types**: align native image sources ([f244235](https://github.com/craft-native/craft/commit/f244235)) _(by glennmichael123)_
- **types**: align native image resize modes ([7e89cd2](https://github.com/craft-native/craft/commit/7e89cd2)) _(by glennmichael123)_
- **android**: scale map stroke widths for density ([1a7bedb](https://github.com/craft-native/craft/commit/1a7bedb)) _(by glennmichael123)_
- **native**: preserve map camera across reconciliations ([0c919d6](https://github.com/craft-native/craft/commit/0c919d6)) _(by glennmichael123)_
- **android**: align map overlay color parsing ([9f13375](https://github.com/craft-native/craft/commit/9f13375)) _(by glennmichael123)_
- **android**: preserve safe areas during tab swipes ([c4e9d00](https://github.com/craft-native/craft/commit/c4e9d00)) _(by glennmichael123)_
- **native**: align gradient backgrounds ([e6a523c](https://github.com/craft-native/craft/commit/e6a523c)) _(by glennmichael123)_
- **native**: align per-edge border styles ([c632211](https://github.com/craft-native/craft/commit/c632211)) _(by glennmichael123)_
- **ios**: schedule targeted layout events ([31b8602](https://github.com/craft-native/craft/commit/31b8602)) _(by glennmichael123)_
- **native**: align transformed layout events ([a47ebd4](https://github.com/craft-native/craft/commit/a47ebd4)) _(by glennmichael123)_
- **ios**: parse native map overlay colors ([7ea9b90](https://github.com/craft-native/craft/commit/7ea9b90)) _(by glennmichael123)_
- **ios**: recover canceled hybrid tab routes ([11536cb](https://github.com/craft-native/craft/commit/11536cb)) _(by glennmichael123)_

## 📚 Documentation

- **native**: document FlatList scroll controls ([3624d7e](https://github.com/craft-native/craft/commit/3624d7e)) _(by glennmichael123)_
- **native**: document shared screen backgrounds ([6a73ec2](https://github.com/craft-native/craft/commit/6a73ec2)) _(by glennmichael123)_
- **native**: align image URL policy ([c77e75e](https://github.com/craft-native/craft/commit/c77e75e)) _(by glennmichael123)_
- **types**: align native accessibility roles ([0a9bdec](https://github.com/craft-native/craft/commit/0a9bdec)) _(by glennmichael123)_
- **native**: document map camera contract ([92dd8b2](https://github.com/craft-native/craft/commit/92dd8b2)) _(by glennmichael123)_
- **native**: document shared visual styles ([a570a1a](https://github.com/craft-native/craft/commit/a570a1a)) _(by glennmichael123)_
- **native**: sync stx compiler pin ([ffbcdc5](https://github.com/craft-native/craft/commit/ffbcdc5)) _(by glennmichael123)_

## 🧪 Tests

- **native**: cover FlatList scroll targets ([5ca407b](https://github.com/craft-native/craft/commit/5ca407b)) _(by glennmichael123)_
- **native**: cover FlatList paging ([cfe9403](https://github.com/craft-native/craft/commit/cfe9403)) _(by glennmichael123)_
- **native**: cover FlatList scroll defaults ([e9df6e4](https://github.com/craft-native/craft/commit/e9df6e4)) _(by glennmichael123)_
- **native**: cover recycled button style resets ([5e202bd](https://github.com/craft-native/craft/commit/5e202bd)) _(by glennmichael123)_
- **native**: cover horizontal list intrinsic widths ([31413cf](https://github.com/craft-native/craft/commit/31413cf)) _(by glennmichael123)_
- **native**: cover Android screen background options ([9bec224](https://github.com/craft-native/craft/commit/9bec224)) _(by glennmichael123)_
- **ios**: cover every solid navigation appearance slot ([74275d4](https://github.com/craft-native/craft/commit/74275d4)) _(by glennmichael123)_
- **native**: update svg dash offset assertions ([77698eb](https://github.com/craft-native/craft/commit/77698eb)) _(by glennmichael123)_
- **native**: cover image background resize mode ([99462e6](https://github.com/craft-native/craft/commit/99462e6)) _(by glennmichael123)_
- **native**: cover typed picker items in navigation fixture ([69b7a0c](https://github.com/craft-native/craft/commit/69b7a0c)) _(by glennmichael123)_
- **android**: retain native link targets ([05ace91](https://github.com/craft-native/craft/commit/05ace91)) _(by glennmichael123)_
- **native**: cover selective safe area edges ([ebf0067](https://github.com/craft-native/craft/commit/ebf0067)) _(by glennmichael123)_
- **android**: cover retained native navigation state ([ce83bbd](https://github.com/craft-native/craft/commit/ce83bbd)) _(by glennmichael123)_

## 🧹 Chores

- retain current native component fixes ([3dacb0f](https://github.com/craft-native/craft/commit/3dacb0f)) _(by Chris Breuer)_
- preserve current native renderer updates ([0ed74f6](https://github.com/craft-native/craft/commit/0ed74f6)) _(by Chris Breuer)_
- integrate verified Android App Link wildcard support ([b9ff70d](https://github.com/craft-native/craft/commit/b9ff70d)) _(by Chris Breuer)_
- integrate current native component updates ([7aa3d7f](https://github.com/craft-native/craft/commit/7aa3d7f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.203...v0.0.204)

## 🐛 Bug Fixes

- **android**: match nonempty App Link path segments ([ee9018f](https://github.com/craft-native/craft/commit/ee9018f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.202...v0.0.203)

## 🐛 Bug Fixes

- **native**: keep iOS map overlay colors aligned with Android CSS colors
- **native**: parse Android map overlay colors through the shared CSS color path
- **native**: schedule iOS `onLayout` delivery after targeted geometry mutations
- **native**: align per-edge dashed and dotted borders across iOS and Android
- **native**: align linear-gradient directions and stops across native hosts
- **native**: canonicalize renderer node aliases ([ca12954](https://github.com/craft-native/craft/commit/ca12954)) _(by glennmichael123)_
- **ios**: keep slow hybrid pages visible until they commit ([77fc683](https://github.com/craft-native/craft/commit/77fc683)) _(by Chris Breuer)_
- **ios**: pair simulator runtimes with the selected Xcode SDK ([cdda65f](https://github.com/craft-native/craft/commit/cdda65f)) _(by Chris Breuer)_
- **ios**: clip nested scroll content to its viewport ([7ed9190](https://github.com/craft-native/craft/commit/7ed9190)) _(by Chris Breuer)_
- **ios**: preserve native input touches and link activation ([58d672f](https://github.com/craft-native/craft/commit/58d672f)) _(by Chris Breuer)_
- **android**: drain lifecycle messages before closing screens ([71ea48f](https://github.com/craft-native/craft/commit/71ea48f)) _(by Chris Breuer)_
- **ios**: invalidate cached item sizes when list width changes ([7dd2571](https://github.com/craft-native/craft/commit/7dd2571)) _(by Chris Breuer)_
- **android**: retain text inputs when multiline mode changes ([fd32fa6](https://github.com/craft-native/craft/commit/fd32fa6)) _(by Chris Breuer)_
- **ios**: keep list measurement separate from committed layout ([cce4d5c](https://github.com/craft-native/craft/commit/cce4d5c)) _(by Chris Breuer)_
- **android**: scope descendants to retained parent identities ([7dbb0fd](https://github.com/craft-native/craft/commit/7dbb0fd)) _(by Chris Breuer)_
- **android**: include browser dependency for both renderers ([cf67fee](https://github.com/craft-native/craft/commit/cf67fee)) _(by Chris Breuer)_
- **mobile**: preserve refresh controls and invalidate list metrics ([828bd4a](https://github.com/craft-native/craft/commit/828bd4a)) _(by Chris Breuer)_
- **ios**: refresh list estimates and retry file sizes ([b95d74e](https://github.com/craft-native/craft/commit/b95d74e)) _(by Chris Breuer)_
- **android**: preserve text keyboard class and multiline flags ([27ad059](https://github.com/craft-native/craft/commit/27ad059)) _(by Chris Breuer)_

## 📚 Documentation

- **native**: synchronize the STX compiler pin in the native guide with mobile CI
- synchronize verified native release candidate notes ([6345912](https://github.com/craft-native/craft/commit/6345912)) _(by Chris Breuer)_
- **native**: document shared transforms and shadows ([4e065e1](https://github.com/craft-native/craft/commit/4e065e1)) _(by glennmichael123)_
- record cold simulator startup verification ([6177834](https://github.com/craft-native/craft/commit/6177834)) _(by Chris Breuer)_
- record default simulator test invocation ([a823efd](https://github.com/craft-native/craft/commit/a823efd)) _(by Chris Breuer)_
- include UIKit fixture metadata verification ([954683f](https://github.com/craft-native/craft/commit/954683f)) _(by Chris Breuer)_
- record simulator compatibility and hybrid rendering fixes ([2431f89](https://github.com/craft-native/craft/commit/2431f89)) _(by Chris Breuer)_
- record complete parallel device verification ([eeb471f](https://github.com/craft-native/craft/commit/eeb471f)) _(by Chris Breuer)_
- synchronize native release verification notes ([8d534df](https://github.com/craft-native/craft/commit/8d534df)) _(by Chris Breuer)_
- record the hybrid device harness fix ([6c19f0f](https://github.com/craft-native/craft/commit/6c19f0f)) _(by Chris Breuer)_
- complete native device release notes ([233bbd8](https://github.com/craft-native/craft/commit/233bbd8)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: cover solid navigation bar title modes ([ba7e5fc](https://github.com/craft-native/craft/commit/ba7e5fc)) _(by glennmichael123)_
- **ios**: await cold WebKit startup with the device suite budget ([0705910](https://github.com/craft-native/craft/commit/0705910)) _(by Chris Breuer)_
- **ios**: request Xcode repetitions only for stress runs ([0e3a1e9](https://github.com/craft-native/craft/commit/0e3a1e9)) _(by Chris Breuer)_
- **ios**: declare complete UIKit test target metadata ([51f2f5a](https://github.com/craft-native/craft/commit/51f2f5a)) _(by Chris Breuer)_
- **ios**: use ad hoc signing for UIKit simulator fixtures ([b1d8b00](https://github.com/craft-native/craft/commit/b1d8b00)) _(by Chris Breuer)_
- **ios**: retain hybrid HTTP and Xcode failure evidence ([f2f9cfc](https://github.com/craft-native/craft/commit/f2f9cfc)) _(by Chris Breuer)_
- **ios**: keep hybrid fixture HTTP serving during Xcode checks ([877cdad](https://github.com/craft-native/craft/commit/877cdad)) _(by Chris Breuer)_
- **ios**: verify native link retention and diagnose tab settling ([e3b34f5](https://github.com/craft-native/craft/commit/e3b34f5)) _(by Chris Breuer)_
- align native contracts with shared service APIs ([429cc95](https://github.com/craft-native/craft/commit/429cc95)) _(by Chris Breuer)_
- **android**: share Gradle Kotlin fixture execution ([21161be](https://github.com/craft-native/craft/commit/21161be)) _(by Chris Breuer)_
- **ios**: assert selected tabs without matching back buttons ([9449168](https://github.com/craft-native/craft/commit/9449168)) _(by Chris Breuer)_
- **ios**: query the floating native tab buttons by role ([b559c4c](https://github.com/craft-native/craft/commit/b559c4c)) _(by Chris Breuer)_
- **mobile**: verify native link pushes and edge back with tab gestures ([7bd8e85](https://github.com/craft-native/craft/commit/7bd8e85)) _(by Chris Breuer)_
- **ios**: align color fixture coverage with RGBA assertions ([f329926](https://github.com/craft-native/craft/commit/f329926)) _(by Chris Breuer)_
- **ios**: assert rendered navigation colors across color spaces ([54c6c5c](https://github.com/craft-native/craft/commit/54c6c5c)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- support fixed-ref release candidate verification ([b7d2e54](https://github.com/craft-native/craft/commit/b7d2e54)) _(by Chris Breuer)_
- run required iOS native and protocol suites independently ([1b50fec](https://github.com/craft-native/craft/commit/1b50fec)) _(by Chris Breuer)_

## 🧹 Chores

- integrate current native link retention coverage ([4306c99](https://github.com/craft-native/craft/commit/4306c99)) _(by Chris Breuer)_
- release v0.0.203 ([00fd401](https://github.com/craft-native/craft/commit/00fd401)) _(by Chris Breuer)_
- integrate current native navigation fixes ([075a6f6](https://github.com/craft-native/craft/commit/075a6f6)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/device-ci-native ([1a37724](https://github.com/craft-native/craft/commit/1a37724)) _(by Chris Breuer)_
- Merge remote-tracking branch 'origin/main' into codex/device-ci-native ([48419a5](https://github.com/craft-native/craft/commit/48419a5)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.201...v0.0.202)

## 🐛 Bug Fixes

- **ios**: let newer navigation interrupt native tab settling ([a3dfe7f](https://github.com/craft-native/craft/commit/a3dfe7f)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: isolate pending transitions during fixture cleanup ([6f4da5f](https://github.com/craft-native/craft/commit/6f4da5f)) _(by Chris Breuer)_
- **ios**: yield the main actor while waiting for native frames ([58e1bc3](https://github.com/craft-native/craft/commit/58e1bc3)) _(by Chris Breuer)_
- **ios**: handle additive UIKit position interpolation ([9c47515](https://github.com/craft-native/craft/commit/9c47515)) _(by Chris Breuer)_

## 🤖 Continuous Integration

- **mobile**: verify navigation with published stx 0.2.544 ([b5ef9bd](https://github.com/craft-native/craft/commit/b5ef9bd)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.200...v0.0.201)

## 🚀 Features

- **android**: declare verified HTTPS links and explicit browser handoff ([ddae1c2](https://github.com/craft-native/craft/commit/ddae1c2)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **android**: respect app link exclusions on cold and warm launches ([486bd39](https://github.com/craft-native/craft/commit/486bd39)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: separate native fixture builds from XCTest launch ([c44555d](https://github.com/craft-native/craft/commit/c44555d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.199...v0.0.200)

## 🐛 Bug Fixes

- **ios**: complete and cancel interactive native tab transitions ([32d59a9](https://github.com/craft-native/craft/commit/32d59a9)) _(by Chris Breuer)_
- **updater**: reject missing bundles before invoking codesign ([3e1a797](https://github.com/craft-native/craft/commit/3e1a797)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: assert focus on the field receiving input ([a181ed9](https://github.com/craft-native/craft/commit/a181ed9)) _(by Chris Breuer)_
- **mobile**: separate image load recovery and tint feedback ([6147cc1](https://github.com/craft-native/craft/commit/6147cc1)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.198...v0.0.199)

## 🐛 Bug Fixes

- **mobile**: recover interrupted offline media downloads ([aa9f494](https://github.com/craft-native/craft/commit/aa9f494)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.197...v0.0.198)

## 🐛 Bug Fixes

- **ios**: preserve Live Activity contrast and nullable timers ([47289a9](https://github.com/craft-native/craft/commit/47289a9)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.196...v0.0.197)

## 🐛 Bug Fixes

- **ios**: derive reusable cell sizing from current list bounds ([628f411](https://github.com/craft-native/craft/commit/628f411)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: resize a reused list inside its constrained parent ([3920e98](https://github.com/craft-native/craft/commit/3920e98)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.195...v0.0.196)

## 🐛 Bug Fixes

- **mobile**: reconcile intrinsic control and list measurements ([7ffad50](https://github.com/craft-native/craft/commit/7ffad50)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' into codex/device-ci-publication ([5c1e7d1](https://github.com/craft-native/craft/commit/5c1e7d1)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.194...v0.0.195)

## 🚀 Features

- **mobile**: share ActivityKit lifecycle across native and web hosts ([e612375](https://github.com/craft-native/craft/commit/e612375)) _(by Chris Breuer)_
- **ios**: add native session Live Activity presentations ([d91bf7b](https://github.com/craft-native/craft/commit/d91bf7b)) _(by Chris Breuer)_

## 🧪 Tests

- **mobile**: preserve fractional intrinsic image measurements ([53b630c](https://github.com/craft-native/craft/commit/53b630c)) _(by Chris Breuer)_
- **android**: account for pixel snapping in constrained widths ([881ab5c](https://github.com/craft-native/craft/commit/881ab5c)) _(by Chris Breuer)_
- **android**: compare layout callbacks at physical pixel precision ([dc53143](https://github.com/craft-native/craft/commit/dc53143)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.193...v0.0.194)

## 🚀 Features

- **android**: support leading neutral toolbar actions ([be29a1c](https://github.com/craft-native/craft/commit/be29a1c)) _(by Chris Breuer)_
- **ios**: add leading and neutral native toolbar buttons ([9c6d536](https://github.com/craft-native/craft/commit/9c6d536)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.192...v0.0.193)

## 🐛 Bug Fixes

- **mobile**: preserve indicator sizes when reconciling transforms ([8569b18](https://github.com/craft-native/craft/commit/8569b18)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: exercise stepped sliders using native positions ([b59f9ec](https://github.com/craft-native/craft/commit/b59f9ec)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.191...v0.0.192)

## 🚀 Features

- **android**: title native share link previews ([dfbc316](https://github.com/craft-native/craft/commit/dfbc316)) _(by Chris Breuer <chris@stacksjs.com>)_
- **ios**: share titled URLs with native link previews ([eb75e6a](https://github.com/craft-native/craft/commit/eb75e6a)) _(by Chris Breuer <chris@stacksjs.com>)_

## 🐛 Bug Fixes

- **android**: retain checkbox change handlers during press reconciliation ([2d41620](https://github.com/craft-native/craft/commit/2d41620)) _(by Chris Breuer <chris@stacksjs.com>)_

## 🧪 Tests

- **android**: skip JVM input check without a cached toolchain ([4e734ba](https://github.com/craft-native/craft/commit/4e734ba)) _(by Chris Breuer <chris@stacksjs.com>)_

## 🧹 Chores

- release v0.0.192 ([84c4638](https://github.com/craft-native/craft/commit/84c4638)) _(by Chris Breuer <chris@stacksjs.com>)_

## Contributors

- _Chris Breuer <chris@stacksjs.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.190...v0.0.191)

## 🐛 Bug Fixes

- **android**: preserve newer input and native video frames ([7a47d54](https://github.com/craft-native/craft/commit/7a47d54)) _(by Chris Breuer)_

## 🧪 Tests

- **ios**: verify streamed multipart bodies from their temporary files ([be1b25b](https://github.com/craft-native/craft/commit/be1b25b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.189...v0.0.190)

## 🚀 Features

- support live tab icons and profile images ([68198d8](https://github.com/craft-native/craft/commit/68198d8)) _(by Chris Breuer <chris@stacksjs.com>)_

## 🧹 Chores

- release v0.0.190 ([2ec74a1](https://github.com/craft-native/craft/commit/2ec74a1)) _(by Chris Breuer <chris@stacksjs.com>)_

## Contributors

- _Chris Breuer <chris@stacksjs.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.188...v0.0.189)

## 🐛 Bug Fixes

- **browser**: retire website identity caches when accounts change ([60ea542](https://github.com/craft-native/craft/commit/60ea542)) _(by Chris Breuer <chris@stacksjs.com>)_

## Contributors

- _Chris Breuer <chris@stacksjs.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.187...v0.0.188)

## 🚀 Features

- **browser**: provide Craft services for portable stx screens ([797a33a](https://github.com/craft-native/craft/commit/797a33a)) _(by Chris Breuer <chris@stacksjs.com>)_
- **ios**: support solid native navigation bars ([7de71de](https://github.com/craft-native/craft/commit/7de71de)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: route wrap-reverse trees through shared layout ([72562a6](https://github.com/craft-native/craft/commit/72562a6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **layout**: add wrap-reverse tree ABI ([92786c6](https://github.com/craft-native/craft/commit/92786c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: route reverse trees through shared layout ([5d779fe](https://github.com/craft-native/craft/commit/5d779fe)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **layout**: add versioned reverse tree ABI ([a924e1b](https://github.com/craft-native/craft/commit/a924e1b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: route nested grids through shared layout ([ee7e736](https://github.com/craft-native/craft/commit/ee7e736)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: route nested flex trees through shared layout ([e93f339](https://github.com/craft-native/craft/commit/e93f339)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: route nested flex trees through shared layout ([fff00b0](https://github.com/craft-native/craft/commit/fff00b0)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🐛 Bug Fixes

- **mobile**: support video selection and streaming multipart uploads ([3fde828](https://github.com/craft-native/craft/commit/3fde828)) _(by Chris Breuer <chris@stacksjs.com>)_
- **android**: apply native switch thumb tint ([9767cde](https://github.com/craft-native/craft/commit/9767cde)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: compile dynamic navigation color fixture ([91dad49](https://github.com/craft-native/craft/commit/91dad49)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: keep interactive tab swipe edge stable ([8860fb9](https://github.com/craft-native/craft/commit/8860fb9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: compile shared line trees ([4d47a9b](https://github.com/craft-native/craft/commit/4d47a9b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: unwrap shared layout bridge results ([c57283e](https://github.com/craft-native/craft/commit/c57283e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: compile shared tree bridge buffers ([77ca6c4](https://github.com/craft-native/craft/commit/77ca6c4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: lock nested carousel gestures ([4108703](https://github.com/craft-native/craft/commit/4108703)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: retain measured horizontal scroll width ([5b61224](https://github.com/craft-native/craft/commit/5b61224)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: measure exact horizontal scroll content ([1daf51e](https://github.com/craft-native/craft/commit/1daf51e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: preserve horizontal scroll axis after styling ([42dd718](https://github.com/craft-native/craft/commit/42dd718)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: measure horizontal scroll content unbounded ([75984af](https://github.com/craft-native/craft/commit/75984af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: defer tab swipes over carousels ([699c378](https://github.com/craft-native/craft/commit/699c378)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: keep nested scrolls touch-enabled ([d6a7afb](https://github.com/craft-native/craft/commit/d6a7afb)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: preserve nested horizontal scroll gestures ([f793989](https://github.com/craft-native/craft/commit/f793989)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: preserve hybrid web pages during transitions ([087d9dc](https://github.com/craft-native/craft/commit/087d9dc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: preserve nested horizontal swipe ownership ([6f4f715](https://github.com/craft-native/craft/commit/6f4f715)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 📚 Documentation

- distinguish native mobile rendering and release boundaries ([4363e12](https://github.com/craft-native/craft/commit/4363e12)) _(by Chris Breuer <chris@stacksjs.com>)_
- **ios**: clarify hybrid navigation fixture scope ([3920b86](https://github.com/craft-native/craft/commit/3920b86)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: describe floating navigation fixture ([1a0c898](https://github.com/craft-native/craft/commit/1a0c898)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧪 Tests

- **browser**: verify account isolation and multipart file transport ([48d3759](https://github.com/craft-native/craft/commit/48d3759)) _(by Chris Breuer <chris@stacksjs.com>)_
- **android**: tolerate nested grid rounding ([0168b61](https://github.com/craft-native/craft/commit/0168b61)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: tolerate percentage rounding ([bbd3b30](https://github.com/craft-native/craft/commit/bbd3b30)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: cover dynamic solid navigation colors ([7ce96b3](https://github.com/craft-native/craft/commit/7ce96b3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: tolerate nested gap rounding ([ab779c7](https://github.com/craft-native/craft/commit/ab779c7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: tolerate fractional gap rounding ([4123907](https://github.com/craft-native/craft/commit/4123907)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: resolve scroll wrappers in navigation fixture ([16ea2e8](https://github.com/craft-native/craft/commit/16ea2e8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: drive tab swipe callbacks deterministically ([75e92e4](https://github.com/craft-native/craft/commit/75e92e4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: make tab swipes deterministic ([a726ec2](https://github.com/craft-native/craft/commit/a726ec2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: track versioned layout natives ([612ea34](https://github.com/craft-native/craft/commit/612ea34)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: cover nested wrap-reverse layout ([6b538ea](https://github.com/craft-native/craft/commit/6b538ea)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: cover nested reverse layout ([f077696](https://github.com/craft-native/craft/commit/f077696)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native**: cover nested grid placement ([55b5e28](https://github.com/craft-native/craft/commit/55b5e28)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: avoid restricted pointer injection ([bb10375](https://github.com/craft-native/craft/commit/bb10375)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: inject carousel swipes through window ([27dec87](https://github.com/craft-native/craft/commit/27dec87)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: send incremental carousel swipe ([47317b4](https://github.com/craft-native/craft/commit/47317b4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: await carousel layout before gestures ([c4c3f17](https://github.com/craft-native/craft/commit/c4c3f17)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: reject overlapping floating navigation buttons ([3f494ce](https://github.com/craft-native/craft/commit/3f494ce)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: enforce validation conformance table ([47088f5](https://github.com/craft-native/craft/commit/47088f5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: cover multiple floating navigation buttons ([053e624](https://github.com/craft-native/craft/commit/053e624)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: traverse native scroll wrappers ([b5f0b2a](https://github.com/craft-native/craft/commit/b5f0b2a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: make hybrid fixture server deterministic ([bf1bde0](https://github.com/craft-native/craft/commit/bf1bde0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: exercise slow hybrid page arrivals ([cbd2f4d](https://github.com/craft-native/craft/commit/cbd2f4d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: document hybrid navigation coverage ([e9642af](https://github.com/craft-native/craft/commit/e9642af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: cover hybrid web navigation transitions ([f8fb94c](https://github.com/craft-native/craft/commit/f8fb94c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: verify root overlays stay pinned ([c491488](https://github.com/craft-native/craft/commit/c491488)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: prove nested carousel gesture ownership ([4ed3c4a](https://github.com/craft-native/craft/commit/4ed3c4a)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧹 Chores

- release v0.0.188 ([e7e9d39](https://github.com/craft-native/craft/commit/e7e9d39)) _(by Chris Breuer <chris@stacksjs.com>)_

## Contributors

- _Chris Breuer <chris@stacksjs.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.186...v0.0.187)

## 🐛 Bug Fixes

- builds and tests no longer leave craft-* directories in temp (#357) ([8e48f41](https://github.com/craft-native/craft/commit/8e48f41)) _(by Chris Breuer)_ ([#357](https://github.com/craft-native/craft/issues/357))

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.185...v0.0.186)

## 🐛 Bug Fixes

- **ios**: a video's system controls answer touches and VoiceOver ([3ba12c2](https://github.com/craft-native/craft/commit/3ba12c2)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.184...v0.0.185)

## 🐛 Bug Fixes

- **ios**: an animated change never shows the new screen for a frame first ([a039d4a](https://github.com/craft-native/craft/commit/a039d4a)) _(by Chris Breuer)_
- **ios**: an animated change leaves the screen's own values alone ([0360b36](https://github.com/craft-native/craft/commit/0360b36)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.183...v0.0.184)

## 🐛 Bug Fixes

- **ios**: a labelled scroll view or group keeps its content for VoiceOver ([5e1c1d9](https://github.com/craft-native/craft/commit/5e1c1d9)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.182...v0.0.183)

## 🐛 Bug Fixes

- **ios**: a node keeps its own identity, and a hidden bar stays hidden ([5510c7e](https://github.com/craft-native/craft/commit/5510c7e)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.181...v0.0.182)

## 🚀 Features

- **native**: picture in picture, calmer speech in the best voice, animated changes ([14ea516](https://github.com/craft-native/craft/commit/14ea516)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **native**: explicit Kotlin setters, availability check on its own ([b0e9652](https://github.com/craft-native/craft/commit/b0e9652)) _(by Chris Breuer)_
- **ios**: an app built through craft-native names its Craft version ([f1d0e63](https://github.com/craft-native/craft/commit/f1d0e63)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.180...v0.0.181)

## 🐛 Bug Fixes

- **ios**: a child that overflows its view takes its touches, as on the web ([be93eaf](https://github.com/craft-native/craft/commit/be93eaf)) _(by Chris)_

## 🧪 Tests

- **zig**: the iOS ratchet counts bluetoothChannel ([724bfdc](https://github.com/craft-native/craft/commit/724bfdc)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.179...v0.0.180)

## 🐛 Bug Fixes

- **ios**: a bar's round button is 44 points, and a later sibling takes its touches ([7b0182e](https://github.com/craft-native/craft/commit/7b0182e)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.178...v0.0.179)

## 🐛 Bug Fixes

- **ios**: crash reports reach bughq: JSON-safe events, the right message ([64e294d](https://github.com/craft-native/craft/commit/64e294d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.177...v0.0.178)

## 🚀 Features

- **android**: add Bluetooth GATT setup and notification reads ([9095440](https://github.com/craft-native/craft/commit/9095440)) _(by Chris Breuer)_
- **ios**: add a native Bluetooth GATT request channel ([09bcd26](https://github.com/craft-native/craft/commit/09bcd26)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **test**: preserve the Android builder suite after integration ([af8e9df](https://github.com/craft-native/craft/commit/af8e9df)) _(by Chris Breuer)_
- **android**: the native activity template compiles again ([bf36578](https://github.com/craft-native/craft/commit/bf36578)) _(by Chris Breuer)_

## 🧪 Tests

- **android**: layout assertions put JUnit's message first ([232e042](https://github.com/craft-native/craft/commit/232e042)) _(by Chris Breuer)_
- **android**: check shared intrinsic layout invalidation ([5f5fe60](https://github.com/craft-native/craft/commit/5f5fe60)) _(by Chris Breuer)_

## 🧹 Chores

- integrate current native renderer fixes ([77d35b6](https://github.com/craft-native/craft/commit/77d35b6)) _(by Chris Breuer)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' ([bf7294b](https://github.com/craft-native/craft/commit/bf7294b)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.176...v0.0.177)

## 🚀 Features

- **ios**: the simulator driver drags in from the screen's edge ([bca254f](https://github.com/craft-native/craft/commit/bca254f)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: native screens keep their presses, modals, layout reports and keyboard straight ([fdd566d](https://github.com/craft-native/craft/commit/fdd566d)) _(by Chris Breuer)_

## 🧪 Tests

- **native**: the navigation fixture asks what its screens now promise ([1e110ec](https://github.com/craft-native/craft/commit/1e110ec)) _(by Chris Breuer)_

## Contributors

- _Chris_
- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.175...v0.0.176)

## 🚀 Features

- **mobile**: crash and error reporting to bughq on iOS and Android ([43e4852](https://github.com/craft-native/craft/commit/43e4852)) _(by Chris Breuer)_
- **native**: share independent flex gaps ([6692a20](https://github.com/craft-native/craft/commit/6692a20)) _(by glennmichael123)_
- **native**: share wrapped flex layout across hosts ([aa79b60](https://github.com/craft-native/craft/commit/aa79b60)) _(by glennmichael123)_
- **android**: expand native web audio graph ([702c6d7](https://github.com/craft-native/craft/commit/702c6d7)) _(by glennmichael123)_
- **android**: route simple layout through shared tree ABI ([977240d](https://github.com/craft-native/craft/commit/977240d)) _(by glennmichael123)_
- **ios**: route simple layout through shared tree ABI ([1c3464c](https://github.com/craft-native/craft/commit/1c3464c)) _(by glennmichael123)_
- **native**: expose shared tree layout ABI ([7806fe9](https://github.com/craft-native/craft/commit/7806fe9)) _(by glennmichael123)_
- **sdk**: type native component parity ([8aeed9b](https://github.com/craft-native/craft/commit/8aeed9b)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: pass flexWrap after alignItems, as StyleInput declares it ([0378767](https://github.com/craft-native/craft/commit/0378767)) _(by Chris Breuer)_
- **android**: fill vertical native list rows ([e21bb0a](https://github.com/craft-native/craft/commit/e21bb0a)) _(by glennmichael123)_
- **native**: preserve intrinsic FlatList row heights ([12dbc08](https://github.com/craft-native/craft/commit/12dbc08)) _(by glennmichael123)_
- **native**: invalidate image intrinsic layout across hosts ([b733cef](https://github.com/craft-native/craft/commit/b733cef)) _(by glennmichael123)_
- **native**: resolve percentage grid heights ([3701359](https://github.com/craft-native/craft/commit/3701359)) _(by glennmichael123)_
- **native**: share responsive percentage layout ([06e07bb](https://github.com/craft-native/craft/commit/06e07bb)) _(by glennmichael123)_
- **native**: inherit svg paint styles across hosts ([0349027](https://github.com/craft-native/craft/commit/0349027)) _(by glennmichael123)_
- **android**: preserve native audio channels ([6f1f420](https://github.com/craft-native/craft/commit/6f1f420)) _(by glennmichael123)_
- **android**: render native audio buffer samples ([239fada](https://github.com/craft-native/craft/commit/239fada)) _(by glennmichael123)_
- **ios**: pin native root viewport beside scroll views ([40f7623](https://github.com/craft-native/craft/commit/40f7623)) _(by glennmichael123)_
- **ios**: validate shared layout frames safely ([cbcfa68](https://github.com/craft-native/craft/commit/cbcfa68)) _(by glennmichael123)_
- **ios**: the native screen template compiles again ([96bf52a](https://github.com/craft-native/craft/commit/96bf52a)) _(by Chris Breuer)_
- **ios**: name generated native targets ([e93c85b](https://github.com/craft-native/craft/commit/e93c85b)) _(by glennmichael123)_
- **ios**: invalidate image intrinsic layout ([f173ed5](https://github.com/craft-native/craft/commit/f173ed5)) _(by glennmichael123)_
- **android**: invalidate ancestor layout measurements ([242b4fd](https://github.com/craft-native/craft/commit/242b4fd)) _(by glennmichael123)_
- **android**: invalidate native layout measurements ([411d30a](https://github.com/craft-native/craft/commit/411d30a)) _(by glennmichael123)_
- **android**: sanitize map stroke colors ([ab2298b](https://github.com/craft-native/craft/commit/ab2298b)) _(by glennmichael123)_
- **android**: ignore null scroll callbacks ([572ca52](https://github.com/craft-native/craft/commit/572ca52)) _(by glennmichael123)_
- **android**: ignore null native event handlers ([dd9d509](https://github.com/craft-native/craft/commit/dd9d509)) _(by glennmichael123)_
- **android**: ignore null modal handlers ([3067c2a](https://github.com/craft-native/craft/commit/3067c2a)) _(by glennmichael123)_
- **android**: treat null utility booleans as unset ([f4c9988](https://github.com/craft-native/craft/commit/f4c9988)) _(by glennmichael123)_
- **android**: sanitize refresh control colors ([b402f84](https://github.com/craft-native/craft/commit/b402f84)) _(by glennmichael123)_
- **android**: sanitize map overlay identity ([5e34bb6](https://github.com/craft-native/craft/commit/5e34bb6)) _(by glennmichael123)_
- **android**: sanitize top-level native sources ([131b627](https://github.com/craft-native/craft/commit/131b627)) _(by glennmichael123)_
- **android**: clear removed native metadata ([25008ec](https://github.com/craft-native/craft/commit/25008ec)) _(by glennmichael123)_
- **android**: reset removed control tints ([5c1973d](https://github.com/craft-native/craft/commit/5c1973d)) _(by glennmichael123)_
- **android**: ignore null native string props ([63314a3](https://github.com/craft-native/craft/commit/63314a3)) _(by glennmichael123)_
- **android**: treat null resize mode as unset ([1aabcc1](https://github.com/craft-native/craft/commit/1aabcc1)) _(by glennmichael123)_
- **android**: honor native video resize mode ([beb1639](https://github.com/craft-native/craft/commit/beb1639)) _(by glennmichael123)_
- **android**: reset date picker bounds ([a1e4004](https://github.com/craft-native/craft/commit/a1e4004)) _(by glennmichael123)_
- **android**: reset checkbox tint on reconcile ([9c01e2b](https://github.com/craft-native/craft/commit/9c01e2b)) _(by glennmichael123)_
- **android**: consume native map marker taps ([8561797](https://github.com/craft-native/craft/commit/8561797)) _(by glennmichael123)_
- **ios**: match Android layout visibility ([0bc04cc](https://github.com/craft-native/craft/commit/0bc04cc)) _(by glennmichael123)_
- **ios**: suppress hidden native layout events ([0767a7f](https://github.com/craft-native/craft/commit/0767a7f)) _(by glennmichael123)_
- **android**: forward map low memory events ([a77d566](https://github.com/craft-native/craft/commit/a77d566)) _(by glennmichael123)_
- **android**: ignore late map callbacks ([c5cccec](https://github.com/craft-native/craft/commit/c5cccec)) _(by glennmichael123)_
- **android**: destroy released map views ([81f7fa9](https://github.com/craft-native/craft/commit/81f7fa9)) _(by glennmichael123)_
- **native**: validate SVG viewBox geometry ([e3368c4](https://github.com/craft-native/craft/commit/e3368c4)) _(by glennmichael123)_
- **native**: reject non-finite countdown values ([2970eba](https://github.com/craft-native/craft/commit/2970eba)) _(by glennmichael123)_
- **native**: reject invalid SVG geometry ([bd8b157](https://github.com/craft-native/craft/commit/bd8b157)) _(by glennmichael123)_
- **native**: sanitize date picker timestamps ([d27103a](https://github.com/craft-native/craft/commit/d27103a)) _(by glennmichael123)_
- **native**: sanitize activity indicator sizes ([46153e5](https://github.com/craft-native/craft/commit/46153e5)) _(by glennmichael123)_
- **native**: sanitize SVG text geometry ([18657dc](https://github.com/craft-native/craft/commit/18657dc)) _(by glennmichael123)_
- **native**: sanitize SVG paint inputs ([3ac6bf7](https://github.com/craft-native/craft/commit/3ac6bf7)) _(by glennmichael123)_
- **native**: sanitize list end thresholds ([5d2226c](https://github.com/craft-native/craft/commit/5d2226c)) _(by glennmichael123)_
- **android**: sanitize native font sizes ([a9cf214](https://github.com/craft-native/craft/commit/a9cf214)) _(by glennmichael123)_
- **android**: sanitize native transforms ([bd4a027](https://github.com/craft-native/craft/commit/bd4a027)) _(by glennmichael123)_
- **android**: sanitize native view dimensions ([f5cdba7](https://github.com/craft-native/craft/commit/f5cdba7)) _(by glennmichael123)_
- **android**: reject non-finite text styles ([ab79407](https://github.com/craft-native/craft/commit/ab79407)) _(by glennmichael123)_
- **native**: reject non-finite slider values ([4e85ef3](https://github.com/craft-native/craft/commit/4e85ef3)) _(by glennmichael123)_
- **native**: sanitize keyboard avoidance offsets ([26d082a](https://github.com/craft-native/craft/commit/26d082a)) _(by glennmichael123)_
- **android**: sanitize pressable active opacity ([2895e84](https://github.com/craft-native/craft/commit/2895e84)) _(by glennmichael123)_
- **android**: reject invalid map stroke widths ([411bf28](https://github.com/craft-native/craft/commit/411bf28)) _(by glennmichael123)_
- **native**: bound map region spans ([96c1de5](https://github.com/craft-native/craft/commit/96c1de5)) _(by glennmichael123)_
- **native**: validate map coordinates consistently ([0b8804e](https://github.com/craft-native/craft/commit/0b8804e)) _(by glennmichael123)_
- **native**: accept map overlay mutations ([a7e94bc](https://github.com/craft-native/craft/commit/a7e94bc)) _(by glennmichael123)_
- **android**: target mutations at drawn ancestors ([49dafff](https://github.com/craft-native/craft/commit/49dafff)) _(by glennmichael123)_
- **ios**: sanitize map overlay geometry ([1173d31](https://github.com/craft-native/craft/commit/1173d31)) _(by glennmichael123)_
- **ios**: retain unchanged map overlays ([a3b447d](https://github.com/craft-native/craft/commit/a3b447d)) _(by glennmichael123)_
- **android**: update map polylines in place ([9c33a13](https://github.com/craft-native/craft/commit/9c33a13)) _(by glennmichael123)_
- **android**: sanitize native shadow values ([144ad35](https://github.com/craft-native/craft/commit/144ad35)) _(by glennmichael123)_
- **android**: sanitize native drawable dimensions ([24213d5](https://github.com/craft-native/craft/commit/24213d5)) _(by glennmichael123)_
- **android**: sanitize native opacity values ([300ffce](https://github.com/craft-native/craft/commit/300ffce)) _(by glennmichael123)_
- **native**: sanitize tree layout gaps ([ad93b04](https://github.com/craft-native/craft/commit/ad93b04)) _(by glennmichael123)_
- **android**: reject overflowing flex gaps ([cbd0b4f](https://github.com/craft-native/craft/commit/cbd0b4f)) _(by glennmichael123)_
- **native**: normalize list and control padding ([7f4ecc8](https://github.com/craft-native/craft/commit/7f4ecc8)) _(by glennmichael123)_
- **native**: normalize container padding ([086190d](https://github.com/craft-native/craft/commit/086190d)) _(by glennmichael123)_
- **native**: clamp flex and grid gaps ([1825ac1](https://github.com/craft-native/craft/commit/1825ac1)) _(by glennmichael123)_
- **native**: clamp negative layout lengths ([63a466c](https://github.com/craft-native/craft/commit/63a466c)) _(by glennmichael123)_
- **native**: reject non-finite layout numbers ([50ae8ed](https://github.com/craft-native/craft/commit/50ae8ed)) _(by glennmichael123)_
- **native**: reject non-finite layout lengths ([05552de](https://github.com/craft-native/craft/commit/05552de)) _(by glennmichael123)_
- **ios**: expose date pickers to accessibility ([88cdd3d](https://github.com/craft-native/craft/commit/88cdd3d)) _(by glennmichael123)_
- **ios**: canonicalize date picker aliases ([f808134](https://github.com/craft-native/craft/commit/f808134)) _(by glennmichael123)_
- **android**: keep app-script options stackless ([bcbde0c](https://github.com/craft-native/craft/commit/bcbde0c)) _(by glennmichael123)_
- **android**: keep app-script back stackless ([fc1ee38](https://github.com/craft-native/craft/commit/fc1ee38)) _(by glennmichael123)_
- **android**: keep app-script navigation stackless ([8505d0c](https://github.com/craft-native/craft/commit/8505d0c)) _(by glennmichael123)_
- **android**: gate maps dependency to native renderer ([426152d](https://github.com/craft-native/craft/commit/426152d)) _(by glennmichael123)_
- **android**: accept navigation from visible screen ([1336bc4](https://github.com/craft-native/craft/commit/1336bc4)) _(by glennmichael123)_
- **android**: keep descendant test ids local ([1edd091](https://github.com/craft-native/craft/commit/1edd091)) _(by glennmichael123)_
- **ios**: mirror associated domains in zig config ([a1c5b7d](https://github.com/craft-native/craft/commit/a1c5b7d)) _(by glennmichael123)_
- **test**: align native fixture route names ([cee91d7](https://github.com/craft-native/craft/commit/cee91d7)) _(by glennmichael123)_
- **native**: align iOS layout and capability config ([2c22e98](https://github.com/craft-native/craft/commit/2c22e98)) _(by glennmichael123)_
- **native**: restore mobile template build imports ([a0c0cc3](https://github.com/craft-native/craft/commit/a0c0cc3)) _(by glennmichael123)_

## 📚 Documentation

- **native**: list svg primitives in host inventories ([6e10a73](https://github.com/craft-native/craft/commit/6e10a73)) _(by glennmichael123)_
- **native**: document shared layout adapter parity ([4fb344a](https://github.com/craft-native/craft/commit/4fb344a)) _(by glennmichael123)_
- **ios**: align notification validation notes ([e18604c](https://github.com/craft-native/craft/commit/e18604c)) _(by glennmichael123)_
- **ios**: record native validation divergences ([5198fac](https://github.com/craft-native/craft/commit/5198fac)) _(by glennmichael123)_
- **native**: document map input bounds ([f442f40](https://github.com/craft-native/craft/commit/f442f40)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: classify validation conformance coverage ([7701209](https://github.com/craft-native/craft/commit/7701209)) _(by glennmichael123)_
- **native**: cover nested percentage measurements ([7fa48b4](https://github.com/craft-native/craft/commit/7fa48b4)) _(by glennmichael123)_
- **ios**: bound native navigation button surfaces ([54e07c7](https://github.com/craft-native/craft/commit/54e07c7)) _(by glennmichael123)_
- **ios**: pin plain root overlays beside scroll views ([68084b1](https://github.com/craft-native/craft/commit/68084b1)) _(by glennmichael123)_
- **native**: cover nested shared layout trees ([6a64550](https://github.com/craft-native/craft/commit/6a64550)) _(by glennmichael123)_
- **native**: cover independent flex gaps ([97a81c2](https://github.com/craft-native/craft/commit/97a81c2)) _(by glennmichael123)_
- **native**: cover percentage grid heights ([bb76f96](https://github.com/craft-native/craft/commit/bb76f96)) _(by glennmichael123)_
- **native**: cover percentage flex basis ([17af56b](https://github.com/craft-native/craft/commit/17af56b)) _(by glennmichael123)_
- **native**: document shared percentage sizing ([cf0bf51](https://github.com/craft-native/craft/commit/cf0bf51)) _(by glennmichael123)_
- **native**: cover nested shared layout trees ([abf65de](https://github.com/craft-native/craft/commit/abf65de)) _(by glennmichael123)_
- **native**: pin root overlays beside scroll views ([e75b19f](https://github.com/craft-native/craft/commit/e75b19f)) _(by glennmichael123)_
- **native**: cover hidden ancestor layout events ([ad7c3d7](https://github.com/craft-native/craft/commit/ad7c3d7)) _(by glennmichael123)_
- **native**: cover map overlay mutations on both hosts ([a515078](https://github.com/craft-native/craft/commit/a515078)) _(by glennmichael123)_
- **ios**: a chat bubble with a percentage max-width takes its text's width ([de45873](https://github.com/craft-native/craft/commit/de45873)) _(by Chris Breuer)_

## 🧹 Chores

- **native**: pin mobile e2e to map-aware stx ([0817340](https://github.com/craft-native/craft/commit/0817340)) _(by glennmichael123)_

## 📄 Miscellaneous

- Merge remote-tracking branch 'origin/main' ([dfc4a44](https://github.com/craft-native/craft/commit/dfc4a44)) _(by glennmichael123)_
- Merge remote-tracking branch 'origin/main' ([389d4ed](https://github.com/craft-native/craft/commit/389d4ed)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.174...v0.0.175)

## 🚀 Features

- **native**: gate map location and lifecycle ([014c8b2](https://github.com/craft-native/craft/commit/014c8b2)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **native**: preserve map polyline widths ([8381084](https://github.com/craft-native/craft/commit/8381084)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: cover native badge capability ([f684cc3](https://github.com/craft-native/craft/commit/f684cc3)) _(by glennmichael123)_

## Contributors

- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.173...v0.0.174)

## 🚀 Features

- **android**: configure native map credentials ([4dc7094](https://github.com/craft-native/craft/commit/4dc7094)) _(by glennmichael123)_
- **native**: add trail map primitive ([e028b20](https://github.com/craft-native/craft/commit/e028b20)) _(by glennmichael123)_
- **native**: honor image default sources ([bfbde60](https://github.com/craft-native/craft/commit/bfbde60)) _(by glennmichael123)_
- **native**: honor SafeAreaView edge insets ([b4f3922](https://github.com/craft-native/craft/commit/b4f3922)) _(by glennmichael123)_
- **native**: align refresh control appearance ([f55a817](https://github.com/craft-native/craft/commit/f55a817)) _(by glennmichael123)_
- **native**: support status bar and refresh control nodes ([6b8bc27](https://github.com/craft-native/craft/commit/6b8bc27)) _(by glennmichael123)_
- **ios**: add native passkey capability ([963053b](https://github.com/craft-native/craft/commit/963053b)) _(by glennmichael123)_
- **android**: navigate authored native links ([c216815](https://github.com/craft-native/craft/commit/c216815)) _(by glennmichael123)_
- **ios**: navigate authored native links ([5e35cd1](https://github.com/craft-native/craft/commit/5e35cd1)) _(by glennmichael123)_
- **ios**: expose application Swift audit ([8639282](https://github.com/craft-native/craft/commit/8639282)) _(by glennmichael123)_
- **android**: add interactive tab swipes ([5ebf7de](https://github.com/craft-native/craft/commit/5ebf7de)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: present passkey sheets on main ([faf3284](https://github.com/craft-native/craft/commit/faf3284)) _(by glennmichael123)_
- **native**: keep linked pressables interactive ([efa40e8](https://github.com/craft-native/craft/commit/efa40e8)) _(by glennmichael123)_
- **ios**: a nested scroll view scrolls alone, grid cells fill their column, sliders report their decimal ([1a98e1c](https://github.com/craft-native/craft/commit/1a98e1c)) _(by Chris Breuer)_
- **android**: a date-only picker tells the screen when its day changes ([49ec1e8](https://github.com/craft-native/craft/commit/49ec1e8)) _(by Chris Breuer)_
- **native**: a countdown picker no longer aborts iOS, and rounding does not wrap a full Android row ([f047b79](https://github.com/craft-native/craft/commit/f047b79)) _(by Chris Breuer)_

## 📚 Documentation

- **native**: document trail map contract ([08e9e54](https://github.com/craft-native/craft/commit/08e9e54)) _(by glennmichael123)_
- **ios**: specify native passkey contract ([19d3490](https://github.com/craft-native/craft/commit/19d3490)) _(by glennmichael123)_
- **native**: document cross-host tab swipes ([8eebbf6](https://github.com/craft-native/craft/commit/8eebbf6)) _(by glennmichael123)_

## 🧪 Tests

- **native**: exercise selective safe area edges ([dd14424](https://github.com/craft-native/craft/commit/dd14424)) _(by glennmichael123)_
- **ios**: update linked pressable contract ([9af8ccb](https://github.com/craft-native/craft/commit/9af8ccb)) _(by glennmichael123)_
- **native**: protect horizontal carousel swipes ([46a843c](https://github.com/craft-native/craft/commit/46a843c)) _(by glennmichael123)_
- **native**: exercise tab swipes in mobile fixtures ([e3969b7](https://github.com/craft-native/craft/commit/e3969b7)) _(by glennmichael123)_
- **native**: cover image background failures ([4aa5dc0](https://github.com/craft-native/craft/commit/4aa5dc0)) _(by glennmichael123)_
- **windows**: compile the Win32 window probe once, before Craft starts ([63aa606](https://github.com/craft-native/craft/commit/63aa606)) _(by Chris Breuer)_
- **ios**: navigation UI tests reach nested scroll content and answer the notification alert ([f8692a4](https://github.com/craft-native/craft/commit/f8692a4)) _(by Chris Breuer)_
- **ios**: the ambient music bed counts its nodes after a real collection ([34e6e2d](https://github.com/craft-native/craft/commit/34e6e2d)) _(by Chris Breuer)_
- **ci**: the stx compiler pin is 9282a03e in the workflow contract and the guides ([8e78b1b](https://github.com/craft-native/craft/commit/8e78b1b)) _(by Chris Breuer)_
- **native**: the Android navigation fixture compiles and checks what it means to ([9067222](https://github.com/craft-native/craft/commit/9067222)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.172...v0.0.173)

## 🚀 Features

- **macos**: render stx screens with AppKit and zig-js ([0a051e0](https://github.com/craft-native/craft/commit/0a051e0)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **ios**: a native screen's keyboard is avoided once, and a text view keeps its own traits ([e8b5329](https://github.com/craft-native/craft/commit/e8b5329)) _(by Chris Breuer)_
- **macos**: preserve readable appearance and size native text controls ([ec38694](https://github.com/craft-native/craft/commit/ec38694)) _(by Chris Breuer)_
- **macos**: scroll native test controls into view ([639f842](https://github.com/craft-native/craft/commit/639f842)) _(by Chris Breuer)_
- **macos**: follow system appearance in native windows ([ebe8afa](https://github.com/craft-native/craft/commit/ebe8afa)) _(by Chris Breuer)_

## 🧹 Chores

- add the macos workspace package to the lockfile ([909cfaa](https://github.com/craft-native/craft/commit/909cfaa)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.171...v0.0.172)

## 🚀 Features

- **ios**: pagers keep their back-swipe, tabs swipe from their roots, bar buttons float ([0021a4f](https://github.com/craft-native/craft/commit/0021a4f)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.170...v0.0.171)

## 🐛 Bug Fixes

- **ios**: a drawing revealed after the first paint takes its shapes ([c42e969](https://github.com/craft-native/craft/commit/c42e969)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.169...v0.0.170)

## 🚀 Features

- **media**: keep a video on Wi-Fi only, and say it is waiting rather than failing ([2b5571e](https://github.com/craft-native/craft/commit/2b5571e)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.168...v0.0.169)

## 🚀 Features

- **android**: native app shell around native screens, with Health Connect ([be88e7d](https://github.com/craft-native/craft/commit/be88e7d)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.167...v0.0.168)

## 🐛 Bug Fixes

- **ios**: a screen that starts with its scroll view runs edge to edge, and scroll views stay unclipped ([4f43efd](https://github.com/craft-native/craft/commit/4f43efd)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.166...v0.0.167)

## 🐛 Bug Fixes

- **ios**: every countdown number is spoken, scroll views clip, a screen can colour its safe areas ([37a2050](https://github.com/craft-native/craft/commit/37a2050)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.165...v0.0.166)

## 🐛 Bug Fixes

- **ios**: the source-audit re-export names its .js, so the published declarations resolve ([aa9d07f](https://github.com/craft-native/craft/commit/aa9d07f)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.164...v0.0.165)

## 🚀 Features

- **ios**: the simulator's heart-rate strap varies beat to beat ([12c45a8](https://github.com/craft-native/craft/commit/12c45a8)) _(by Chris Breuer)_
- **ios**: stream Apple Health heart rate as it arrives ([cbb987d](https://github.com/craft-native/craft/commit/cbb987d)) _(by Chris Breuer)_
- **native**: share baseline flex placement ([fc53a1f](https://github.com/craft-native/craft/commit/fc53a1f)) _(by glennmichael123)_
- **ios**: audit app-owned Swift sources ([407d766](https://github.com/craft-native/craft/commit/407d766)) _(by glennmichael123)_
- **native**: propagate dynamic appearance traits ([95f9c1e](https://github.com/craft-native/craft/commit/95f9c1e)) _(by glennmichael123)_
- **native**: share measured baseline alignment ([4e1e2b3](https://github.com/craft-native/craft/commit/4e1e2b3)) _(by glennmichael123)_
- **native**: feed intrinsic sizes into shared layout ([e785bef](https://github.com/craft-native/craft/commit/e785bef)) _(by glennmichael123)_
- **android**: render shared skew transforms ([678ede5](https://github.com/craft-native/craft/commit/678ede5)) _(by glennmichael123)_
- **ios**: animate native to web tab swipes ([fbbf92f](https://github.com/craft-native/craft/commit/fbbf92f)) _(by glennmichael123)_
- **native**: apply shared view transforms ([57453a3](https://github.com/craft-native/craft/commit/57453a3)) _(by glennmichael123)_
- **ios**: make native tab swipes interactive ([89e6f3a](https://github.com/craft-native/craft/commit/89e6f3a)) _(by glennmichael123)_
- **native**: support per-corner radii ([4aefbed](https://github.com/craft-native/craft/commit/4aefbed)) _(by glennmichael123)_
- **native**: support per-edge borders ([376fae7](https://github.com/craft-native/craft/commit/376fae7)) _(by glennmichael123)_
- **native**: honor explicit view shadows ([8a270dd](https://github.com/craft-native/craft/commit/8a270dd)) _(by glennmichael123)_
- **native**: honor dashed border styles ([ec12890](https://github.com/craft-native/craft/commit/ec12890)) _(by glennmichael123)_
- **native**: support text decoration styles ([d02ff6b](https://github.com/craft-native/craft/commit/d02ff6b)) _(by glennmichael123)_
- **ios**: let hybrid tabs opt out of swipes ([305f953](https://github.com/craft-native/craft/commit/305f953)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: first baselines from the font's ascender, so the iOS host compiles ([4f613ac](https://github.com/craft-native/craft/commit/4f613ac)) _(by Chris Breuer)_
- **android**: align native text input traits ([ad1fd24](https://github.com/craft-native/craft/commit/ad1fd24)) _(by glennmichael123)_
- **android**: refresh motion traits while active ([8353901](https://github.com/craft-native/craft/commit/8353901)) _(by glennmichael123)_
- **android**: report reduced motion trait ([91226f2](https://github.com/craft-native/craft/commit/91226f2)) _(by glennmichael123)_
- **ios**: measure padded text baselines ([ed3153a](https://github.com/craft-native/craft/commit/ed3153a)) _(by glennmichael123)_
- **ios**: disambiguate native transform parsing ([0b9d3ba](https://github.com/craft-native/craft/commit/0b9d3ba)) _(by glennmichael123)_
- **native**: align flex items by baseline ([65109a1](https://github.com/craft-native/craft/commit/65109a1)) _(by glennmichael123)_
- **ios**: yield native pagers to back swipe ([d9f967b](https://github.com/craft-native/craft/commit/d9f967b)) _(by glennmichael123)_
- **android**: honor shadow offsets ([b8be9e9](https://github.com/craft-native/craft/commit/b8be9e9)) _(by glennmichael123)_
- **ios**: recognize slow tab swipes ([d3ddccf](https://github.com/craft-native/craft/commit/d3ddccf)) _(by glennmichael123)_
- **android**: retain text decoration on inputs ([85a86b6](https://github.com/craft-native/craft/commit/85a86b6)) _(by glennmichael123)_
- **native**: honor text shadows across hosts ([3b6b294](https://github.com/craft-native/craft/commit/3b6b294)) _(by glennmichael123)_
- **native**: support reverse flex wrapping ([5d83b74](https://github.com/craft-native/craft/commit/5d83b74)) _(by glennmichael123)_
- **native**: honor z-index in host views ([1638056](https://github.com/craft-native/craft/commit/1638056)) _(by glennmichael123)_
- **ios**: resume health callbacks on main queue ([db6bfa3](https://github.com/craft-native/craft/commit/db6bfa3)) _(by glennmichael123)_
- **android**: preserve large slider ranges ([8d594f9](https://github.com/craft-native/craft/commit/8d594f9)) _(by glennmichael123)_
- **native**: reject malformed countdown durations ([7d6fcc9](https://github.com/craft-native/craft/commit/7d6fcc9)) _(by glennmichael123)_
- **ios**: yield tab swipes to web scrolling ([26d39a3](https://github.com/craft-native/craft/commit/26d39a3)) _(by glennmichael123)_
- **android**: preserve countdown seconds ([83340ad](https://github.com/craft-native/craft/commit/83340ad)) _(by glennmichael123)_
- **android**: load local development images ([710e6dc](https://github.com/craft-native/craft/commit/710e6dc)) _(by glennmichael123)_
- **windows**: initialize COM before WebView2 ([83fb00f](https://github.com/craft-native/craft/commit/83fb00f)) _(by glennmichael123)_

## 📚 Documentation

- **native**: scope shared layout tree spike ([5a010d5](https://github.com/craft-native/craft/commit/5a010d5)) _(by glennmichael123)_
- **native**: document baseline flex alignment ([d01db2a](https://github.com/craft-native/craft/commit/d01db2a)) _(by glennmichael123)_
- **ios**: document hybrid tab swipe opt-out ([8532d69](https://github.com/craft-native/craft/commit/8532d69)) _(by glennmichael123)_

## 🧪 Tests

- **windows**: guard WebView2 COM initialization ([e2fc920](https://github.com/craft-native/craft/commit/e2fc920)) _(by glennmichael123)_
- **native**: cover text decoration fixtures ([d97367f](https://github.com/craft-native/craft/commit/d97367f)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.163...v0.0.164)

## 🚀 Features

- **ios**: keep video on the phone for offline, and play the kept copy ([f6bbeca](https://github.com/craft-native/craft/commit/f6bbeca)) _(by Chris Breuer)_
- **ios**: allow screens to disable tab swipes ([a7cb229](https://github.com/craft-native/craft/commit/a7cb229)) _(by glennmichael123)_
- **mobile**: expose HealthKit quantity writes ([da73c82](https://github.com/craft-native/craft/commit/da73c82)) _(by glennmichael123)_
- **ios**: switch tabs from horizontal swipes ([88303a7](https://github.com/craft-native/craft/commit/88303a7)) _(by glennmichael123)_
- **ios**: expose app badges to native screens ([d76653a](https://github.com/craft-native/craft/commit/d76653a)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **android**: read shared flex positions correctly ([d80773d](https://github.com/craft-native/craft/commit/d80773d)) _(by glennmichael123)_
- **native**: align SVG opacity cascade ([253c261](https://github.com/craft-native/craft/commit/253c261)) _(by glennmichael123)_
- **ios**: write HealthKit quantity samples ([363f643](https://github.com/craft-native/craft/commit/363f643)) _(by glennmichael123)_
- **ios**: let native screens opt out of content back swipes ([da3dd91](https://github.com/craft-native/craft/commit/da3dd91)) _(by glennmichael123)_
- **android**: preserve fractional flex gaps ([996c79c](https://github.com/craft-native/craft/commit/996c79c)) _(by glennmichael123)_
- **android**: preserve fractional grid tracks ([e5e3c5b](https://github.com/craft-native/craft/commit/e5e3c5b)) _(by glennmichael123)_
- **android**: preserve stepped slider precision ([5c92e2c](https://github.com/craft-native/craft/commit/5c92e2c)) _(by glennmichael123)_
- **android**: preserve fractional stretch line sizing ([68ef091](https://github.com/craft-native/craft/commit/68ef091)) _(by glennmichael123)_
- **android**: preserve fractional wrapped cross-axis spacing ([c70fdda](https://github.com/craft-native/craft/commit/c70fdda)) _(by glennmichael123)_
- **native**: preserve wrapped reverse flex line order ([774e673](https://github.com/craft-native/craft/commit/774e673)) _(by glennmichael123)_

## 🧪 Tests

- **native**: refresh shrink-to-fit layout contracts ([5c0dc34](https://github.com/craft-native/craft/commit/5c0dc34)) _(by glennmichael123)_
- **native**: cover fractional grid fixtures ([79af30e](https://github.com/craft-native/craft/commit/79af30e)) _(by glennmichael123)_
- **native**: lock wrapped reverse flex parity ([0cbc9ee](https://github.com/craft-native/craft/commit/0cbc9ee)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.162...v0.0.163)

## 🚀 Features

- **ios**: craft.scheduledWorkouts puts structured workouts on the Apple Watch ([7880ecf](https://github.com/craft-native/craft/commit/7880ecf)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- **android**: preserve fractional flex fallback spacing ([d3a09cf](https://github.com/craft-native/craft/commit/d3a09cf)) _(by glennmichael123)_
- **ios**: map wrapped space-evenly to shared layout ([ae5db7b](https://github.com/craft-native/craft/commit/ae5db7b)) _(by glennmichael123)_
- **android**: preserve fractional grid fallback spacing ([4f06845](https://github.com/craft-native/craft/commit/4f06845)) _(by glennmichael123)_
- **ios**: preserve grid space-evenly fallback ([49112bb](https://github.com/craft-native/craft/commit/49112bb)) _(by glennmichael123)_
- align grid rows evenly across hosts ([b44724c](https://github.com/craft-native/craft/commit/b44724c)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.161...v0.0.162)

## 🚀 Features

- **ios**: keep sound playing with the screen locked (enableBackgroundAudio) ([cebe54b](https://github.com/craft-native/craft/commit/cebe54b)) _(by Chris Breuer)_

## 🐛 Bug Fixes

- align wrapped lines evenly across hosts ([bdabd62](https://github.com/craft-native/craft/commit/bdabd62)) _(by glennmichael123)_
- add aspect ratios to shared native layout ([15bcbbb](https://github.com/craft-native/craft/commit/15bcbbb)) _(by glennmichael123)_

## 📚 Documentation

- document evenly distributed native lines ([84a44a1](https://github.com/craft-native/craft/commit/84a44a1)) _(by glennmichael123)_

## 🧪 Tests

- cover evenly distributed native lines ([61d9f60](https://github.com/craft-native/craft/commit/61d9f60)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.160...v0.0.161)

## 🚀 Features

- **ios**: write and read mindful sessions in Apple Health ([7eadd00](https://github.com/craft-native/craft/commit/7eadd00)) _(by Chris Breuer)_
- **native**: honor aspect ratio in flex sizing ([b866413](https://github.com/craft-native/craft/commit/b866413)) _(by glennmichael123)_
- **native**: wire grid align content to hosts ([c163d27](https://github.com/craft-native/craft/commit/c163d27)) _(by glennmichael123)_
- **native**: distribute grid align content ([3fbc81d](https://github.com/craft-native/craft/commit/3fbc81d)) _(by glennmichael123)_
- **native**: align intrinsic grid children ([03c2f17](https://github.com/craft-native/craft/commit/03c2f17)) _(by glennmichael123)_
- **native**: share wrapped line alignment ([4d73b38](https://github.com/craft-native/craft/commit/4d73b38)) _(by glennmichael123)_
- **native**: share wrapped tree flex layout ([627d621](https://github.com/craft-native/craft/commit/627d621)) _(by glennmichael123)_
- **native**: share cross-axis tree alignment ([0d4664f](https://github.com/craft-native/craft/commit/0d4664f)) _(by glennmichael123)_
- **native**: share tree justify layout ([f7fb27a](https://github.com/craft-native/craft/commit/f7fb27a)) _(by glennmichael123)_
- **native**: route SectionList through scroll hosts ([4962103](https://github.com/craft-native/craft/commit/4962103)) _(by glennmichael123)_

## 🐛 Bug Fixes

- preserve aspect ratios in native grids ([ba8e792](https://github.com/craft-native/craft/commit/ba8e792)) _(by glennmichael123)_
- **native**: align grid fallback rows ([2b938cb](https://github.com/craft-native/craft/commit/2b938cb)) _(by glennmichael123)_
- **native**: sanitize tree layout dimensions ([4263b46](https://github.com/craft-native/craft/commit/4263b46)) _(by glennmichael123)_
- **android**: compile files capability handler ([14d02ac](https://github.com/craft-native/craft/commit/14d02ac)) _(by glennmichael123)_
- **native**: align icon accessibility ([05dde78](https://github.com/craft-native/craft/commit/05dde78)) _(by glennmichael123)_

## 🧪 Tests

- **native**: cover aspect ratio sizing ([a0d46f0](https://github.com/craft-native/craft/commit/a0d46f0)) _(by glennmichael123)_
- **native**: cover aligned auto rows ([934c36a](https://github.com/craft-native/craft/commit/934c36a)) _(by glennmichael123)_
- **android**: track aligned grid natives ([98881c9](https://github.com/craft-native/craft/commit/98881c9)) _(by glennmichael123)_
- **native**: cover grid align content ([3808fab](https://github.com/craft-native/craft/commit/3808fab)) _(by glennmichael123)_
- **native**: cover wrapped align self ([3d8557b](https://github.com/craft-native/craft/commit/3d8557b)) _(by glennmichael123)_
- **native**: cover cross-axis alignment ([e930da0](https://github.com/craft-native/craft/commit/e930da0)) _(by glennmichael123)_
- **native**: exercise SectionList scrolling ([3ba78cb](https://github.com/craft-native/craft/commit/3ba78cb)) _(by glennmichael123)_
- **native**: align SectionList builder contract ([1eb412e](https://github.com/craft-native/craft/commit/1eb412e)) _(by glennmichael123)_
- **native**: cover SectionList fixtures ([d4515f9](https://github.com/craft-native/craft/commit/d4515f9)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.159...v0.0.160)

## 🚀 Features

- **ios**: read the day's food from Apple Health (energy, protein, carbohydrate, fat) ([8e78df9](https://github.com/craft-native/craft/commit/8e78df9)) _(by Chris Breuer)_
- **native**: render icons on Android ([b7c70c9](https://github.com/craft-native/craft/commit/b7c70c9)) _(by glennmichael123)_

## 📚 Documentation

- **native**: specify icon fallback contract ([e5d0fc3](https://github.com/craft-native/craft/commit/e5d0fc3)) _(by glennmichael123)_
- **native**: document cross-platform icons ([bff162b](https://github.com/craft-native/craft/commit/bff162b)) _(by glennmichael123)_

## 🧪 Tests

- **native**: exercise dynamic theme fixtures ([f945da0](https://github.com/craft-native/craft/commit/f945da0)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.158...v0.0.159)

## 🚀 Features

- **android**: add native files capability ([2dccbf7](https://github.com/craft-native/craft/commit/2dccbf7)) _(by glennmichael123)_
- **android**: add keyboard avoiding native view ([78fbf1f](https://github.com/craft-native/craft/commit/78fbf1f)) _(by glennmichael123)_
- **ios**: add keyboard avoiding native view ([7581945](https://github.com/craft-native/craft/commit/7581945)) _(by glennmichael123)_
- **native**: add ImageBackground host parity ([751d2d2](https://github.com/craft-native/craft/commit/751d2d2)) _(by glennmichael123)_
- **native**: add checkbox parity ([6a9d4f1](https://github.com/craft-native/craft/commit/6a9d4f1)) _(by glennmichael123)_
- **native**: add Android date picker parity ([b17a02d](https://github.com/craft-native/craft/commit/b17a02d)) _(by glennmichael123)_
- **native**: expose shared grid auto rows ([38879ac](https://github.com/craft-native/craft/commit/38879ac)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: text wider than its room wraps again ([54d41b0](https://github.com/craft-native/craft/commit/54d41b0)) _(by Chris Breuer)_
- **android**: align native file size semantics ([775f7fb](https://github.com/craft-native/craft/commit/775f7fb)) _(by glennmichael123)_
- **android**: align file download responses ([ae567a0](https://github.com/craft-native/craft/commit/ae567a0)) _(by glennmichael123)_
- **android**: preserve native files across recreation ([74582ec](https://github.com/craft-native/craft/commit/74582ec)) _(by glennmichael123)_
- **android**: cancel native file downloads ([08c5f8a](https://github.com/craft-native/craft/commit/08c5f8a)) _(by glennmichael123)_
- **android**: normalize picked native images ([ff97991](https://github.com/craft-native/craft/commit/ff97991)) _(by glennmichael123)_
- **android**: validate native file inputs ([d307337](https://github.com/craft-native/craft/commit/d307337)) _(by glennmichael123)_
- **android**: use numeric assertion overload for flex bounds ([ceab1d2](https://github.com/craft-native/craft/commit/ceab1d2)) _(by glennmichael123)_
- **ios**: resolve builder version from package root ([925d5f5](https://github.com/craft-native/craft/commit/925d5f5)) _(by glennmichael123)_
- **ios**: keep native horizontal swipes in scroll views ([8ffb340](https://github.com/craft-native/craft/commit/8ffb340)) _(by glennmichael123)_
- **ios**: checkboxes and ImageBackground compile again ([91fda67](https://github.com/craft-native/craft/commit/91fda67)) _(by Chris Breuer)_
- **ios**: a native row with a role but no label reads its text to VoiceOver ([bd97d45](https://github.com/craft-native/craft/commit/bd97d45)) _(by Chris Breuer)_
- **native**: preserve mixed checkbox visuals ([d1aaf1a](https://github.com/craft-native/craft/commit/d1aaf1a)) _(by glennmichael123)_
- **native**: preserve indeterminate checkbox state ([b6457ca](https://github.com/craft-native/craft/commit/b6457ca)) _(by glennmichael123)_
- **native**: normalize countdown duration bounds ([ca52873](https://github.com/craft-native/craft/commit/ca52873)) _(by glennmichael123)_
- **native**: align countdown picker events ([1f7f1d0](https://github.com/craft-native/craft/commit/1f7f1d0)) _(by glennmichael123)_
- **native**: route auto rows through shared layout ([5cdd4e2](https://github.com/craft-native/craft/commit/5cdd4e2)) _(by glennmichael123)_
- **ios**: type grid auto rows as native lengths ([82979fc](https://github.com/craft-native/craft/commit/82979fc)) _(by glennmichael123)_
- **native**: honor grid auto rows across hosts ([67ac2a9](https://github.com/craft-native/craft/commit/67ac2a9)) _(by glennmichael123)_
- **native**: align fallback flex bounds ([9f890cc](https://github.com/craft-native/craft/commit/9f890cc)) _(by glennmichael123)_
- **native**: redistribute bounded flex space ([e2d3a36](https://github.com/craft-native/craft/commit/e2d3a36)) _(by glennmichael123)_
- **native**: measure text from max-content ([af22209](https://github.com/craft-native/craft/commit/af22209)) _(by glennmichael123)_
- **android**: invalidate targeted layout ancestors ([ddb27e6](https://github.com/craft-native/craft/commit/ddb27e6)) _(by glennmichael123)_
- **ci**: pin native E2E to Video-capable stx ([2254d63](https://github.com/craft-native/craft/commit/2254d63)) _(by glennmichael123)_
- **android**: emit layout events after full renders ([270aaa9](https://github.com/craft-native/craft/commit/270aaa9)) _(by glennmichael123)_
- **android**: preserve targeted mutation view paths ([c2950c7](https://github.com/craft-native/craft/commit/c2950c7)) _(by glennmichael123)_
- **native**: canonicalize protocol types and row keys ([e928a6c](https://github.com/craft-native/craft/commit/e928a6c)) _(by glennmichael123)_
- **native**: stabilize maintained mobile fixtures ([9f58823](https://github.com/craft-native/craft/commit/9f58823)) _(by glennmichael123)_

## 📚 Documentation

- **native**: document owned file uploads ([c553301](https://github.com/craft-native/craft/commit/c553301)) _(by glennmichael123)_
- **native**: document keyboard avoiding parity ([0900e2a](https://github.com/craft-native/craft/commit/0900e2a)) _(by glennmichael123)_
- **native**: document ImageBackground support ([1d88a3f](https://github.com/craft-native/craft/commit/1d88a3f)) _(by glennmichael123)_
- **native**: document checkbox parity ([9ebccdb](https://github.com/craft-native/craft/commit/9ebccdb)) _(by glennmichael123)_

## 🧪 Tests

- **android**: cover file download errors ([c5d7caf](https://github.com/craft-native/craft/commit/c5d7caf)) _(by glennmichael123)_
- **native**: cover max-content text bubbles ([90ecf54](https://github.com/craft-native/craft/commit/90ecf54)) _(by glennmichael123)_
- **native**: cover ImageBackground fixtures ([cf26efa](https://github.com/craft-native/craft/commit/cf26efa)) _(by glennmichael123)_
- **native**: cover mixed checkbox builders ([caf3ae7](https://github.com/craft-native/craft/commit/caf3ae7)) _(by glennmichael123)_
- **native**: cover checkbox fixtures ([47d562c](https://github.com/craft-native/craft/commit/47d562c)) _(by glennmichael123)_
- **native**: cover countdown picker fixtures ([5d365ee](https://github.com/craft-native/craft/commit/5d365ee)) _(by glennmichael123)_
- **native**: cover Android date picker fixture ([ead2462](https://github.com/craft-native/craft/commit/ead2462)) _(by glennmichael123)_
- **android**: cover auto-row native binding ([c3e3a7b](https://github.com/craft-native/craft/commit/c3e3a7b)) _(by glennmichael123)_
- **android**: await modal lifecycle events ([2fe18f1](https://github.com/craft-native/craft/commit/2fe18f1)) _(by glennmichael123)_
- **native**: keep link fixture compiler-safe ([42f2ba6](https://github.com/craft-native/craft/commit/42f2ba6)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.157...v0.0.158)

## 🐛 Bug Fixes

- **ios**: a tab's first screen covered at launch keeps its script ([1010687](https://github.com/craft-native/craft/commit/1010687)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.156...v0.0.157)

## 🚀 Features

- **ios**: the simulator driver checks a label exactly and runs a step only when an element is there ([5a26572](https://github.com/craft-native/craft/commit/5a26572)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.155...v0.0.156)

## 🚀 Features

- **ios**: an all-native app with tabs, paths, an app script and the services the web view held ([39ef8be](https://github.com/craft-native/craft/commit/39ef8be)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.154...v0.0.155)

## 🚀 Features

- **ios**: restore package-owned Swift shells for cloud builds ([0b1606c](https://github.com/craft-native/craft/commit/0b1606c)) _(by Chris Breuer)_
- **ios**: ship configurable simulator and mutation test shells ([21d48c9](https://github.com/craft-native/craft/commit/21d48c9)) _(by Chris Breuer)_

## Contributors

- _Chris Breuer_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.153...v0.0.154)

## 🚀 Features

- **ios**: native screens write their own files for the share sheet ([4106938](https://github.com/craft-native/craft/commit/4106938)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.152...v0.0.153)

## 🚀 Features

- **ios**: native screens pick photos, download files and post forms ([4fc11a6](https://github.com/craft-native/craft/commit/4fc11a6)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.151...v0.0.152)

## 🚀 Features

- **ios**: craft.heartRate reads a Bluetooth heart-rate strap ([9f57c7b](https://github.com/craft-native/craft/commit/9f57c7b)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.150...v0.0.151)

## 🚀 Features

- **ios**: native screens render the whole Web Audio graph ([0917c01](https://github.com/craft-native/craft/commit/0917c01)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.149...v0.0.150)

## 🚀 Features

- **ios**: a native screen can ask the tab bar away while it shows ([2454eac](https://github.com/craft-native/craft/commit/2454eac)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.148...v0.0.149)

## 🚀 Features

- native screens can pop to the first screen of their stack ([ff8996e](https://github.com/craft-native/craft/commit/ff8996e)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.147...v0.0.148)

## 🚀 Features

- **ios**: native screens show and steer the Music app ([60ff38a](https://github.com/craft-native/craft/commit/60ff38a)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.146...v0.0.147)

## 🚀 Features

- **ios**: native screens hear they are back, and get the page's services ([9c3931c](https://github.com/craft-native/craft/commit/9c3931c)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: the page's router is wrapped again after native sign-in ([5d7ac70](https://github.com/craft-native/craft/commit/5d7ac70)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.145...v0.0.146)

## 🐛 Bug Fixes

- **ios**: the simulator's music stand-in plays from launch, as other audio ([b65695d](https://github.com/craft-native/craft/commit/b65695d)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.144...v0.0.145)

## 🚀 Features

- **ios**: native screens can sign in ([513702a](https://github.com/craft-native/craft/commit/513702a)) _(by Chris)_

## 🧪 Tests

- **ios**: mirror enableAppleMusic in Zig's config and type craftMusicChange ([716ea8f](https://github.com/craft-native/craft/commit/716ea8f)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.143...v0.0.144)

## 🚀 Features

- **ios**: craft.music shows and steers what the Music app is playing ([6acc94b](https://github.com/craft-native/craft/commit/6acc94b)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.142...v0.0.143)

## 🚀 Features

- **ios**: native screens can ask with the system's alerts and sheets ([dac85bd](https://github.com/craft-native/craft/commit/dac85bd)) _(by Chris)_

## 🐛 Bug Fixes

- **android**: invalidate native layout ancestors ([6d28f3e](https://github.com/craft-native/craft/commit/6d28f3e)) _(by glennmichael123)_
- **android**: emit layout events after native layout ([1064262](https://github.com/craft-native/craft/commit/1064262)) _(by glennmichael123)_
- **native**: preserve keyed rows and layout events ([096e111](https://github.com/craft-native/craft/commit/096e111)) _(by glennmichael123)_

## 🧪 Tests

- **native**: align iOS SVG stroke contract ([b1d4432](https://github.com/craft-native/craft/commit/b1d4432)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.141...v0.0.142)

## 🚀 Features

- **native**: svg stretches to its box and keeps non-scaling strokes ([31cd291](https://github.com/craft-native/craft/commit/31cd291)) _(by Chris)_

## 🐛 Bug Fixes

- **android**: validate shared flex line ids ([3a90f3e](https://github.com/craft-native/craft/commit/3a90f3e)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.140...v0.0.141)

## 🚀 Features

- **ios**: native screens read Apple Health through the Health module ([99295b4](https://github.com/craft-native/craft/commit/99295b4)) _(by Chris)_
- **native**: share flex justification positions ([47e36ff](https://github.com/craft-native/craft/commit/47e36ff)) _(by glennmichael123)_
- **native**: consume shared flex positions ([eebf3d6](https://github.com/craft-native/craft/commit/eebf3d6)) _(by glennmichael123)_
- **android**: consume shared grid layout bridge ([1dd7df0](https://github.com/craft-native/craft/commit/1dd7df0)) _(by glennmichael123)_
- **ios**: consume shared grid layout bridge ([19004b2](https://github.com/craft-native/craft/commit/19004b2)) _(by glennmichael123)_
- **native**: expose shared grid layout bridge ([c3b6ea9](https://github.com/craft-native/craft/commit/c3b6ea9)) _(by glennmichael123)_
- **android**: consume shared flex layout bridge ([7a44ff6](https://github.com/craft-native/craft/commit/7a44ff6)) _(by glennmichael123)_
- **ios**: consume shared flex layout bridge ([2819e1f](https://github.com/craft-native/craft/commit/2819e1f)) _(by glennmichael123)_
- **native**: expose shared flex row bridge ([0659fd5](https://github.com/craft-native/craft/commit/0659fd5)) _(by glennmichael123)_
- **native**: add padding to shared layout core ([6346098](https://github.com/craft-native/craft/commit/6346098)) _(by glennmichael123)_
- **android**: expose native audio context subset ([b6c8b83](https://github.com/craft-native/craft/commit/b6c8b83)) _(by glennmichael123)_
- **ios**: expose native audio context subset ([a77882c](https://github.com/craft-native/craft/commit/a77882c)) _(by glennmichael123)_
- **native**: add cross-platform video primitive ([ebc06d7](https://github.com/craft-native/craft/commit/ebc06d7)) _(by glennmichael123)_
- **native**: share flex and grid margins ([6495a39](https://github.com/craft-native/craft/commit/6495a39)) _(by glennmichael123)_
- **native**: add shared grid and svg rendering ([3a5d431](https://github.com/craft-native/craft/commit/3a5d431)) _(by glennmichael123)_
- **native**: share bounded flex layout semantics ([3407983](https://github.com/craft-native/craft/commit/3407983)) _(by glennmichael123)_
- **native**: add host-neutral flex layout spike ([2691f5f](https://github.com/craft-native/craft/commit/2691f5f)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **android**: share flex line distribution ([86bc0f2](https://github.com/craft-native/craft/commit/86bc0f2)) _(by glennmichael123)_
- **native**: share flex line distribution ([b051466](https://github.com/craft-native/craft/commit/b051466)) _(by glennmichael123)_
- **android**: share flex line formation ([89ab52e](https://github.com/craft-native/craft/commit/89ab52e)) _(by glennmichael123)_
- **native**: share flex line formation ([9e95e13](https://github.com/craft-native/craft/commit/9e95e13)) _(by glennmichael123)_
- **ios**: stretch wrapped flex lines ([11ce19c](https://github.com/craft-native/craft/commit/11ce19c)) _(by glennmichael123)_
- **native**: use shared flex positions ([d91de53](https://github.com/craft-native/craft/commit/d91de53)) _(by glennmichael123)_
- **android**: share cross-axis alignment ([f36e2e2](https://github.com/craft-native/craft/commit/f36e2e2)) _(by glennmichael123)_
- **native**: share flex cross-axis alignment ([995a17b](https://github.com/craft-native/craft/commit/995a17b)) _(by glennmichael123)_
- **native**: reject non-finite grid results ([2cd06e0](https://github.com/craft-native/craft/commit/2cd06e0)) _(by glennmichael123)_
- **native**: reject non-finite flex results ([35955ba](https://github.com/craft-native/craft/commit/35955ba)) _(by glennmichael123)_
- **android**: fall back on malformed layout results ([a0c58a0](https://github.com/craft-native/craft/commit/a0c58a0)) _(by glennmichael123)_
- **native**: make layout frames c-compatible ([0cc3507](https://github.com/craft-native/craft/commit/0cc3507)) _(by glennmichael123)_
- **ios**: use raw pointers for layout ABI ([faf8c89](https://github.com/craft-native/craft/commit/faf8c89)) _(by glennmichael123)_
- **android**: coerce SVG text sizes to Float ([0370676](https://github.com/craft-native/craft/commit/0370676)) _(by glennmichael123)_
- **crypto**: support evolving X25519 key generation ([c1e47cf](https://github.com/craft-native/craft/commit/c1e47cf)) _(by glennmichael123)_
- **android**: schedule native audio parameters ([2890fef](https://github.com/craft-native/craft/commit/2890fef)) _(by glennmichael123)_
- **ios**: schedule native audio parameters ([0a64634](https://github.com/craft-native/craft/commit/0a64634)) _(by glennmichael123)_
- **native**: contain iOS video controllers ([4df7493](https://github.com/craft-native/craft/commit/4df7493)) _(by glennmichael123)_
- **native**: add iOS video controls ([08c27d5](https://github.com/craft-native/craft/commit/08c27d5)) _(by glennmichael123)_
- **native**: constrain grid children to cells ([eb696d8](https://github.com/craft-native/craft/commit/eb696d8)) _(by glennmichael123)_
- **android**: type repeated SVG dash patterns ([f2a4b81](https://github.com/craft-native/craft/commit/f2a4b81)) _(by glennmichael123)_
- **android**: type SVG dash patterns ([bdcd993](https://github.com/craft-native/craft/commit/bdcd993)) _(by glennmichael123)_
- **android**: inherit svg root paint ([e4cbcd3](https://github.com/craft-native/craft/commit/e4cbcd3)) _(by glennmichael123)_
- **native**: align svg stroke semantics ([dc816e7](https://github.com/craft-native/craft/commit/dc816e7)) _(by glennmichael123)_
- **android**: emit nested flex layout events ([86fc789](https://github.com/craft-native/craft/commit/86fc789)) _(by glennmichael123)_
- **android**: emit layout after traversal ([8bab3f6](https://github.com/craft-native/craft/commit/8bab3f6)) _(by glennmichael123)_
- **ci**: declare buddy-bot test dependency ([19763f2](https://github.com/craft-native/craft/commit/19763f2)) _(by glennmichael123)_
- **android**: flush targeted layout events ([f520a5f](https://github.com/craft-native/craft/commit/f520a5f)) _(by glennmichael123)_
- **android**: allow stopped native indicators ([fdce000](https://github.com/craft-native/craft/commit/fdce000)) _(by glennmichael123)_
- **native**: keep modal close without a handler inert ([c3cf7c3](https://github.com/craft-native/craft/commit/c3cf7c3)) _(by glennmichael123)_
- **native**: release modal touch capture on close ([e4c6992](https://github.com/craft-native/craft/commit/e4c6992)) _(by glennmichael123)_
- **native**: preserve modal close request lifecycle ([c7677ea](https://github.com/craft-native/craft/commit/c7677ea)) _(by glennmichael123)_
- **native**: use the full stx compiler pin ([650e588](https://github.com/craft-native/craft/commit/650e588)) _(by glennmichael123)_
- **ios**: constrain native screen roots to viewport ([a463780](https://github.com/craft-native/craft/commit/a463780)) _(by glennmichael123)_
- **native**: defer Android modal lifecycle events ([7147260](https://github.com/craft-native/craft/commit/7147260)) _(by glennmichael123)_
- **native**: honor modal visibility props across hosts ([fc1f25f](https://github.com/craft-native/craft/commit/fc1f25f)) _(by glennmichael123)_
- **native**: honor Android modal display mutations (#1992) ([d252c1d](https://github.com/craft-native/craft/commit/d252c1d)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: protect Android modal visibility (#1992) ([bff881a](https://github.com/craft-native/craft/commit/bff881a)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: honor Android modal visibility mutations (#1992) ([791281c](https://github.com/craft-native/craft/commit/791281c)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))

## 📚 Documentation

- **native**: describe shared flex line ABI ([aba3dcd](https://github.com/craft-native/craft/commit/aba3dcd)) _(by glennmichael123)_
- **native**: document fixture and ABI parity ([578b3c8](https://github.com/craft-native/craft/commit/578b3c8)) _(by glennmichael123)_
- **native**: clarify shared stx compiler ownership ([76e9fc2](https://github.com/craft-native/craft/commit/76e9fc2)) _(by glennmichael123)_
- **native**: document video primitive ([60579c3](https://github.com/craft-native/craft/commit/60579c3)) _(by glennmichael123)_

## 🧪 Tests

- **native**: cover stretched flex lines ([30829c9](https://github.com/craft-native/craft/commit/30829c9)) _(by glennmichael123)_
- **native**: make video fixture network free ([fcffd43](https://github.com/craft-native/craft/commit/fcffd43)) _(by glennmichael123)_
- **ci**: pin shared stx compiler ([fefde90](https://github.com/craft-native/craft/commit/fefde90)) _(by glennmichael123)_
- **native**: mount video in acceptance fixtures ([e63aeaf](https://github.com/craft-native/craft/commit/e63aeaf)) _(by glennmichael123)_
- **native**: verify SVG tree accessibility ([f6c7e7e](https://github.com/craft-native/craft/commit/f6c7e7e)) _(by glennmichael123)_
- **native**: cover space-between positions ([b4275c2](https://github.com/craft-native/craft/commit/b4275c2)) _(by glennmichael123)_
- **native**: cover shared justify positions ([8b92797](https://github.com/craft-native/craft/commit/8b92797)) _(by glennmichael123)_
- **native**: exercise audio context lifecycle ([c3f60b9](https://github.com/craft-native/craft/commit/c3f60b9)) _(by glennmichael123)_
- **native**: assert svg host mounting ([f2969ba](https://github.com/craft-native/craft/commit/f2969ba)) _(by glennmichael123)_
- **native**: cover svg primitives in navigation fixture ([c633e25](https://github.com/craft-native/craft/commit/c633e25)) _(by glennmichael123)_
- **android**: await activity indicator reconciliation ([bb0289d](https://github.com/craft-native/craft/commit/bb0289d)) _(by glennmichael123)_
- **android**: await native slider reconciliation ([d2dd13e](https://github.com/craft-native/craft/commit/d2dd13e)) _(by glennmichael123)_
- **android**: await native switch reconciliation ([2967030](https://github.com/craft-native/craft/commit/2967030)) _(by glennmichael123)_
- **native**: align numeric label parity ([4727375](https://github.com/craft-native/craft/commit/4727375)) _(by glennmichael123)_

## 🧹 Chores

- **native**: pin Craft to the handler-ordering fix ([bf1362e](https://github.com/craft-native/craft/commit/bf1362e)) _(by glennmichael123)_
- **native**: pin Craft to current stx compiler ([92231ac](https://github.com/craft-native/craft/commit/92231ac)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.139...v0.0.140)

## 🐛 Bug Fixes

- **ios**: gradients follow their view's size, and a styled text field draws no system box ([9ad3e48](https://github.com/craft-native/craft/commit/9ad3e48)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.138...v0.0.139)

## 🚀 Features

- **ios**: read heart-rate samples and sleep intervals from Apple Health ([1377336](https://github.com/craft-native/craft/commit/1377336)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.137...v0.0.138)

## 🐛 Bug Fixes

- **ios**: native bar buttons in the system's own fills and blue ([6aed18f](https://github.com/craft-native/craft/commit/6aed18f)) _(by Chris)_
- drop the node_modules links a worktree release committed ([78fc83c](https://github.com/craft-native/craft/commit/78fc83c)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.136...v0.0.137)

## 🚀 Features

- **zig**: sign in with Apple takes the page's nonce and answers with Apple's code ([93770aa](https://github.com/craft-native/craft/commit/93770aa)) _(by Chris)_
- **ios**: sign in with Apple hands back a code for the server, tied to a nonce ([068c485](https://github.com/craft-native/craft/commit/068c485)) _(by Chris)_
- **ios**: linear gradients on native screens ([3edff37](https://github.com/craft-native/craft/commit/3edff37)) _(by Chris)_
- **ios**: draw svg on native screens ([20b0397](https://github.com/craft-native/craft/commit/20b0397)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: native buttons keep the padding their style asks for ([2d90b61](https://github.com/craft-native/craft/commit/2d90b61)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.135...v0.0.136)

## 🐛 Bug Fixes

- **ios**: move the page to a native root's path after it reloaded above it ([f97d9f7](https://github.com/craft-native/craft/commit/f97d9f7)) _(by Chris)_
- **ios**: end the web view at the keyboard ([15c63b3](https://github.com/craft-native/craft/commit/15c63b3)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.134...v0.0.135)

## 🚀 Features

- **mobile**: screen brightness for pages that dim the backlight ([97eeb5d](https://github.com/craft-native/craft/commit/97eeb5d)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.133...v0.0.134)

## 🐛 Bug Fixes

- **ios**: keyboard covers the tab bar; unread badges keep their colour ([df05963](https://github.com/craft-native/craft/commit/df05963)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.132...v0.0.133)

## 🐛 Bug Fixes

- **ios**: draw account bar buttons as their own circles on iOS 26 ([6db8540](https://github.com/craft-native/craft/commit/6db8540)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.131...v0.0.132)

## 🐛 Bug Fixes

- **release**: resolve the Stacks CLI for signing credentials ([32fb1bc](https://github.com/craft-native/craft/commit/32fb1bc)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.130...v0.0.131)

## 🐛 Bug Fixes

- **deps**: build SDK releases with the patched Go compiler ([701fcc6](https://github.com/craft-native/craft/commit/701fcc6)) _(by Chris)_

## 🧪 Tests

- **ios**: cover a sticky header under a large title and grow patches ([af1ff79](https://github.com/craft-native/craft/commit/af1ff79)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.129...v0.0.130)

## 🚀 Features

- **native**: distribute wrapped flex lines ([192bfa8](https://github.com/craft-native/craft/commit/192bfa8)) _(by glennmichael123)_
- **android**: resolve native percentage lengths ([6bc8e09](https://github.com/craft-native/craft/commit/6bc8e09)) _(by glennmichael123)_
- **android**: add native screen fetch capability (#1992) ([931e811](https://github.com/craft-native/craft/commit/931e811)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))

## 🐛 Bug Fixes

- **ios**: retry a hybrid page stuck on the offline page behind a native screen ([3def809](https://github.com/craft-native/craft/commit/3def809)) _(by Chris)_
- **native**: suppress Android picker reconciliation events (#1992) ([1dfe46c](https://github.com/craft-native/craft/commit/1dfe46c)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: normalize Android switch boolean props (#1992) ([bd4d64f](https://github.com/craft-native/craft/commit/bd4d64f)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: restore intrinsic Android sizing after style removal (#1992) ([468ba5b](https://github.com/craft-native/craft/commit/468ba5b)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **android**: refresh targeted layout styles ([3550e88](https://github.com/craft-native/craft/commit/3550e88)) _(by glennmichael123)_
- **native**: expose initial Android color scheme ([e1dd737](https://github.com/craft-native/craft/commit/e1dd737)) _(by glennmichael123)_
- **native**: normalize raw text child metrics ([8c1b17f](https://github.com/craft-native/craft/commit/8c1b17f)) _(by glennmichael123)_
- **native**: align text intrinsic metrics ([35d5b95](https://github.com/craft-native/craft/commit/35d5b95)) _(by glennmichael123)_
- **native**: publish Android appearance changes ([83a661d](https://github.com/craft-native/craft/commit/83a661d)) _(by glennmichael123)_
- **native**: preserve button label casing ([8de493a](https://github.com/craft-native/craft/commit/8de493a)) _(by glennmichael123)_
- **native**: clamp negative flex growth ([3a7b517](https://github.com/craft-native/craft/commit/3a7b517)) _(by glennmichael123)_
- **native**: align flex shorthand basis across hosts ([6359ce4](https://github.com/craft-native/craft/commit/6359ce4)) _(by glennmichael123)_
- **native**: inherit parent alignment for auto align-self ([ee408fa](https://github.com/craft-native/craft/commit/ee408fa)) _(by glennmichael123)_
- **native**: correct pinned stx commit (#1992) ([f6ac120](https://github.com/craft-native/craft/commit/f6ac120)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **android**: add ScrollView refresh parity ([f146da3](https://github.com/craft-native/craft/commit/f146da3)) _(by glennmichael123)_
- **native**: preserve stopped indicator visibility ([b5cfc3f](https://github.com/craft-native/craft/commit/b5cfc3f)) _(by glennmichael123)_
- **native**: pin leaf-safe stx compiler (#1992) ([8133674](https://github.com/craft-native/craft/commit/8133674)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: honor modal display styles ([36b5ce4](https://github.com/craft-native/craft/commit/36b5ce4)) _(by glennmichael123)_
- **native**: deduplicate missing image errors ([6e92eb4](https://github.com/craft-native/craft/commit/6e92eb4)) _(by glennmichael123)_
- **native**: cancel modal animations on teardown ([1feb2e9](https://github.com/craft-native/craft/commit/1feb2e9)) _(by glennmichael123)_
- **native**: reconcile modal opacity updates ([b6e90ac](https://github.com/craft-native/craft/commit/b6e90ac)) _(by glennmichael123)_
- **native**: animate modal slide transitions ([f9c6f3a](https://github.com/craft-native/craft/commit/f9c6f3a)) _(by glennmichael123)_
- **native**: pin shared stx runtime compiler (#1992) ([53fed91](https://github.com/craft-native/craft/commit/53fed91)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: suppress initial picker changes ([cef6dcb](https://github.com/craft-native/craft/commit/cef6dcb)) _(by glennmichael123)_
- **android**: align default flex shrink behavior ([94a4b30](https://github.com/craft-native/craft/commit/94a4b30)) _(by glennmichael123)_
- **native**: make fixture style resets explicit ([ca0ab51](https://github.com/craft-native/craft/commit/ca0ab51)) _(by glennmichael123)_
- **native**: harden mobile tint and SDK tests ([a7afb1f](https://github.com/craft-native/craft/commit/a7afb1f)) _(by glennmichael123)_
- **native**: keep image and account controls portable ([5b3df62](https://github.com/craft-native/craft/commit/5b3df62)) _(by glennmichael123)_
- **native**: align navigation fixture with runtime ([d1dfd37](https://github.com/craft-native/craft/commit/d1dfd37)) _(by glennmichael123)_
- synchronize native account headers and unread controls ([b20ad33](https://github.com/craft-native/craft/commit/b20ad33)) _(by Chris)_

## ♻️ Code Refactoring

- **native**: use shared stx screen bindings (#1992) ([fd8763f](https://github.com/craft-native/craft/commit/fd8763f)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))

## 📚 Documentation

- **native**: align stx compiler guidance ([37edfc5](https://github.com/craft-native/craft/commit/37edfc5)) _(by glennmichael123)_
- **native**: describe wrapped layout parity ([69992c0](https://github.com/craft-native/craft/commit/69992c0)) _(by glennmichael123)_
- **native**: describe script lifecycle contract ([f8a3305](https://github.com/craft-native/craft/commit/f8a3305)) _(by glennmichael123)_

## 🧪 Tests

- **native**: align picker baseline assertions (#1992) ([c439515](https://github.com/craft-native/craft/commit/c439515)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: stabilize simulator control targeting (#1992) ([d73315c](https://github.com/craft-native/craft/commit/d73315c)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: cover ScrollView refresh fixtures ([78646e0](https://github.com/craft-native/craft/commit/78646e0)) _(by glennmichael123)_
- **native**: cover hidden activity indicator styles ([164663a](https://github.com/craft-native/craft/commit/164663a)) _(by glennmichael123)_
- **native**: cover hidden activity indicators ([730f6b9](https://github.com/craft-native/craft/commit/730f6b9)) _(by glennmichael123)_
- **native**: cover missing image source deduplication ([e8faa60](https://github.com/craft-native/craft/commit/e8faa60)) _(by glennmichael123)_
- **native**: cover modal opacity reconciliation ([68db9b5](https://github.com/craft-native/craft/commit/68db9b5)) _(by glennmichael123)_
- **native**: verify wrapped line distribution ([19351ee](https://github.com/craft-native/craft/commit/19351ee)) _(by glennmichael123)_
- **native**: document percentage layout parity ([4837c78](https://github.com/craft-native/craft/commit/4837c78)) _(by glennmichael123)_
- **native**: lock shared lifecycle bridge contract ([cc9fa52](https://github.com/craft-native/craft/commit/cc9fa52)) _(by glennmichael123)_
- **native**: exercise shared signal lifecycle (#1992) ([d82db4c](https://github.com/craft-native/craft/commit/d82db4c)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **android**: await native style mutations ([faa019c](https://github.com/craft-native/craft/commit/faa019c)) _(by glennmichael123)_
- **ios**: cover keyboard safe area updates ([db4859a](https://github.com/craft-native/craft/commit/db4859a)) _(by glennmichael123)_
- **ios**: cover native fetch validation ([b468e95](https://github.com/craft-native/craft/commit/b468e95)) _(by glennmichael123)_
- **android**: cover native fetch validation ([c524d74](https://github.com/craft-native/craft/commit/c524d74)) _(by glennmichael123)_
- **native**: cover reverse flex directions ([aab9040](https://github.com/craft-native/craft/commit/aab9040)) _(by glennmichael123)_

## 📦 Build System

- **native**: pin grid-style compiler (#1992) ([59f4807](https://github.com/craft-native/craft/commit/59f4807)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: pin false-prop compiler (#1992) ([f967b91](https://github.com/craft-native/craft/commit/f967b91)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))
- **native**: pin shared event compiler (#1992) ([9d323fb](https://github.com/craft-native/craft/commit/9d323fb)) _(by glennmichael123)_ ([#1992](https://github.com/craft-native/craft/issues/1992))

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.128...v0.0.129)

## 🐛 Bug Fixes

- resolve map types through the declared first-party dependency ([8b47f2f](https://github.com/craft-native/craft/commit/8b47f2f)) _(by Chris Breuer)_
- update iOS badges without changing notification authorization ([191b751](https://github.com/craft-native/craft/commit/191b751)) _(by Chris Breuer)_
- **native**: dispose replaced iOS screen runtime ([0bf2354](https://github.com/craft-native/craft/commit/0bf2354)) _(by glennmichael123)_
- **ios**: dispose replaced native screen runtime ([2745dbf](https://github.com/craft-native/craft/commit/2745dbf)) _(by glennmichael123)_
- **native**: accept shared lifecycle bundle marker ([5a024d2](https://github.com/craft-native/craft/commit/5a024d2)) _(by glennmichael123)_
- **native**: merge incremental node patches ([73caef2](https://github.com/craft-native/craft/commit/73caef2)) _(by glennmichael123)_
- **native**: keep lifecycle bundle guard compatible ([9d59529](https://github.com/craft-native/craft/commit/9d59529)) _(by glennmichael123)_
- **native**: dispose screen runtimes on navigation teardown ([994fd89](https://github.com/craft-native/craft/commit/994fd89)) _(by glennmichael123)_
- **native**: stabilize disabled long press navigation ([55e710f](https://github.com/craft-native/craft/commit/55e710f)) _(by glennmichael123)_
- **native**: preserve disabled pressable state ([d686a88](https://github.com/craft-native/craft/commit/d686a88)) _(by glennmichael123)_
- **native**: make pressables programmatically clickable ([80644cd](https://github.com/craft-native/craft/commit/80644cd)) _(by glennmichael123)_
- **ios**: contain native JavaScript exceptions ([893dbf8](https://github.com/craft-native/craft/commit/893dbf8)) _(by glennmichael123)_
- **ci**: use portable mobile diagnostics watchdog ([19c1930](https://github.com/craft-native/craft/commit/19c1930)) _(by glennmichael123)_
- **ci**: bound simulator diagnostics ([f294f72](https://github.com/craft-native/craft/commit/f294f72)) _(by glennmichael123)_
- **ci**: bound emulator diagnostics ([077a8f7](https://github.com/craft-native/craft/commit/077a8f7)) _(by glennmichael123)_

## 🧪 Tests

- **native**: prove keyed list focus retention ([4bb33c3](https://github.com/craft-native/craft/commit/4bb33c3)) _(by glennmichael123)_
- **native**: stabilize shared navigation fixture runtime ([44ef8fe](https://github.com/craft-native/craft/commit/44ef8fe)) _(by glennmichael123)_
- **native**: cover Android navigation lifecycle ([43948f8](https://github.com/craft-native/craft/commit/43948f8)) _(by glennmichael123)_
- **native**: stabilize navigation fixture assertions ([229a9dd](https://github.com/craft-native/craft/commit/229a9dd)) _(by glennmichael123)_
- **native**: add navigation lifecycle fixtures ([1d28304](https://github.com/craft-native/craft/commit/1d28304)) _(by glennmichael123)_
- **native**: verify shared lifecycle bundle ([8420f9d](https://github.com/craft-native/craft/commit/8420f9d)) _(by glennmichael123)_
- **native**: stabilize mobile fixture toggles ([4825b41](https://github.com/craft-native/craft/commit/4825b41)) _(by glennmichael123)_
- **native**: stabilize long press and outer scrolling ([cbb1fa1](https://github.com/craft-native/craft/commit/cbb1fa1)) _(by glennmichael123)_
- **native**: harden mobile gesture timing ([b828979](https://github.com/craft-native/craft/commit/b828979)) _(by glennmichael123)_
- **native**: stabilize mobile fixture scrolling ([9161d9e](https://github.com/craft-native/craft/commit/9161d9e)) _(by glennmichael123)_
- **native**: stabilize mobile navigation fixtures ([702d338](https://github.com/craft-native/craft/commit/702d338)) _(by glennmichael123)_
- **android**: attach native list fixture to activity ([dc172b2](https://github.com/craft-native/craft/commit/dc172b2)) _(by glennmichael123)_
- **ci**: preserve mobile runner diagnostics ([7234854](https://github.com/craft-native/craft/commit/7234854)) _(by glennmichael123)_

## Contributors

- _Chris Breuer_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.127...v0.0.128)

## 🚀 Features

- **ios**: a native screen's bar button can be a picture, drawn round like an account button ([8219337](https://github.com/craft-native/craft/commit/8219337)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.126...v0.0.127)

## 🐛 Bug Fixes

- **ios**: the page's Back link at a native screen's entry goes back to it ([ac16c36](https://github.com/craft-native/craft/commit/ac16c36)) _(by Chris)_
- **ios**: a redirect to a native path takes the page there too ([94571f4](https://github.com/craft-native/craft/commit/94571f4)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.125...v0.0.126)

## 🚀 Features

- **ios**: sticky headers and scroll targets for native scroll views ([743d616](https://github.com/craft-native/craft/commit/743d616)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: a hybrid tab's native root keeps the bar it asked for, and native screens get setInterval ([ef950cb](https://github.com/craft-native/craft/commit/ef950cb)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.124...v0.0.125)

## 🚀 Features

- **ios**: web plus native screens in one app ([4efabb6](https://github.com/craft-native/craft/commit/4efabb6)) _(by Chris)_
- **mobile**: snapshots and hybrid navigation for native screens ([d672c7a](https://github.com/craft-native/craft/commit/d672c7a)) _(by Chris)_
- **ios**: native screens lay out with flexbox and read their first frame synchronously ([b370456](https://github.com/craft-native/craft/commit/b370456)) _(by Chris)_
- **native**: add flat list refresh controls ([6300d42](https://github.com/craft-native/craft/commit/6300d42)) _(by glennmichael123)_
- **android**: add native flat list refresh host ([0b4f142](https://github.com/craft-native/craft/commit/0b4f142)) _(by glennmichael123)_
- **native**: emit press lifecycle callbacks ([d702f30](https://github.com/craft-native/craft/commit/d702f30)) _(by glennmichael123)_
- **native**: honor keyboard tap persistence ([d2f8f1b](https://github.com/craft-native/craft/commit/d2f8f1b)) _(by glennmichael123)_
- **native**: support pressable primitive containers ([131396e](https://github.com/craft-native/craft/commit/131396e)) _(by glennmichael123)_
- **native**: add modal lifecycle events ([51589ce](https://github.com/craft-native/craft/commit/51589ce)) _(by glennmichael123)_
- **native**: render parent-scoped modal controls ([fd19ffb](https://github.com/craft-native/craft/commit/fd19ffb)) _(by glennmichael123)_
- **native**: render picker controls on both hosts ([e783aa6](https://github.com/craft-native/craft/commit/e783aa6)) _(by glennmichael123)_
- **ios**: fetch and timers for native screens ([2002006](https://github.com/craft-native/craft/commit/2002006)) _(by Chris)_

## 🐛 Bug Fixes

- **native**: stabilize mobile reconciliation fixtures ([1d5d3bc](https://github.com/craft-native/craft/commit/1d5d3bc)) _(by glennmichael123)_
- **ci**: resolve external stx dependencies with pantry bun ([06f7350](https://github.com/craft-native/craft/commit/06f7350)) _(by glennmichael123)_
- **ios**: escape the backticks in the CLI's --native-bundle help ([9c88be1](https://github.com/craft-native/craft/commit/9c88be1)) _(by Chris)_
- **ci**: pin mobile compiler to lockfile release ([b8af55c](https://github.com/craft-native/craft/commit/b8af55c)) _(by glennmichael123)_
- **ios**: send background work events by name at their call sites ([09f7574](https://github.com/craft-native/craft/commit/09f7574)) _(by Chris)_
- **ios**: Zig validates every stored config key Swift decodes ([45a7d37](https://github.com/craft-native/craft/commit/45a7d37)) _(by Chris)_
- **native**: repair iOS fixture initialization and props ([dac7d21](https://github.com/craft-native/craft/commit/dac7d21)) _(by glennmichael123)_
- **ios**: a hybrid app's swipe back, tabs and pushes, as tried on the simulator ([938e849](https://github.com/craft-native/craft/commit/938e849)) _(by Chris)_
- **ios**: build the native modal on Xcode 27 and settle three renderer tests ([aa620bd](https://github.com/craft-native/craft/commit/aa620bd)) _(by Chris)_
- **native**: repair mobile fixture compilation ([dba0c22](https://github.com/craft-native/craft/commit/dba0c22)) _(by glennmichael123)_
- **native**: compile generated mobile renderers ([9e5891c](https://github.com/craft-native/craft/commit/9e5891c)) _(by glennmichael123)_
- **ios**: release flat list refresh handlers ([77ce467](https://github.com/craft-native/craft/commit/77ce467)) _(by glennmichael123)_
- **android**: release refresh list handlers ([ccde8eb](https://github.com/craft-native/craft/commit/ccde8eb)) _(by glennmichael123)_
- **android**: reset refresh state on detach ([17c94c6](https://github.com/craft-native/craft/commit/17c94c6)) _(by glennmichael123)_
- **native**: honor flat list content padding ([69aeb76](https://github.com/craft-native/craft/commit/69aeb76)) _(by glennmichael123)_
- **native**: honor scroll content container styles ([cee06a3](https://github.com/craft-native/craft/commit/cee06a3)) _(by glennmichael123)_
- **ios**: resize native screens around keyboard ([43d9849](https://github.com/craft-native/craft/commit/43d9849)) _(by glennmichael123)_
- **ios**: exclude modal overlays from flow measurement ([8470251](https://github.com/craft-native/craft/commit/8470251)) _(by glennmichael123)_
- **android**: refresh layout after inset changes ([aaf7b7f](https://github.com/craft-native/craft/commit/aaf7b7f)) _(by glennmichael123)_
- **native**: match pressable opacity feedback ([f17cab1](https://github.com/craft-native/craft/commit/f17cab1)) _(by glennmichael123)_
- **native**: make modal controls cover their parent ([8c8b2f1](https://github.com/craft-native/craft/commit/8c8b2f1)) _(by glennmichael123)_
- **ios**: keep native containers touchable without a press handler of their own ([f23c03d](https://github.com/craft-native/craft/commit/f23c03d)) _(by Chris)_

## 📚 Documentation

- **native**: document keyboard tap persistence ([3fdf2d9](https://github.com/craft-native/craft/commit/3fdf2d9)) _(by glennmichael123)_
- **native**: describe keyboard layout measurement ([9c8347b](https://github.com/craft-native/craft/commit/9c8347b)) _(by glennmichael123)_
- **native**: document pressable primitive parity ([130a4a4](https://github.com/craft-native/craft/commit/130a4a4)) _(by glennmichael123)_
- **native**: document modal lifecycle contract ([9c36da1](https://github.com/craft-native/craft/commit/9c36da1)) _(by glennmichael123)_
- **native**: align platform primitive inventories ([884ea50](https://github.com/craft-native/craft/commit/884ea50)) _(by glennmichael123)_

## 🧪 Tests

- **ci**: expect the stx compiler pin mobile-e2e now uses ([6b25827](https://github.com/craft-native/craft/commit/6b25827)) _(by Chris)_
- **ios**: clear the page script's timers when each test ends ([327c552](https://github.com/craft-native/craft/commit/327c552)) _(by Chris)_
- **typescript**: run the CJS bundle under Bun where Node is not installed ([171bf2e](https://github.com/craft-native/craft/commit/171bf2e)) _(by Chris)_
- **native**: check the iOS flexbox engine for bounds, margins and list sizing ([fcbc650](https://github.com/craft-native/craft/commit/fcbc650)) _(by Chris)_
- **ios**: count the dispatcher's own __craftReady as handled ([4ecaaa3](https://github.com/craft-native/craft/commit/4ecaaa3)) _(by Chris)_
- **ios**: cover native screen layout and host functions on the simulator ([86dc44b](https://github.com/craft-native/craft/commit/86dc44b)) _(by Chris)_
- **native**: exercise flat list refresh gestures ([9586bcf](https://github.com/craft-native/craft/commit/9586bcf)) _(by glennmichael123)_
- **native**: exercise iOS refresh control ([a3f7acf](https://github.com/craft-native/craft/commit/a3f7acf)) _(by glennmichael123)_
- **native**: cover flat list refresh state ([2334961](https://github.com/craft-native/craft/commit/2334961)) _(by glennmichael123)_
- **native**: cover press lifecycle callbacks ([a960e2f](https://github.com/craft-native/craft/commit/a960e2f)) _(by glennmichael123)_
- **native**: cover flat list content padding ([1dae7da](https://github.com/craft-native/craft/commit/1dae7da)) _(by glennmichael123)_
- **native**: cover scroll content padding ([2d6ff18](https://github.com/craft-native/craft/commit/2d6ff18)) _(by glennmichael123)_
- **native**: cover pressable fixture parity ([8e67cc7](https://github.com/craft-native/craft/commit/8e67cc7)) _(by glennmichael123)_
- **native**: verify modal lifecycle fixtures ([52a1da5](https://github.com/craft-native/craft/commit/52a1da5)) _(by glennmichael123)_
- **native**: lock modal generator output ([b643ac9](https://github.com/craft-native/craft/commit/b643ac9)) _(by glennmichael123)_
- **native**: cover modal navigation fixtures ([ec89aa6](https://github.com/craft-native/craft/commit/ec89aa6)) _(by glennmichael123)_
- **native**: align picker generator fixtures ([3363d7d](https://github.com/craft-native/craft/commit/3363d7d)) _(by glennmichael123)_
- **native**: exercise picker fixture parity ([ffba42b](https://github.com/craft-native/craft/commit/ffba42b)) _(by glennmichael123)_
- **native**: lock lifecycle fallback teardown ([b8efe29](https://github.com/craft-native/craft/commit/b8efe29)) _(by glennmichael123)_
- **native**: cover slider renderer parity ([47cb9bc](https://github.com/craft-native/craft/commit/47cb9bc)) _(by glennmichael123)_
- **native**: lock FlatList scroll payload parity ([6ff1e51](https://github.com/craft-native/craft/commit/6ff1e51)) _(by glennmichael123)_

## 🧹 Chores

- **native**: compile native screens with `stx native compile` ([ed26283](https://github.com/craft-native/craft/commit/ed26283)) _(by Chris)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.123...v0.0.124)

## 🚀 Features

- **mobile**: type and wrap the new iOS native APIs ([e3e8238](https://github.com/craft-native/craft/commit/e3e8238)) _(by Chris)_
- **ios**: give the page background time for silent pushes and refreshes ([973a4bb](https://github.com/craft-native/craft/commit/973a4bb)) _(by Chris)_
- **ios**: recover a dead page on a budget and keep the person's place ([9cd0009](https://github.com/craft-native/craft/commit/9cd0009)) _(by Chris)_
- **ios**: tell the page the text size and motion settings ([9405cb8](https://github.com/craft-native/craft/commit/9405cb8)) _(by Chris)_
- **ios**: make the web view feel like an app ([4d05272](https://github.com/craft-native/craft/commit/4d05272)) _(by Chris)_
- **ios**: drive native dialogs, menus, browser and chrome from the page ([eec4665](https://github.com/craft-native/craft/commit/eec4665)) _(by Chris)_
- **ios**: give the web view a UI delegate ([e5437df](https://github.com/craft-native/craft/commit/e5437df)) _(by Chris)_
- **ios**: cap the splash at first paint and replace the placeholder with an offline page ([b68b860](https://github.com/craft-native/craft/commit/b68b860)) _(by Chris)_
- **ios**: install the bridge at document start ([f86041b](https://github.com/craft-native/craft/commit/f86041b)) _(by Chris)_
- **ios**: play each haptic on its own generator, kept warm ([290e063](https://github.com/craft-native/craft/commit/290e063)) _(by Chris)_
- **android**: honor configured appearance ([a9ea34c](https://github.com/craft-native/craft/commit/a9ea34c)) _(by glennmichael123)_
- **native**: forward flat list scroll events ([26e2e2e](https://github.com/craft-native/craft/commit/26e2e2e)) _(by glennmichael123)_
- **native**: expose scroll momentum events ([9263ae2](https://github.com/craft-native/craft/commit/9263ae2)) _(by glennmichael123)_
- **native**: support scroll view paging ([674c202](https://github.com/craft-native/craft/commit/674c202)) _(by glennmichael123)_
- **native**: expose image alt accessibility ([b6ae17b](https://github.com/craft-native/craft/commit/b6ae17b)) _(by glennmichael123)_
- **native**: align scroll bounce behavior ([f300e4c](https://github.com/craft-native/craft/commit/f300e4c)) _(by glennmichael123)_
- **native**: support text input defaults ([bcdecb6](https://github.com/craft-native/craft/commit/bcdecb6)) _(by glennmichael123)_
- **native**: support text truncation props ([05ece0f](https://github.com/craft-native/craft/commit/05ece0f)) _(by glennmichael123)_
- **native**: support long press handlers ([088ed61](https://github.com/craft-native/craft/commit/088ed61)) _(by glennmichael123)_
- **native**: dismiss keyboard from flat lists ([94aad0c](https://github.com/craft-native/craft/commit/94aad0c)) _(by glennmichael123)_
- **native**: support scroll keyboard dismissal ([987d0dd](https://github.com/craft-native/craft/commit/987d0dd)) _(by glennmichael123)_
- **native**: make safe area containers explicit ([11a7079](https://github.com/craft-native/craft/commit/11a7079)) _(by glennmichael123)_
- **native**: distribute flex layout space ([9e9086c](https://github.com/craft-native/craft/commit/9e9086c)) _(by glennmichael123)_
- **native**: add image lifecycle events ([0447a2a](https://github.com/craft-native/craft/commit/0447a2a)) _(by glennmichael123)_
- **native**: style multiline text inputs ([40de4b8](https://github.com/craft-native/craft/commit/40de4b8)) _(by glennmichael123)_
- **native**: add multiline text input parity ([fb2e33a](https://github.com/craft-native/craft/commit/fb2e33a)) _(by glennmichael123)_
- **native**: align text input limits and colors ([1b7bc33](https://github.com/craft-native/craft/commit/1b7bc33)) _(by glennmichael123)_
- **native**: support switch tint props ([0f6508b](https://github.com/craft-native/craft/commit/0f6508b)) _(by glennmichael123)_
- **native**: complete slider control parity ([216be42](https://github.com/craft-native/craft/commit/216be42)) _(by glennmichael123)_
- **native**: add activity indicator controls ([84af916](https://github.com/craft-native/craft/commit/84af916)) _(by glennmichael123)_
- **native**: emit responsive layout measurements ([aed1222](https://github.com/craft-native/craft/commit/aed1222)) _(by glennmichael123)_
- **native**: add native slider controls ([495c3c2](https://github.com/craft-native/craft/commit/495c3c2)) _(by glennmichael123)_
- **native**: support Android night backgrounds ([2bd1f4e](https://github.com/craft-native/craft/commit/2bd1f4e)) _(by glennmichael123)_
- **native**: add native switch controls ([d0bb7ea](https://github.com/craft-native/craft/commit/d0bb7ea)) _(by glennmichael123)_
- **native**: add native link controls ([238032b](https://github.com/craft-native/craft/commit/238032b)) _(by glennmichael123)_
- **native**: add cross-platform grid layout ([b738cf7](https://github.com/craft-native/craft/commit/b738cf7)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: compile the native list and screen again, and record the new Swift actions ([53d5b57](https://github.com/craft-native/craft/commit/53d5b57)) _(by Chris)_
- **ios**: show the offline page in apps with app-bound domains ([a4b425d](https://github.com/craft-native/craft/commit/a4b425d)) _(by Chris)_
- **ios**: open the system context menu and pin the viewport first ([75d3873](https://github.com/craft-native/craft/commit/75d3873)) _(by Chris)_
- **ios**: preserve image resize mode fallbacks ([992846e](https://github.com/craft-native/craft/commit/992846e)) _(by glennmichael123)_
- **android**: support justified text alignment ([72e522b](https://github.com/craft-native/craft/commit/72e522b)) _(by glennmichael123)_
- **ios**: align capitalize text transform ([1f1e46b](https://github.com/craft-native/craft/commit/1f1e46b)) _(by glennmichael123)_
- **native**: align default text metrics ([0b1d8ba](https://github.com/craft-native/craft/commit/0b1d8ba)) _(by glennmichael123)_
- **ios**: include text in input focus events ([5cc633f](https://github.com/craft-native/craft/commit/5cc633f)) _(by glennmichael123)_
- **android**: normalize nullable layout styles ([c31d28a](https://github.com/craft-native/craft/commit/c31d28a)) _(by glennmichael123)_
- **android**: align scroll bounce axes ([b1ae725](https://github.com/craft-native/craft/commit/b1ae725)) _(by glennmichael123)_
- **android**: honor null list thresholds ([1cb28d8](https://github.com/craft-native/craft/commit/1cb28d8)) _(by glennmichael123)_
- **android**: preserve nullable control props ([00db3d9](https://github.com/craft-native/craft/commit/00db3d9)) _(by glennmichael123)_
- **android**: clear null backgrounds ([6631715](https://github.com/craft-native/craft/commit/6631715)) _(by glennmichael123)_
- **android**: honor link color props ([3b89b3e](https://github.com/craft-native/craft/commit/3b89b3e)) _(by glennmichael123)_
- **android**: preserve optional grid tracks ([2fa2e89](https://github.com/craft-native/craft/commit/2fa2e89)) _(by glennmichael123)_
- **android**: keep null dimensions intrinsic ([a60730c](https://github.com/craft-native/craft/commit/a60730c)) _(by glennmichael123)_
- **android**: preserve null layout values ([72d88d9](https://github.com/craft-native/craft/commit/72d88d9)) _(by glennmichael123)_
- **android**: snap initial slider values ([b100368](https://github.com/craft-native/craft/commit/b100368)) _(by glennmichael123)_
- **android**: refresh FlatList holder sizing ([66b17d7](https://github.com/craft-native/craft/commit/66b17d7)) _(by glennmichael123)_
- **android**: clear recycled input identities ([bdf9429](https://github.com/craft-native/craft/commit/bdf9429)) _(by glennmichael123)_
- **native**: preserve Android image accessibility labels ([39abc83](https://github.com/craft-native/craft/commit/39abc83)) _(by glennmichael123)_
- **native**: snap Android sliders to steps ([f882361](https://github.com/craft-native/craft/commit/f882361)) _(by glennmichael123)_
- **native**: align TextInput keyboard types ([59d9f3c](https://github.com/craft-native/craft/commit/59d9f3c)) _(by glennmichael123)_
- **native**: clear recycled input suppression ([7fcd9b3](https://github.com/craft-native/craft/commit/7fcd9b3)) _(by glennmichael123)_
- **native**: suppress controlled Android input events ([ad37240](https://github.com/craft-native/craft/commit/ad37240)) _(by glennmichael123)_
- **native**: align iOS event alias fallback ([e746bc9](https://github.com/craft-native/craft/commit/e746bc9)) _(by glennmichael123)_
- **native**: filter blank iOS list handlers ([b131e59](https://github.com/craft-native/craft/commit/b131e59)) _(by glennmichael123)_
- **native**: normalize iOS control handlers ([827f599](https://github.com/craft-native/craft/commit/827f599)) _(by glennmichael123)_
- **native**: ignore blank iOS press handlers ([3ad5f5f](https://github.com/craft-native/craft/commit/3ad5f5f)) _(by glennmichael123)_
- **native**: preserve Android text accessibility ([389631a](https://github.com/craft-native/craft/commit/389631a)) _(by glennmichael123)_
- **native**: disable long press accessibility ([a92dacc](https://github.com/craft-native/craft/commit/a92dacc)) _(by glennmichael123)_
- **native**: enable iOS long press views ([73807fe](https://github.com/craft-native/craft/commit/73807fe)) _(by glennmichael123)_
- **native**: preserve Android input selection ([3bb1209](https://github.com/craft-native/craft/commit/3bb1209)) _(by glennmichael123)_
- **native**: retain recycled iOS input drafts ([456daaa](https://github.com/craft-native/craft/commit/456daaa)) _(by glennmichael123)_
- **native**: preserve iOS input drafts ([1106dc7](https://github.com/craft-native/craft/commit/1106dc7)) _(by glennmichael123)_
- **native**: refresh retained iOS themes ([588dd9a](https://github.com/craft-native/craft/commit/588dd9a)) _(by glennmichael123)_
- **native**: refresh retained route themes ([3f7fa57](https://github.com/craft-native/craft/commit/3f7fa57)) _(by glennmichael123)_
- **native**: release replaced list rows ([963f9b2](https://github.com/craft-native/craft/commit/963f9b2)) _(by glennmichael123)_
- **native**: guard nullable input reuse ([ebce391](https://github.com/craft-native/craft/commit/ebce391)) _(by glennmichael123)_
- **native**: recreate changed text inputs ([9f59ed5](https://github.com/craft-native/craft/commit/9f59ed5)) _(by glennmichael123)_
- **native**: recreate changed action controls ([397b437](https://github.com/craft-native/craft/commit/397b437)) _(by glennmichael123)_
- **native**: defer list theme refreshes ([148ffea](https://github.com/craft-native/craft/commit/148ffea)) _(by glennmichael123)_
- **native**: report recycled row layouts ([deab9a7](https://github.com/craft-native/craft/commit/deab9a7)) _(by glennmichael123)_
- **native**: emit android flatlist layouts ([d6876b3](https://github.com/craft-native/craft/commit/d6876b3)) _(by glennmichael123)_
- **native**: report flatlist row layouts ([4410370](https://github.com/craft-native/craft/commit/4410370)) _(by glennmichael123)_
- **native**: refresh virtualized row themes ([2ff9221](https://github.com/craft-native/craft/commit/2ff9221)) _(by glennmichael123)_
- **native**: clamp flex sizes to bounds ([d6a8e2b](https://github.com/craft-native/craft/commit/d6a8e2b)) _(by glennmichael123)_
- **native**: deduplicate android image errors ([05936b9](https://github.com/craft-native/craft/commit/05936b9)) _(by glennmichael123)_
- **native**: restore generic accessibility pressables ([dad50cc](https://github.com/craft-native/craft/commit/dad50cc)) _(by glennmichael123)_
- **native**: align ios image error accessibility ([e2064cc](https://github.com/craft-native/craft/commit/e2064cc)) _(by glennmichael123)_
- **native**: preserve ios image errors ([9d2bc25](https://github.com/craft-native/craft/commit/9d2bc25)) _(by glennmichael123)_
- **native**: reset list pagination signatures ([778d70a](https://github.com/craft-native/craft/commit/778d70a)) _(by glennmichael123)_
- **native**: separate text input end editing ([3d71390](https://github.com/craft-native/craft/commit/3d71390)) _(by glennmichael123)_
- **native**: apply bounce settings to lists ([851377a](https://github.com/craft-native/craft/commit/851377a)) _(by glennmichael123)_
- **native**: honor button color props ([64d62dc](https://github.com/craft-native/craft/commit/64d62dc)) _(by glennmichael123)_
- **native**: align activity indicators ([9806f8f](https://github.com/craft-native/craft/commit/9806f8f)) _(by glennmichael123)_
- **native**: report android disabled controls ([e1af975](https://github.com/craft-native/craft/commit/e1af975)) _(by glennmichael123)_
- **native**: preserve android autofocus state ([95b66a8](https://github.com/craft-native/craft/commit/95b66a8)) _(by glennmichael123)_
- **native**: align multiline input traits ([546f8ea](https://github.com/craft-native/craft/commit/546f8ea)) _(by glennmichael123)_
- **native**: submit multiline ios inputs ([aaf714a](https://github.com/craft-native/craft/commit/aaf714a)) _(by glennmichael123)_
- **native**: disable ios press targets accessibly ([413b230](https://github.com/craft-native/craft/commit/413b230)) _(by glennmichael123)_
- **native**: honor accessibility disabled state ([af36cd7](https://github.com/craft-native/craft/commit/af36cd7)) _(by glennmichael123)_
- **native**: enable ios generic press targets ([f9a021d](https://github.com/craft-native/craft/commit/f9a021d)) _(by glennmichael123)_
- **native**: expose android accessibility hints ([d77eeb2](https://github.com/craft-native/craft/commit/d77eeb2)) _(by glennmichael123)_
- **native**: preserve text input accessibility values ([7faa070](https://github.com/craft-native/craft/commit/7faa070)) _(by glennmichael123)_
- **native**: reset accessibility metadata ([0a7d4e8](https://github.com/craft-native/craft/commit/0a7d4e8)) _(by glennmichael123)_
- **native**: align ios input text styles ([86bac31](https://github.com/craft-native/craft/commit/86bac31)) _(by glennmichael123)_
- **native**: align ios action text styles ([22b05e4](https://github.com/craft-native/craft/commit/22b05e4)) _(by glennmichael123)_
- **native**: map elevation to ios shadows ([07a0618](https://github.com/craft-native/craft/commit/07a0618)) _(by glennmichael123)_
- **native**: align android margin placement ([cdb21b7](https://github.com/craft-native/craft/commit/cdb21b7)) _(by glennmichael123)_
- **native**: align ios margins with android layout ([1ab0b91](https://github.com/craft-native/craft/commit/1ab0b91)) _(by glennmichael123)_
- **native**: refresh android input theme defaults ([2829230](https://github.com/craft-native/craft/commit/2829230)) _(by glennmichael123)_
- **native**: restore android default backgrounds ([16d62c1](https://github.com/craft-native/craft/commit/16d62c1)) _(by glennmichael123)_
- **native**: apply text transforms to ios actions ([4c13676](https://github.com/craft-native/craft/commit/4c13676)) _(by glennmichael123)_
- **native**: honor reverse flex scroll direction ([ff0d46b](https://github.com/craft-native/craft/commit/ff0d46b)) _(by glennmichael123)_
- **native**: measure horizontal list rows intrinsically ([fabb09d](https://github.com/craft-native/craft/commit/fabb09d)) _(by glennmichael123)_
- **native**: equalize intrinsic grid tracks ([98ab0c0](https://github.com/craft-native/craft/commit/98ab0c0)) _(by glennmichael123)_
- **native**: align wrapped flex gaps ([2cb0fb9](https://github.com/craft-native/craft/commit/2cb0fb9)) _(by glennmichael123)_
- **native**: refresh ios trait controls ([cc462c1](https://github.com/craft-native/craft/commit/cc462c1)) _(by glennmichael123)_
- **native**: refresh android theme changes ([6f01d2b](https://github.com/craft-native/craft/commit/6f01d2b)) _(by glennmichael123)_
- **native**: reset input theme colors ([f1c6417](https://github.com/craft-native/craft/commit/f1c6417)) _(by glennmichael123)_
- **native**: reset dynamic control styles ([e84e270](https://github.com/craft-native/craft/commit/e84e270)) _(by glennmichael123)_
- **native**: align text input styling ([6d62c01](https://github.com/craft-native/craft/commit/6d62c01)) _(by glennmichael123)_
- **native**: size horizontal list rows ([4a600cf](https://github.com/craft-native/craft/commit/4a600cf)) _(by glennmichael123)_
- **native**: align button text styling ([58ac63a](https://github.com/craft-native/craft/commit/58ac63a)) _(by glennmichael123)_
- **native**: apply image tint parity ([94bb42b](https://github.com/craft-native/craft/commit/94bb42b)) _(by glennmichael123)_
- **native**: preserve reverse scroll direction ([db7ad5b](https://github.com/craft-native/craft/commit/db7ad5b)) _(by glennmichael123)_
- **native**: align intrinsic grid measurement ([a5f0b5f](https://github.com/craft-native/craft/commit/a5f0b5f)) _(by glennmichael123)_
- **native**: honor disabled button props ([14d2e2a](https://github.com/craft-native/craft/commit/14d2e2a)) _(by glennmichael123)_
- **native**: compile Android grid rows ([07a2f31](https://github.com/craft-native/craft/commit/07a2f31)) _(by glennmichael123)_
- **native**: apply Android safe area insets ([02f8ed8](https://github.com/craft-native/craft/commit/02f8ed8)) _(by glennmichael123)_
- **native**: refresh iOS appearance traits ([6c18727](https://github.com/craft-native/craft/commit/6c18727)) _(by glennmichael123)_
- **ios**: place mobile test targets before schemes ([ae3e333](https://github.com/craft-native/craft/commit/ae3e333)) _(by glennmichael123)_
- **ios**: type tab bar layout events ([40e8655](https://github.com/craft-native/craft/commit/40e8655)) _(by glennmichael123)_
- **ios**: gate liquid glass by compiler version ([b9d6c20](https://github.com/craft-native/craft/commit/b9d6c20)) _(by glennmichael123)_
- **ios**: include native fixtures in test schemes ([0a3ae87](https://github.com/craft-native/craft/commit/0a3ae87)) _(by glennmichael123)_
- **ios**: keep native test targets out of schemes ([88e8b0b](https://github.com/craft-native/craft/commit/88e8b0b)) _(by glennmichael123)_
- **ios**: anchor conformance dispatcher scan ([9db1324](https://github.com/craft-native/craft/commit/9db1324)) _(by glennmichael123)_

## ♻️ Code Refactoring

- **native**: centralize theme refresh ([8111b70](https://github.com/craft-native/craft/commit/8111b70)) _(by glennmichael123)_

## 📚 Documentation

- **native**: describe appearance parity ([f975cc8](https://github.com/craft-native/craft/commit/f975cc8)) _(by glennmichael123)_
- **native**: document virtualized row layouts ([d29ccce](https://github.com/craft-native/craft/commit/d29ccce)) _(by glennmichael123)_
- **native**: align renderer contract ([42919cd](https://github.com/craft-native/craft/commit/42919cd)) _(by glennmichael123)_
- **native**: exercise scroll keyboard dismissal ([442180a](https://github.com/craft-native/craft/commit/442180a)) _(by glennmichael123)_
- **native**: document flex space distribution ([233a94a](https://github.com/craft-native/craft/commit/233a94a)) _(by glennmichael123)_
- **native**: document image lifecycle events ([2a92d8a](https://github.com/craft-native/craft/commit/2a92d8a)) _(by glennmichael123)_
- **native**: document multiline text inputs ([411520c](https://github.com/craft-native/craft/commit/411520c)) _(by glennmichael123)_
- **native**: document text input styling ([6fa836a](https://github.com/craft-native/craft/commit/6fa836a)) _(by glennmichael123)_
- **native**: document switch and slider styling ([ef24805](https://github.com/craft-native/craft/commit/ef24805)) _(by glennmichael123)_
- **native**: document activity indicators ([52cba23](https://github.com/craft-native/craft/commit/52cba23)) _(by glennmichael123)_
- **native**: document layout measurement events ([f15d5d6](https://github.com/craft-native/craft/commit/f15d5d6)) _(by glennmichael123)_

## 🧪 Tests

- **native**: cover justified text fixtures ([19b7aa1](https://github.com/craft-native/craft/commit/19b7aa1)) _(by glennmichael123)_
- **native**: cover text input focus payloads ([082ce5c](https://github.com/craft-native/craft/commit/082ce5c)) _(by glennmichael123)_
- **native**: cover null intrinsic dimensions ([b9df4d6](https://github.com/craft-native/craft/commit/b9df4d6)) _(by glennmichael123)_
- **native**: cover image source recovery ([ca10e93](https://github.com/craft-native/craft/commit/ca10e93)) _(by glennmichael123)_
- **ios**: support fixture preparation without simulators ([922586f](https://github.com/craft-native/craft/commit/922586f)) _(by glennmichael123)_
- **native**: cover accessibility parity ([9bb4ee6](https://github.com/craft-native/craft/commit/9bb4ee6)) _(by glennmichael123)_
- **native**: cover input mode transitions ([44ec43c](https://github.com/craft-native/craft/commit/44ec43c)) _(by glennmichael123)_
- **native**: stabilize recycled row assertions ([41b3cc7](https://github.com/craft-native/craft/commit/41b3cc7)) _(by glennmichael123)_
- **native**: keep image errors stable ([3ca42aa](https://github.com/craft-native/craft/commit/3ca42aa)) _(by glennmichael123)_
- **native**: cover pressable accessibility recovery ([5f51173](https://github.com/craft-native/craft/commit/5f51173)) _(by glennmichael123)_
- **native**: cover input keyboard traits ([ede8176](https://github.com/craft-native/craft/commit/ede8176)) _(by glennmichael123)_
- **native**: cover secure text inputs ([0797ff3](https://github.com/craft-native/craft/commit/0797ff3)) _(by glennmichael123)_
- **native**: cover read only text inputs ([802f15c](https://github.com/craft-native/craft/commit/802f15c)) _(by glennmichael123)_
- **native**: cover text input focus events ([9e26cbd](https://github.com/craft-native/craft/commit/9e26cbd)) _(by glennmichael123)_
- **native**: cover list header accessibility ([39627ca](https://github.com/craft-native/craft/commit/39627ca)) _(by glennmichael123)_
- **native**: cover image error events ([85d0533](https://github.com/craft-native/craft/commit/85d0533)) _(by glennmichael123)_
- **native**: cover activity indicator props ([7f7ccbf](https://github.com/craft-native/craft/commit/7f7ccbf)) _(by glennmichael123)_
- **native**: cover slider completion events ([abbaa9c](https://github.com/craft-native/craft/commit/abbaa9c)) _(by glennmichael123)_
- **native**: cover selected accessibility state ([362b8f7](https://github.com/craft-native/craft/commit/362b8f7)) _(by glennmichael123)_
- **native**: cover checked accessibility state ([7c556d3](https://github.com/craft-native/craft/commit/7c556d3)) _(by glennmichael123)_
- **native**: cover accessibility metadata ([378df59](https://github.com/craft-native/craft/commit/378df59)) _(by glennmichael123)_
- **native**: cover multiline input callbacks ([b70f1e9](https://github.com/craft-native/craft/commit/b70f1e9)) _(by glennmichael123)_
- **native**: cover text input default values ([7c87608](https://github.com/craft-native/craft/commit/7c87608)) _(by glennmichael123)_
- **native**: cover text input end editing ([8dadca3](https://github.com/craft-native/craft/commit/8dadca3)) _(by glennmichael123)_
- **native**: exercise flat list scroll callbacks ([9e4a42d](https://github.com/craft-native/craft/commit/9e4a42d)) _(by glennmichael123)_
- **native**: cover flat list scroll events ([864b5fd](https://github.com/craft-native/craft/commit/864b5fd)) _(by glennmichael123)_
- **native**: cover multiline submit events ([8290796](https://github.com/craft-native/craft/commit/8290796)) _(by glennmichael123)_
- **native**: cover flat list keyboard dismissal ([329dbb0](https://github.com/craft-native/craft/commit/329dbb0)) _(by glennmichael123)_
- **native**: cover accessibility disabled fixtures ([ebd68a9](https://github.com/craft-native/craft/commit/ebd68a9)) _(by glennmichael123)_
- **native**: cover image source parity ([008c6d1](https://github.com/craft-native/craft/commit/008c6d1)) _(by glennmichael123)_
- **native**: cover vertical list sizing ([72fa287](https://github.com/craft-native/craft/commit/72fa287)) _(by glennmichael123)_
- **native**: cover absolute trailing insets ([4e1d689](https://github.com/craft-native/craft/commit/4e1d689)) _(by glennmichael123)_
- **native**: cover dynamic style resets ([8f56315](https://github.com/craft-native/craft/commit/8f56315)) _(by glennmichael123)_
- **native**: cover responsive layout updates ([c6d854a](https://github.com/craft-native/craft/commit/c6d854a)) _(by glennmichael123)_
- **native**: cover reversible input styles ([1f44980](https://github.com/craft-native/craft/commit/1f44980)) _(by glennmichael123)_
- **native**: cover dynamic image and button styles ([f84a62d](https://github.com/craft-native/craft/commit/f84a62d)) _(by glennmichael123)_
- **native**: cover flex growth ([bbafe63](https://github.com/craft-native/craft/commit/bbafe63)) _(by glennmichael123)_
- **native**: cover image lifecycle events ([dd07b1c](https://github.com/craft-native/craft/commit/dd07b1c)) _(by glennmichael123)_
- **native**: cover multiline input styling ([06414bb](https://github.com/craft-native/craft/commit/06414bb)) _(by glennmichael123)_
- **native**: cover multiline text inputs ([d075643](https://github.com/craft-native/craft/commit/d075643)) _(by glennmichael123)_
- **native**: cover text input styling ([0720f98](https://github.com/craft-native/craft/commit/0720f98)) _(by glennmichael123)_
- **native**: cover switch tint props ([8ed0acf](https://github.com/craft-native/craft/commit/8ed0acf)) _(by glennmichael123)_
- **native**: cover slider step behavior ([997707d](https://github.com/craft-native/craft/commit/997707d)) _(by glennmichael123)_
- **native**: cover disabled button state ([50e5fe8](https://github.com/craft-native/craft/commit/50e5fe8)) _(by glennmichael123)_
- **native**: cover activity indicator controls ([3263542](https://github.com/craft-native/craft/commit/3263542)) _(by glennmichael123)_
- **native**: cover responsive layout events ([cfb8388](https://github.com/craft-native/craft/commit/cfb8388)) _(by glennmichael123)_
- **native**: cover native slider controls ([ef7ced1](https://github.com/craft-native/craft/commit/ef7ced1)) _(by glennmichael123)_
- **native**: enforce shared renderer contract ([ac76b0c](https://github.com/craft-native/craft/commit/ac76b0c)) _(by glennmichael123)_
- **native**: cover native switch controls ([938ade8](https://github.com/craft-native/craft/commit/938ade8)) _(by glennmichael123)_
- **native**: cover native link controls ([184264c](https://github.com/craft-native/craft/commit/184264c)) _(by glennmichael123)_
- **native**: cover cross-platform grid layout ([4eb1b9b](https://github.com/craft-native/craft/commit/4eb1b9b)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.122...v0.0.123)

## 🚀 Features

- **ios**: a native Liquid Glass tab bar and a launch splash the page drives ([98e2e8a](https://github.com/craft-native/craft/commit/98e2e8a)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.121...v0.0.122)

## 🐛 Bug Fixes

- **ios**: purpose strings for every API the shell links, so App Store Connect accepts the build ([b5189b1](https://github.com/craft-native/craft/commit/b5189b1)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.120...v0.0.121)

## 🚀 Features

- **native**: type accessibility interaction props ([344f58b](https://github.com/craft-native/craft/commit/344f58b)) _(by glennmichael123)_
- **native**: expose accessibility state parity ([31e9692](https://github.com/craft-native/craft/commit/31e9692)) _(by glennmichael123)_
- **native**: add scroll event parity ([6f3505b](https://github.com/craft-native/craft/commit/6f3505b)) _(by glennmichael123)_
- **native**: wire text input interaction parity ([c8217ec](https://github.com/craft-native/craft/commit/c8217ec)) _(by glennmichael123)_
- **android**: add native flex layout parity ([e7383fe](https://github.com/craft-native/craft/commit/e7383fe)) _(by glennmichael123)_
- **ios**: add native flex layout parity ([ffeb9fd](https://github.com/craft-native/craft/commit/ffeb9fd)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: share the app's scheme, so CI such as Xcode Cloud can archive it ([592bfdb](https://github.com/craft-native/craft/commit/592bfdb)) _(by Chris)_
- **ios**: an App Store icon with no alpha, and exempt encryption declared ([a0d150d](https://github.com/craft-native/craft/commit/a0d150d)) _(by Chris)_
- **ios**: preserve dynamic input accessibility values ([2722009](https://github.com/craft-native/craft/commit/2722009)) _(by glennmichael123)_
- **ios**: delay keyboard focus handoff ([081a4b6](https://github.com/craft-native/craft/commit/081a4b6)) _(by glennmichael123)_
- **ios**: restore focus before native events ([71aa521](https://github.com/craft-native/craft/commit/71aa521)) _(by glennmichael123)_
- **ios**: anchor focused native inputs ([86419a1](https://github.com/craft-native/craft/commit/86419a1)) _(by glennmichael123)_
- **ios**: retain focus across native events ([acb2873](https://github.com/craft-native/craft/commit/acb2873)) _(by glennmichael123)_
- **ios**: restore input focus synchronously ([13fcc1a](https://github.com/craft-native/craft/commit/13fcc1a)) _(by glennmichael123)_
- **ios**: retain focus across native mutations ([8da760d](https://github.com/craft-native/craft/commit/8da760d)) _(by glennmichael123)_
- **ios**: preserve focused native text inputs ([055674c](https://github.com/craft-native/craft/commit/055674c)) _(by glennmichael123)_
- **android**: avoid nested scroll view API collision ([445a5ea](https://github.com/craft-native/craft/commit/445a5ea)) _(by glennmichael123)_
- **android**: close native scroll event payload ([c86837c](https://github.com/craft-native/craft/commit/c86837c)) _(by glennmichael123)_
- **native**: repair interaction template compilation ([14af6a8](https://github.com/craft-native/craft/commit/14af6a8)) _(by glennmichael123)_
- **native**: align android scroll callbacks ([28a5baf](https://github.com/craft-native/craft/commit/28a5baf)) _(by glennmichael123)_
- **ios**: retain native dimension constraints ([aad887b](https://github.com/craft-native/craft/commit/aad887b)) _(by glennmichael123)_
- **ios**: match stack coder initializer contract ([e264d9c](https://github.com/craft-native/craft/commit/e264d9c)) _(by glennmichael123)_
- **ios**: use a failable stack initializer ([787cffd](https://github.com/craft-native/craft/commit/787cffd)) _(by glennmichael123)_
- **ios**: preserve stack compatibility in flow host ([80791fa](https://github.com/craft-native/craft/commit/80791fa)) _(by glennmichael123)_
- **android**: normalize layout spacing units ([977c1ea](https://github.com/craft-native/craft/commit/977c1ea)) _(by glennmichael123)_
- **android**: qualify native layout measurement APIs ([4839713](https://github.com/craft-native/craft/commit/4839713)) _(by glennmichael123)_
- **ios**: generate navigation test metadata ([f72f8ea](https://github.com/craft-native/craft/commit/f72f8ea)) _(by glennmichael123)_

## 🧪 Tests

- **ios**: expose simulator assertion diagnostics ([8cff5c1](https://github.com/craft-native/craft/commit/8cff5c1)) _(by glennmichael123)_
- **ios**: await native keyboard restoration ([e5004ff](https://github.com/craft-native/craft/commit/e5004ff)) _(by glennmichael123)_
- **native**: cover text input submission ([567e683](https://github.com/craft-native/craft/commit/567e683)) _(by glennmichael123)_
- **android**: assert absolute layout in local coordinates ([2980410](https://github.com/craft-native/craft/commit/2980410)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.119...v0.0.120)

## 🐛 Bug Fixes

- **ios**: Zig validates limitNavigationsToAppBoundDomains like Swift does ([8c0279b](https://github.com/craft-native/craft/commit/8c0279b)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.118...v0.0.119)

## 🚀 Features

- **ios**: app-bound domains, so the app's own site can work offline ([b7521e1](https://github.com/craft-native/craft/commit/b7521e1)) _(by Chris)_
- **native**: add typed secure storage and biometrics ([0751045](https://github.com/craft-native/craft/commit/0751045)) _(by glennmichael123)_
- **android**: persist native notifications ([8450009](https://github.com/craft-native/craft/commit/8450009)) _(by glennmichael123)_
- **native**: identify capability hosts ([3685c48](https://github.com/craft-native/craft/commit/3685c48)) _(by glennmichael123)_
- **sdk**: type native runtime capabilities ([8be30c1](https://github.com/craft-native/craft/commit/8be30c1)) _(by glennmichael123)_
- **ios**: deliver native runtime events ([5349eb8](https://github.com/craft-native/craft/commit/5349eb8)) _(by glennmichael123)_
- **android**: bridge native runtime capabilities ([7904954](https://github.com/craft-native/craft/commit/7904954)) _(by glennmichael123)_
- **ios**: bridge native runtime capabilities ([6d5eb55](https://github.com/craft-native/craft/commit/6d5eb55)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **ios**: sign native keychain simulator tests ([dd60bdd](https://github.com/craft-native/craft/commit/dd60bdd)) _(by glennmichael123)_
- **sdk**: preserve secure storage remove alias ([d7dbbdd](https://github.com/craft-native/craft/commit/d7dbbdd)) _(by glennmichael123)_
- **native**: preserve secure storage remove alias ([59b53c6](https://github.com/craft-native/craft/commit/59b53c6)) _(by glennmichael123)_
- **ios**: declare secure storage keychain access ([a47e73b](https://github.com/craft-native/craft/commit/a47e73b)) _(by glennmichael123)_
- **android**: retain sandbox connection future ([6ee6625](https://github.com/craft-native/craft/commit/6ee6625)) _(by glennmichael123)_
- **ios**: replace typed keychain entries safely ([1728fb8](https://github.com/craft-native/craft/commit/1728fb8)) _(by glennmichael123)_
- **android**: reuse native sandbox across relaunch ([651e664](https://github.com/craft-native/craft/commit/651e664)) _(by glennmichael123)_
- **ios**: set secure storage accessibility ([e182d17](https://github.com/craft-native/craft/commit/e182d17)) _(by glennmichael123)_
- **android**: complete secure storage dispatch ([7719bf6](https://github.com/craft-native/craft/commit/7719bf6)) _(by glennmichael123)_
- **android**: keep typed storage in native renderer ([b41c4a2](https://github.com/craft-native/craft/commit/b41c4a2)) _(by glennmichael123)_
- **android**: narrow secure storage keys ([4308544](https://github.com/craft-native/craft/commit/4308544)) _(by glennmichael123)_
- **native**: claim cold-start links once ([55a9241](https://github.com/craft-native/craft/commit/55a9241)) _(by glennmichael123)_
- **ios**: align native device reply contract ([a06616e](https://github.com/craft-native/craft/commit/a06616e)) _(by glennmichael123)_
- **android**: compile capability storage safely ([391b465](https://github.com/craft-native/craft/commit/391b465)) _(by glennmichael123)_
- **native**: enforce capability deadlines ([0d20708](https://github.com/craft-native/craft/commit/0d20708)) _(by glennmichael123)_
- **native**: align lifecycle and deep links ([0483080](https://github.com/craft-native/craft/commit/0483080)) _(by glennmichael123)_
- **android**: normalize recycled row layout params ([3ff2767](https://github.com/craft-native/craft/commit/3ff2767)) _(by glennmichael123)_
- **android**: surface native render failures ([967c52d](https://github.com/craft-native/craft/commit/967c52d)) _(by glennmichael123)_
- **native**: stabilize flat list device tests ([a2184c1](https://github.com/craft-native/craft/commit/a2184c1)) _(by glennmichael123)_

## 📚 Documentation

- **native**: align biometric bridge contract ([7b922b9](https://github.com/craft-native/craft/commit/7b922b9)) _(by glennmichael123)_
- **native**: describe typed security capabilities ([3f77bc7](https://github.com/craft-native/craft/commit/3f77bc7)) _(by glennmichael123)_
- **native**: document capability bridge ([1ac3a2e](https://github.com/craft-native/craft/commit/1ac3a2e)) _(by glennmichael123)_

## 🧪 Tests

- **native**: cover secure storage on mobile hosts ([f42af0c](https://github.com/craft-native/craft/commit/f42af0c)) _(by glennmichael123)_
- **android**: exercise capability relaunch ([0c78291](https://github.com/craft-native/craft/commit/0c78291)) _(by glennmichael123)_
- **ios**: verify native capability persistence ([cb5877b](https://github.com/craft-native/craft/commit/cb5877b)) _(by glennmichael123)_
- **ios**: stabilize interactive back swipe ([6ef171b](https://github.com/craft-native/craft/commit/6ef171b)) _(by glennmichael123)_
- **android**: import flat list layout params ([90607ea](https://github.com/craft-native/craft/commit/90607ea)) _(by glennmichael123)_
- **android**: isolate flat list instrumentation ([e4932d1](https://github.com/craft-native/craft/commit/e4932d1)) _(by glennmichael123)_

## 🤖 Continuous Integration

- **native**: pin bare runtime compiler ([c81f1e7](https://github.com/craft-native/craft/commit/c81f1e7)) _(by glennmichael123)_
- **native**: pin typed capability runtime ([0920844](https://github.com/craft-native/craft/commit/0920844)) _(by glennmichael123)_
- **native**: pin capability bridge compiler ([8e80197](https://github.com/craft-native/craft/commit/8e80197)) _(by glennmichael123)_
- **native**: pin compact stx payloads ([38a13cf](https://github.com/craft-native/craft/commit/38a13cf)) _(by glennmichael123)_
- **native**: pin installable stx renderer ([6ceabb5](https://github.com/craft-native/craft/commit/6ceabb5)) _(by glennmichael123)_
- **native**: pin atomic stx renderer ([235f54e](https://github.com/craft-native/craft/commit/235f54e)) _(by glennmichael123)_

## 🧹 Chores

- **native**: pin typed bridge compiler ([d8c8e06](https://github.com/craft-native/craft/commit/d8c8e06)) _(by glennmichael123)_

## types

- **native**: declare typed security capabilities ([74b811b](https://github.com/craft-native/craft/commit/74b811b)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.117...v0.0.118)

## 🐛 Bug Fixes

- **deps**: source-map-js 1.2.2, and no package overrides ([5456d4d](https://github.com/craft-native/craft/commit/5456d4d)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.116...v0.0.117)

## 🐛 Bug Fixes

- **ios**: set up the speech audio session off the main thread ([3d42b81](https://github.com/craft-native/craft/commit/3d42b81)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.115...v0.0.116)

## 🚀 Features

- **mobile**: craft.speech speaks cues over the music, natively ([07786da](https://github.com/craft-native/craft/commit/07786da)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.114...v0.0.115)

## 🤖 Continuous Integration

- jobs that only run Bun install Bun, not the pinned Zig ([6c2a1da](https://github.com/craft-native/craft/commit/6c2a1da)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.113...v0.0.114)

## 🚀 Features

- **macos**: craft.fs.watch hears the filesystem, through FSEvents ([4751f1b](https://github.com/craft-native/craft/commit/4751f1b)) _(by Chris)_
- **macos**: haptic feedback on the Force Touch trackpad ([e1d9d94](https://github.com/craft-native/craft/commit/e1d9d94)) _(by Chris)_
- **android**: recycle native flat list rows ([49e79f9](https://github.com/craft-native/craft/commit/49e79f9)) _(by glennmichael123)_
- **ios**: render flat lists with collection views ([ca164c5](https://github.com/craft-native/craft/commit/ca164c5)) _(by glennmichael123)_
- **native**: advertise mutation protocol support ([34bcc31](https://github.com/craft-native/craft/commit/34bcc31)) _(by glennmichael123)_
- **android**: apply native mutation batches ([73bf2b6](https://github.com/craft-native/craft/commit/73bf2b6)) _(by glennmichael123)_
- **android**: define native mutation batches ([13fa955](https://github.com/craft-native/craft/commit/13fa955)) _(by glennmichael123)_
- **ios**: apply native mutation batches ([2bac964](https://github.com/craft-native/craft/commit/2bac964)) _(by glennmichael123)_
- **ios**: define native mutation batches ([a11e82e](https://github.com/craft-native/craft/commit/a11e82e)) _(by glennmichael123)_
- **android**: style native STX view trees ([9dd7f9c](https://github.com/craft-native/craft/commit/9dd7f9c)) _(by glennmichael123)_
- **ios**: style native STX view trees ([ff83669](https://github.com/craft-native/craft/commit/ff83669)) _(by glennmichael123)_
- **native**: deliver accessible STX press events ([68ecafd](https://github.com/craft-native/craft/commit/68ecafd)) _(by glennmichael123)_
- **android**: render native STX images and scroll views ([c1ce829](https://github.com/craft-native/craft/commit/c1ce829)) _(by glennmichael123)_
- **ios**: render native STX images and scroll views ([d8ecca4](https://github.com/craft-native/craft/commit/d8ecca4)) _(by glennmichael123)_

## 🐛 Bug Fixes

- Mac haptics play the right pattern, and craft.fs keeps what it is sent ([1a7cefc](https://github.com/craft-native/craft/commit/1a7cefc)) _(by Chris)_
- **ios**: serialize flat list snapshots ([a0f5e05](https://github.com/craft-native/craft/commit/a0f5e05)) _(by glennmichael123)_
- **ios**: avoid reentrant flat list layout ([1731357](https://github.com/craft-native/craft/commit/1731357)) _(by glennmichael123)_
- **native**: reject disconnected mutation trees ([ce3e864](https://github.com/craft-native/craft/commit/ce3e864)) _(by glennmichael123)_
- **native**: preserve test identifiers across mutations ([49b0243](https://github.com/craft-native/craft/commit/49b0243)) _(by glennmichael123)_
- **native**: release image work with view trees ([c967757](https://github.com/craft-native/craft/commit/c967757)) _(by glennmichael123)_

## ⚡ Performance Improvements

- **benchmarks**: compare native mutation updates ([59561cb](https://github.com/craft-native/craft/commit/59561cb)) _(by glennmichael123)_
- **native**: reconcile structural mutation parents ([ec3ab78](https://github.com/craft-native/craft/commit/ec3ab78)) _(by glennmichael123)_
- **native**: target node-only mutation updates ([5089f12](https://github.com/craft-native/craft/commit/5089f12)) _(by glennmichael123)_

## 📚 Documentation

- **native**: document recycling flat lists ([5b4d5a7](https://github.com/craft-native/craft/commit/5b4d5a7)) _(by glennmichael123)_
- **native**: specify mutation protocol v1 ([6d1b34e](https://github.com/craft-native/craft/commit/6d1b34e)) _(by glennmichael123)_
- define the native STX mobile contract ([df8df34](https://github.com/craft-native/craft/commit/df8df34)) _(by glennmichael123)_

## 💅 Styles

- **zig**: format native macOS components ([f856c53](https://github.com/craft-native/craft/commit/f856c53)) _(by glennmichael123)_

## 🧪 Tests

- **native**: benchmark large list updates ([12f4505](https://github.com/craft-native/craft/commit/12f4505)) _(by glennmichael123)_
- **android**: cover flat list recycling ([365cbce](https://github.com/craft-native/craft/commit/365cbce)) _(by glennmichael123)_
- **native**: exercise flat lists on mobile devices ([d2f9815](https://github.com/craft-native/craft/commit/d2f9815)) _(by glennmichael123)_
- **native**: exercise mutations in mobile e2e ([abec3af](https://github.com/craft-native/craft/commit/abec3af)) _(by glennmichael123)_
- **native**: cover targeted mutation reconciliation ([c1fb50d](https://github.com/craft-native/craft/commit/c1fb50d)) _(by glennmichael123)_
- **native**: stabilize cross-platform image and scroll checks ([d164f6f](https://github.com/craft-native/craft/commit/d164f6f)) _(by glennmichael123)_
- **android**: use recursive class-based view lookup ([d70d2b8](https://github.com/craft-native/craft/commit/d70d2b8)) _(by glennmichael123)_
- **native**: verify native scrolling behavior ([3daf5c8](https://github.com/craft-native/craft/commit/3daf5c8)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.112...v0.0.113)

## 🐛 Bug Fixes

- **macos**: the native sidebar looks and behaves like Finder's ([c7e4899](https://github.com/craft-native/craft/commit/c7e4899)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.111...v0.0.112)

## 🚀 Features

- **macos**: a live native sidebar - updates, badges and selection events ([02dbe22](https://github.com/craft-native/craft/commit/02dbe22)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.110...v0.0.111)

## 🚀 Features

- **android**: enableLocalNetwork allows plain HTTP to the person's own devices ([285103f](https://github.com/craft-native/craft/commit/285103f)) _(by Chris)_
- **ios**: enableLocalNetwork adds the Local Network usage description ([300af18](https://github.com/craft-native/craft/commit/300af18)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.109...v0.0.110)

## 🚀 Features

- **macos**: context menu items can show a checkmark ([e081f03](https://github.com/craft-native/craft/commit/e081f03)) _(by Chris)_

## 🐛 Bug Fixes

- **ios**: expose craft.db, and bind SQLite text and integers safely ([a9ed5b8](https://github.com/craft-native/craft/commit/a9ed5b8)) _(by Chris)_

## 📚 Documentation

- the context menu and shortcut-name fixes shipped in 0.0.109 ([e64c63d](https://github.com/craft-native/craft/commit/e64c63d)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.108...v0.0.109)

## 🐛 Bug Fixes

- **release**: build the Linux and Windows binaries for a baseline CPU ([3f90816](https://github.com/craft-native/craft/commit/3f90816)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.107...v0.0.108)

## 🐛 Bug Fixes

- **macos**: a chosen context-menu item reaches the page ([3618695](https://github.com/craft-native/craft/commit/3618695)) _(by Chris)_
- **macos**: context menu icons read past the end of their names ([b597d33](https://github.com/craft-native/craft/commit/b597d33)) _(by Chris)_
- **macos**: menu shortcuts take key names like delete, up and enter ([fab0cbe](https://github.com/craft-native/craft/commit/fab0cbe)) _(by Chris)_

## 🧪 Tests

- **macos**: register the installed app and retry an unanswered notification request ([e5e33d4](https://github.com/craft-native/craft/commit/e5e33d4)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.106...v0.0.107)

## 🐛 Bug Fixes

- **release**: let the download verifiers see the draft release ([8077cdf](https://github.com/craft-native/craft/commit/8077cdf)) _(by Chris)_

## 🤖 Continuous Integration

- pin the pantry action at v0.11.66, whose matrix legs share one draft ([a1ab4f7](https://github.com/craft-native/craft/commit/a1ab4f7)) _(by Chris)_

## Contributors

- _Chris_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.105...v0.0.106)

## 🚀 Features

- **android**: bridge STX through sandbox console when ports lack support ([5be5f2a](https://github.com/craft-native/craft/commit/5be5f2a)) _(by glennmichael123)_
- **android**: host STX screens in native views ([40dfcd9](https://github.com/craft-native/craft/commit/40dfcd9)) _(by glennmichael123)_
- **android**: package compiled native STX screens ([fd4e37b](https://github.com/craft-native/craft/commit/fd4e37b)) _(by glennmichael123)_
- **ios**: host native screens in a navigation stack ([3b842ba](https://github.com/craft-native/craft/commit/3b842ba)) _(by glennmichael123)_
- reconcile native iOS screen views incrementally ([a247d99](https://github.com/craft-native/craft/commit/a247d99)) _(by glennmichael123)_
- expose native iOS screens through Craft CLI ([b1b7da7](https://github.com/craft-native/craft/commit/b1b7da7)) _(by glennmichael123)_
- host stx-native screens in UIKit without WebView ([b10103f](https://github.com/craft-native/craft/commit/b10103f)) _(by glennmichael123)_
- support parent-scoped windows on Windows ([cd19fec](https://github.com/craft-native/craft/commit/cd19fec)) _(by glennmichael123)_
- support parent-scoped windows on Linux ([97775fa](https://github.com/craft-native/craft/commit/97775fa)) _(by glennmichael123)_
- attach parented windows and modal sheets on macOS ([25ae7b3](https://github.com/craft-native/craft/commit/25ae7b3)) _(by glennmichael123)_
- model parented desktop window relationships ([7f79299](https://github.com/craft-native/craft/commit/7f79299)) _(by glennmichael123)_
- request named-window attention on desktop ([80aa81d](https://github.com/craft-native/craft/commit/80aa81d)) _(by glennmichael123)_
- support desktop window visibility toggle ([73941e2](https://github.com/craft-native/craft/commit/73941e2)) _(by glennmichael123)_
- expose desktop window state on Linux and Windows ([68e2756](https://github.com/craft-native/craft/commit/68e2756)) _(by glennmichael123)_
- support relative movement of desktop child windows ([5a58975](https://github.com/craft-native/craft/commit/5a58975)) _(by glennmichael123)_
- support topmost controls in desktop child windows ([82aebf9](https://github.com/craft-native/craft/commit/82aebf9)) _(by glennmichael123)_

## 🐛 Bug Fixes

- **macos**: enable element fullscreen in every web view ([1560dee](https://github.com/craft-native/craft/commit/1560dee)) _(by Chris)_
- **android**: contrast native STX text with app background ([ec8397c](https://github.com/craft-native/craft/commit/ec8397c)) _(by glennmichael123)_
- **android**: preserve native focus through STX rerenders ([bccb834](https://github.com/craft-native/craft/commit/bccb834)) _(by glennmichael123)_
- **android**: separate native and web fixture tests ([df1fbee](https://github.com/craft-native/craft/commit/df1fbee)) _(by glennmichael123)_
- **android**: retain native controls across STX renders ([ddead5e](https://github.com/craft-native/craft/commit/ddead5e)) _(by glennmichael123)_
- **ios**: align Zig capability config with Swift defaults ([8dbee58](https://github.com/craft-native/craft/commit/8dbee58)) _(by glennmichael123)_
- verify npm archives before publishing release ([c98264c](https://github.com/craft-native/craft/commit/c98264c)) _(by glennmichael123)_
- gate npm publication on complete native release ([1afbac7](https://github.com/craft-native/craft/commit/1afbac7)) _(by glennmichael123)_
- **linux**: restore parent sensitivity after modal ([d1354c7](https://github.com/craft-native/craft/commit/d1354c7)) _(by glennmichael123)_
- reject unsupported parented window requests ([f61c045](https://github.com/craft-native/craft/commit/f61c045)) _(by glennmichael123)_
- cancel macOS window attention by request ID ([c803bda](https://github.com/craft-native/craft/commit/c803bda)) _(by glennmichael123)_
- honor desktop window size-limit aliases ([4511070](https://github.com/craft-native/craft/commit/4511070)) _(by glennmichael123)_
- publish pantry package after verified release ([5f53453](https://github.com/craft-native/craft/commit/5f53453)) _(by glennmichael123)_
- emit first Linux child resize from installed apps ([782d854](https://github.com/craft-native/craft/commit/782d854)) _(by glennmichael123)_
- verify child controls in installed desktop apps ([33fbd66](https://github.com/craft-native/craft/commit/33fbd66)) _(by glennmichael123)_
- announce releases only after publication ([c4d4e5a](https://github.com/craft-native/craft/commit/c4d4e5a)) _(by glennmichael123)_
- pin Pantry CLI across remaining workflows ([0b091a6](https://github.com/craft-native/craft/commit/0b091a6)) _(by glennmichael123)_
- pin Pantry CLI for CI and release setup ([4d69a26](https://github.com/craft-native/craft/commit/4d69a26)) _(by glennmichael123)_
- deduplicate references in release changelogs ([aecc383](https://github.com/craft-native/craft/commit/aecc383)) _(by glennmichael123)_
- keep release drafts private until artifacts pass gates ([b5a07e0](https://github.com/craft-native/craft/commit/b5a07e0)) _(by glennmichael123)_

## ♻️ Code Refactoring

- share iOS native actions across screen hosts ([94da2b4](https://github.com/craft-native/craft/commit/94da2b4)) _(by glennmichael123)_

## 📚 Documentation

- **android**: explain native STX support and evidence ([ae9c6a3](https://github.com/craft-native/craft/commit/ae9c6a3)) _(by glennmichael123)_
- separate app-wide events from multi-window contract ([dbb468a](https://github.com/craft-native/craft/commit/dbb468a)) _(by glennmichael123)_
- align window guide with native handle contract ([7500e75](https://github.com/craft-native/craft/commit/7500e75)) _(by glennmichael123)_
- mark desktop parent modal contract implemented ([8ceb9f4](https://github.com/craft-native/craft/commit/8ceb9f4)) _(by glennmichael123)_
- **ios**: clarify strict file picker filters ([0870b52](https://github.com/craft-native/craft/commit/0870b52)) _(by glennmichael123)_
- propose parent-scoped desktop window semantics ([12d3175](https://github.com/craft-native/craft/commit/12d3175)) _(by glennmichael123)_

## 🧪 Tests

- **android**: report native emulator bootstrap failures ([d2b215a](https://github.com/craft-native/craft/commit/d2b215a)) _(by glennmichael123)_
- **android**: exercise native STX navigation on emulator ([40b2ce3](https://github.com/craft-native/craft/commit/40b2ce3)) _(by glennmichael123)_
- **ios**: scan shared native action dispatcher ([5f01e90](https://github.com/craft-native/craft/commit/5f01e90)) _(by glennmichael123)_
- **ios**: verify native route lifecycles on simulator ([6d0b693](https://github.com/craft-native/craft/commit/6d0b693)) _(by glennmichael123)_
- exercise compiled stx screens on the iOS simulator ([5c9702c](https://github.com/craft-native/craft/commit/5c9702c)) _(by glennmichael123)_
- run native renderer simulator checks in mobile CI ([0f6eadf](https://github.com/craft-native/craft/commit/0f6eadf)) _(by glennmichael123)_
- exercise native iOS capability responses ([2db0fff](https://github.com/craft-native/craft/commit/2db0fff)) _(by glennmichael123)_
- report installed multi-window checks before notifications ([14ddaae](https://github.com/craft-native/craft/commit/14ddaae)) _(by glennmichael123)_
- pass Openbox display context to native probe ([c4c24b6](https://github.com/craft-native/craft/commit/c4c24b6)) _(by glennmichael123)_
- verify Linux transient stacking under Openbox ([7440c89](https://github.com/craft-native/craft/commit/7440c89)) _(by glennmichael123)_
- exercise Linux modal focus under Openbox ([f70a71f](https://github.com/craft-native/craft/commit/f70a71f)) _(by glennmichael123)_
- verify native Windows modal ownership ([c569ed3](https://github.com/craft-native/craft/commit/c569ed3)) _(by glennmichael123)_
- **windows**: enumerate native windows by process ([f1233a1](https://github.com/craft-native/craft/commit/f1233a1)) _(by glennmichael123)_
- **windows**: inspect parent-only modal state ([ef2cd4c](https://github.com/craft-native/craft/commit/ef2cd4c)) _(by glennmichael123)_
- reject invalid desktop window parenting ([4849e50](https://github.com/craft-native/craft/commit/4849e50)) _(by glennmichael123)_
- verify parented windows in installed MSI ([5f6adc4](https://github.com/craft-native/craft/commit/5f6adc4)) _(by glennmichael123)_
- verify macOS parented windows in installed app ([1187b26](https://github.com/craft-native/craft/commit/1187b26)) _(by glennmichael123)_
- exercise macOS window attention in installed app ([c6cbdde](https://github.com/craft-native/craft/commit/c6cbdde)) _(by glennmichael123)_
- guard desktop child lifecycle event ownership ([db86e38](https://github.com/craft-native/craft/commit/db86e38)) _(by glennmichael123)_
- verify addressed window state in installed apps ([0660213](https://github.com/craft-native/craft/commit/0660213)) _(by glennmichael123)_
- verify installed window adoption on every desktop ([1dc6db7](https://github.com/craft-native/craft/commit/1dc6db7)) _(by glennmichael123)_
- verify installed macOS window adoption ([5fc86e1](https://github.com/craft-native/craft/commit/5fc86e1)) _(by glennmichael123)_
- cover orphaned child window adoption ([01db103](https://github.com/craft-native/craft/commit/01db103)) _(by glennmichael123)_
- distinguish macOS notification denial in installed smoke ([e114267](https://github.com/craft-native/craft/commit/e114267)) _(by glennmichael123)_
- reject every incomplete release draft ([5e9ea97](https://github.com/craft-native/craft/commit/5e9ea97)) _(by glennmichael123)_
- rehearse guarded release commit and tag ([61b61d9](https://github.com/craft-native/craft/commit/61b61d9)) _(by glennmichael123)_
- exercise child windows in installed desktop apps ([4187cb1](https://github.com/craft-native/craft/commit/4187cb1)) _(by glennmichael123)_
- assert child window events stay with their owners ([9256687](https://github.com/craft-native/craft/commit/9256687)) _(by glennmichael123)_
- verify downloaded Linux and Windows release binaries ([ad84e80](https://github.com/craft-native/craft/commit/ad84e80)) _(by glennmichael123)_

## Contributors

- _Chris_
- _glennmichael123_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.104...v0.0.105)

## 🚀 Features

- forward Windows deep links to the running app ([198e715](https://github.com/craft-native/craft/commit/198e715)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- forward Linux deep links to the running app ([ad8fdfe](https://github.com/craft-native/craft/commit/ad8fdfe)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- smoke cold deep links from installed desktop packages ([27b7d3c](https://github.com/craft-native/craft/commit/27b7d3c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- pass desktop protocol URLs as deep links ([a5df29b](https://github.com/craft-native/craft/commit/a5df29b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- seed desktop deep links before WebView loads ([1232c55](https://github.com/craft-native/craft/commit/1232c55)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- parse desktop protocol activation separately from page URL ([7c700bd](https://github.com/craft-native/craft/commit/7c700bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- request provisional macOS notification delivery ([8ef0fb1](https://github.com/craft-native/craft/commit/8ef0fb1)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- register desktop URL schemes in DEB and MSI ([dcfb13a](https://github.com/craft-native/craft/commit/dcfb13a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- check macOS delivered notification IDs ([68a95dd](https://github.com/craft-native/craft/commit/68a95dd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- deliver installed Windows desktop toasts ([4ea5b79](https://github.com/craft-native/craft/commit/4ea5b79)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- package Windows notification identity ([52e3779](https://github.com/craft-native/craft/commit/52e3779)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- verify installed Linux desktop notifications ([30a5ba4](https://github.com/craft-native/craft/commit/30a5ba4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- bundle Windows runtime companion files in app packages ([87b48fc](https://github.com/craft-native/craft/commit/87b48fc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- return Windows window script results to their sender ([2e8d61f](https://github.com/craft-native/craft/commit/2e8d61f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- return Linux window script results to their sender ([3e9efcd](https://github.com/craft-native/craft/commit/3e9efcd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- track pending desktop window evaluations ([acda8fb](https://github.com/craft-native/craft/commit/acda8fb)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add Windows portable window controls ([0750bf3](https://github.com/craft-native/craft/commit/0750bf3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- implement Linux typed window controls ([db0c772](https://github.com/craft-native/craft/commit/db0c772)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- validate portable window controls per live handle ([ed50868](https://github.com/craft-native/craft/commit/ed50868)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🐛 Bug Fixes

- distinguish macOS notification errors from denied permission ([e3be1c4](https://github.com/craft-native/craft/commit/e3be1c4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- inspect macOS authorization and dispatch Linux URI through GIO ([fc894ff](https://github.com/craft-native/craft/commit/fc894ff)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- preserve immediate notification bridge contract ([8c3b042](https://github.com/craft-native/craft/commit/8c3b042)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- resolve macOS notification permission requests ([1e3dd0e](https://github.com/craft-native/craft/commit/1e3dd0e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- stabilize installed Linux notification smoke ([07ee554](https://github.com/craft-native/craft/commit/07ee554)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- keep Windows logger off POSIX clock ([c38db81](https://github.com/craft-native/craft/commit/c38db81)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- limit desktop clipboard dispatch to text actions ([5c0434c](https://github.com/craft-native/craft/commit/5c0434c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- route installed desktop clipboard bridges ([9bd41e5](https://github.com/craft-native/craft/commit/9bd41e5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- preserve null desktop script evaluation results ([fa63760](https://github.com/craft-native/craft/commit/fa63760)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- preserve native tracking bounds for partial limits ([d28bdaf](https://github.com/craft-native/craft/commit/d28bdaf)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- honor initial desktop window size limits without libc ([84f11cf](https://github.com/craft-native/craft/commit/84f11cf)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧪 Tests

- sign installed macOS notification smoke app ([6fdc2b3](https://github.com/craft-native/craft/commit/6fdc2b3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- verify installed app clipboard integration ([87fa3f3](https://github.com/craft-native/craft/commit/87fa3f3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- smoke installed Craft packages on native CI runners ([74d388e](https://github.com/craft-native/craft/commit/74d388e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- cover evaluation navigation and close races ([caec6f2](https://github.com/craft-native/craft/commit/caec6f2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- smoke portable controls on live desktop windows ([115bade](https://github.com/craft-native/craft/commit/115bade)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧹 Chores

- release v0.0.105 ([3ca41e8](https://github.com/craft-native/craft/commit/3ca41e8)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 📄 Miscellaneous

- Merge pull request #326 from craft-native/codex/portable-window-parity ([36af50e](https://github.com/craft-native/craft/commit/36af50e)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#326](https://github.com/craft-native/craft/issues/326), [#326](https://github.com/craft-native/craft/issues/326))

## Contributors

- _Glenn Michael Torregosa <gtorregosa@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.103...v0.0.104)

## 🐛 Bug Fixes

- **ios**: resume a paused recording restored at launch ([bc85a82](https://github.com/craft-native/craft/commit/bc85a82)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.104 ([67792ed](https://github.com/craft-native/craft/commit/67792ed)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.102...v0.0.103)

## 🐛 Bug Fixes

- **deps**: pin fast-uri to 3.1.7+ for GHSA-qw65-cvwx-89v3 and GHSA-58mr-gqgx-xq4g ([dcff522](https://github.com/craft-native/craft/commit/dcff522)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.103 ([bf8b741](https://github.com/craft-native/craft/commit/bf8b741)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.101...v0.0.102)

## 🐛 Bug Fixes

- **ios**: let an embedded frame load, so YouTube and Vimeo players play ([495ecc6](https://github.com/craft-native/craft/commit/495ecc6)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📚 Documentation

- **ios**: appearance, swipe navigation, the debug page log, and reading Apple Health ([eda1e8f](https://github.com/craft-native/craft/commit/eda1e8f)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.102 ([733f2a8](https://github.com/craft-native/craft/commit/733f2a8)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.100...v0.0.101)

## 🐛 Bug Fixes

- **mobile**: keep a default when a config key is undefined, and show a debug build's page errors in the device log ([f663274](https://github.com/craft-native/craft/commit/f663274)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.101 ([b0a73e4](https://github.com/craft-native/craft/commit/b0a73e4)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.99...v0.0.100)

## 🚀 Features

- **ios**: swipe back through history, and let Safari inspect debug builds ([800c6d1](https://github.com/craft-native/craft/commit/800c6d1)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **ios**: let a person take their time with a permission sheet, and ask for health read access alone ([852c2ba](https://github.com/craft-native/craft/commit/852c2ba)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.100 ([c4d275f](https://github.com/craft-native/craft/commit/c4d275f)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.98...v0.0.99)

## 🚀 Features

- **ios**: name apps with any display name, follow the system appearance, and read Apple Health workouts ([26d0afb](https://github.com/craft-native/craft/commit/26d0afb)) _(by Chris <chrisbreuer93@gmail.com>)_
- launch styled URL and HTML windows on desktop ([1e08fa5](https://github.com/craft-native/craft/commit/1e08fa5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- read live desktop window handle state ([2133022](https://github.com/craft-native/craft/commit/2133022)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- route native desktop events to live pages ([dba36bf](https://github.com/craft-native/craft/commit/dba36bf)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- track desktop window event transitions ([af909eb](https://github.com/craft-native/craft/commit/af909eb)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- route Windows WebView2 messages to named windows ([fa5dd52](https://github.com/craft-native/craft/commit/fa5dd52)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- receive and route Linux window bridge messages ([4a8869a](https://github.com/craft-native/craft/commit/4a8869a)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🐛 Bug Fixes

- defer WebView2 child creation past message callback ([06a7d9d](https://github.com/craft-native/craft/commit/06a7d9d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- route WebView2 messages by bound window subscription ([32bb4a3](https://github.com/craft-native/craft/commit/32bb4a3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- retain Windows WebView2 controllers past callback ([5234e0b](https://github.com/craft-native/craft/commit/5234e0b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- support Windows Zig archive layouts ([c433945](https://github.com/craft-native/craft/commit/c433945)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- locate Pantry Zig package on Windows ([6a8dc85](https://github.com/craft-native/craft/commit/6a8dc85)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- invoke pinned Zig installation on Windows ([36a06c2](https://github.com/craft-native/craft/commit/36a06c2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- scan shipped WebView2 loader with native artifacts ([9c51096](https://github.com/craft-native/craft/commit/9c51096)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- register GTK application before opening windows ([b489b0b](https://github.com/craft-native/craft/commit/b489b0b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- use GTK live resize and coordinate move APIs ([4f5be92](https://github.com/craft-native/craft/commit/4f5be92)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- use injected window bridge in WebView2 SDK ([84bad09](https://github.com/craft-native/craft/commit/84bad09)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- install desktop bridge before first navigation ([bf68015](https://github.com/craft-native/craft/commit/bf68015)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- post injected bridge messages through WebView2 ([eeb0e4e](https://github.com/craft-native/craft/commit/eeb0e4e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- scope Windows WebView2 lifecycle to each window ([a02b082](https://github.com/craft-native/craft/commit/a02b082)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- forget Linux windows on native destroy ([0c310e8](https://github.com/craft-native/craft/commit/0c310e8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- route Linux bridge replies to live sender webview ([06d7f2b](https://github.com/craft-native/craft/commit/06d7f2b)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 📚 Documentation

- align desktop window lifecycle and CI coverage ([1279f74](https://github.com/craft-native/craft/commit/1279f74)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- describe cross-platform named-window lifecycle ([512de9f](https://github.com/craft-native/craft/commit/512de9f)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧪 Tests

- verify queued WebView2 child cleanup ([7da2736](https://github.com/craft-native/craft/commit/7da2736)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- trace WebView2 startup in Windows smoke ([fbe9cb3](https://github.com/craft-native/craft/commit/fbe9cb3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- smoke Windows named-window lifecycle in CI ([7a5fccd](https://github.com/craft-native/craft/commit/7a5fccd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- smoke Linux named-window lifecycle in CI ([d989008](https://github.com/craft-native/craft/commit/d989008)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧹 Chores

- release v0.0.99 ([3f0e633](https://github.com/craft-native/craft/commit/3f0e633)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📄 Miscellaneous

- Merge pull request #325 from craft-native/codex/multi-window-linux-windows ([e0055f6](https://github.com/craft-native/craft/commit/e0055f6)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#325](https://github.com/craft-native/craft/issues/325), [#325](https://github.com/craft-native/craft/issues/325))

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.97...v0.0.98)

## ✨ Features

- **tray**: --tray-popover, a status item's native popover ([6da2680](https://github.com/craft-native/craft/commit/6da2680)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **cli**: give tray apps every window style option ([cb213b6](https://github.com/craft-native/craft/commit/cb213b6)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🔧 Chores

- release v0.0.98 ([d81e1d8](https://github.com/craft-native/craft/commit/d81e1d8)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.96...v0.0.97)

## 🐛 Bug Fixes

- **create-craft**: restore the README tree that npm refused to publish ([607a859](https://github.com/craft-native/craft/commit/607a859)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🔧 Chores

- release v0.0.97 ([05a5930](https://github.com/craft-native/craft/commit/05a5930)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.95...v0.0.96)

## 🐛 Bug Fixes

- **release**: close the notarization loop, and parse every workflow script ([15f13a7](https://github.com/craft-native/craft/commit/15f13a7)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🔧 Chores

- release v0.0.96 ([674f5df](https://github.com/craft-native/craft/commit/674f5df)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.94...v0.0.95)

## 🐛 Bug Fixes

- **ci**: run workflow test files as paths, not filters ([9426f79](https://github.com/craft-native/craft/commit/9426f79)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🔧 Chores

- release v0.0.95 ([8726f35](https://github.com/craft-native/craft/commit/8726f35)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.93...v0.0.94)

## 🐛 Bug Fixes

- **release**: release:patch keeps the Zig manifests on the release version ([559df08](https://github.com/craft-native/craft/commit/559df08)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🔧 Chores

- release v0.0.94 ([73effc2](https://github.com/craft-native/craft/commit/73effc2)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.92...v0.0.93)

## ✨ Features

- **security**: gate SBOM findings on whether they ship ([a91ed0c](https://github.com/craft-native/craft/commit/a91ed0c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **security**: decide dependency advisories instead of counting them ([2c7fa41](https://github.com/craft-native/craft/commit/2c7fa41)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- scan exact release archives before publication ([955adad](https://github.com/craft-native/craft/commit/955adad)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: report busy native resources distinctly ([430c0a9](https://github.com/craft-native/craft/commit/430c0a9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: tell the page about a notification that arrives while the app is open ([e178b89](https://github.com/craft-native/craft/commit/e178b89)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🐛 Bug Fixes

- **release**: the release scripts run @stacksjs/bumpx, not the unrelated bumpx ([eff9313](https://github.com/craft-native/craft/commit/eff9313)) _(by Chris <chrisbreuer93@gmail.com>)_
- **tray**: SystemTray sends messages the macOS runtime handles ([7f2a3fe](https://github.com/craft-native/craft/commit/7f2a3fe)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: stop re-running the first-party Zig dependency setup ([06e4d72](https://github.com/craft-native/craft/commit/06e4d72)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#323](https://github.com/craft-native/craft/issues/323), [#316](https://github.com/craft-native/craft/issues/316), [#317](https://github.com/craft-native/craft/issues/317))
- **ci**: keep full-scan Critical gate on npm publishing ([33e9ea2](https://github.com/craft-native/craft/commit/33e9ea2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ci**: reject malformed release scanner commands ([a5950a1](https://github.com/craft-native/craft/commit/a5950a1)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ci**: gate release publishing on SBOM scan ([c321130](https://github.com/craft-native/craft/commit/c321130)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ci**: enforce dependency update boundaries ([e7410b5](https://github.com/craft-native/craft/commit/e7410b5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **svelte**: expose public store declaration types ([533a8b0](https://github.com/craft-native/craft/commit/533a8b0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ci**: select dependency bot jobs for current schedules ([e649c6e](https://github.com/craft-native/craft/commit/e649c6e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: add non-mutating changelog previews ([7d38f99](https://github.com/craft-native/craft/commit/7d38f99)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: reject invalid SBOMs before artifact upload ([a6b0225](https://github.com/craft-native/craft/commit/a6b0225)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: notify the registry only after artifact verification ([36fbb50](https://github.com/craft-native/craft/commit/36fbb50)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **sbom**: discard stale reports before every scan ([ff7d278](https://github.com/craft-native/craft/commit/ff7d278)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **security**: fail closed on vulnerability scanner errors ([c33bd97](https://github.com/craft-native/craft/commit/c33bd97)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **dev**: enforce the locked Zig toolchain in root commands ([6c265f7](https://github.com/craft-native/craft/commit/6c265f7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **sbom**: retain scanned components and dependency relationships ([5e20d9d](https://github.com/craft-native/craft/commit/5e20d9d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: attach SBOMs from the same release workflow ([a8adc7d](https://github.com/craft-native/craft/commit/a8adc7d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: preserve every explicit native bridge error ([a2dc262](https://github.com/craft-native/craft/commit/a2dc262)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: enforce the generated runtime minimum SDK ([ee07aec](https://github.com/craft-native/craft/commit/ee07aec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **types**: align mobile errors with the native wire vocabulary ([f3cda79](https://github.com/craft-native/craft/commit/f3cda79)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: generate the manifest from all uploaded platforms ([d1e4620](https://github.com/craft-native/craft/commit/d1e4620)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **cli**: reject unknown templates before creating projects ([8fa698c](https://github.com/craft-native/craft/commit/8fa698c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **packaging**: resolve framework types before runtime conditions ([8d0b697](https://github.com/craft-native/craft/commit/8d0b697)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: validate tag and workspace identity before publishing ([ed54a43](https://github.com/craft-native/craft/commit/ed54a43)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: sign the macOS CLI without app sandbox ([61674f3](https://github.com/craft-native/craft/commit/61674f3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **sdk**: embed a relocatable package version ([d54ba84](https://github.com/craft-native/craft/commit/d54ba84)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: gate npm publishing on packed workspace artifacts ([594c300](https://github.com/craft-native/craft/commit/594c300)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **svelte**: include the published source entry ([83d767d](https://github.com/craft-native/craft/commit/83d767d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile**: ship standalone builder declarations ([1911c60](https://github.com/craft-native/craft/commit/1911c60)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: preserve busy errors through dispatch ([661aef9](https://github.com/craft-native/craft/commit/661aef9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **location**: unify watch handles across mobile surfaces ([f58cb78](https://github.com/craft-native/craft/commit/f58cb78)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: report busy permission and device pools ([2536781](https://github.com/craft-native/craft/commit/2536781)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: report busy service pools ([f47b23e](https://github.com/craft-native/craft/commit/f47b23e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: report busy data and picker pools ([9c9e72b](https://github.com/craft-native/craft/commit/9c9e72b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: report busy async media and auth pools ([82a0bd9](https://github.com/craft-native/craft/commit/82a0bd9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: recover remote loads after connectivity returns ([7d55a7d](https://github.com/craft-native/craft/commit/7d55a7d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: ask again when Core Location has no fix yet, rather than failing the caller ([d4f6672](https://github.com/craft-native/craft/commit/d4f6672)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#260](https://github.com/craft-native/craft/issues/260))
- **sdk**: schedule a notification for its scheduleAt, not immediately ([8890fec](https://github.com/craft-native/craft/commit/8890fec)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#258](https://github.com/craft-native/craft/issues/258))
- **ios**: schedule a notification with the data the page gave it ([e12da07](https://github.com/craft-native/craft/commit/e12da07)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **types**: declare craftNotificationReceived in the SDK's window event map ([4b67259](https://github.com/craft-native/craft/commit/4b67259)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: hand a notification tap that launches the app to the page that asks for it ([97bb0a2](https://github.com/craft-native/craft/commit/97bb0a2)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#198](https://github.com/craft-native/craft/issues/198))
- **ios**: fall back to the bundle only when the remote is out of reach, and come back ([52c3b12](https://github.com/craft-native/craft/commit/52c3b12)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#252](https://github.com/craft-native/craft/issues/252))
- **ios**: resolve openSettings' selector before the lease, and say why two actions have no deadline ([efa348e](https://github.com/craft-native/craft/commit/efa348e)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#223](https://github.com/craft-native/craft/issues/223), [#223](https://github.com/craft-native/craft/issues/223), [#223](https://github.com/craft-native/craft/issues/223), [#223](https://github.com/craft-native/craft/issues/223))
- **ios**: give getHealthData and saveHealthWorkout deadlines, on the shared block table ([c9668ea](https://github.com/craft-native/craft/commit/c9668ea)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#223](https://github.com/craft-native/craft/issues/223), [#223](https://github.com/craft-native/craft/issues/223))
- **ios**: give scheduleNotification's add a deadline, starting on the grant ([a6b5d36](https://github.com/craft-native/craft/commit/a6b5d36)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#223](https://github.com/craft-native/craft/issues/223), [#223](https://github.com/craft-native/craft/issues/223))
- **ios**: give getPendingNotifications a deadline, on the shared block table ([01eb383](https://github.com/craft-native/craft/commit/01eb383)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#223](https://github.com/craft-native/craft/issues/223), [#223](https://github.com/craft-native/craft/issues/223), [#223](https://github.com/craft-native/craft/issues/223))
- **ios**: answer a malformed argument instead of leaving the page waiting ([24982f7](https://github.com/craft-native/craft/commit/24982f7)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#221](https://github.com/craft-native/craft/issues/221))
- **ios**: give the Swift-only calls that wait on a framework callback a deadline ([226a13e](https://github.com/craft-native/craft/commit/226a13e)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#224](https://github.com/craft-native/craft/issues/224), [#211](https://github.com/craft-native/craft/issues/211))
- **ios**: give each page load callback ids no earlier load is still owed ([2f4e079](https://github.com/craft-native/craft/commit/2f4e079)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#226](https://github.com/craft-native/craft/issues/226), [#211](https://github.com/craft-native/craft/issues/211))
- **ios**: answer the lease a hop was queued for, not whichever call holds the slot ([6502f39](https://github.com/craft-native/craft/commit/6502f39)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#225](https://github.com/craft-native/craft/issues/225))

## ♻️ Code Refactoring

- **ios**: lift #211's owed-block design out of Siri, so other actions can use it ([02f9db8](https://github.com/craft-native/craft/commit/02f9db8)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#223](https://github.com/craft-native/craft/issues/223), [#211](https://github.com/craft-native/craft/issues/211), [#211](https://github.com/craft-native/craft/issues/211), [#223](https://github.com/craft-native/craft/issues/223), [#211](https://github.com/craft-native/craft/issues/211))

## 📝 Documentation

- **agents**: brief Codex on the environment a fresh checkout cannot infer ([1b6a10b](https://github.com/craft-native/craft/commit/1b6a10b)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## ✅ Tests

- **ios**: bind the fallback reset assertion to the recovery function ([febb090](https://github.com/craft-native/craft/commit/febb090)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#252](https://github.com/craft-native/craft/issues/252))
- **ci**: launch the versioned native binary ([3a5ceb5](https://github.com/craft-native/craft/commit/3a5ceb5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: enforce a cold-start notification deadline ([de856c7](https://github.com/craft-native/craft/commit/de856c7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **sdk**: isolate window routing handles across reruns ([e41de98](https://github.com/craft-native/craft/commit/e41de98)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: tap a notification the page scheduled with data, and judge what it hands back ([c5809c8](https://github.com/craft-native/craft/commit/c5809c8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: push to the open app after the tap, and judge what onReceive hands the page ([d201de9](https://github.com/craft-native/craft/commit/d201de9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: tap a real pushed notification that launches the app, and judge what the page gets ([9879ea5](https://github.com/craft-native/craft/commit/9879ea5)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#255](https://github.com/craft-native/craft/issues/255))
- **ios**: require a deadline per parked call, or a written reason for none ([2caecba](https://github.com/craft-native/craft/commit/2caecba)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#223](https://github.com/craft-native/craft/issues/223), [#248](https://github.com/craft-native/craft/issues/248))
- **android**: compare each JNI descriptor with its Kotlin external fun ([f4377dd](https://github.com/craft-native/craft/commit/f4377dd)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#230](https://github.com/craft-native/craft/issues/230))

## 💚 Continuous Integration

- **security**: run the shipping-scope gate on every SBOM scan ([08676a8](https://github.com/craft-native/craft/commit/08676a8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **security**: gate pull requests and releases on reviewed advisories ([b02d2f9](https://github.com/craft-native/craft/commit/b02d2f9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- gate release on shipped artifact findings ([5d65a10](https://github.com/craft-native/craft/commit/5d65a10)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🔧 Chores

- release v0.0.93 ([04273c8](https://github.com/craft-native/craft/commit/04273c8)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: pin artifact download action ([052eacf](https://github.com/craft-native/craft/commit/052eacf)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **deps**: refresh shared development tooling ([a75b5e5](https://github.com/craft-native/craft/commit/a75b5e5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **deps**: refresh Vue patch and verify packed SSR ([a0a99db](https://github.com/craft-native/craft/commit/a0a99db)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🎉 Miscellaneous

- Merge pull request #315 from craft-native/codex/pin-artifact-download ([d92feec](https://github.com/craft-native/craft/commit/d92feec)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#315](https://github.com/craft-native/craft/issues/315), [#315](https://github.com/craft-native/craft/issues/315))

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.91...v0.0.92)

## 🚀 Features

- **android**: actually ship the Zig runtime, and let it speak ([911016e](https://github.com/craft-native/craft/commit/911016e)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🐛 Bug Fixes

- **deep-links**: deliver the launch link once to a craftReady handler ([82399ca](https://github.com/craft-native/craft/commit/82399ca)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: hand the launch link to the page that subscribes for it ([077fcac](https://github.com/craft-native/craft/commit/077fcac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: settle a Siri shortcut removal whose completion never comes ([7dac516](https://github.com/craft-native/craft/commit/7dac516)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **haptics**: keep the framework haptic helpers from failing on haptics left off ([d60e2fd](https://github.com/craft-native/craft/commit/d60e2fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: hand the page the answers native was already sending ([484a652](https://github.com/craft-native/craft/commit/484a652)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: hand a cold-start link to the page that subscribes for it ([7ac9408](https://github.com/craft-native/craft/commit/7ac9408)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: launch iOS apps without a pty, so a cold simulator cannot eat the budget ([29d48fe](https://github.com/craft-native/craft/commit/29d48fe)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: resolve share() with whether the person picked an app ([c7e9465](https://github.com/craft-native/craft/commit/c7e9465)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: let share() settle the promise its native side answers ([cc3c769](https://github.com/craft-native/craft/commit/cc3c769)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: make every Zig decline speak, and prove Zig answers ([b81fd40](https://github.com/craft-native/craft/commit/b81fd40)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: link bionic, so the Zig runtime actually loads ([2bb2f56](https://github.com/craft-native/craft/commit/2bb2f56)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile**: six defects the new end-to-end suite found on real devices ([080e5ae](https://github.com/craft-native/craft/commit/080e5ae)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## ⚡ Performance Improvements

- **android**: ship libcraft.so without its DWARF, and keep the DWARF for symbols ([44ce7b8](https://github.com/craft-native/craft/commit/44ce7b8)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧪 Tests

- **mobile-e2e**: cold-start Android through a link, both ways iOS does ([ccb14c1](https://github.com/craft-native/craft/commit/ccb14c1)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: hear haptic, vibrate, speech and watch answers on a simulator ([71c8a31](https://github.com/craft-native/craft/commit/71c8a31)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: install the Watch-enabled app and read the APNs environment it signs ([8f5f536](https://github.com/craft-native/craft/commit/8f5f536)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: prove Android reports approximate location as granted ([dd278b7](https://github.com/craft-native/craft/commit/dd278b7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: prove iOS location settles, and that Zig served it ([3fc2f94](https://github.com/craft-native/craft/commit/3fc2f94)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: dismiss the real Android share menu and require false ([9c88cc6](https://github.com/craft-native/craft/commit/9c88cc6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: run the Android suite twice, and say which side answered ([598128d](https://github.com/craft-native/craft/commit/598128d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: put the suite on a real simulator and a real emulator ([d2bc33b](https://github.com/craft-native/craft/commit/d2bc33b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile-e2e**: a self-driving page, and rules for reading what it says ([2466726](https://github.com/craft-native/craft/commit/2466726)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧹 Chores

- release v0.0.92 ([1ee996b](https://github.com/craft-native/craft/commit/1ee996b)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## Contributors

- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.90...v0.0.91)

## 🚀 Features

- **android**: guard native promise channels ([4e99a29](https://github.com/craft-native/craft/commit/4e99a29)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: destroy typed child windows ([f757386](https://github.com/craft-native/craft/commit/f757386)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: execute scripts in typed handles ([ec98e12](https://github.com/craft-native/craft/commit/ec98e12)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: route child events to creator ([df6b01a](https://github.com/craft-native/craft/commit/df6b01a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile**: return typed Live Activity handles ([07f2342](https://github.com/craft-native/craft/commit/07f2342)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: open PDFs through Zig ([d750fe2](https://github.com/craft-native/craft/commit/d750fe2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: process ML images through Zig ([827bd81](https://github.com/craft-native/craft/commit/827bd81)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: query billing through Zig ([8b18448](https://github.com/craft-native/craft/commit/8b18448)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: capture screenshots through Zig ([6226eed](https://github.com/craft-native/craft/commit/6226eed)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: manage deep links in Zig ([446f9a7](https://github.com/craft-native/craft/commit/446f9a7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: record audio through Zig ([9ebc1e7](https://github.com/craft-native/craft/commit/9ebc1e7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: recognize speech through Zig ([236ccb6](https://github.com/craft-native/craft/commit/236ccb6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: request app reviews through Zig ([576317c](https://github.com/craft-native/craft/commit/576317c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: launch contact picker in Zig ([b6c35c4](https://github.com/craft-native/craft/commit/b6c35c4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: launch file and video pickers in Zig — ratchet 48 -> 46 ([5cf20dd](https://github.com/craft-native/craft/commit/5cf20dd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: authenticate through Zig — ratchet 49 -> 48 ([c743eaf](https://github.com/craft-native/craft/commit/c743eaf)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: launch the image picker pair in Zig — ratchet 51 -> 49 ([2d2ba47](https://github.com/craft-native/craft/commit/2d2ba47)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: getCurrentPosition in Zig — ratchet 52 -> 51 (#188) ([c425a16](https://github.com/craft-native/craft/commit/c425a16)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#188](https://github.com/craft-native/craft/issues/188), [#188](https://github.com/craft-native/craft/issues/188))
- **android**: the motion pair, and org.json's numbers — ratchet 54 -> 52 (#187) ([be465f9](https://github.com/craft-native/craft/commit/be465f9)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#187](https://github.com/craft-native/craft/issues/187), [#187](https://github.com/craft-native/craft/issues/187))
- **android**: the Bluetooth scan pair in Zig — ratchet 56 -> 54 (#186) ([f4889d6](https://github.com/craft-native/craft/commit/f4889d6)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#186](https://github.com/craft-native/craft/issues/186), [#186](https://github.com/craft-native/craft/issues/186))
- **android**: the app-state trio in Zig — ratchet 59 -> 56 (#184) ([1c7a2c4](https://github.com/craft-native/craft/commit/1c7a2c4)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#184](https://github.com/craft-native/craft/issues/184), [#184](https://github.com/craft-native/craft/issues/184))
- **android**: the first listener shim, and network monitoring on it — 61 -> 59 (#183) ([346887c](https://github.com/craft-native/craft/commit/346887c)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#183](https://github.com/craft-native/craft/issues/183), [#183](https://github.com/craft-native/craft/issues/183))
- **android**: the location-recording controls in Zig — ratchet 65 -> 61 (#181) ([b6eef54](https://github.com/craft-native/craft/commit/b6eef54)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#181](https://github.com/craft-native/craft/issues/181), [#181](https://github.com/craft-native/craft/issues/181))
- **android**: the recording store's two reads in Zig — ratchet 67 -> 65 (#177) ([719f70a](https://github.com/craft-native/craft/commit/719f70a)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#177](https://github.com/craft-native/craft/issues/177), [#177](https://github.com/craft-native/craft/issues/177))
- **android**: downloadFile and saveFile in Zig — ratchet 69 -> 67 (#176) ([5849ef7](https://github.com/craft-native/craft/commit/5849ef7)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#176](https://github.com/craft-native/craft/issues/176), [#176](https://github.com/craft-native/craft/issues/176))
- **android**: setKeepAwake through the trampoline — ratchet 70 -> 69 (#174) ([5f83fae](https://github.com/craft-native/craft/commit/5f83fae)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#174](https://github.com/craft-native/craft/issues/174), [#174](https://github.com/craft-native/craft/issues/174))
- **android**: a main-thread trampoline, and the orientation pair to prove it (#173) ([a94ff26](https://github.com/craft-native/craft/commit/a94ff26)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#173](https://github.com/craft-native/craft/issues/173), [#173](https://github.com/craft-native/craft/issues/173))
- **android**: the immediate half of scheduleNotification — ratchet 73 -> 72 (#172) ([f79018b](https://github.com/craft-native/craft/commit/f79018b)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#172](https://github.com/craft-native/craft/issues/172), [#172](https://github.com/craft-native/craft/issues/172))
- **android**: the shortcut pair in Zig — ratchet 75 -> 73 (#171) ([084c56d](https://github.com/craft-native/craft/commit/084c56d)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#171](https://github.com/craft-native/craft/issues/171), [#171](https://github.com/craft-native/craft/issues/171))
- **android**: the widget pair in Zig — ratchet 77 -> 75 (#167) ([be8d85c](https://github.com/craft-native/craft/commit/be8d85c)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#167](https://github.com/craft-native/craft/issues/167), [#167](https://github.com/craft-native/craft/issues/167))
- **android**: the contacts pair in Zig — ratchet 79 → 77 (#166) ([15e65a5](https://github.com/craft-native/craft/commit/15e65a5)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#166](https://github.com/craft-native/craft/issues/166), [#166](https://github.com/craft-native/craft/issues/166))
- **android**: the shared-item trio in Zig — ratchet 82 -> 79 (#161) ([f4cce95](https://github.com/craft-native/craft/commit/f4cce95)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#161](https://github.com/craft-native/craft/issues/161), [#161](https://github.com/craft-native/craft/issues/161))
- **android**: dbExecute and dbQuery in Zig — ratchet 84 -> 82 (#160) ([1788f48](https://github.com/craft-native/craft/commit/1788f48)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#160](https://github.com/craft-native/craft/issues/160), [#160](https://github.com/craft-native/craft/issues/160))
- **android**: getCalendarEvents and createCalendarEvent in Zig — ratchet 86 → 84 (#158) ([0ad9cfb](https://github.com/craft-native/craft/commit/0ad9cfb)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#158](https://github.com/craft-native/craft/issues/158), [#158](https://github.com/craft-native/craft/issues/158))
- **android**: deleteCalendarEvent — the first action to answer through the channel (#155) ([c65c927](https://github.com/craft-native/craft/commit/c65c927)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#155](https://github.com/craft-native/craft/issues/155), [#155](https://github.com/craft-native/craft/issues/155))
- **android**: the reply channel, so async actions become reachable (#152) ([4dc81da](https://github.com/craft-native/craft/commit/4dc81da)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#152](https://github.com/craft-native/craft/issues/152), [#152](https://github.com/craft-native/craft/issues/152))
- **android**: the notification cancels, and the flashlight pair deferred (#151) ([699d961](https://github.com/craft-native/craft/commit/699d961)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#151](https://github.com/craft-native/craft/issues/151), [#151](https://github.com/craft-native/craft/issues/151))
- **android**: haptic and vibrate — ratchet 91 -> 89 (#150) ([a6d9fe1](https://github.com/craft-native/craft/commit/a6d9fe1)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#150](https://github.com/craft-native/craft/issues/150), [#150](https://github.com/craft-native/craft/issues/150))
- **android**: the secure-storage quartet — ratchet 95 -> 91 (#147) ([9cfb210](https://github.com/craft-native/craft/commit/9cfb210)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#147](https://github.com/craft-native/craft/issues/147), [#147](https://github.com/craft-native/craft/issues/147))
- **android**: getNetworkStatus — the action iOS cannot serve (#146) ([88d589f](https://github.com/craft-native/craft/commit/88d589f)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#146](https://github.com/craft-native/craft/issues/146), [#146](https://github.com/craft-native/craft/issues/146))
- **android**: openURL and share — ratchet 98 -> 96 (#145) ([3d9f9f8](https://github.com/craft-native/craft/commit/3d9f9f8)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#145](https://github.com/craft-native/craft/issues/145), [#145](https://github.com/craft-native/craft/issues/145))
- **android**: the clipboard pair — ratchet 100 -> 98 (#144) ([dcc457a](https://github.com/craft-native/craft/commit/dcc457a)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#144](https://github.com/craft-native/craft/issues/144), [#144](https://github.com/craft-native/craft/issues/144))
- **android**: getMemoryUsage and log — ratchet 102 -> 100 (#143) ([dd4500b](https://github.com/craft-native/craft/commit/dd4500b)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#143](https://github.com/craft-native/craft/issues/143), [#143](https://github.com/craft-native/craft/issues/143))
- **android**: the seam — Kotlin can now call into Zig (#138) ([5d58ad2](https://github.com/craft-native/craft/commit/5d58ad2)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#138](https://github.com/craft-native/craft/issues/138), [#138](https://github.com/craft-native/craft/issues/138))

## 🐛 Bug Fixes

- **ios**: require Contacts operations before settling callbacks ([32ac502](https://github.com/craft-native/craft/commit/32ac502)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: settle calendar callbacks after EventKit operations ([c67256f](https://github.com/craft-native/craft/commit/c67256f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- avoid obsolete Android SDK tools package in CI ([e032105](https://github.com/craft-native/craft/commit/e032105)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **macos**: map every typed vibrancy material ([00b0b21](https://github.com/craft-native/craft/commit/00b0b21)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **macos**: parse complete opacity numbers ([8c550cc](https://github.com/craft-native/craft/commit/8c550cc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **macos**: decode window titles before AppKit ([2db4045](https://github.com/craft-native/craft/commit/2db4045)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: generate complete Watch companion ([6bd84f4](https://github.com/craft-native/craft/commit/6bd84f4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: select APNs environment by build config ([611be12](https://github.com/craft-native/craft/commit/611be12)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: honor location request options ([c626116](https://github.com/craft-native/craft/commit/c626116)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: settle silent location requests ([4fe86f0](https://github.com/craft-native/craft/commit/4fe86f0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: contain page delivery failures ([092222d](https://github.com/craft-native/craft/commit/092222d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: claim health permission results once ([e636923](https://github.com/craft-native/craft/commit/e636923)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: release silent location requests ([4f4d581](https://github.com/craft-native/craft/commit/4f4d581)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject requests after bridge close ([14237ed](https://github.com/craft-native/craft/commit/14237ed)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: include product titles ([210a979](https://github.com/craft-native/craft/commit/210a979)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: align typed mutation replies ([e398e1d](https://github.com/craft-native/craft/commit/e398e1d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: type watch reachability replies ([af9ecf7](https://github.com/craft-native/craft/commit/af9ecf7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject eager native call failures ([dbde0b0](https://github.com/craft-native/craft/commit/dbde0b0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle before permission prompts ([25da993](https://github.com/craft-native/craft/commit/25da993)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: gate JavaScript delivery after close ([7e3529b](https://github.com/craft-native/craft/commit/7e3529b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: close permission request races ([bb77157](https://github.com/craft-native/craft/commit/bb77157)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: suppress stale health replies ([02f2dc4](https://github.com/craft-native/craft/commit/02f2dc4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: cancel stale main-thread tasks ([97439a8](https://github.com/craft-native/craft/commit/97439a8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: ignore late activity results ([14f1caa](https://github.com/craft-native/craft/commit/14f1caa)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: register orphaned promise channels ([e18993e](https://github.com/craft-native/craft/commit/e18993e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: invalidate queued promise replies ([e7fa1d6](https://github.com/craft-native/craft/commit/e7fa1d6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle ML promise tasks once ([d6f2975](https://github.com/craft-native/craft/commit/d6f2975)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: guard interactive promise callbacks ([4503dcc](https://github.com/craft-native/craft/commit/4503dcc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: isolate current location callbacks ([99d4208](https://github.com/craft-native/craft/commit/99d4208)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle billing callbacks once ([4b7de91](https://github.com/craft-native/craft/commit/4b7de91)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject unreadable picked contacts ([3b050ac](https://github.com/craft-native/craft/commit/3b050ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject widget reload failures ([d65efb0](https://github.com/craft-native/craft/commit/d65efb0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject location setup failures ([8fbb9e0](https://github.com/craft-native/craft/commit/8fbb9e0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: initialize billing restores ([422943d](https://github.com/craft-native/craft/commit/422943d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle billing failures ([9b6857c](https://github.com/craft-native/craft/commit/9b6857c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject contact provider failures ([8ed949f](https://github.com/craft-native/craft/commit/8ed949f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle contact picker failures ([8be1a62](https://github.com/craft-native/craft/commit/8be1a62)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle media launcher failures ([ba88e30](https://github.com/craft-native/craft/commit/ba88e30)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle denied camera requests ([25e08c9](https://github.com/craft-native/craft/commit/25e08c9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: require exact bundled app origin ([20aa59c](https://github.com/craft-native/craft/commit/20aa59c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: validate Health Connect authorization ([60d584d](https://github.com/craft-native/craft/commit/60d584d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: stop failed location recordings ([0e7c40d](https://github.com/craft-native/craft/commit/0e7c40d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: guard web asset replacement ([287b93a](https://github.com/craft-native/craft/commit/287b93a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: validate generator input files ([efd2e4d](https://github.com/craft-native/craft/commit/efd2e4d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: normalize SDK and icon inputs ([b137374](https://github.com/craft-native/craft/commit/b137374)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle and release fresh location requests ([23970c6](https://github.com/craft-native/craft/commit/23970c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: release bridge resources on destroy ([c0cae51](https://github.com/craft-native/craft/commit/c0cae51)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: support approximate location operations ([3fa3b2d](https://github.com/craft-native/craft/commit/3fa3b2d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: omit local paths from app assets ([57a89ce](https://github.com/craft-native/craft/commit/57a89ce)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: validate remote project configuration ([34e5398](https://github.com/craft-native/craft/commit/34e5398)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: sanitize Gradle project names ([1ac7a80](https://github.com/craft-native/craft/commit/1ac7a80)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: preserve JNI bindings in release builds ([fb68aff](https://github.com/craft-native/craft/commit/fb68aff)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: validate generated project metadata ([e9f9118](https://github.com/craft-native/craft/commit/e9f9118)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: stage background location requests ([1289930](https://github.com/craft-native/craft/commit/1289930)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: always generate location support types ([2383abb](https://github.com/craft-native/craft/commit/2383abb)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: accept approximate location grants ([780e952](https://github.com/craft-native/craft/commit/780e952)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: replace Quick Look items atomically ([e5e1a42](https://github.com/craft-native/craft/commit/e5e1a42)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: validate context menu payloads ([4b7e828](https://github.com/craft-native/craft/commit/4b7e828)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: validate component payload shapes ([e0e7e9e](https://github.com/craft-native/craft/commit/e0e7e9e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: validate space payload shapes ([9cb34ed](https://github.com/craft-native/craft/commit/9cb34ed)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: replace space list updates ([108c646](https://github.com/craft-native/craft/commit/108c646)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: replace space switchers atomically ([e6259b3](https://github.com/craft-native/craft/commit/e6259b3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: retain close event subscriptions ([c64acb2](https://github.com/craft-native/craft/commit/c64acb2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: decode typed window identities ([435569d](https://github.com/craft-native/craft/commit/435569d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: reject conflicting handle owners ([6aaa3b1](https://github.com/craft-native/craft/commit/6aaa3b1)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: reserve the main handle ([6dcb8f4](https://github.com/craft-native/craft/commit/6dcb8f4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: retain content during restore ([fb37a06](https://github.com/craft-native/craft/commit/fb37a06)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: preserve ownership on failed mutations ([31db8d4](https://github.com/craft-native/craft/commit/31db8d4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: prepare typed open atomically ([481dc1d](https://github.com/craft-native/craft/commit/481dc1d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: own context menu lifetimes ([67ff699](https://github.com/craft-native/craft/commit/67ff699)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: enforce registry capacity ([c345ade](https://github.com/craft-native/craft/commit/c345ade)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: route gestures to their owner ([dd7dbb3](https://github.com/craft-native/craft/commit/dd7dbb3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: tear down component graphs safely ([10d84cb](https://github.com/craft-native/craft/commit/10d84cb)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **native-ui**: make component creation transactional ([73a0bd7](https://github.com/craft-native/craft/commit/73a0bd7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: partition native sidebar state ([dcb063f](https://github.com/craft-native/craft/commit/dcb063f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: scope native UI key callbacks ([f47727a](https://github.com/craft-native/craft/commit/f47727a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: isolate native UI state ([2c2591f](https://github.com/craft-native/craft/commit/2c2591f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: preserve native UI primary target ([6079fad](https://github.com/craft-native/craft/commit/6079fad)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: pass sender to action selectors ([beff989](https://github.com/craft-native/craft/commit/beff989)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: balance sidebar WebKit ownership ([efee44a](https://github.com/craft-native/craft/commit/efee44a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: balance runtime WebKit ownership ([68c6b5d](https://github.com/craft-native/craft/commit/68c6b5d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: bind delegates to webview lifetime ([486d190](https://github.com/craft-native/craft/commit/486d190)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: release retained chrome observers ([2345dd3](https://github.com/craft-native/craft/commit/2345dd3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: preserve primary callback target ([2e63c40](https://github.com/craft-native/craft/commit/2e63c40)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: emit fullscreen lifecycle events ([29c1d4f](https://github.com/craft-native/craft/commit/29c1d4f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: revive retained handles on reopen ([7a16e82](https://github.com/craft-native/craft/commit/7a16e82)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: honor remaining creation styles ([82e88de](https://github.com/craft-native/craft/commit/82e88de)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: apply runtime size constraints ([b314bdf](https://github.com/craft-native/craft/commit/b314bdf)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: honor runtime appearance options ([b2e47b5](https://github.com/craft-native/craft/commit/b2e47b5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: escape created handle names ([a560f85](https://github.com/craft-native/craft/commit/a560f85)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: route focused handle lookup ([669e8a6](https://github.com/craft-native/craft/commit/669e8a6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: settle unavailable location services ([6b080f6](https://github.com/craft-native/craft/commit/6b080f6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: expose native permissions bridge ([bb5c1b5](https://github.com/craft-native/craft/commit/bb5c1b5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: route content loads to handles ([d064807](https://github.com/craft-native/craft/commit/d064807)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: complete common handle mutations ([0d07cee](https://github.com/craft-native/craft/commit/0d07cee)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: implement typed handle getters ([ac1984c](https://github.com/craft-native/craft/commit/ac1984c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: route native surfaces to sender ([d02c4c3](https://github.com/craft-native/craft/commit/d02c4c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: isolate sidebar material state ([1b2a185](https://github.com/craft-native/craft/commit/1b2a185)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: keep native events window-scoped ([f7989bc](https://github.com/craft-native/craft/commit/f7989bc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **sdk**: initialize window API without DOM globals ([a5f5ab4](https://github.com/craft-native/craft/commit/a5f5ab4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: address retained window handles ([c7909a0](https://github.com/craft-native/craft/commit/c7909a0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: route media activity results ([19dc04b](https://github.com/craft-native/craft/commit/19dc04b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: return completed video recordings ([61e86b0](https://github.com/craft-native/craft/commit/61e86b0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile**: deliver native event subscriptions ([c37c221](https://github.com/craft-native/craft/commit/c37c221)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **mobile**: align typed bridge methods ([0e24305](https://github.com/craft-native/craft/commit/0e24305)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: remove redundant plist proxy gates ([c66f499](https://github.com/craft-native/craft/commit/c66f499)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: report app badges unsupported ([d677e1a](https://github.com/craft-native/craft/commit/d677e1a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: report database row counts ([a457fda](https://github.com/craft-native/craft/commit/a457fda)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject calendar provider failures ([1f7075e](https://github.com/craft-native/craft/commit/1f7075e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: persist local auth sessions ([cb9099c](https://github.com/craft-native/craft/commit/cb9099c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: batch contact provider queries ([691fb93](https://github.com/craft-native/craft/commit/691fb93)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: remove unreachable voice action registration ([b8812db](https://github.com/craft-native/craft/commit/b8812db)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject malformed save data URLs ([273bfa0](https://github.com/craft-native/craft/commit/273bfa0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: escape background task rejection ([3cb19a8](https://github.com/craft-native/craft/commit/3cb19a8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject unavailable background tasks ([e91c493](https://github.com/craft-native/craft/commit/e91c493)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: track location watches by id ([93923c3](https://github.com/craft-native/craft/commit/93923c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: make network monitoring idempotent ([5cc3fd0](https://github.com/craft-native/craft/commit/5cc3fd0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: reject Bluetooth scans that do not start ([5c3fd3c](https://github.com/craft-native/craft/commit/5c3fd3c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **cli**: pin scaffolded SDK versions ([593cb04](https://github.com/craft-native/craft/commit/593cb04)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- support both Zig 0.17 mode spellings ([ac02206](https://github.com/craft-native/craft/commit/ac02206)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- preserve WindowBuilder options ([11b7071](https://github.com/craft-native/craft/commit/11b7071)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- support current Zig 0.17 optimize modes ([1f19050](https://github.com/craft-native/craft/commit/1f19050)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: text going to the JVM is modified UTF-8, and was not being (#168) ([d3be3e1](https://github.com/craft-native/craft/commit/d3be3e1)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#168](https://github.com/craft-native/craft/issues/168), [#168](https://github.com/craft-native/craft/issues/168))
- **android**: jsQuote takes Any?, because three call sites are not strings (#164) ([d9ab3d4](https://github.com/craft-native/craft/commit/d9ab3d4)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#164](https://github.com/craft-native/craft/issues/164), [#164](https://github.com/craft-native/craft/issues/164))
- **android**: an apostrophe in a reply hangs the page forever (#156) ([69b52de](https://github.com/craft-native/craft/commit/69b52de)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#156](https://github.com/craft-native/craft/issues/156), [#156](https://github.com/craft-native/craft/issues/156))
- **build**: three test artifacts reach Carbon and none of them linked it (#139) ([c5b8146](https://github.com/craft-native/craft/commit/c5b8146)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#139](https://github.com/craft-native/craft/issues/139), [#139](https://github.com/craft-native/craft/issues/139))

## ♻️ Code Refactoring

- **android**: centralize promise delivery ([b58346a](https://github.com/craft-native/craft/commit/b58346a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: guard lifecycle promise channels ([1407390](https://github.com/craft-native/craft/commit/1407390)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: guard device promise channels ([a3ad578](https://github.com/craft-native/craft/commit/a3ad578)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: guard data promise channels ([3b2f560](https://github.com/craft-native/craft/commit/3b2f560)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: one SharedPreferences helper, after the third caller turned out to be dead (#170) ([38d1680](https://github.com/craft-native/craft/commit/38d1680)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#170](https://github.com/craft-native/craft/issues/170), [#170](https://github.com/craft-native/craft/issues/170))

## 📚 Documentation

- **ios**: define fail-closed bridge contract ([5140171](https://github.com/craft-native/craft/commit/5140171)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: align setup with generator validation ([5887eb9](https://github.com/craft-native/craft/commit/5887eb9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: document trusted remote configuration ([5d7a1eb](https://github.com/craft-native/craft/commit/5d7a1eb)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: clarify permission and template checks ([2b199f2](https://github.com/craft-native/craft/commit/2b199f2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: record Touch Bar ownership ([2198ce0](https://github.com/craft-native/craft/commit/2198ce0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: map multi-window ownership ([84a87df](https://github.com/craft-native/craft/commit/84a87df)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: describe owned child events ([a0afb42](https://github.com/craft-native/craft/commit/a0afb42)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: classify generated bridge deferrals ([05fd2f7](https://github.com/craft-native/craft/commit/05fd2f7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: thirteen more deferrals, so the remaining 65 reads honestly (#180) ([b64db45](https://github.com/craft-native/craft/commit/b64db45)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#180](https://github.com/craft-native/craft/issues/180), [#180](https://github.com/craft-native/craft/issues/180))

## 🧪 Tests

- compile generated iOS and Watch templates in CI ([3c17591](https://github.com/craft-native/craft/commit/3c17591)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **ios**: exercise location settlement on simulator ([b8e7889](https://github.com/craft-native/craft/commit/b8e7889)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: inventory promise channels ([24a213d](https://github.com/craft-native/craft/commit/24a213d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: remove deleted template inputs ([baec126](https://github.com/craft-native/craft/commit/baec126)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: detect unresolved template markers ([611e738](https://github.com/craft-native/craft/commit/611e738)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: compile generated Kotlin projects ([6f3a4d7](https://github.com/craft-native/craft/commit/6f3a4d7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: cover recreation after destroy ([f972644](https://github.com/craft-native/craft/commit/f972644)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: classify permission bridge ownership ([bef28ac](https://github.com/craft-native/craft/commit/bef28ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **window**: type bridge routing mock ([dc10e91](https://github.com/craft-native/craft/commit/dc10e91)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: eleven refusals recorded, so the ratchet cannot be gamed (#153) ([1584d8f](https://github.com/craft-native/craft/commit/1584d8f)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#153](https://github.com/craft-native/craft/issues/153), [#153](https://github.com/craft-native/craft/issues/153))
- **android**: the deferral table, and the no-op it was needed for (#149) ([bbbaf34](https://github.com/craft-native/craft/commit/bbbaf34)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#149](https://github.com/craft-native/craft/issues/149), [#149](https://github.com/craft-native/craft/issues/149))
- **android**: the ratchet, and the two seams JNI leaves unchecked (#142) ([949f786](https://github.com/craft-native/craft/commit/949f786)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#142](https://github.com/craft-native/craft/issues/142), [#142](https://github.com/craft-native/craft/issues/142))
- **bridge**: the other direction — what window.craft promises (#141) ([c5e4756](https://github.com/craft-native/craft/commit/c5e4756)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#141](https://github.com/craft-native/craft/issues/141), [#141](https://github.com/craft-native/craft/issues/141))

## 🤖 Continuous Integration

- **docs**: reject broken API index links ([46181fa](https://github.com/craft-native/craft/commit/46181fa)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- cancel superseded branch workflows ([620975c](https://github.com/craft-native/craft/commit/620975c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **android**: use current setup actions ([3d12299](https://github.com/craft-native/craft/commit/3d12299)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 🧹 Chores

- **android**: remove unreachable Kotlin templates ([79127a0](https://github.com/craft-native/craft/commit/79127a0)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.89...v0.0.90)

## 🐛 Bug Fixes

- **window**: carry the new options on every platform's WindowStyle ([3f4980c](https://github.com/craft-native/craft/commit/3f4980c)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.90 ([de95502](https://github.com/craft-native/craft/commit/de95502)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.88...v0.0.89)

## 🚀 Features

- **window**: let an app keep what its page stores ([d978eb3](https://github.com/craft-native/craft/commit/d978eb3)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: let a page turn off the chrome Craft draws for it ([c35ad4e](https://github.com/craft-native/craft/commit/c35ad4e)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: a second window, and the window that asked ([69d65b4](https://github.com/craft-native/craft/commit/69d65b4)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **window**: answer the window that asked, not the one built last ([e26c90b](https://github.com/craft-native/craft/commit/e26c90b)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.89 ([9d8f130](https://github.com/craft-native/craft/commit/9d8f130)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.87...v0.0.88)

## 🚀 Features

- **updater**: verify with codesign before swapping, and swap atomically ([80bbb26](https://github.com/craft-native/craft/commit/80bbb26)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: getDeviceInfo in Zig, and the JNI calls it needed (#137) ([b89d4b6](https://github.com/craft-native/craft/commit/b89d4b6)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#137](https://github.com/craft-native/craft/issues/137), [#137](https://github.com/craft-native/craft/issues/137))
- **android**: a JNI runtime layer, and the discipline it has to carry (#136) ([c073afa](https://github.com/craft-native/craft/commit/c073afa)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#136](https://github.com/craft-native/craft/issues/136), [#136](https://github.com/craft-native/craft/issues/136))
- **ios**: haptic, whose reason expired when ios_config landed (#134) ([d92a01b](https://github.com/craft-native/craft/commit/d92a01b)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#134](https://github.com/craft-native/craft/issues/134), [#134](https://github.com/craft-native/craft/issues/134))
- **ios**: AR moves to Zig — ratchet 18 -> 13 (#126) ([87752aa](https://github.com/craft-native/craft/commit/87752aa)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#126](https://github.com/craft-native/craft/issues/126), [#126](https://github.com/craft-native/craft/issues/126))
- **ios**: location recording moves to the manager it always shared — ratchet 23 -> 18 (#125) ([a8a516a](https://github.com/craft-native/craft/commit/a8a516a)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#125](https://github.com/craft-native/craft/issues/125), [#125](https://github.com/craft-native/craft/issues/125))
- **ios**: signInWithApple, and scanQRCode's real reason — ratchet 25 -> 23 (#122) ([f503c4a](https://github.com/craft-native/craft/commit/f503c4a)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#122](https://github.com/craft-native/craft/issues/122), [#122](https://github.com/craft-native/craft/issues/122))
- **ios**: scanNFC — the first migration with no blocker to expire, ratchet 25 -> 24 (#121) ([fbbc041](https://github.com/craft-native/craft/commit/fbbc041)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#121](https://github.com/craft-native/craft/issues/121), [#121](https://github.com/craft-native/craft/issues/121))
- **ios**: scheduleNotification — the deferral that expired on its own, ratchet 26 → 25 (#110) ([f5d28af](https://github.com/craft-native/craft/commit/f5d28af)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#110](https://github.com/craft-native/craft/issues/110), [#110](https://github.com/craft-native/craft/issues/110))
- **ios**: the Zig runtime, offered to a Swift-hosted app (#103) ([b5c609e](https://github.com/craft-native/craft/commit/b5c609e)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#103](https://github.com/craft-native/craft/issues/103), [#103](https://github.com/craft-native/craft/issues/103))
- **ios**: the speech pair closes the last deferral — ratchet 28 -> 26 (#101) ([14fe431](https://github.com/craft-native/craft/commit/14fe431)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#101](https://github.com/craft-native/craft/issues/101), [#101](https://github.com/craft-native/craft/issues/101))

## 🐛 Bug Fixes

- **sdk**: restore craftVoiceAction — the event map is cross-platform (#135) ([848da1d](https://github.com/craft-native/craft/commit/848da1d)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#135](https://github.com/craft-native/craft/issues/135), [#135](https://github.com/craft-native/craft/issues/135))
- **ios**: no gated dispatcher arm can hang the page any more (58 → 0) (#120) ([f2c0fba](https://github.com/craft-native/craft/commit/f2c0fba)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#120](https://github.com/craft-native/craft/issues/120), [#120](https://github.com/craft-native/craft/issues/120))
- **ios**: give the generator a runtimeDir option, and run its tests in CI (#108) ([50badb6](https://github.com/craft-native/craft/commit/50badb6)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#108](https://github.com/craft-native/craft/issues/108), [#108](https://github.com/craft-native/craft/issues/108))
- **ci**: guard the pantry-env evals in package.json too, which #107 missed (#111) ([47858a1](https://github.com/craft-native/craft/commit/47858a1)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#107](https://github.com/craft-native/craft/issues/107), [#111](https://github.com/craft-native/craft/issues/111), [#107](https://github.com/craft-native/craft/issues/107), [#111](https://github.com/craft-native/craft/issues/111))
- **ci**: stop evaluating `pantry env`, which re-installs JS deps mid-job (#107) ([dbbe0af](https://github.com/craft-native/craft/commit/dbbe0af)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#107](https://github.com/craft-native/craft/issues/107), [#107](https://github.com/craft-native/craft/issues/107))
- **ios**: answer the shapes the spec answers, now that a bare false survives (#105) ([7d3e6b7](https://github.com/craft-native/craft/commit/7d3e6b7)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#105](https://github.com/craft-native/craft/issues/105), [#105](https://github.com/craft-native/craft/issues/105))
- **ci**: build the SDK types with the repo's own tsc (and pin the pantry action) (#104) ([d4c214e](https://github.com/craft-native/craft/commit/d4c214e)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#104](https://github.com/craft-native/craft/issues/104), [#104](https://github.com/craft-native/craft/issues/104))
- **lint**: drop fourteen unused imports that pickier now errors on (#102) ([b693fb0](https://github.com/craft-native/craft/commit/b693fb0)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#102](https://github.com/craft-native/craft/issues/102), [#102](https://github.com/craft-native/craft/issues/102))

## 📚 Documentation

- **ios**: correct the permanently-Swift list, 5 of whose 13 entries were migrated (#114) ([3653cf5](https://github.com/craft-native/craft/commit/3653cf5)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#114](https://github.com/craft-native/craft/issues/114), [#114](https://github.com/craft-native/craft/issues/114))
- **ios**: retire three refusal notes that outlived their refusals (#113) ([7567765](https://github.com/craft-native/craft/commit/7567765)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#113](https://github.com/craft-native/craft/issues/113), [#113](https://github.com/craft-native/craft/issues/113))

## 🧪 Tests

- **ios**: every field the spec's replies carry, not just getDeviceInfo's (#129) ([9e5bf0a](https://github.com/craft-native/craft/commit/9e5bf0a)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#129](https://github.com/craft-native/craft/issues/129), [#129](https://github.com/craft-native/craft/issues/129))
- **ios**: check the event channel, the half nothing was checking (#128) ([4a1be4a](https://github.com/craft-native/craft/commit/4a1be4a)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#128](https://github.com/craft-native/craft/issues/128), [#128](https://github.com/craft-native/craft/issues/128))
- **ios**: record registerPush, so every unmigrated action now has a checked reason (#123) ([a7e15e0](https://github.com/craft-native/craft/commit/a7e15e0)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#123](https://github.com/craft-native/craft/issues/123), [#123](https://github.com/craft-native/craft/issues/123))
- **ios**: record every deliberate deferral where something checks it (#119) ([1f7ab69](https://github.com/craft-native/craft/commit/1f7ab69)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#119](https://github.com/craft-native/craft/issues/119), [#119](https://github.com/craft-native/craft/issues/119))

## 🧹 Chores

- release v0.0.88 ([c64c7d5](https://github.com/craft-native/craft/commit/c64c7d5)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: pin zig-js at #876, the first revision that builds on Zig 1963 (#106) ([b6e3fd4](https://github.com/craft-native/craft/commit/b6e3fd4)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#876](https://github.com/craft-native/craft/issues/876), [#106](https://github.com/craft-native/craft/issues/106), [#876](https://github.com/craft-native/craft/issues/876), [#106](https://github.com/craft-native/craft/issues/106))

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.86...v0.0.87)

## 🚀 Features

- **chrome**: publish the window buttons' own rectangle, beside the reserve ([695cca7](https://github.com/craft-native/craft/commit/695cca7)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: a material behind the whole window, not just a sidebar strip ([505334e](https://github.com/craft-native/craft/commit/505334e)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: saveHealthWorkout closes the health tier — ratchet 29 -> 28 (#100) ([d4e9930](https://github.com/craft-native/craft/commit/d4e9930)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#100](https://github.com/craft-native/craft/issues/100), [#100](https://github.com/craft-native/craft/issues/100))
- **ios**: the health query pair — ratchet 31 -> 29 (#99) ([553708c](https://github.com/craft-native/craft/commit/553708c)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#99](https://github.com/craft-native/craft/issues/99), [#99](https://github.com/craft-native/craft/issues/99))
- **ios**: the audio recording pair — ratchet 33 -> 31 (#98) ([7ee78b9](https://github.com/craft-native/craft/commit/7ee78b9)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#98](https://github.com/craft-native/craft/issues/98), [#98](https://github.com/craft-native/craft/issues/98))
- **ios**: the Bluetooth scan pair — ratchet 35 -> 33 (#97) ([59d75b2](https://github.com/craft-native/craft/commit/59d75b2)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#97](https://github.com/craft-native/craft/issues/97), [#97](https://github.com/craft-native/craft/issues/97))
- **ios**: retire three stale refusals — ratchet 38 -> 35 (#96) ([bdfa2ae](https://github.com/craft-native/craft/commit/bdfa2ae)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#96](https://github.com/craft-native/craft/issues/96), [#96](https://github.com/craft-native/craft/issues/96))

## 🧹 Chores

- release v0.0.87 ([3905523](https://github.com/craft-native/craft/commit/3905523)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.85...v0.0.86)

## 🚀 Features

- **ios**: the PDF viewer — ratchet 40 -> 38 (#95) ([bbee0c8](https://github.com/craft-native/craft/commit/bbee0c8)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#95](https://github.com/craft-native/craft/issues/95), [#95](https://github.com/craft-native/craft/issues/95))
- **ios**: biometric prompt and Siri shortcuts — ratchet 43 -> 40 (#94) ([50dee21](https://github.com/craft-native/craft/commit/50dee21)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#94](https://github.com/craft-native/craft/issues/94), [#94](https://github.com/craft-native/craft/issues/94))
- **ios**: the Vision tier — ratchet 46 -> 43 (#93) ([36382eb](https://github.com/craft-native/craft/commit/36382eb)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#93](https://github.com/craft-native/craft/issues/93), [#93](https://github.com/craft-native/craft/issues/93))

## 🐛 Bug Fixes

- **chrome**: the host's chrome outlives the buttons in fullscreen ([057eda9](https://github.com/craft-native/craft/commit/057eda9)) _(by Chris <chrisbreuer93@gmail.com>)_
- **chrome**: reserve the room Craft's own chrome takes, not just the buttons ([f694324](https://github.com/craft-native/craft/commit/f694324)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.86 ([90af650](https://github.com/craft-native/craft/commit/90af650)) _(by Chris <chrisbreuer93@gmail.com>)_

## iOS

- the capability gate, and the two actions it unblocks — ratchet 48 → 46 (#92) ([881097f](https://github.com/craft-native/craft/commit/881097f)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#92](https://github.com/craft-native/craft/issues/92), [#92](https://github.com/craft-native/craft/issues/92))

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.84...v0.0.85)

## 🚀 Features

- **window**: tell the page whether its window is the active one ([666e6a4](https://github.com/craft-native/craft/commit/666e6a4)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **release**: notify the registry with the token we already have ([2315bdf](https://github.com/craft-native/craft/commit/2315bdf)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.85 ([7cfcec5](https://github.com/craft-native/craft/commit/7cfcec5)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.83...v0.0.84)

## 🚀 Features

- **ios**: calendar and contacts — ratchet 53 -> 48 (#91) ([dbc6fd3](https://github.com/craft-native/craft/commit/dbc6fd3)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#91](https://github.com/craft-native/craft/issues/91), [#91](https://github.com/craft-native/craft/issues/91))

## 🐛 Bug Fixes

- **release**: build macOS binaries against a current SDK, and pin the floor ([66c0cd1](https://github.com/craft-native/craft/commit/66c0cd1)) _(by Chris <chrisbreuer93@gmail.com>)_
- **release**: a half-published release looked exactly like a whole one ([a58e2f8](https://github.com/craft-native/craft/commit/a58e2f8)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.84 ([6ffe5c1](https://github.com/craft-native/craft/commit/6ffe5c1)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📄 Miscellaneous

- iOS Phase 8: the presented pickers — ratchet 58 → 53, last mechanism landed (#90) ([abfbd8f](https://github.com/craft-native/craft/commit/abfbd8f)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#90](https://github.com/craft-native/craft/issues/90), [#90](https://github.com/craft-native/craft/issues/90))
- iOS Phase 7: location and motion streams — ratchet 64 → 58 (#89) ([7f605ab](https://github.com/craft-native/craft/commit/7f605ab)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#89](https://github.com/craft-native/craft/issues/89), [#89](https://github.com/craft-native/craft/issues/89))
- iOS Phase 6: notifications, background tasks, Watch — ratchet 70 → 64 (#88) ([0a97def](https://github.com/craft-native/craft/commit/0a97def)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#88](https://github.com/craft-native/craft/issues/88), [#88](https://github.com/craft-native/craft/issues/88))

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.82...v0.0.83)

## 🐛 Bug Fixes

- **menu**: a role item with no id was skipped in silence ([05790e0](https://github.com/craft-native/craft/commit/05790e0)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.83 ([5b93ee1](https://github.com/craft-native/craft/commit/5b93ee1)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.81...v0.0.82)

## 🧹 Chores

- release v0.0.82 ([c73cb84](https://github.com/craft-native/craft/commit/c73cb84)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.80...v0.0.81)

## 🧹 Chores

- release v0.0.81 ([1e0e456](https://github.com/craft-native/craft/commit/1e0e456)) _(by Chris <chrisbreuer93@gmail.com>)_
- configure macOS release signing ([c1bdbce](https://github.com/craft-native/craft/commit/c1bdbce)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.79...v0.0.80)

## 🧹 Chores

- release v0.0.80 ([bcf476b](https://github.com/craft-native/craft/commit/bcf476b)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.78...v0.0.79)

## 🚀 Features

- **ios**: the data tier — SQLite and notification cancels; ratchet 74 -> 70 (#87) ([6c1f198](https://github.com/craft-native/craft/commit/6c1f198)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#87](https://github.com/craft-native/craft/issues/87), [#87](https://github.com/craft-native/craft/issues/87))

## 🐛 Bug Fixes

- **release**: missing signing material must not swallow the macOS binaries ([2596e98](https://github.com/craft-native/craft/commit/2596e98)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: inject the nativeUI bridge in every window ([d82e9b6](https://github.com/craft-native/craft/commit/d82e9b6)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.79 ([4a33ac4](https://github.com/craft-native/craft/commit/4a33ac4)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📄 Miscellaneous

- iOS Phase 4: the secure tier — async replies, Keychain, permissions; ratchet 86 → 74 (#86) ([2f6e5f3](https://github.com/craft-native/craft/commit/2f6e5f3)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#86](https://github.com/craft-native/craft/issues/86), [#86](https://github.com/craft-native/craft/issues/86))
- iOS Phase 3: Tier-0 actions in Zig — 19 migrated, ratchet 105 → 86 (#85) ([585173e](https://github.com/craft-native/craft/commit/585173e)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#85](https://github.com/craft-native/craft/issues/85), [#85](https://github.com/craft-native/craft/issues/85))

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.77...v0.0.78)

## 🚀 Features

- **sdk**: type the measured window-controls contract ([b29b15b](https://github.com/craft-native/craft/commit/b29b15b)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: say there is no window chrome here ([d6d935f](https://github.com/craft-native/craft/commit/d6d935f)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: measure the window buttons instead of remembering them ([1774a40](https://github.com/craft-native/craft/commit/1774a40)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: let a shared UI keep its browser-only traffic lights ([2273c84](https://github.com/craft-native/craft/commit/2273c84)) _(by Chris <chrisbreuer93@gmail.com>)_
- **sdk**: type `window.craft.windowControls` ([182062d](https://github.com/craft-native/craft/commit/182062d)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: tell the page where the native window buttons are ([f7b47de](https://github.com/craft-native/craft/commit/f7b47de)) _(by Chris <chrisbreuer93@gmail.com>)_
- **log**: --log-file, and a logger that survives being used (#78) ([c602b3e](https://github.com/craft-native/craft/commit/c602b3e)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#78](https://github.com/craft-native/craft/issues/78), [#78](https://github.com/craft-native/craft/issues/78))
- **notifications**: make the banner answerable — clicks, buttons, and a crash (#74) ([e891d56](https://github.com/craft-native/craft/commit/e891d56)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#74](https://github.com/craft-native/craft/issues/74), [#74](https://github.com/craft-native/craft/issues/74))
- **lifecycle**: an app delegate, so closing the window is not the end (#73) ([d4b885f](https://github.com/craft-native/craft/commit/d4b885f)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#73](https://github.com/craft-native/craft/issues/73), [#73](https://github.com/craft-native/craft/issues/73))

## 🐛 Bug Fixes

- **build**: format build.zig ([c542e3e](https://github.com/craft-native/craft/commit/c542e3e)) _(by Chris <chrisbreuer93@gmail.com>)_
- **sdk**: stop offering to move the traffic lights ([73bb1ee](https://github.com/craft-native/craft/commit/73bb1ee)) _(by Chris <chrisbreuer93@gmail.com>)_
- **examples**: repair the Arc example's template literal, and its fallback ([cdb5d6b](https://github.com/craft-native/craft/commit/cdb5d6b)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: stop making every window's titlebar see-through ([aaeebec](https://github.com/craft-native/craft/commit/aaeebec)) _(by Chris <chrisbreuer93@gmail.com>)_
- **examples**: use the real traffic lights in the Arc example ([908837c](https://github.com/craft-native/craft/commit/908837c)) _(by Chris <chrisbreuer93@gmail.com>)_
- **bridge**: stop discarding the fields the page actually sends (#82) ([49fe9e4](https://github.com/craft-native/craft/commit/49fe9e4)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#82](https://github.com/craft-native/craft/issues/82), [#82](https://github.com/craft-native/craft/issues/82))
- **log**: keep the terminal's colour, and let logging be turned off (#81) ([9e4e58f](https://github.com/craft-native/craft/commit/9e4e58f)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#81](https://github.com/craft-native/craft/issues/81), [#81](https://github.com/craft-native/craft/issues/81))
- **sync**: stop craft's locks busy-waiting (#80) ([e5cb271](https://github.com/craft-native/craft/commit/e5cb271)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#80](https://github.com/craft-native/craft/issues/80), [#80](https://github.com/craft-native/craft/issues/80))
- **log**: send the page's own log somewhere it can be read (#79) ([bc35ed9](https://github.com/craft-native/craft/commit/bc35ed9)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#79](https://github.com/craft-native/craft/issues/79), [#79](https://github.com/craft-native/craft/issues/79))
- **shell**: actually pass spawn its arguments (#77) ([1e19526](https://github.com/craft-native/craft/commit/1e19526)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#77](https://github.com/craft-native/craft/issues/77), [#77](https://github.com/craft-native/craft/issues/77))
- **ci**: make the benchmark gate measure something, and stop it failing at random (#75) ([97d9b70](https://github.com/craft-native/craft/commit/97d9b70)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#75](https://github.com/craft-native/craft/issues/75), [#75](https://github.com/craft-native/craft/issues/75))
- **bridge**: correlate replies by request id, not by action name (#71) ([a394ecc](https://github.com/craft-native/craft/commit/a394ecc)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#71](https://github.com/craft-native/craft/issues/71), [#71](https://github.com/craft-native/craft/issues/71))
- **capabilities**: stop the channel manifest claiming knowledge it does not have (#68) ([3a3270c](https://github.com/craft-native/craft/commit/3a3270c)) _(by Chris <chrisbreuer93@gmail.com>)_ ([#68](https://github.com/craft-native/craft/issues/68), [#68](https://github.com/craft-native/craft/issues/68))
- **webview**: recover from renderer crashes, and stop dropping window.open() (#72) ([93fc86e](https://github.com/craft-native/craft/commit/93fc86e)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#72](https://github.com/craft-native/craft/issues/72), [#72](https://github.com/craft-native/craft/issues/72))

## 📚 Documentation

- **window**: name the hosts that cannot publish this yet, and why ([93648cc](https://github.com/craft-native/craft/commit/93648cc)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: describe the contract as measured, not as constant ([69abed3](https://github.com/craft-native/craft/commit/69abed3)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: document the window-controls contract ([1b5dc0c](https://github.com/craft-native/craft/commit/1b5dc0c)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧪 Tests

- **window**: drive the injected client with the host's own literals ([eee2538](https://github.com/craft-native/craft/commit/eee2538)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: make "every window can be reopened" a property the build checks (#76) ([ccfb1ed](https://github.com/craft-native/craft/commit/ccfb1ed)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#76](https://github.com/craft-native/craft/issues/76), [#76](https://github.com/craft-native/craft/issues/76))

## 🧹 Chores

- release v0.0.78 ([aa545f5](https://github.com/craft-native/craft/commit/aa545f5)) _(by Chris <chrisbreuer93@gmail.com>)_

## iOS

- hand unserved actions to the host shim, over one reply path (#84) ([d1dca20](https://github.com/craft-native/craft/commit/d1dca20)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#84](https://github.com/craft-native/craft/issues/84), [#84](https://github.com/craft-native/craft/issues/84))

## 📄 Miscellaneous

- Zig-native mobile: iOS compiles, serves a bridge call on a simulator, and is gated against drift (#83) ([08f42fb](https://github.com/craft-native/craft/commit/08f42fb)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#83](https://github.com/craft-native/craft/issues/83), [#83](https://github.com/craft-native/craft/issues/83))

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.76...v0.0.77)

## 🚀 Features

- **bridge**: let the page ask what native actually serves (#60) ([8f14e43](https://github.com/craft-native/craft/commit/8f14e43)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#60](https://github.com/craft-native/craft/issues/60), [#60](https://github.com/craft-native/craft/issues/60))
- **cli**: --headless, and make DevTools reachable at all (#61) ([f93ad1e](https://github.com/craft-native/craft/commit/f93ad1e)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#61](https://github.com/craft-native/craft/issues/61), [#61](https://github.com/craft-native/craft/issues/61))
- **packaging**: register the URL schemes an app declares (#57) ([bb2d6fd](https://github.com/craft-native/craft/commit/bb2d6fd)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#57](https://github.com/craft-native/craft/issues/57), [#57](https://github.com/craft-native/craft/issues/57))
- **prefs**: a Settings… item and a preference store that keeps its types (#58) ([a391437](https://github.com/craft-native/craft/commit/a391437)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#58](https://github.com/craft-native/craft/issues/58), [#58](https://github.com/craft-native/craft/issues/58))
- **window**: --frame-autosave, so windows come back where they were (#56) ([fbbe035](https://github.com/craft-native/craft/commit/fbbe035)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#56](https://github.com/craft-native/craft/issues/56), [#56](https://github.com/craft-native/craft/issues/56))
- **cli**: --app-name, so an app can be itself without packaging (#55) ([9abf96c](https://github.com/craft-native/craft/commit/9abf96c)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#55](https://github.com/craft-native/craft/issues/55), [#55](https://github.com/craft-native/craft/issues/55))

## 🐛 Bug Fixes

- **shortcuts**: make global hotkeys actually fire (#54) ([1263c79](https://github.com/craft-native/craft/commit/1263c79)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#54](https://github.com/craft-native/craft/issues/54), [#54](https://github.com/craft-native/craft/issues/54))
- **packaging**: stop macOS packages relocating themselves elsewhere (#46) ([ed17bff](https://github.com/craft-native/craft/commit/ed17bff)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#46](https://github.com/craft-native/craft/issues/46), [#46](https://github.com/craft-native/craft/issues/46))

## 🤖 Continuous Integration

- **lifecycle**: run the packaging test as a path, not as a filter (#59) ([ac1f7bb](https://github.com/craft-native/craft/commit/ac1f7bb)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#59](https://github.com/craft-native/craft/issues/59), [#59](https://github.com/craft-native/craft/issues/59))

## 🧹 Chores

- release v0.0.77 ([142c04d](https://github.com/craft-native/craft/commit/142c04d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **release**: set what can be set, and generate the signing request ([724fa28](https://github.com/craft-native/craft/commit/724fa28)) _(by Chris <chrisbreuer93@gmail.com>)_
- **release**: generate the production keypair, and set the one value that is not a credential ([b06a467](https://github.com/craft-native/craft/commit/b06a467)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.75...v0.0.76)

## ♻️ Code Refactoring

- **release**: read the credentials with `buddy env`, and drop the wrapper ([2a93ede](https://github.com/craft-native/craft/commit/2a93ede)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📚 Documentation

- **env**: say why the credentials script is not `buddy env` yet ([2f5fb96](https://github.com/craft-native/craft/commit/2f5fb96)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.76 ([1684add](https://github.com/craft-native/craft/commit/1684add)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.74...v0.0.75)

## ♻️ Code Refactoring

- **release**: encrypt the credentials with Stacks env, not dotenvx ([909fac7](https://github.com/craft-native/craft/commit/909fac7)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.75 ([7a4da47](https://github.com/craft-native/craft/commit/7a4da47)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.73...v0.0.74)

## 🐛 Bug Fixes

- **release**: restore the env key the credential move took with it ([30912b7](https://github.com/craft-native/craft/commit/30912b7)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.74 ([1b2514f](https://github.com/craft-native/craft/commit/1b2514f)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.72...v0.0.73)

## 🚀 Features

- **packages**: publish the android, react, vue and svelte adapters ([cd6aa37](https://github.com/craft-native/craft/commit/cd6aa37)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **release**: keep the signing credentials encrypted in the repository ([b20e759](https://github.com/craft-native/craft/commit/b20e759)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.73 ([583404a](https://github.com/craft-native/craft/commit/583404a)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.71...v0.0.72)

## 🐛 Bug Fixes

- **packages**: point every published package at the repository that builds it ([26ed5c4](https://github.com/craft-native/craft/commit/26ed5c4)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.72 ([4645615](https://github.com/craft-native/craft/commit/4645615)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.70...v0.0.71)

## 🐛 Bug Fixes

- **release**: stop a missing Apple certificate from blocking every npm publish ([f6ce289](https://github.com/craft-native/craft/commit/f6ce289)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.71 ([0b54496](https://github.com/craft-native/craft/commit/0b54496)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: publish the package, and spell its bin path the way npm wants ([11f4131](https://github.com/craft-native/craft/commit/11f4131)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.69...v0.0.70)

## 🐛 Bug Fixes

- **ios**: find Simulator.app under the selected Xcode, not through its name ([d7b0038](https://github.com/craft-native/craft/commit/d7b0038)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: make `run --simulator` actually install and launch the app ([a819e06](https://github.com/craft-native/craft/commit/a819e06)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.70 ([faab917](https://github.com/craft-native/craft/commit/faab917)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.68...v0.0.69)

## 🐛 Bug Fixes

- **macos**: stop pretending to move the traffic lights ([603f1a1](https://github.com/craft-native/craft/commit/603f1a1)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: finish the TypeScript 7 move across the workspace (#44) ([794ea7b](https://github.com/craft-native/craft/commit/794ea7b)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#44](https://github.com/craft-native/craft/issues/44), [#44](https://github.com/craft-native/craft/issues/44))

## 🧹 Chores

- release v0.0.69 ([df35b6b](https://github.com/craft-native/craft/commit/df35b6b)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.67...v0.0.68)

## 🚀 Features

- **macos**: give the default menu bar an Edit, App and Window menu (#35) ([dc71b29](https://github.com/craft-native/craft/commit/dc71b29)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#35](https://github.com/craft-native/craft/issues/35), [#35](https://github.com/craft-native/craft/issues/35))

## 🐛 Bug Fixes

- **types**: name the bun types the compiler stopped finding on its own ([da3d131](https://github.com/craft-native/craft/commit/da3d131)) _(by Chris <chrisbreuer93@gmail.com>)_
- **docs**: use the config keys bunpress actually has ([9b9f81d](https://github.com/craft-native/craft/commit/9b9f81d)) _(by Chris <chrisbreuer93@gmail.com>)_
- **release**: stop shipping the wrong binaries, and delete the dead notifier (#43) ([14c3d54](https://github.com/craft-native/craft/commit/14c3d54)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#43](https://github.com/craft-native/craft/issues/43), [#43](https://github.com/craft-native/craft/issues/43))
- **sdk**: ship declarations that resolve under node16/nodenext (#42) ([055d289](https://github.com/craft-native/craft/commit/055d289)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#42](https://github.com/craft-native/craft/issues/42), [#42](https://github.com/craft-native/craft/issues/42))
- **ci**: let the benchmark job comment on pull requests (#41) ([98b5f6d](https://github.com/craft-native/craft/commit/98b5f6d)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#41](https://github.com/craft-native/craft/issues/41), [#41](https://github.com/craft-native/craft/issues/41))
- **build**: keep test declarations out of the published SDK (#40) ([14bce5b](https://github.com/craft-native/craft/commit/14bce5b)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#40](https://github.com/craft-native/craft/issues/40), [#40](https://github.com/craft-native/craft/issues/40))
- **ci**: unblock the three failing native lifecycle legs (#37) ([d8a19ed](https://github.com/craft-native/craft/commit/d8a19ed)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#37](https://github.com/craft-native/craft/issues/37), [#37](https://github.com/craft-native/craft/issues/37))
- **db**: bind SQLITE_TRANSIENT directly instead of through asm stubs (#38) ([b64c9d2](https://github.com/craft-native/craft/commit/b64c9d2)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#38](https://github.com/craft-native/craft/issues/38), [#38](https://github.com/craft-native/craft/issues/38))
- **menu**: give bridge-built items a live target, and roles for standard behaviors (#29) ([1884215](https://github.com/craft-native/craft/commit/1884215)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#29](https://github.com/craft-native/craft/issues/29), [#29](https://github.com/craft-native/craft/issues/29))

## ♻️ Code Refactoring

- **menu**: retire the inert menu implementations, test the real path (#34) ([fe99495](https://github.com/craft-native/craft/commit/fe99495)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#34](https://github.com/craft-native/craft/issues/34), [#34](https://github.com/craft-native/craft/issues/34))

## 📚 Documentation

- **menu**: delete the dead NativeMenus class, document the real menu API (#36) ([b6fea1c](https://github.com/craft-native/craft/commit/b6fea1c)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#36](https://github.com/craft-native/craft/issues/36), [#36](https://github.com/craft-native/craft/issues/36))

## 🤖 Continuous Integration

- pin the first-party Zig dependencies to commits (#39) ([d695897](https://github.com/craft-native/craft/commit/d695897)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#39](https://github.com/craft-native/craft/issues/39), [#39](https://github.com/craft-native/craft/issues/39))

## 🧹 Chores

- release v0.0.68 ([f1badea](https://github.com/craft-native/craft/commit/f1badea)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: bunpress 0.2.13 ([10afcc4](https://github.com/craft-native/craft/commit/10afcc4)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: move the framework wrappers to TypeScript 7 ([2c3b616](https://github.com/craft-native/craft/commit/2c3b616)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/craft-native/craft/compare/v0.0.66...v0.0.67)

## 🐛 Bug Fixes

- **cli**: tell the user when `craft` on PATH is the CLI, not the binary (#28) ([85ff14b](https://github.com/craft-native/craft/commit/85ff14b)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#28](https://github.com/craft-native/craft/issues/28), [#28](https://github.com/craft-native/craft/issues/28))
- **menu**: align the injected bridge with the contract native parses (#27) ([6fc212d](https://github.com/craft-native/craft/commit/6fc212d)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#27](https://github.com/craft-native/craft/issues/27), [#27](https://github.com/craft-native/craft/issues/27))
- **ci**: link libc in the test artifacts that need it, retire mobile E2E (#23) ([e1bc449](https://github.com/craft-native/craft/commit/e1bc449)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#23](https://github.com/craft-native/craft/issues/23), [#23](https://github.com/craft-native/craft/issues/23))
- **ci**: get the CI workflow green again (#22) ([3c7bcec](https://github.com/craft-native/craft/commit/3c7bcec)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#22](https://github.com/craft-native/craft/issues/22), [#22](https://github.com/craft-native/craft/issues/22))
- **build**: keep unwind tables on Windows so the release can cross-compile (#21) ([5872e09](https://github.com/craft-native/craft/commit/5872e09)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#21](https://github.com/craft-native/craft/issues/21), [#21](https://github.com/craft-native/craft/issues/21))
- **macos**: trust local development certificates behind an opt-in (#20) ([3e7c589](https://github.com/craft-native/craft/commit/3e7c589)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#20](https://github.com/craft-native/craft/issues/20), [#20](https://github.com/craft-native/craft/issues/20))
- **macos**: anchor titlebar controls to the titlebar band (#19) ([aec7337](https://github.com/craft-native/craft/commit/aec7337)) _(by Glenn Michael Torregosa <gtorregosa@gmail.com>)_ ([#19](https://github.com/craft-native/craft/issues/19), [#19](https://github.com/craft-native/craft/issues/19))
- **build**: move the zig pin past the SEH miscompile ([5930464](https://github.com/craft-native/craft/commit/5930464)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: drop unused vitest to clear critical Go stdlib CVEs from the SBOM gate ([b53392d](https://github.com/craft-native/craft/commit/b53392d)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: stop Buddy Bot's every-minute schedule ([7edbaad](https://github.com/craft-native/craft/commit/7edbaad)) _(by Chris <chrisbreuer93@gmail.com>)_

## ⚡ Performance Improvements

- **build**: stop shipping sourcemaps and declaration maps ([332b96a](https://github.com/craft-native/craft/commit/332b96a)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🤖 Continuous Integration

- **size**: rebaseline the binary gate for the bundled zig-js runtime ([e3c0a65](https://github.com/craft-native/craft/commit/e3c0a65)) _(by Chris Breuer <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.67 ([922c87f](https://github.com/craft-native/craft/commit/922c87f)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: follow the org moves in workflow and doc references ([0e30d01](https://github.com/craft-native/craft/commit/0e30d01)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Chris Breuer <chrisbreuer93@gmail.com>_
- _Glenn Michael Torregosa <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.65...v0.0.66)

## 🚀 Features

- **ios**: configure supported device families ([26d927f](https://github.com/home-lang/craft/commit/26d927f)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: integrate Health Connect workouts ([5298420](https://github.com/home-lang/craft/commit/5298420)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: generate a watchOS companion ([005e075](https://github.com/home-lang/craft/commit/005e075)) _(by Chris <chrisbreuer93@gmail.com>)_
- **health**: save native iOS workouts ([209b2fb](https://github.com/home-lang/craft/commit/209b2fb)) _(by Chris <chrisbreuer93@gmail.com>)_
- **sdk**: expose native activity integrations ([0dcbf38](https://github.com/home-lang/craft/commit/0dcbf38)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: generate native Live Activities ([638e123](https://github.com/home-lang/craft/commit/638e123)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: persist background location recordings ([bb9a0b0](https://github.com/home-lang/craft/commit/bb9a0b0)) _(by Chris <chrisbreuer93@gmail.com>)_
- **mobile**: add bundled offline recovery ([989ee6b](https://github.com/home-lang/craft/commit/989ee6b)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: add production mobile builder contract ([c6d76ea](https://github.com/home-lang/craft/commit/c6d76ea)) _(by Chris <chrisbreuer93@gmail.com>)_
- **sdk**: expose mobile lifecycle services ([19a61a8](https://github.com/home-lang/craft/commit/19a61a8)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: harden native mobile runtime ([68c6d3a](https://github.com/home-lang/craft/commit/68c6d3a)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **ios**: generate modern watch app metadata ([c63fe15](https://github.com/home-lang/craft/commit/c63fe15)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: validate embedded watch bundle ([aa3c4ec](https://github.com/home-lang/craft/commit/aa3c4ec)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: embed generated web resources ([47423b6](https://github.com/home-lang/craft/commit/47423b6)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: resolve bundled entry point reliably ([3d55ba7](https://github.com/home-lang/craft/commit/3d55ba7)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: locate bundled web resources ([3348023](https://github.com/home-lang/craft/commit/3348023)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: retain generated stx assets ([722175c](https://github.com/home-lang/craft/commit/722175c)) _(by Chris <chrisbreuer93@gmail.com>)_
- **mobile**: normalize native deep link payloads ([182e42a](https://github.com/home-lang/craft/commit/182e42a)) _(by Chris <chrisbreuer93@gmail.com>)_
- **mobile**: serve bundled routes from secure origins ([5e1c20c](https://github.com/home-lang/craft/commit/5e1c20c)) _(by Chris <chrisbreuer93@gmail.com>)_
- **watchos**: use platform-valid session delegates ([5d03387](https://github.com/home-lang/craft/commit/5d03387)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: generate modern single-target watch apps ([10b6166](https://github.com/home-lang/craft/commit/10b6166)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: generate a real watch extension target ([60cef64](https://github.com/home-lang/craft/commit/60cef64)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: preserve release bridge contracts ([546d9f2](https://github.com/home-lang/craft/commit/546d9f2)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: deliver queued watch commands ([832255d](https://github.com/home-lang/craft/commit/832255d)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: avoid generated JVM getter clashes ([a83eea7](https://github.com/home-lang/craft/commit/a83eea7)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: compile generated Kotlin bridge ([2c93157](https://github.com/home-lang/craft/commit/2c93157)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: compile modern ActivityKit APIs safely ([dbc91b7](https://github.com/home-lang/craft/commit/dbc91b7)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: resolve generated Swift conformance errors ([c09963f](https://github.com/home-lang/craft/commit/c09963f)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: complete Live Activity metadata ([b5b92b8](https://github.com/home-lang/craft/commit/b5b92b8)) _(by Chris <chrisbreuer93@gmail.com>)_
- **android**: ship real push and bridge dependencies ([33523a1](https://github.com/home-lang/craft/commit/33523a1)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📦 Build System

- **android**: support current Health Connect SDK ([f914621](https://github.com/home-lang/craft/commit/f914621)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.66 ([0cbecaa](https://github.com/home-lang/craft/commit/0cbecaa)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.64...v0.0.65)

## 🚀 Features

- **sdk**: add browser-safe mobile entrypoint ([e525749](https://github.com/home-lang/craft/commit/e525749)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: expose production project builder ([31d94b2](https://github.com/home-lang/craft/commit/31d94b2)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **ios**: default native capabilities off ([02c97bf](https://github.com/home-lang/craft/commit/02c97bf)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ios**: load bundled app from dist ([facae34](https://github.com/home-lang/craft/commit/facae34)) _(by Chris <chrisbreuer93@gmail.com>)_
- **cli**: report native version reliably ([0985620](https://github.com/home-lang/craft/commit/0985620)) _(by Chris Breuer <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.65 ([99ca57f](https://github.com/home-lang/craft/commit/99ca57f)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _Chris Breuer <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.63...v0.0.64)

## 🚀 Features

- **js**: craft's own JavaScript runs on zig-js, not on the platform engine ([8556d46](https://github.com/home-lang/craft/commit/8556d46)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **window**: parse colours properly instead of silently painting white ([4511f1d](https://github.com/home-lang/craft/commit/4511f1d)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.64 ([9d76958](https://github.com/home-lang/craft/commit/9d76958)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.62...v0.0.63)

## 🧪 Tests

- **js**: run craft's injected JavaScript headlessly against zig-js ([a2c484b](https://github.com/home-lang/craft/commit/a2c484b)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.63 ([3971b7c](https://github.com/home-lang/craft/commit/3971b7c)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.61...v0.0.62)

## 🐛 Bug Fixes

- **zig**: route payloads to the window and app bridges, and unblock the test suite ([d28bdeb](https://github.com/home-lang/craft/commit/d28bdeb)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.62 ([d865750](https://github.com/home-lang/craft/commit/d865750)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.60...v0.0.61)

## 🐛 Bug Fixes

- **macos**: inject the native UI surface for web-sidebar windows too ([bc80637](https://github.com/home-lang/craft/commit/bc80637)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.61 ([5512219](https://github.com/home-lang/craft/commit/5512219)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.59...v0.0.60)

## 🚀 Features

- **spaces**: native switcher for Arc-style sidebar spaces ([2813a86](https://github.com/home-lang/craft/commit/2813a86)) _(by Chris <chrisbreuer93@gmail.com>)_

## ♻️ Code Refactoring

- **sidebar**: one SidebarItem instead of two that disagreed ([0c57dcd](https://github.com/home-lang/craft/commit/0c57dcd)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.60 ([5561d69](https://github.com/home-lang/craft/commit/5561d69)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.58...v0.0.59)

## 💥 Breaking Changes

- feat(menubar)!: drop the always-hidden section ([1ff0ced](https://github.com/home-lang/craft/commit/1ff0ced)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🚀 Features

- **gestures**: forward real trackpad swipe phases to the webview ([51a5a74](https://github.com/home-lang/craft/commit/51a5a74)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **menubar**: take the pressed look off the marker after a click ([e528a3c](https://github.com/home-lang/craft/commit/e528a3c)) _(by Chris <chrisbreuer93@gmail.com>)_
- **menubar**: draw the marker as a divider, not a chevron ([26627f8](https://github.com/home-lang/craft/commit/26627f8)) _(by Chris <chrisbreuer93@gmail.com>)_
- **menubar**: one marker, and the tray icon as the way back ([21ccdaf](https://github.com/home-lang/craft/commit/21ccdaf)) _(by Chris <chrisbreuer93@gmail.com>)_
- **menubar**: pass the auto-collapse delay as a number ([c326d78](https://github.com/home-lang/craft/commit/c326d78)) _(by Chris <chrisbreuer93@gmail.com>)_
- **menubar**: never let a collapse take the app's own icon with it ([4c0d7b5](https://github.com/home-lang/craft/commit/4c0d7b5)) _(by Chris <chrisbreuer93@gmail.com>)_
- **build**: link MIDI in tray tests ([90e9c83](https://github.com/home-lang/craft/commit/90e9c83)) _(by Chris <chrisbreuer93@gmail.com>)_
- **sidebar**: serialize native navigation URLs ([a04ebe9](https://github.com/home-lang/craft/commit/a04ebe9)) _(by Chris <chrisbreuer93@gmail.com>)_
- **menubar**: hide items across the whole bar, not one item's worth ([16b63eb](https://github.com/home-lang/craft/commit/16b63eb)) _(by Chris <chrisbreuer93@gmail.com>)_

## ♻️ Code Refactoring

- **macos**: one JS injection path for every window ([dd27334](https://github.com/home-lang/craft/commit/dd27334)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📦 Build System

- **deps**: pin bun and zig to exact versions ([c2b3542](https://github.com/home-lang/craft/commit/c2b3542)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.59 ([3518b84](https://github.com/home-lang/craft/commit/3518b84)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.57...v0.0.58)

## 🐛 Bug Fixes

- **cli**: honour --benchmark in the system-tray path, and free parsed options ([9e5fe86](https://github.com/home-lang/craft/commit/9e5fe86)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.58 ([3523c8b](https://github.com/home-lang/craft/commit/3523c8b)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.56...v0.0.57)

## 🚀 Features

- **focus**: add a sandbox-legal strategy for running Focus shortcuts ([9dcdbfe](https://github.com/home-lang/craft/commit/9dcdbfe)) _(by Chris <chrisbreuer93@gmail.com>)_
- **cli**: read Contents/Resources/craft.json so craft can be the app executable ([80eb4d8](https://github.com/home-lang/craft/commit/80eb4d8)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.57 ([bd631d6](https://github.com/home-lang/craft/commit/bd631d6)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.55...v0.0.56)

## 🚀 Features

- **cli**: add --html-file for loading a document from disk ([ae62e7d](https://github.com/home-lang/craft/commit/ae62e7d)) _(by Chris <chrisbreuer93@gmail.com>)_
- **focus**: add Focus/DND and screen-sharing detection bridges ([9d74e1b](https://github.com/home-lang/craft/commit/9d74e1b)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **menubar**: make collapsing actually hide items ([5ff5190](https://github.com/home-lang/craft/commit/5ff5190)) _(by Chris <chrisbreuer93@gmail.com>)_
- **bridge**: restore parameter names and payload keys in the JS facade ([b0d1c62](https://github.com/home-lang/craft/commit/b0d1c62)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📚 Documentation

- **focus**: type and document the focus and screenSharing bridges ([4a09fee](https://github.com/home-lang/craft/commit/4a09fee)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.56 ([439e51f](https://github.com/home-lang/craft/commit/439e51f)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.54...v0.0.55)

## 🚀 Features

- **tray**: accept a template image file as the icon ([f49b11c](https://github.com/home-lang/craft/commit/f49b11c)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **sidebar**: expose native document marker ([fbc5118](https://github.com/home-lang/craft/commit/fbc5118)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.55 ([36c43cb](https://github.com/home-lang/craft/commit/36c43cb)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.53...v0.0.54)

## 🐛 Bug Fixes

- **tray**: enable the tray message channel for tray windows ([f72acca](https://github.com/home-lang/craft/commit/f72acca)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.54 ([1670bfb](https://github.com/home-lang/craft/commit/1670bfb)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.52...v0.0.53)

## 🚀 Features

- **tray**: tell left and right click apart ([cff82b9](https://github.com/home-lang/craft/commit/cff82b9)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.53 ([ed675f5](https://github.com/home-lang/craft/commit/ed675f5)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.51...v0.0.52)

## 🐛 Bug Fixes

- **tray**: render the icon setIcon was handed, at menu bar size ([4cef134](https://github.com/home-lang/craft/commit/4cef134)) _(by Chris <chrisbreuer93@gmail.com>)_
- **build**: compile against the pinned Zig again ([7ccaf53](https://github.com/home-lang/craft/commit/7ccaf53)) _(by Chris <chrisbreuer93@gmail.com>)_
- **tray**: draw the icon setIcon assigns ([e74f1fe](https://github.com/home-lang/craft/commit/e74f1fe)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.52 ([a8beb97](https://github.com/home-lang/craft/commit/a8beb97)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.50...v0.0.51)

## 🚀 Features

- export the auto-updater surface top-level ([b594bef](https://github.com/home-lang/craft/commit/b594bef)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.51 ([ddcbd8c](https://github.com/home-lang/craft/commit/ddcbd8c)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.49...v0.0.50)

## 🚀 Features

- export the craft binary resolution contract ([6a74170](https://github.com/home-lang/craft/commit/6a74170)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.50 ([b84b2b6](https://github.com/home-lang/craft/commit/b84b2b6)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.48...v0.0.49)

## 🚀 Features

- **packaging**: bundle helper executables into the macOS .app ([4ecc35b](https://github.com/home-lang/craft/commit/4ecc35b)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packaging**: build signed Mac App Store submission packages ([2d17221](https://github.com/home-lang/craft/commit/2d17221)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📚 Documentation

- link the community as stacksjs.com/discord ([fd1454f](https://github.com/home-lang/craft/commit/fd1454f)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.49 ([22ca683](https://github.com/home-lang/craft/commit/22ca683)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.47...v0.0.48)

## 🐛 Bug Fixes

- **packaging**: retry transient DMG contention ([f14a415](https://github.com/home-lang/craft/commit/f14a415)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.48 ([0b78ba5](https://github.com/home-lang/craft/commit/0b78ba5)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.46...v0.0.47)

## 🐛 Bug Fixes

- **packaging**: encode native MSI architecture ([4c0b1eb](https://github.com/home-lang/craft/commit/4c0b1eb)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.47 ([3f0dda7](https://github.com/home-lang/craft/commit/3f0dda7)) _(by Chris <chrisbreuer93@gmail.com>)_
- **release**: adopt lock-consistent Bumpx ([4b190c5](https://github.com/home-lang/craft/commit/4b190c5)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.45...v0.0.46)

## 🐛 Bug Fixes

- **release**: let bumpx own changelog state ([68a4c4e](https://github.com/home-lang/craft/commit/68a4c4e)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packaging**: harden native installer artifacts ([5c72c4a](https://github.com/home-lang/craft/commit/5c72c4a)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.46 ([076118c](https://github.com/home-lang/craft/commit/076118c)) _(by Chris <chrisbreuer93@gmail.com>)_
- **release**: pin atomic bumpx publisher ([6ac987f](https://github.com/home-lang/craft/commit/6ac987f)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.44...v0.0.45)

## 🐛 Bug Fixes

- **packaging**: perform explicit macOS rollback ([ae2f053](https://github.com/home-lang/craft/commit/ae2f053)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packaging**: retain macOS image diagnostics ([504227e](https://github.com/home-lang/craft/commit/504227e)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.45 ([5c6fd8c](https://github.com/home-lang/craft/commit/5c6fd8c)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.44...HEAD)

## 🐛 Bug Fixes

- **packaging**: perform explicit macOS rollback ([ae2f053](https://github.com/home-lang/craft/commit/ae2f053)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packaging**: retain macOS image diagnostics ([504227e](https://github.com/home-lang/craft/commit/504227e)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.43...v0.0.44)

## 🐛 Bug Fixes

- **evidence**: distinguish source and orchestrator revisions ([9062c8e](https://github.com/home-lang/craft/commit/9062c8e)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.44 ([6058f37](https://github.com/home-lang/craft/commit/6058f37)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.43...HEAD)

## 🐛 Bug Fixes

- **evidence**: distinguish source and orchestrator revisions ([9062c8e](https://github.com/home-lang/craft/commit/9062c8e)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.42...v0.0.43)

## 🧪 Tests

- **packaging**: cover macOS Intel lifecycle ([490a4e3](https://github.com/home-lang/craft/commit/490a4e3)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.43 ([b4469a5](https://github.com/home-lang/craft/commit/b4469a5)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.42...HEAD)

## 🧪 Tests

- **packaging**: cover macOS Intel lifecycle ([490a4e3](https://github.com/home-lang/craft/commit/490a4e3)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.41...v0.0.42)

## 🐛 Bug Fixes

- **packaging**: implement Windows MSI generation ([3116fc9](https://github.com/home-lang/craft/commit/3116fc9)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧪 Tests

- **packaging**: exercise native lifecycle matrix ([59a3fba](https://github.com/home-lang/craft/commit/59a3fba)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.42 ([27f7b06](https://github.com/home-lang/craft/commit/27f7b06)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.41...HEAD)

## 🐛 Bug Fixes

- **packaging**: implement Windows MSI generation ([3116fc9](https://github.com/home-lang/craft/commit/3116fc9)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧪 Tests

- **packaging**: exercise native lifecycle matrix ([59a3fba](https://github.com/home-lang/craft/commit/59a3fba)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.40...v0.0.41)

## 🚀 Features

- **package**: sign and notarize release artifacts ([0e2b094](https://github.com/home-lang/craft/commit/0e2b094)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: evaluate scripts in shown windows ([3c146c1](https://github.com/home-lang/craft/commit/3c146c1)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ipc**: open named shared memory ([2a75ec5](https://github.com/home-lang/craft/commit/2a75ec5)) _(by Chris <chrisbreuer93@gmail.com>)_
- **http**: implement clients and websockets ([d4bdf9d](https://github.com/home-lang/craft/commit/d4bdf9d)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **zig**: validate external json shapes ([cd8cbfd](https://github.com/home-lang/craft/commit/cd8cbfd)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: gate releases on supported verified surfaces ([1e50f98](https://github.com/home-lang/craft/commit/1e50f98)) _(by Chris <chrisbreuer93@gmail.com>)_
- **runtime**: harden updates assets and framework bridge ([df69fc7](https://github.com/home-lang/craft/commit/df69fc7)) _(by Chris <chrisbreuer93@gmail.com>)_
- **zig**: correct native ownership and callback lifetimes ([fc11ef8](https://github.com/home-lang/craft/commit/fc11ef8)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ts**: secure devtools and ship the sdk cli ([8e85336](https://github.com/home-lang/craft/commit/8e85336)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.41 ([b77acd1](https://github.com/home-lang/craft/commit/b77acd1)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.40...HEAD)

## 🚀 Features

- **package**: sign and notarize release artifacts ([0e2b094](https://github.com/home-lang/craft/commit/0e2b094)) _(by Chris <chrisbreuer93@gmail.com>)_
- **window**: evaluate scripts in shown windows ([3c146c1](https://github.com/home-lang/craft/commit/3c146c1)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ipc**: open named shared memory ([2a75ec5](https://github.com/home-lang/craft/commit/2a75ec5)) _(by Chris <chrisbreuer93@gmail.com>)_
- **http**: implement clients and websockets ([d4bdf9d](https://github.com/home-lang/craft/commit/d4bdf9d)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **zig**: validate external json shapes ([cd8cbfd](https://github.com/home-lang/craft/commit/cd8cbfd)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: gate releases on supported verified surfaces ([1e50f98](https://github.com/home-lang/craft/commit/1e50f98)) _(by Chris <chrisbreuer93@gmail.com>)_
- **runtime**: harden updates assets and framework bridge ([df69fc7](https://github.com/home-lang/craft/commit/df69fc7)) _(by Chris <chrisbreuer93@gmail.com>)_
- **zig**: correct native ownership and callback lifetimes ([fc11ef8](https://github.com/home-lang/craft/commit/fc11ef8)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ts**: secure devtools and ship the sdk cli ([8e85336](https://github.com/home-lang/craft/commit/8e85336)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.39...v0.0.40)

## 🐛 Bug Fixes

- **zig**: build with zig 0.17.0-dev and activate windowed apps ([894897c](https://github.com/home-lang/craft/commit/894897c)) _(by Chris <chrisbreuer93@gmail.com>)_

## ♻️ Code Refactoring

- **ts**: align tahoe web sidebar styles with the real macOS Tahoe spec ([e1383f5](https://github.com/home-lang/craft/commit/e1383f5)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📚 Documentation

- **ts**: point web sidebar users at the stx macos Sidebar; fix example metrics ([2e34bdc](https://github.com/home-lang/craft/commit/2e34bdc)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.40 ([b1b99d4](https://github.com/home-lang/craft/commit/b1b99d4)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: declare bun ^1.3.14 in deps.yaml ([0dabd54](https://github.com/home-lang/craft/commit/0dabd54)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.39...HEAD)

## 🐛 Bug Fixes

- **zig**: build with zig 0.17.0-dev and activate windowed apps ([894897c](https://github.com/home-lang/craft/commit/894897c)) _(by Chris <chrisbreuer93@gmail.com>)_

## ♻️ Code Refactoring

- **ts**: align tahoe web sidebar styles with the real macOS Tahoe spec ([e1383f5](https://github.com/home-lang/craft/commit/e1383f5)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📚 Documentation

- **ts**: point web sidebar users at the stx macos Sidebar; fix example metrics ([2e34bdc](https://github.com/home-lang/craft/commit/2e34bdc)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- **deps**: declare bun ^1.3.14 in deps.yaml ([0dabd54](https://github.com/home-lang/craft/commit/0dabd54)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.38...v0.0.39)

## 🧹 Chores

- release v0.0.39 ([96cf7d1](https://github.com/home-lang/craft/commit/96cf7d1)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([40bfe4a](https://github.com/home-lang/craft/commit/40bfe4a)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.38...HEAD)

## 🧹 Chores

- wip ([40bfe4a](https://github.com/home-lang/craft/commit/40bfe4a)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.37...v0.0.38)

## 🚀 Features

- **macos**: tune web sidebar material opacity ([5949cc3](https://github.com/home-lang/craft/commit/5949cc3)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🐛 Bug Fixes

- **macos**: flip web sidebar toggle icon ([e8a9fd3](https://github.com/home-lang/craft/commit/e8a9fd3)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: tighten web sidebar chrome inset ([9e4d381](https://github.com/home-lang/craft/commit/9e4d381)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: align web sidebar chrome row ([308ef64](https://github.com/home-lang/craft/commit/308ef64)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: stabilize web sidebar material ([fa827b4](https://github.com/home-lang/craft/commit/fa827b4)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: render web sidebar chrome natively ([0914dac](https://github.com/home-lang/craft/commit/0914dac)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: align web sidebar chrome dragging ([75d85e3](https://github.com/home-lang/craft/commit/75d85e3)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: support dragging web chrome ([d82472a](https://github.com/home-lang/craft/commit/d82472a)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: guard transparent webview scroll access ([9442daa](https://github.com/home-lang/craft/commit/9442daa)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: support web sidebar material ([052f2af](https://github.com/home-lang/craft/commit/052f2af)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: render sidebar with native vibrancy ([76a7844](https://github.com/home-lang/craft/commit/76a7844)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: expose native sidebar chrome markers ([3d19b8f](https://github.com/home-lang/craft/commit/3d19b8f)) _(by Chris <chrisbreuer93@gmail.com>)_
- **macos**: make native surfaces translucent ([d3a8d4d](https://github.com/home-lang/craft/commit/d3a8d4d)) _(by Chris <chrisbreuer93@gmail.com>)_

## ♻️ Code Refactoring

- **dev**: drop ws dep, use Bun-native WebSocket servers ([d6f775e](https://github.com/home-lang/craft/commit/d6f775e)) _(by Chris <chrisbreuer93@gmail.com>)_
- **package**: drop archiver dep, zip with a dependency-free writer ([65fb521](https://github.com/home-lang/craft/commit/65fb521)) _(by Chris <chrisbreuer93@gmail.com>)_

## 📚 Documentation

- update JS-engine status through tier-3 (slots + shapes + ICs) ([1c4a853](https://github.com/home-lang/craft/commit/1c4a853)) _(by Chris <chrisbreuer93@gmail.com>)_
- note tier-1 bytecode VM landed in the JS-engine roadmap ([31a7ad3](https://github.com/home-lang/craft/commit/31a7ad3)) _(by Chris <chrisbreuer93@gmail.com>)_
- add homegrown web engine (Loom) + zig-js build plan ([95998d8](https://github.com/home-lang/craft/commit/95998d8)) _(by Chris <chrisbreuer93@gmail.com>)_

## 🧹 Chores

- release v0.0.38 ([36b1ec0](https://github.com/home-lang/craft/commit/36b1ec0)) _(by Chris <chrisbreuer93@gmail.com>)_
- **pkg**: publish the TS package as @stacksjs/ts-craft ([21adc28](https://github.com/home-lang/craft/commit/21adc28)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: refresh lock after dropping archiver ([29adb84](https://github.com/home-lang/craft/commit/29adb84)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: refresh bun.lock to pick up pickier 0.1.37 ([33c8bd0](https://github.com/home-lang/craft/commit/33c8bd0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **deps**: refresh bun.lock to pick up pickier 0.1.35 ([d619105](https://github.com/home-lang/craft/commit/d619105)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **deps**: refresh bun.lock to pick up pickier 0.1.33 ([622d497](https://github.com/home-lang/craft/commit/622d497)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **deps**: pin Zig to 0.17-dev via pantry ([efa5543](https://github.com/home-lang/craft/commit/efa5543)) _(by Chris <chrisbreuer93@gmail.com>)_
- **deps**: refresh bun.lock to pick up @stacksjs/logsmith 0.2.3 ([5bc5e10](https://github.com/home-lang/craft/commit/5bc5e10)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **deps**: refresh bun.lock to pick up buddy-bot 0.9.20 ([3780779](https://github.com/home-lang/craft/commit/3780779)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- **deps**: bump better-dx to ^0.2.15 ([92acb43](https://github.com/home-lang/craft/commit/92acb43)) _(by glennmichael123 <gtorregosa@gmail.com>)_

## 📄 Miscellaneous

- Merge branch 'web-engine-zig-js' ([3f63bdb](https://github.com/home-lang/craft/commit/3f63bdb)) _(by Chris <chrisbreuer93@gmail.com>)_

## Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.36...v0.0.37)

### 🤖 Continuous Integration

- **release**: skip sysrootless linux cross targets ([9d84412](https://github.com/home-lang/craft/commit/9d84412)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.37 ([3a552d8](https://github.com/home-lang/craft/commit/3a552d8)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.36...HEAD)

### 🤖 Continuous Integration

- **release**: skip sysrootless linux cross targets ([9d84412](https://github.com/home-lang/craft/commit/9d84412)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.35...v0.0.36)

### 🤖 Continuous Integration

- **release**: publish zig package from workspace ([8fa0f1f](https://github.com/home-lang/craft/commit/8fa0f1f)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.36 ([a65e01f](https://github.com/home-lang/craft/commit/a65e01f)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.35...HEAD)

### 🤖 Continuous Integration

- **release**: publish zig package from workspace ([8fa0f1f](https://github.com/home-lang/craft/commit/8fa0f1f)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.34...v0.0.35)

### 🐛 Bug Fixes

- **zig**: align native build with Zig 0.17 ([a6917f8](https://github.com/home-lang/craft/commit/a6917f8)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.35 ([85622a3](https://github.com/home-lang/craft/commit/85622a3)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.34...HEAD)

### 🐛 Bug Fixes

- **zig**: align native build with Zig 0.17 ([a6917f8](https://github.com/home-lang/craft/commit/a6917f8)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.33...v0.0.34)

### 🐛 Bug Fixes

- **zig**: centralize sentinel string allocation ([95a263d](https://github.com/home-lang/craft/commit/95a263d)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.34 ([ec02470](https://github.com/home-lang/craft/commit/ec02470)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.33...HEAD)

### 🐛 Bug Fixes

- **zig**: centralize sentinel string allocation ([95a263d](https://github.com/home-lang/craft/commit/95a263d)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.32...v0.0.33)

### 🐛 Bug Fixes

- **zig**: support Zig 0.17 array repeats ([e2fb1c3](https://github.com/home-lang/craft/commit/e2fb1c3)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.33 ([a79edcf](https://github.com/home-lang/craft/commit/a79edcf)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.32...HEAD)

### 🐛 Bug Fixes

- **zig**: support Zig 0.17 array repeats ([e2fb1c3](https://github.com/home-lang/craft/commit/e2fb1c3)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.31...v0.0.32)

### 🤖 Continuous Integration

- filter pantry env shell exports ([4e7cc87](https://github.com/home-lang/craft/commit/4e7cc87)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.32 ([4074c6e](https://github.com/home-lang/craft/commit/4074c6e)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.31...HEAD)

### 🤖 Continuous Integration

- filter pantry env shell exports ([4e7cc87](https://github.com/home-lang/craft/commit/4e7cc87)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.30...v0.0.31)

### 🐛 Bug Fixes

- **macos**: avoid unsafe theme observer array creation ([0882ee0](https://github.com/home-lang/craft/commit/0882ee0)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.31 ([15ec9a4](https://github.com/home-lang/craft/commit/15ec9a4)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.30...HEAD)

### 🐛 Bug Fixes

- **macos**: avoid unsafe theme observer array creation ([0882ee0](https://github.com/home-lang/craft/commit/0882ee0)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.29...v0.0.30)

### ♻️ Code Refactoring

- **typescript**: rename sdk package to craft-native ([e1c295e](https://github.com/home-lang/craft/commit/e1c295e)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.30 ([b198bbe](https://github.com/home-lang/craft/commit/b198bbe)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.29...HEAD)

### ♻️ Code Refactoring

- **typescript**: rename sdk package to craft-native ([e1c295e](https://github.com/home-lang/craft/commit/e1c295e)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.28...v0.0.29)

## 🧹 Chores

- release v0.0.29 ([a8bdb22](https://github.com/home-lang/craft/commit/a8bdb22)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.27...v0.0.28)

### 💅 Styles

- **zig**: format bridge api source ([36ba7d2](https://github.com/home-lang/craft/commit/36ba7d2)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🤖 Continuous Integration

- use pantry stable zig toolchain ([a97b0be](https://github.com/home-lang/craft/commit/a97b0be)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.28 ([4edec57](https://github.com/home-lang/craft/commit/4edec57)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.27...HEAD)

### 💅 Styles

- **zig**: format bridge api source ([36ba7d2](https://github.com/home-lang/craft/commit/36ba7d2)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🤖 Continuous Integration

- use pantry stable zig toolchain ([a97b0be](https://github.com/home-lang/craft/commit/a97b0be)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.26...v0.0.27)

### 🧹 Chores

- release v0.0.27 ([0fe1af5](https://github.com/home-lang/craft/commit/0fe1af5)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.25...v0.0.26)

### 🐛 Bug Fixes

- **native**: implement serial and spotlight bridges ([c86de40](https://github.com/home-lang/craft/commit/c86de40)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packages**: verify publishable package outputs ([7c3b968](https://github.com/home-lang/craft/commit/7c3b968)) _(by Chris <chrisbreuer93@gmail.com>)_
- **zig**: finish Zig 0.17 database migration ([b4221a0](https://github.com/home-lang/craft/commit/b4221a0)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packages**: align SDK and package builds ([eff83a9](https://github.com/home-lang/craft/commit/eff83a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- **zig**: migrate core to Zig 0.17 dev ([1b6f285](https://github.com/home-lang/craft/commit/1b6f285)) _(by Chris <chrisbreuer93@gmail.com>)_
- add setup-bun step to all CI and release jobs ([4b0e0f3](https://github.com/home-lang/craft/commit/4b0e0f3)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🤖 Continuous Integration

- **sbom**: drop cyclonedx-npm; rely on syft (works with bun.lock) ([b52244a](https://github.com/home-lang/craft/commit/b52244a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- verify pantry builds and publishes ([afe7b95](https://github.com/home-lang/craft/commit/afe7b95)) _(by Chris <chrisbreuer93@gmail.com>)_
- fail real mobile build and test errors ([6a4c077](https://github.com/home-lang/craft/commit/6a4c077)) _(by Chris <chrisbreuer93@gmail.com>)_
- add publish-commit job for TypeScript SDK ([da709e6](https://github.com/home-lang/craft/commit/da709e6)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.26 ([0d03c51](https://github.com/home-lang/craft/commit/0d03c51)) _(by Chris <chrisbreuer93@gmail.com>)_
- **tooling**: use pantry env directly ([0160d17](https://github.com/home-lang/craft/commit/0160d17)) _(by Chris <chrisbreuer93@gmail.com>)_
- **tooling**: add cross-platform verification flow ([52f7628](https://github.com/home-lang/craft/commit/52f7628)) _(by Chris <chrisbreuer93@gmail.com>)_
- **tooling**: resolve Zig through pantry helper ([3ad019c](https://github.com/home-lang/craft/commit/3ad019c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7f520d3](https://github.com/home-lang/craft/commit/7f520d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: bump actions/checkout to v6, actions/cache to v5 ([16979cc](https://github.com/home-lang/craft/commit/16979cc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1e6a828](https://github.com/home-lang/craft/commit/1e6a828)) _(by Chris <chrisbreuer93@gmail.com>)_
- refresh bun.lock ([e7fa32a](https://github.com/home-lang/craft/commit/e7fa32a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ab2f7bb](https://github.com/home-lang/craft/commit/ab2f7bb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f05644c](https://github.com/home-lang/craft/commit/f05644c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([02e4117](https://github.com/home-lang/craft/commit/02e4117)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0282a3e](https://github.com/home-lang/craft/commit/0282a3e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c45459f](https://github.com/home-lang/craft/commit/c45459f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8b33422](https://github.com/home-lang/craft/commit/8b33422)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0ed0654](https://github.com/home-lang/craft/commit/0ed0654)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ce657d0](https://github.com/home-lang/craft/commit/ce657d0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6867722](https://github.com/home-lang/craft/commit/6867722)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a7b1f77](https://github.com/home-lang/craft/commit/a7b1f77)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([228ebfa](https://github.com/home-lang/craft/commit/228ebfa)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6fe683c](https://github.com/home-lang/craft/commit/6fe683c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([04508da](https://github.com/home-lang/craft/commit/04508da)) _(by Chris <chrisbreuer93@gmail.com>)_
- migrate all CI commands from bun to pantry ([4db16c6](https://github.com/home-lang/craft/commit/4db16c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ee2836d](https://github.com/home-lang/craft/commit/ee2836d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- migrate from bun install to pantry install ([daba266](https://github.com/home-lang/craft/commit/daba266)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([10f2cdb](https://github.com/home-lang/craft/commit/10f2cdb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7eb97e0](https://github.com/home-lang/craft/commit/7eb97e0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([96771c3](https://github.com/home-lang/craft/commit/96771c3)) _(by Chris <chrisbreuer93@gmail.com>)_
- fresh install to pick up pickier 0.1.21 ([042ba29](https://github.com/home-lang/craft/commit/042ba29)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint errors ([51501c7](https://github.com/home-lang/craft/commit/51501c7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([653b4a3](https://github.com/home-lang/craft/commit/653b4a3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e030259](https://github.com/home-lang/craft/commit/e030259)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([1c8633d](https://github.com/home-lang/craft/commit/1c8633d)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([515fb45](https://github.com/home-lang/craft/commit/515fb45)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8fb1517](https://github.com/home-lang/craft/commit/8fb1517)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7abfa48](https://github.com/home-lang/craft/commit/7abfa48)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([37c3997](https://github.com/home-lang/craft/commit/37c3997)) _(by Chris <chrisbreuer93@gmail.com>)_
- gitignore pantry directory ([80de871](https://github.com/home-lang/craft/commit/80de871)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint errors ([3dc7c18](https://github.com/home-lang/craft/commit/3dc7c18)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- auto-fix lint errors ([0910c2e](https://github.com/home-lang/craft/commit/0910c2e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- include md in pickier lint extensions ([a52f405](https://github.com/home-lang/craft/commit/a52f405)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### ⏪ Reverts

- keep staged-lint kebab + bunx gitlint shorthand ([e21ed11](https://github.com/home-lang/craft/commit/e21ed11)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- restore bun commands in CI until pantry handles npm deps ([2aa2883](https://github.com/home-lang/craft/commit/2aa2883)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- use bun install until pantry handles npm deps (home-lang/pantry#200) ([80882fc](https://github.com/home-lang/craft/commit/80882fc)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#200](https://github.com/home-lang/craft/issues/200), [#200](https://github.com/home-lang/craft/issues/200))

### merge

- resolve conflicts keeping pantry commands ([f2c580b](https://github.com/home-lang/craft/commit/f2c580b)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.25...HEAD)

### 🐛 Bug Fixes

- **native**: implement serial and spotlight bridges ([c86de40](https://github.com/home-lang/craft/commit/c86de40)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packages**: verify publishable package outputs ([7c3b968](https://github.com/home-lang/craft/commit/7c3b968)) _(by Chris <chrisbreuer93@gmail.com>)_
- **zig**: finish Zig 0.17 database migration ([b4221a0](https://github.com/home-lang/craft/commit/b4221a0)) _(by Chris <chrisbreuer93@gmail.com>)_
- **packages**: align SDK and package builds ([eff83a9](https://github.com/home-lang/craft/commit/eff83a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- **zig**: migrate core to Zig 0.17 dev ([1b6f285](https://github.com/home-lang/craft/commit/1b6f285)) _(by Chris <chrisbreuer93@gmail.com>)_
- add setup-bun step to all CI and release jobs ([4b0e0f3](https://github.com/home-lang/craft/commit/4b0e0f3)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🤖 Continuous Integration

- **sbom**: drop cyclonedx-npm; rely on syft (works with bun.lock) ([b52244a](https://github.com/home-lang/craft/commit/b52244a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- verify pantry builds and publishes ([afe7b95](https://github.com/home-lang/craft/commit/afe7b95)) _(by Chris <chrisbreuer93@gmail.com>)_
- fail real mobile build and test errors ([6a4c077](https://github.com/home-lang/craft/commit/6a4c077)) _(by Chris <chrisbreuer93@gmail.com>)_
- add publish-commit job for TypeScript SDK ([da709e6](https://github.com/home-lang/craft/commit/da709e6)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- **tooling**: use pantry env directly ([0160d17](https://github.com/home-lang/craft/commit/0160d17)) _(by Chris <chrisbreuer93@gmail.com>)_
- **tooling**: add cross-platform verification flow ([52f7628](https://github.com/home-lang/craft/commit/52f7628)) _(by Chris <chrisbreuer93@gmail.com>)_
- **tooling**: resolve Zig through pantry helper ([3ad019c](https://github.com/home-lang/craft/commit/3ad019c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7f520d3](https://github.com/home-lang/craft/commit/7f520d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- **ci**: bump actions/checkout to v6, actions/cache to v5 ([16979cc](https://github.com/home-lang/craft/commit/16979cc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1e6a828](https://github.com/home-lang/craft/commit/1e6a828)) _(by Chris <chrisbreuer93@gmail.com>)_
- refresh bun.lock ([e7fa32a](https://github.com/home-lang/craft/commit/e7fa32a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ab2f7bb](https://github.com/home-lang/craft/commit/ab2f7bb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f05644c](https://github.com/home-lang/craft/commit/f05644c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([02e4117](https://github.com/home-lang/craft/commit/02e4117)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0282a3e](https://github.com/home-lang/craft/commit/0282a3e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c45459f](https://github.com/home-lang/craft/commit/c45459f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8b33422](https://github.com/home-lang/craft/commit/8b33422)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0ed0654](https://github.com/home-lang/craft/commit/0ed0654)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ce657d0](https://github.com/home-lang/craft/commit/ce657d0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6867722](https://github.com/home-lang/craft/commit/6867722)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a7b1f77](https://github.com/home-lang/craft/commit/a7b1f77)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([228ebfa](https://github.com/home-lang/craft/commit/228ebfa)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6fe683c](https://github.com/home-lang/craft/commit/6fe683c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([04508da](https://github.com/home-lang/craft/commit/04508da)) _(by Chris <chrisbreuer93@gmail.com>)_
- migrate all CI commands from bun to pantry ([4db16c6](https://github.com/home-lang/craft/commit/4db16c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ee2836d](https://github.com/home-lang/craft/commit/ee2836d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- migrate from bun install to pantry install ([daba266](https://github.com/home-lang/craft/commit/daba266)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([10f2cdb](https://github.com/home-lang/craft/commit/10f2cdb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7eb97e0](https://github.com/home-lang/craft/commit/7eb97e0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([96771c3](https://github.com/home-lang/craft/commit/96771c3)) _(by Chris <chrisbreuer93@gmail.com>)_
- fresh install to pick up pickier 0.1.21 ([042ba29](https://github.com/home-lang/craft/commit/042ba29)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint errors ([51501c7](https://github.com/home-lang/craft/commit/51501c7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([653b4a3](https://github.com/home-lang/craft/commit/653b4a3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e030259](https://github.com/home-lang/craft/commit/e030259)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([1c8633d](https://github.com/home-lang/craft/commit/1c8633d)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([515fb45](https://github.com/home-lang/craft/commit/515fb45)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8fb1517](https://github.com/home-lang/craft/commit/8fb1517)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7abfa48](https://github.com/home-lang/craft/commit/7abfa48)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([37c3997](https://github.com/home-lang/craft/commit/37c3997)) _(by Chris <chrisbreuer93@gmail.com>)_
- gitignore pantry directory ([80de871](https://github.com/home-lang/craft/commit/80de871)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint errors ([3dc7c18](https://github.com/home-lang/craft/commit/3dc7c18)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- auto-fix lint errors ([0910c2e](https://github.com/home-lang/craft/commit/0910c2e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- include md in pickier lint extensions ([a52f405](https://github.com/home-lang/craft/commit/a52f405)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### ⏪ Reverts

- keep staged-lint kebab + bunx gitlint shorthand ([e21ed11](https://github.com/home-lang/craft/commit/e21ed11)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- restore bun commands in CI until pantry handles npm deps ([2aa2883](https://github.com/home-lang/craft/commit/2aa2883)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- use bun install until pantry handles npm deps (home-lang/pantry#200) ([80882fc](https://github.com/home-lang/craft/commit/80882fc)) _(by glennmichael123 <gtorregosa@gmail.com>)_ ([#200](https://github.com/home-lang/craft/issues/200), [#200](https://github.com/home-lang/craft/issues/200))

### merge

- resolve conflicts keeping pantry commands ([f2c580b](https://github.com/home-lang/craft/commit/f2c580b)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.24...v0.0.25)

## 🐛 Bug Fixes

- sidebar navigation uses window.navigate() instead of _sidebarSelectHandler ([01a4ddf](https://github.com/home-lang/craft/commit/01a4ddf)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- enable Cmd+Q to quit desktop windows ([b3ced0a](https://github.com/home-lang/craft/commit/b3ced0a)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🤖 Continuous Integration

- retrigger with pantry bun fix ([be0734d](https://github.com/home-lang/craft/commit/be0734d)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.25 ([b6e488b](https://github.com/home-lang/craft/commit/b6e488b)) _(by Chris <chrisbreuer93@gmail.com>)_
- update lockfile ([f2a6bb7](https://github.com/home-lang/craft/commit/f2a6bb7)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.24...HEAD)

### 🐛 Bug Fixes

- sidebar navigation uses window.navigate() instead of _sidebarSelectHandler ([01a4ddf](https://github.com/home-lang/craft/commit/01a4ddf)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- enable Cmd+Q to quit desktop windows ([b3ced0a](https://github.com/home-lang/craft/commit/b3ced0a)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🤖 Continuous Integration

- retrigger with pantry bun fix ([be0734d](https://github.com/home-lang/craft/commit/be0734d)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- update lockfile ([f2a6bb7](https://github.com/home-lang/craft/commit/f2a6bb7)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.23...v0.0.24)

### 🐛 Bug Fixes

- simplify release workflow — pantry handles packaging & release ([f763338](https://github.com/home-lang/craft/commit/f763338)) _(by Chris <chrisbreuer93@gmail.com>)_
- let pantry read versions from pantry.jsonc, use pantry publish ([39c4532](https://github.com/home-lang/craft/commit/39c4532)) _(by Chris <chrisbreuer93@gmail.com>)_
- remove pinned pantry version, use latest ([56822e1](https://github.com/home-lang/craft/commit/56822e1)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.15 with TS installer SDK ([a0247e3](https://github.com/home-lang/craft/commit/a0247e3)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.14 ([607a5e6](https://github.com/home-lang/craft/commit/607a5e6)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.12 with Windows zig PATH fix ([5e532a9](https://github.com/home-lang/craft/commit/5e532a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.11 exclusively — no mlugg fallback ([6fd258b](https://github.com/home-lang/craft/commit/6fd258b)) _(by Chris <chrisbreuer93@gmail.com>)_
- pin pantry v0.9.10 to bypass stale toolcache ([6d7425c](https://github.com/home-lang/craft/commit/6d7425c)) _(by Chris <chrisbreuer93@gmail.com>)_
- add bun.sh to pantry.jsonc system deps ([dbad386](https://github.com/home-lang/craft/commit/dbad386)) _(by Chris <chrisbreuer93@gmail.com>)_
- add setup-bun for typescript-sdk job ([eff2d95](https://github.com/home-lang/craft/commit/eff2d95)) _(by Chris <chrisbreuer93@gmail.com>)_
- add mlugg/setup-zig as Windows fallback ([46c1799](https://github.com/home-lang/craft/commit/46c1799)) _(by Chris <chrisbreuer93@gmail.com>)_
- pass zig version explicitly to pantry action packages input ([3ae17a4](https://github.com/home-lang/craft/commit/3ae17a4)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry exclusively for Zig setup, remove mlugg/setup-zig ([4125f61](https://github.com/home-lang/craft/commit/4125f61)) _(by Chris <chrisbreuer93@gmail.com>)_
- use .FALSE enum for BOOL comparison in windows_tray ([289a527](https://github.com/home-lang/craft/commit/289a527)) _(by Chris <chrisbreuer93@gmail.com>)_
- windows_tray BOOL comparison for zig 0.16.0-dev.2984 ([160db7f](https://github.com/home-lang/craft/commit/160db7f)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry for bun + mlugg/setup-zig for zig in CI ([a53981c](https://github.com/home-lang/craft/commit/a53981c)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry for Zig setup in CI, update to zig 0.16.0-dev.2984 ([ca46fcc](https://github.com/home-lang/craft/commit/ca46fcc)) _(by Chris <chrisbreuer93@gmail.com>)_
- align CI Zig version with local (0.16.0-dev.2471) ([cec5ce7](https://github.com/home-lang/craft/commit/cec5ce7)) _(by Chris <chrisbreuer93@gmail.com>)_
- vendor SQLite amalgamation, fix Windows build, fix all tests ([6f209d5](https://github.com/home-lang/craft/commit/6f209d5)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🤖 Continuous Integration

- retrigger with pantry v0.9.10 ([d7a8116](https://github.com/home-lang/craft/commit/d7a8116)) _(by Chris <chrisbreuer93@gmail.com>)_
- retrigger with pantry v0.9.9 (zig direct download fix) ([b9c9317](https://github.com/home-lang/craft/commit/b9c9317)) _(by Chris <chrisbreuer93@gmail.com>)_
- retrigger with updated pantry action ([ff55e25](https://github.com/home-lang/craft/commit/ff55e25)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.24 ([4f5a907](https://github.com/home-lang/craft/commit/4f5a907)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0ed4818](https://github.com/home-lang/craft/commit/0ed4818)) _(by Chris <chrisbreuer93@gmail.com>)_

### 📄 Miscellaneous

- Revert "fix: add setup-bun for typescript-sdk job" ([7aa3593](https://github.com/home-lang/craft/commit/7aa3593)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.23...HEAD)

### 🐛 Bug Fixes

- simplify release workflow — pantry handles packaging & release ([f763338](https://github.com/home-lang/craft/commit/f763338)) _(by Chris <chrisbreuer93@gmail.com>)_
- let pantry read versions from pantry.jsonc, use pantry publish ([39c4532](https://github.com/home-lang/craft/commit/39c4532)) _(by Chris <chrisbreuer93@gmail.com>)_
- remove pinned pantry version, use latest ([56822e1](https://github.com/home-lang/craft/commit/56822e1)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.15 with TS installer SDK ([a0247e3](https://github.com/home-lang/craft/commit/a0247e3)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.14 ([607a5e6](https://github.com/home-lang/craft/commit/607a5e6)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.12 with Windows zig PATH fix ([5e532a9](https://github.com/home-lang/craft/commit/5e532a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry v0.9.11 exclusively — no mlugg fallback ([6fd258b](https://github.com/home-lang/craft/commit/6fd258b)) _(by Chris <chrisbreuer93@gmail.com>)_
- pin pantry v0.9.10 to bypass stale toolcache ([6d7425c](https://github.com/home-lang/craft/commit/6d7425c)) _(by Chris <chrisbreuer93@gmail.com>)_
- add bun.sh to pantry.jsonc system deps ([dbad386](https://github.com/home-lang/craft/commit/dbad386)) _(by Chris <chrisbreuer93@gmail.com>)_
- add setup-bun for typescript-sdk job ([eff2d95](https://github.com/home-lang/craft/commit/eff2d95)) _(by Chris <chrisbreuer93@gmail.com>)_
- add mlugg/setup-zig as Windows fallback ([46c1799](https://github.com/home-lang/craft/commit/46c1799)) _(by Chris <chrisbreuer93@gmail.com>)_
- pass zig version explicitly to pantry action packages input ([3ae17a4](https://github.com/home-lang/craft/commit/3ae17a4)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry exclusively for Zig setup, remove mlugg/setup-zig ([4125f61](https://github.com/home-lang/craft/commit/4125f61)) _(by Chris <chrisbreuer93@gmail.com>)_
- use .FALSE enum for BOOL comparison in windows_tray ([289a527](https://github.com/home-lang/craft/commit/289a527)) _(by Chris <chrisbreuer93@gmail.com>)_
- windows_tray BOOL comparison for zig 0.16.0-dev.2984 ([160db7f](https://github.com/home-lang/craft/commit/160db7f)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry for bun + mlugg/setup-zig for zig in CI ([a53981c](https://github.com/home-lang/craft/commit/a53981c)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry for Zig setup in CI, update to zig 0.16.0-dev.2984 ([ca46fcc](https://github.com/home-lang/craft/commit/ca46fcc)) _(by Chris <chrisbreuer93@gmail.com>)_
- align CI Zig version with local (0.16.0-dev.2471) ([cec5ce7](https://github.com/home-lang/craft/commit/cec5ce7)) _(by Chris <chrisbreuer93@gmail.com>)_
- vendor SQLite amalgamation, fix Windows build, fix all tests ([6f209d5](https://github.com/home-lang/craft/commit/6f209d5)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🤖 Continuous Integration

- retrigger with pantry v0.9.10 ([d7a8116](https://github.com/home-lang/craft/commit/d7a8116)) _(by Chris <chrisbreuer93@gmail.com>)_
- retrigger with pantry v0.9.9 (zig direct download fix) ([b9c9317](https://github.com/home-lang/craft/commit/b9c9317)) _(by Chris <chrisbreuer93@gmail.com>)_
- retrigger with updated pantry action ([ff55e25](https://github.com/home-lang/craft/commit/ff55e25)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- wip ([0ed4818](https://github.com/home-lang/craft/commit/0ed4818)) _(by Chris <chrisbreuer93@gmail.com>)_

### 📄 Miscellaneous

- Revert "fix: add setup-bun for typescript-sdk job" ([7aa3593](https://github.com/home-lang/craft/commit/7aa3593)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.22...v0.0.23)

### 🐛 Bug Fixes

- gracefully skip cross-compile targets missing system libraries ([b4805bf](https://github.com/home-lang/craft/commit/b4805bf)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.23 ([d0ec498](https://github.com/home-lang/craft/commit/d0ec498)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.22...HEAD)

### 🐛 Bug Fixes

- gracefully skip cross-compile targets missing system libraries ([b4805bf](https://github.com/home-lang/craft/commit/b4805bf)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.21...v0.0.22)

### 🐛 Bug Fixes

- only link sqlite3 on macOS/Linux, not cross-compile targets ([0a18e05](https://github.com/home-lang/craft/commit/0a18e05)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.22 ([692ec39](https://github.com/home-lang/craft/commit/692ec39)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.21...HEAD)

### 🐛 Bug Fixes

- only link sqlite3 on macOS/Linux, not cross-compile targets ([0a18e05](https://github.com/home-lang/craft/commit/0a18e05)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.20...v0.0.21)

### 🧹 Chores

- release v0.0.21 ([3538421](https://github.com/home-lang/craft/commit/3538421)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.19...v0.0.20)

### 🚀 Features

- use pantry action for GitHub releases, add release:patch script ([d58ca31](https://github.com/home-lang/craft/commit/d58ca31)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.20 ([b01861d](https://github.com/home-lang/craft/commit/b01861d)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.19...HEAD)

### 🚀 Features

- use pantry action for GitHub releases, add release:patch script ([d58ca31](https://github.com/home-lang/craft/commit/d58ca31)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.18...v0.0.19)

### 🐛 Bug Fixes

- use -Dmacos-sdk instead of --sysroot for cross-compilation ([f94ccd5](https://github.com/home-lang/craft/commit/f94ccd5)) _(by Chris <chrisbreuer93@gmail.com>)_
- only add framework paths from sysroot, not include/lib ([fcea9f2](https://github.com/home-lang/craft/commit/fcea9f2)) _(by Chris <chrisbreuer93@gmail.com>)_
- add sysroot framework search paths for zig cross-compilation ([dc3d85c](https://github.com/home-lang/craft/commit/dc3d85c)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.19 ([ab21916](https://github.com/home-lang/craft/commit/ab21916)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.18...HEAD)

### 🐛 Bug Fixes

- use -Dmacos-sdk instead of --sysroot for cross-compilation ([f94ccd5](https://github.com/home-lang/craft/commit/f94ccd5)) _(by Chris <chrisbreuer93@gmail.com>)_
- only add framework paths from sysroot, not include/lib ([fcea9f2](https://github.com/home-lang/craft/commit/fcea9f2)) _(by Chris <chrisbreuer93@gmail.com>)_
- add sysroot framework search paths for zig cross-compilation ([dc3d85c](https://github.com/home-lang/craft/commit/dc3d85c)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.17...v0.0.18)

### 🐛 Bug Fixes

- resolve release and mobile E2E CI failures ([201d5fa](https://github.com/home-lang/craft/commit/201d5fa)) _(by Chris <chrisbreuer93@gmail.com>)_

### ♻️ Code Refactoring

- merge code coverage into CI workflow ([747f03b](https://github.com/home-lang/craft/commit/747f03b)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.18 ([8d56679](https://github.com/home-lang/craft/commit/8d56679)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d6c8bd8](https://github.com/home-lang/craft/commit/d6c8bd8)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.17...HEAD)

### 🐛 Bug Fixes

- resolve release and mobile E2E CI failures ([201d5fa](https://github.com/home-lang/craft/commit/201d5fa)) _(by Chris <chrisbreuer93@gmail.com>)_

### ♻️ Code Refactoring

- merge code coverage into CI workflow ([747f03b](https://github.com/home-lang/craft/commit/747f03b)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- wip ([d6c8bd8](https://github.com/home-lang/craft/commit/d6c8bd8)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.16...v0.0.17)

### 🚀 Features

- build all platform binaries matching pantry's release matrix ([92f22c9](https://github.com/home-lang/craft/commit/92f22c9)) _(by Chris <chrisbreuer93@gmail.com>)_
- attach platform binaries and checksums to GitHub releases ([725ae5a](https://github.com/home-lang/craft/commit/725ae5a)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🐛 Bug Fixes

- correct SBOM vulnerability-scan job dependency name ([e1549e4](https://github.com/home-lang/craft/commit/e1549e4)) _(by Chris <chrisbreuer93@gmail.com>)_
- iOS simulator build and add cross-compiled release binaries ([025c080](https://github.com/home-lang/craft/commit/025c080)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.17 ([990533d](https://github.com/home-lang/craft/commit/990533d)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.16...HEAD)

### 🚀 Features

- build all platform binaries matching pantry's release matrix ([92f22c9](https://github.com/home-lang/craft/commit/92f22c9)) _(by Chris <chrisbreuer93@gmail.com>)_
- attach platform binaries and checksums to GitHub releases ([725ae5a](https://github.com/home-lang/craft/commit/725ae5a)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🐛 Bug Fixes

- correct SBOM vulnerability-scan job dependency name ([e1549e4](https://github.com/home-lang/craft/commit/e1549e4)) _(by Chris <chrisbreuer93@gmail.com>)_
- iOS simulator build and add cross-compiled release binaries ([025c080](https://github.com/home-lang/craft/commit/025c080)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.15...v0.0.16)

### 🐛 Bug Fixes

- iOS build uses dedicated build steps instead of default target ([a206b89](https://github.com/home-lang/craft/commit/a206b89)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.16 ([0d6fb97](https://github.com/home-lang/craft/commit/0d6fb97)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.15...HEAD)

### 🐛 Bug Fixes

- iOS build uses dedicated build steps instead of default target ([a206b89](https://github.com/home-lang/craft/commit/a206b89)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.14...v0.0.15)

### 🐛 Bug Fixes

- move GitHub Release to pantry job, use PAT token ([843df80](https://github.com/home-lang/craft/commit/843df80)) _(by Chris <chrisbreuer93@gmail.com>)_

### ♻️ Code Refactoring

- consolidate signed release into release.yml ([31d55fc](https://github.com/home-lang/craft/commit/31d55fc)) _(by Chris <chrisbreuer93@gmail.com>)_
- rename release jobs to pantry and npm ([ade5493](https://github.com/home-lang/craft/commit/ade5493)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.15 ([618677b](https://github.com/home-lang/craft/commit/618677b)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.14...HEAD)

### 🐛 Bug Fixes

- move GitHub Release to pantry job, use PAT token ([843df80](https://github.com/home-lang/craft/commit/843df80)) _(by Chris <chrisbreuer93@gmail.com>)_

### ♻️ Code Refactoring

- consolidate signed release into release.yml ([31d55fc](https://github.com/home-lang/craft/commit/31d55fc)) _(by Chris <chrisbreuer93@gmail.com>)_
- rename release jobs to pantry and npm ([ade5493](https://github.com/home-lang/craft/commit/ade5493)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.13...v0.0.14)

### 🚀 Features

- build and publish platform-specific binaries ([20beeef](https://github.com/home-lang/craft/commit/20beeef)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🐛 Bug Fixes

- inject version from package.json into Zig binary ([31deb16](https://github.com/home-lang/craft/commit/31deb16)) _(by Chris <chrisbreuer93@gmail.com>)_
- use AWS CLI for S3 upload instead of pantry publish:binary ([5193e86](https://github.com/home-lang/craft/commit/5193e86)) _(by Chris <chrisbreuer93@gmail.com>)_
- rename all @craft-native/ts references to craft-native ([b21c48d](https://github.com/home-lang/craft/commit/b21c48d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix broken imports in ecommerce and social templates ([693d81d](https://github.com/home-lang/craft/commit/693d81d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- pass iOS Simulator SDK sysroot for cross-compilation ([b3e381b](https://github.com/home-lang/craft/commit/b3e381b)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.14 ([be032f7](https://github.com/home-lang/craft/commit/be032f7)) _(by Chris <chrisbreuer93@gmail.com>)_
- update lockfile ([1fd9ee9](https://github.com/home-lang/craft/commit/1fd9ee9)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/main...HEAD)

### 🐛 Bug Fixes

- inject version from package.json into Zig binary ([31deb16](https://github.com/home-lang/craft/commit/31deb16)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- update lockfile ([1fd9ee9](https://github.com/home-lang/craft/commit/1fd9ee9)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.12...v0.0.13)

### 🧹 Chores

- release v0.0.13 ([43df471](https://github.com/home-lang/craft/commit/43df471)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.11...v0.0.12)

### 🐛 Bug Fixes

- use PANTRY_TOKEN for registry upload instead of AWS credentials ([cbe24bc](https://github.com/home-lang/craft/commit/cbe24bc)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.12 ([82d4be4](https://github.com/home-lang/craft/commit/82d4be4)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.11...HEAD)

### 🐛 Bug Fixes

- use PANTRY_TOKEN for registry upload instead of AWS credentials ([cbe24bc](https://github.com/home-lang/craft/commit/cbe24bc)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.10...v0.0.11)

### 🧹 Chores

- release v0.0.11 ([81eaad4](https://github.com/home-lang/craft/commit/81eaad4)) _(by Chris <chrisbreuer93@gmail.com>)_
- get craft bins to work ([55fdcd4](https://github.com/home-lang/craft/commit/55fdcd4)) _(by Chris <chrisbreuer93@gmail.com>)_
- update org name ([94aa0eb](https://github.com/home-lang/craft/commit/94aa0eb)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.10...HEAD)

### 🧹 Chores

- get craft bins to work ([55fdcd4](https://github.com/home-lang/craft/commit/55fdcd4)) _(by Chris <chrisbreuer93@gmail.com>)_
- update org name ([94aa0eb](https://github.com/home-lang/craft/commit/94aa0eb)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.9...v0.0.10)

### 🧹 Chores

- release v0.0.10 ([4edd950](https://github.com/home-lang/craft/commit/4edd950)) _(by Chris <chrisbreuer93@gmail.com>)_
- rename ([e098db0](https://github.com/home-lang/craft/commit/e098db0)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.9...HEAD)

### 🧹 Chores

- rename ([e098db0](https://github.com/home-lang/craft/commit/e098db0)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.8...v0.0.9)

### 🐛 Bug Fixes

- install GTK3 and WebKit2GTK before building on Linux CI ([fd2e63f](https://github.com/home-lang/craft/commit/fd2e63f)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.9 ([21d4688](https://github.com/home-lang/craft/commit/21d4688)) _(by Chris <chrisbreuer93@gmail.com>)_
- update lockfile ([4289a2e](https://github.com/home-lang/craft/commit/4289a2e)) _(by Chris <chrisbreuer93@gmail.com>)_
- rename package ([2704f3c](https://github.com/home-lang/craft/commit/2704f3c)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.8...HEAD)

### 🐛 Bug Fixes

- install GTK3 and WebKit2GTK before building on Linux CI ([fd2e63f](https://github.com/home-lang/craft/commit/fd2e63f)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- update lockfile ([4289a2e](https://github.com/home-lang/craft/commit/4289a2e)) _(by Chris <chrisbreuer93@gmail.com>)_
- rename package ([2704f3c](https://github.com/home-lang/craft/commit/2704f3c)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.7...v0.0.8)

### 🧹 Chores

- release v0.0.8 ([10f2c63](https://github.com/home-lang/craft/commit/10f2c63)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f9cf542](https://github.com/home-lang/craft/commit/f9cf542)) _(by Chris <chrisbreuer93@gmail.com>)_
- minor action adjustments ([fb5e0bf](https://github.com/home-lang/craft/commit/fb5e0bf)) _(by Chris <chrisbreuer93@gmail.com>)_
- minor adjustments ([ad7893a](https://github.com/home-lang/craft/commit/ad7893a)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.7...HEAD)

### 🧹 Chores

- wip ([f9cf542](https://github.com/home-lang/craft/commit/f9cf542)) _(by Chris <chrisbreuer93@gmail.com>)_
- minor action adjustments ([fb5e0bf](https://github.com/home-lang/craft/commit/fb5e0bf)) _(by Chris <chrisbreuer93@gmail.com>)_
- minor adjustments ([ad7893a](https://github.com/home-lang/craft/commit/ad7893a)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.6...v0.0.7)

### 🚀 Features

- publish craft binary via pantry publish ([ab86762](https://github.com/home-lang/craft/commit/ab86762)) _(by Chris <chrisbreuer93@gmail.com>)_
- publish native binary to pantry S3 registry on release ([56bc4b5](https://github.com/home-lang/craft/commit/56bc4b5)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.7 ([cf5e2f0](https://github.com/home-lang/craft/commit/cf5e2f0)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.6...HEAD)

### 🚀 Features

- publish craft binary via pantry publish ([ab86762](https://github.com/home-lang/craft/commit/ab86762)) _(by Chris <chrisbreuer93@gmail.com>)_
- publish native binary to pantry S3 registry on release ([56bc4b5](https://github.com/home-lang/craft/commit/56bc4b5)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.5...v0.0.6)

### 🐛 Bug Fixes

- update zig source for 0.16.0-dev.2962+ compatibility ([861307e](https://github.com/home-lang/craft/commit/861307e)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- release v0.0.6 ([c155d12](https://github.com/home-lang/craft/commit/c155d12)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9afde30](https://github.com/home-lang/craft/commit/9afde30)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.5...HEAD)

### 🐛 Bug Fixes

- update zig source for 0.16.0-dev.2962+ compatibility ([861307e](https://github.com/home-lang/craft/commit/861307e)) _(by Chris <chrisbreuer93@gmail.com>)_

### 🧹 Chores

- wip ([9afde30](https://github.com/home-lang/craft/commit/9afde30)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.4...v0.0.5)

### 🚀 Features

- add virtual scrolling and testing utilities ([4a186d8](https://github.com/home-lang/craft/commit/4a186d8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add partial hydration (islands architecture) ([8c8ef10](https://github.com/home-lang/craft/commit/8c8ef10)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add transitions, error boundaries, and keep-alive ([ffd1ca2](https://github.com/home-lang/craft/commit/ffd1ca2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add stores, form validation, and browser composables ([aa431da](https://github.com/home-lang/craft/commit/aa431da)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- scope isolation fix, new primitives, composables, expanded auto-imports ([65651b2](https://github.com/home-lang/craft/commit/65651b2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add client-side router, StxLink component, and app shell support ([fed7282](https://github.com/home-lang/craft/commit/fed7282)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- align SFC compiler with stx v2 syntax migration ([f41901c](https://github.com/home-lang/craft/commit/f41901c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- dark mode, SFC compiler, tests, template migrations, create-craft update ([3528be9](https://github.com/home-lang/craft/commit/3528be9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add crosswind CSS and migrate templates to stx ([2e3b666](https://github.com/home-lang/craft/commit/2e3b666)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add stx component library and unified cross-platform build system ([934e30c](https://github.com/home-lang/craft/commit/934e30c)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🐛 Bug Fixes

- resolve typecheck error in hot-reload ([c482985](https://github.com/home-lang/craft/commit/c482985)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- replace hardcoded CSS with crosswind JIT generation ([10464f6](https://github.com/home-lang/craft/commit/10464f6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- split release into pantry + npm jobs, use domain names in deps ([02b38df](https://github.com/home-lang/craft/commit/02b38df)) _(by Chris <chrisbreuer93@gmail.com>)_

### ♻️ Code Refactoring

- remove stx package from craft repo ([e529d45](https://github.com/home-lang/craft/commit/e529d45)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- align stx runtime with stx syntax migration ([3dc4daf](https://github.com/home-lang/craft/commit/3dc4daf)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🧹 Chores

- release v0.0.5 ([9ddf318](https://github.com/home-lang/craft/commit/9ddf318)) _(by Chris <chrisbreuer93@gmail.com>)_
- update zig to 0.16.0-dev.2962+08416b44f ([84d1cd9](https://github.com/home-lang/craft/commit/84d1cd9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([836e2f6](https://github.com/home-lang/craft/commit/836e2f6)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([aac723a](https://github.com/home-lang/craft/commit/aac723a)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e64c035](https://github.com/home-lang/craft/commit/e64c035)) _(by Chris <chrisbreuer93@gmail.com>)_
- repo cleanup and modernization ([ca2f1dc](https://github.com/home-lang/craft/commit/ca2f1dc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9abafdd](https://github.com/home-lang/craft/commit/9abafdd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add git-hooks config ([531917c](https://github.com/home-lang/craft/commit/531917c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- remove version-specific language from stx compiler and tests ([22eecc0](https://github.com/home-lang/craft/commit/22eecc0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a3a8bd6](https://github.com/home-lang/craft/commit/a3a8bd6)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5a59295](https://github.com/home-lang/craft/commit/5a59295)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d5bf643](https://github.com/home-lang/craft/commit/d5bf643)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([42cfe6a](https://github.com/home-lang/craft/commit/42cfe6a)) _(by Chris <chrisbreuer93@gmail.com>)_
- fix remaining lint warning ([ed9120c](https://github.com/home-lang/craft/commit/ed9120c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint warnings ([b4af828](https://github.com/home-lang/craft/commit/b4af828)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e732101](https://github.com/home-lang/craft/commit/e732101)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9387129](https://github.com/home-lang/craft/commit/9387129)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f58f74b](https://github.com/home-lang/craft/commit/f58f74b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([98783e0](https://github.com/home-lang/craft/commit/98783e0)) _(by Chris <chrisbreuer93@gmail.com>)_
- fix lint warnings ([35da09e](https://github.com/home-lang/craft/commit/35da09e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint warnings ([3c74dea](https://github.com/home-lang/craft/commit/3c74dea)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.4...HEAD)

### 🚀 Features

- add virtual scrolling and testing utilities ([4a186d8](https://github.com/home-lang/craft/commit/4a186d8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add partial hydration (islands architecture) ([8c8ef10](https://github.com/home-lang/craft/commit/8c8ef10)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add transitions, error boundaries, and keep-alive ([ffd1ca2](https://github.com/home-lang/craft/commit/ffd1ca2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add stores, form validation, and browser composables ([aa431da](https://github.com/home-lang/craft/commit/aa431da)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- scope isolation fix, new primitives, composables, expanded auto-imports ([65651b2](https://github.com/home-lang/craft/commit/65651b2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add client-side router, StxLink component, and app shell support ([fed7282](https://github.com/home-lang/craft/commit/fed7282)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- align SFC compiler with stx v2 syntax migration ([f41901c](https://github.com/home-lang/craft/commit/f41901c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- dark mode, SFC compiler, tests, template migrations, create-craft update ([3528be9](https://github.com/home-lang/craft/commit/3528be9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add crosswind CSS and migrate templates to stx ([2e3b666](https://github.com/home-lang/craft/commit/2e3b666)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add stx component library and unified cross-platform build system ([934e30c](https://github.com/home-lang/craft/commit/934e30c)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🐛 Bug Fixes

- resolve typecheck error in hot-reload ([c482985](https://github.com/home-lang/craft/commit/c482985)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- replace hardcoded CSS with crosswind JIT generation ([10464f6](https://github.com/home-lang/craft/commit/10464f6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- split release into pantry + npm jobs, use domain names in deps ([02b38df](https://github.com/home-lang/craft/commit/02b38df)) _(by Chris <chrisbreuer93@gmail.com>)_

### ♻️ Code Refactoring

- remove stx package from craft repo ([e529d45](https://github.com/home-lang/craft/commit/e529d45)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- align stx runtime with stx syntax migration ([3dc4daf](https://github.com/home-lang/craft/commit/3dc4daf)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 🧹 Chores

- update zig to 0.16.0-dev.2962+08416b44f ([84d1cd9](https://github.com/home-lang/craft/commit/84d1cd9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([836e2f6](https://github.com/home-lang/craft/commit/836e2f6)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([aac723a](https://github.com/home-lang/craft/commit/aac723a)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e64c035](https://github.com/home-lang/craft/commit/e64c035)) _(by Chris <chrisbreuer93@gmail.com>)_
- repo cleanup and modernization ([ca2f1dc](https://github.com/home-lang/craft/commit/ca2f1dc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9abafdd](https://github.com/home-lang/craft/commit/9abafdd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add git-hooks config ([531917c](https://github.com/home-lang/craft/commit/531917c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- remove version-specific language from stx compiler and tests ([22eecc0](https://github.com/home-lang/craft/commit/22eecc0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a3a8bd6](https://github.com/home-lang/craft/commit/a3a8bd6)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5a59295](https://github.com/home-lang/craft/commit/5a59295)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d5bf643](https://github.com/home-lang/craft/commit/d5bf643)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([42cfe6a](https://github.com/home-lang/craft/commit/42cfe6a)) _(by Chris <chrisbreuer93@gmail.com>)_
- fix remaining lint warning ([ed9120c](https://github.com/home-lang/craft/commit/ed9120c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint warnings ([b4af828](https://github.com/home-lang/craft/commit/b4af828)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e732101](https://github.com/home-lang/craft/commit/e732101)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9387129](https://github.com/home-lang/craft/commit/9387129)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f58f74b](https://github.com/home-lang/craft/commit/f58f74b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([98783e0](https://github.com/home-lang/craft/commit/98783e0)) _(by Chris <chrisbreuer93@gmail.com>)_
- fix lint warnings ([35da09e](https://github.com/home-lang/craft/commit/35da09e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- fix lint warnings ([3c74dea](https://github.com/home-lang/craft/commit/3c74dea)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.3...v0.0.4)

### 🧹 Chores

- release v0.0.4 ([685e553](https://github.com/home-lang/craft/commit/685e553)) _(by Chris <chrisbreuer93@gmail.com>)_
- publish to both pantry registry and npm ([3c59fd3](https://github.com/home-lang/craft/commit/3c59fd3)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.3...HEAD)

### 🧹 Chores

- publish to both pantry registry and npm ([3c59fd3](https://github.com/home-lang/craft/commit/3c59fd3)) _(by Chris <chrisbreuer93@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_

[Compare changes](https://github.com/home-lang/craft/compare/v0.0.2...v0.0.3)

### 🧹 Chores

- release v0.0.3 ([60e204f](https://github.com/home-lang/craft/commit/60e204f)) _(by Chris <chrisbreuer93@gmail.com>)_
- use pantry action for release, fix deps.yaml domain names ([862c9d3](https://github.com/home-lang/craft/commit/862c9d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9617bae](https://github.com/home-lang/craft/commit/9617bae)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([203c441](https://github.com/home-lang/craft/commit/203c441)) _(by Chris <chrisbreuer93@gmail.com>)_
- enrich CLAUDE.md with detailed project context from README ([296b7a7](https://github.com/home-lang/craft/commit/296b7a7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- update CLAUDE.md with project context and crosswind details ([8692fd0](https://github.com/home-lang/craft/commit/8692fd0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add proper claude code guidelines ([b32a0fd](https://github.com/home-lang/craft/commit/b32a0fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- use pantry monorepo action instead of pantry-setup ([1513083](https://github.com/home-lang/craft/commit/1513083)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- ignore claude config in linter ([ea90340](https://github.com/home-lang/craft/commit/ea90340)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add claude code guidelines ([0125d75](https://github.com/home-lang/craft/commit/0125d75)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([77dd226](https://github.com/home-lang/craft/commit/77dd226)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([48e7f91](https://github.com/home-lang/craft/commit/48e7f91)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([bfc25d8](https://github.com/home-lang/craft/commit/bfc25d8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b768617](https://github.com/home-lang/craft/commit/b768617)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8c783ac](https://github.com/home-lang/craft/commit/8c783ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([74e5b72](https://github.com/home-lang/craft/commit/74e5b72)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c0319af](https://github.com/home-lang/craft/commit/c0319af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a21f632](https://github.com/home-lang/craft/commit/a21f632)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1f29236](https://github.com/home-lang/craft/commit/1f29236)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3fc48c1](https://github.com/home-lang/craft/commit/3fc48c1)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e4c927e](https://github.com/home-lang/craft/commit/e4c927e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c5050c5](https://github.com/home-lang/craft/commit/c5050c5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5eb6225](https://github.com/home-lang/craft/commit/5eb6225)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([07efbef](https://github.com/home-lang/craft/commit/07efbef)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5d2c51d](https://github.com/home-lang/craft/commit/5d2c51d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([989962c](https://github.com/home-lang/craft/commit/989962c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2ea6289](https://github.com/home-lang/craft/commit/2ea6289)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2a4ec4c](https://github.com/home-lang/craft/commit/2a4ec4c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([093755a](https://github.com/home-lang/craft/commit/093755a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([89d9cde](https://github.com/home-lang/craft/commit/89d9cde)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([46906c3](https://github.com/home-lang/craft/commit/46906c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7952d04](https://github.com/home-lang/craft/commit/7952d04)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9e40be7](https://github.com/home-lang/craft/commit/9e40be7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([cc5d461](https://github.com/home-lang/craft/commit/cc5d461)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([fc9d25b](https://github.com/home-lang/craft/commit/fc9d25b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3ed0121](https://github.com/home-lang/craft/commit/3ed0121)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7e67755](https://github.com/home-lang/craft/commit/7e67755)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8532b39](https://github.com/home-lang/craft/commit/8532b39)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e13e475](https://github.com/home-lang/craft/commit/e13e475)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2f232ad](https://github.com/home-lang/craft/commit/2f232ad)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([46b1e42](https://github.com/home-lang/craft/commit/46b1e42)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d4eae10](https://github.com/home-lang/craft/commit/d4eae10)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8663714](https://github.com/home-lang/craft/commit/8663714)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b919a1b](https://github.com/home-lang/craft/commit/b919a1b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c0d8c44](https://github.com/home-lang/craft/commit/c0d8c44)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([28e2d1e](https://github.com/home-lang/craft/commit/28e2d1e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([dd69365](https://github.com/home-lang/craft/commit/dd69365)) _(by Chris <chrisbreuer93@gmail.com>)_
- release v0.0.2 ([bb939be](https://github.com/home-lang/craft/commit/bb939be)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### 📄 Miscellaneous

- Merge pull request #7 from home-lang/renovate/oven-sh-setup-bun-2.x ([60d7f0b](https://github.com/home-lang/craft/commit/60d7f0b)) _(by [renovate[bot] <29139614+renovate[bot]@users.noreply.github.com>](https://github.com/renovate[bot]))_ ([#7](https://github.com/home-lang/craft/issues/7), [#7](https://github.com/home-lang/craft/issues/7))

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _[renovate[bot] <29139614+renovate[bot]@users.noreply.github.com>](https://github.com/renovate[bot])_
- _glennmichael123 <gtorregosa@gmail.com>_

### 🧹 Chores

- use pantry action for release, fix deps.yaml domain names ([862c9d3](https://github.com/home-lang/craft/commit/862c9d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9617bae](https://github.com/home-lang/craft/commit/9617bae)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([203c441](https://github.com/home-lang/craft/commit/203c441)) _(by Chris <chrisbreuer93@gmail.com>)_
- enrich CLAUDE.md with detailed project context from README ([296b7a7](https://github.com/home-lang/craft/commit/296b7a7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- update CLAUDE.md with project context and crosswind details ([8692fd0](https://github.com/home-lang/craft/commit/8692fd0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add proper claude code guidelines ([b32a0fd](https://github.com/home-lang/craft/commit/b32a0fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- use pantry monorepo action instead of pantry-setup ([1513083](https://github.com/home-lang/craft/commit/1513083)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- ignore claude config in linter ([ea90340](https://github.com/home-lang/craft/commit/ea90340)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- add claude code guidelines ([0125d75](https://github.com/home-lang/craft/commit/0125d75)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([77dd226](https://github.com/home-lang/craft/commit/77dd226)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([48e7f91](https://github.com/home-lang/craft/commit/48e7f91)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([bfc25d8](https://github.com/home-lang/craft/commit/bfc25d8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b768617](https://github.com/home-lang/craft/commit/b768617)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8c783ac](https://github.com/home-lang/craft/commit/8c783ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([74e5b72](https://github.com/home-lang/craft/commit/74e5b72)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c0319af](https://github.com/home-lang/craft/commit/c0319af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a21f632](https://github.com/home-lang/craft/commit/a21f632)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1f29236](https://github.com/home-lang/craft/commit/1f29236)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3fc48c1](https://github.com/home-lang/craft/commit/3fc48c1)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e4c927e](https://github.com/home-lang/craft/commit/e4c927e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c5050c5](https://github.com/home-lang/craft/commit/c5050c5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5eb6225](https://github.com/home-lang/craft/commit/5eb6225)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([07efbef](https://github.com/home-lang/craft/commit/07efbef)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5d2c51d](https://github.com/home-lang/craft/commit/5d2c51d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([989962c](https://github.com/home-lang/craft/commit/989962c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2ea6289](https://github.com/home-lang/craft/commit/2ea6289)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2a4ec4c](https://github.com/home-lang/craft/commit/2a4ec4c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([093755a](https://github.com/home-lang/craft/commit/093755a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([89d9cde](https://github.com/home-lang/craft/commit/89d9cde)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([46906c3](https://github.com/home-lang/craft/commit/46906c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7952d04](https://github.com/home-lang/craft/commit/7952d04)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9e40be7](https://github.com/home-lang/craft/commit/9e40be7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([cc5d461](https://github.com/home-lang/craft/commit/cc5d461)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([fc9d25b](https://github.com/home-lang/craft/commit/fc9d25b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3ed0121](https://github.com/home-lang/craft/commit/3ed0121)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7e67755](https://github.com/home-lang/craft/commit/7e67755)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8532b39](https://github.com/home-lang/craft/commit/8532b39)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e13e475](https://github.com/home-lang/craft/commit/e13e475)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2f232ad](https://github.com/home-lang/craft/commit/2f232ad)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([46b1e42](https://github.com/home-lang/craft/commit/46b1e42)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d4eae10](https://github.com/home-lang/craft/commit/d4eae10)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8663714](https://github.com/home-lang/craft/commit/8663714)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b919a1b](https://github.com/home-lang/craft/commit/b919a1b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c0d8c44](https://github.com/home-lang/craft/commit/c0d8c44)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([28e2d1e](https://github.com/home-lang/craft/commit/28e2d1e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([dd69365](https://github.com/home-lang/craft/commit/dd69365)) _(by Chris <chrisbreuer93@gmail.com>)_
- release v0.0.2 ([bb939be](https://github.com/home-lang/craft/commit/bb939be)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7ab510d](https://github.com/home-lang/craft/commit/7ab510d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5df3c63](https://github.com/home-lang/craft/commit/5df3c63)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8eda328](https://github.com/home-lang/craft/commit/8eda328)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d2f39bd](https://github.com/home-lang/craft/commit/d2f39bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([567efed](https://github.com/home-lang/craft/commit/567efed)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d3ec5c6](https://github.com/home-lang/craft/commit/d3ec5c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bd6875](https://github.com/home-lang/craft/commit/5bd6875)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1570b94](https://github.com/home-lang/craft/commit/1570b94)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([45b7f2f](https://github.com/home-lang/craft/commit/45b7f2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ccc0d26](https://github.com/home-lang/craft/commit/ccc0d26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a14ea2c](https://github.com/home-lang/craft/commit/a14ea2c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ae94b04](https://github.com/home-lang/craft/commit/ae94b04)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7669cf7](https://github.com/home-lang/craft/commit/7669cf7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0b3136f](https://github.com/home-lang/craft/commit/0b3136f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([10df7fe](https://github.com/home-lang/craft/commit/10df7fe)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4dea542](https://github.com/home-lang/craft/commit/4dea542)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b98ecf4](https://github.com/home-lang/craft/commit/b98ecf4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([883df1c](https://github.com/home-lang/craft/commit/883df1c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4790d89](https://github.com/home-lang/craft/commit/4790d89)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4c2673b](https://github.com/home-lang/craft/commit/4c2673b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e59c9ac](https://github.com/home-lang/craft/commit/e59c9ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a64c5](https://github.com/home-lang/craft/commit/36a64c5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c7e973b](https://github.com/home-lang/craft/commit/c7e973b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2395f0b](https://github.com/home-lang/craft/commit/2395f0b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([962c0b7](https://github.com/home-lang/craft/commit/962c0b7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b8f3c7b](https://github.com/home-lang/craft/commit/b8f3c7b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([18b68ef](https://github.com/home-lang/craft/commit/18b68ef)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ec8a79b](https://github.com/home-lang/craft/commit/ec8a79b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([87ace3f](https://github.com/home-lang/craft/commit/87ace3f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f57af45](https://github.com/home-lang/craft/commit/f57af45)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7389903](https://github.com/home-lang/craft/commit/7389903)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([1a03aec](https://github.com/home-lang/craft/commit/1a03aec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8780f08](https://github.com/home-lang/craft/commit/8780f08)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2003c87](https://github.com/home-lang/craft/commit/2003c87)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([822f28e](https://github.com/home-lang/craft/commit/822f28e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0f9109e](https://github.com/home-lang/craft/commit/0f9109e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dedcd7f](https://github.com/home-lang/craft/commit/dedcd7f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a2ed5](https://github.com/home-lang/craft/commit/36a2ed5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([cd836a0](https://github.com/home-lang/craft/commit/cd836a0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f916bca](https://github.com/home-lang/craft/commit/f916bca)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([139e3e4](https://github.com/home-lang/craft/commit/139e3e4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([eabf49f](https://github.com/home-lang/craft/commit/eabf49f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([435dfea](https://github.com/home-lang/craft/commit/435dfea)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b2b126b](https://github.com/home-lang/craft/commit/b2b126b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e82c573](https://github.com/home-lang/craft/commit/e82c573)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d42239c](https://github.com/home-lang/craft/commit/d42239c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([975b092](https://github.com/home-lang/craft/commit/975b092)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b10788c](https://github.com/home-lang/craft/commit/b10788c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bbb53c](https://github.com/home-lang/craft/commit/5bbb53c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([341831c](https://github.com/home-lang/craft/commit/341831c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7fef9fd](https://github.com/home-lang/craft/commit/7fef9fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4b3a160](https://github.com/home-lang/craft/commit/4b3a160)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a4d3a73](https://github.com/home-lang/craft/commit/a4d3a73)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2c2889a](https://github.com/home-lang/craft/commit/2c2889a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e340937](https://github.com/home-lang/craft/commit/e340937)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([01b733a](https://github.com/home-lang/craft/commit/01b733a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([10f8104](https://github.com/home-lang/craft/commit/10f8104)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3ec38bd](https://github.com/home-lang/craft/commit/3ec38bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1a4fbd8](https://github.com/home-lang/craft/commit/1a4fbd8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d02f1c9](https://github.com/home-lang/craft/commit/d02f1c9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([84cdd45](https://github.com/home-lang/craft/commit/84cdd45)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9431747](https://github.com/home-lang/craft/commit/9431747)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a7972fc](https://github.com/home-lang/craft/commit/a7972fc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f1ebdec](https://github.com/home-lang/craft/commit/f1ebdec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([35a6503](https://github.com/home-lang/craft/commit/35a6503)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([74d5a99](https://github.com/home-lang/craft/commit/74d5a99)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([872fdc8](https://github.com/home-lang/craft/commit/872fdc8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([19582a4](https://github.com/home-lang/craft/commit/19582a4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3835a83](https://github.com/home-lang/craft/commit/3835a83)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([867e95f](https://github.com/home-lang/craft/commit/867e95f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([359387c](https://github.com/home-lang/craft/commit/359387c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([839b51b](https://github.com/home-lang/craft/commit/839b51b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f2e171d](https://github.com/home-lang/craft/commit/f2e171d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([92cf21b](https://github.com/home-lang/craft/commit/92cf21b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a0db486](https://github.com/home-lang/craft/commit/a0db486)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f52347e](https://github.com/home-lang/craft/commit/f52347e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([690d3c3](https://github.com/home-lang/craft/commit/690d3c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e0624a8](https://github.com/home-lang/craft/commit/e0624a8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ecc9aef](https://github.com/home-lang/craft/commit/ecc9aef)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([487f873](https://github.com/home-lang/craft/commit/487f873)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([79ed166](https://github.com/home-lang/craft/commit/79ed166)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5435678](https://github.com/home-lang/craft/commit/5435678)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c211b2f](https://github.com/home-lang/craft/commit/c211b2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ff5f272](https://github.com/home-lang/craft/commit/ff5f272)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([792a81f](https://github.com/home-lang/craft/commit/792a81f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([67fae65](https://github.com/home-lang/craft/commit/67fae65)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a1f00af](https://github.com/home-lang/craft/commit/a1f00af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c73954c](https://github.com/home-lang/craft/commit/c73954c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([136ee60](https://github.com/home-lang/craft/commit/136ee60)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e73633a](https://github.com/home-lang/craft/commit/e73633a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a468722](https://github.com/home-lang/craft/commit/a468722)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([bf73501](https://github.com/home-lang/craft/commit/bf73501)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([43b12f0](https://github.com/home-lang/craft/commit/43b12f0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1557ab8](https://github.com/home-lang/craft/commit/1557ab8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a064f53](https://github.com/home-lang/craft/commit/a064f53)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ee31b3b](https://github.com/home-lang/craft/commit/ee31b3b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([65e4270](https://github.com/home-lang/craft/commit/65e4270)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0bc0e44](https://github.com/home-lang/craft/commit/0bc0e44)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3356ae2](https://github.com/home-lang/craft/commit/3356ae2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4982ced](https://github.com/home-lang/craft/commit/4982ced)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c0beb8b](https://github.com/home-lang/craft/commit/c0beb8b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dfad951](https://github.com/home-lang/craft/commit/dfad951)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f7b2204](https://github.com/home-lang/craft/commit/f7b2204)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([6592531](https://github.com/home-lang/craft/commit/6592531)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([75119f2](https://github.com/home-lang/craft/commit/75119f2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0211031](https://github.com/home-lang/craft/commit/0211031)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([414651c](https://github.com/home-lang/craft/commit/414651c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([080f8e7](https://github.com/home-lang/craft/commit/080f8e7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d4a9c66](https://github.com/home-lang/craft/commit/d4a9c66)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([aa32391](https://github.com/home-lang/craft/commit/aa32391)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([30f6a26](https://github.com/home-lang/craft/commit/30f6a26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6d7e4de](https://github.com/home-lang/craft/commit/6d7e4de)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([440c9e9](https://github.com/home-lang/craft/commit/440c9e9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([85dec09](https://github.com/home-lang/craft/commit/85dec09)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7434672](https://github.com/home-lang/craft/commit/7434672)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8dc77c2](https://github.com/home-lang/craft/commit/8dc77c2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8eec291](https://github.com/home-lang/craft/commit/8eec291)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([07ab769](https://github.com/home-lang/craft/commit/07ab769)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5bebe22](https://github.com/home-lang/craft/commit/5bebe22)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9864be1](https://github.com/home-lang/craft/commit/9864be1)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a19bd0e](https://github.com/home-lang/craft/commit/a19bd0e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7a35a2e](https://github.com/home-lang/craft/commit/7a35a2e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([281e7db](https://github.com/home-lang/craft/commit/281e7db)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([62ffb3c](https://github.com/home-lang/craft/commit/62ffb3c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2e0914f](https://github.com/home-lang/craft/commit/2e0914f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2c0724e](https://github.com/home-lang/craft/commit/2c0724e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([adea193](https://github.com/home-lang/craft/commit/adea193)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d934a44](https://github.com/home-lang/craft/commit/d934a44)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([317657c](https://github.com/home-lang/craft/commit/317657c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([28f58d2](https://github.com/home-lang/craft/commit/28f58d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d27a015](https://github.com/home-lang/craft/commit/d27a015)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([bcdf4bd](https://github.com/home-lang/craft/commit/bcdf4bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([731d6dd](https://github.com/home-lang/craft/commit/731d6dd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2d64f0a](https://github.com/home-lang/craft/commit/2d64f0a)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b5e43bd](https://github.com/home-lang/craft/commit/b5e43bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8863f19](https://github.com/home-lang/craft/commit/8863f19)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([fed5734](https://github.com/home-lang/craft/commit/fed5734)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c0b4837](https://github.com/home-lang/craft/commit/c0b4837)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([51806bb](https://github.com/home-lang/craft/commit/51806bb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d192f85](https://github.com/home-lang/craft/commit/d192f85)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b6f529f](https://github.com/home-lang/craft/commit/b6f529f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e164c51](https://github.com/home-lang/craft/commit/e164c51)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9a415b2](https://github.com/home-lang/craft/commit/9a415b2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0fb5d94](https://github.com/home-lang/craft/commit/0fb5d94)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([edd6c30](https://github.com/home-lang/craft/commit/edd6c30)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f191f5c](https://github.com/home-lang/craft/commit/f191f5c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cc95e2f](https://github.com/home-lang/craft/commit/cc95e2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ab6009b](https://github.com/home-lang/craft/commit/ab6009b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9751414](https://github.com/home-lang/craft/commit/9751414)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5582909](https://github.com/home-lang/craft/commit/5582909)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cf6f9a9](https://github.com/home-lang/craft/commit/cf6f9a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([824b8d3](https://github.com/home-lang/craft/commit/824b8d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a56eab5](https://github.com/home-lang/craft/commit/a56eab5)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3eb3fdf](https://github.com/home-lang/craft/commit/3eb3fdf)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([88a6d9f](https://github.com/home-lang/craft/commit/88a6d9f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5e09c35](https://github.com/home-lang/craft/commit/5e09c35)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([539cafc](https://github.com/home-lang/craft/commit/539cafc)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([af72624](https://github.com/home-lang/craft/commit/af72624)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e623334](https://github.com/home-lang/craft/commit/e623334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([64c00f0](https://github.com/home-lang/craft/commit/64c00f0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6b2c7ac](https://github.com/home-lang/craft/commit/6b2c7ac)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a750334](https://github.com/home-lang/craft/commit/a750334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6cfa448](https://github.com/home-lang/craft/commit/6cfa448)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3ec7d2f](https://github.com/home-lang/craft/commit/3ec7d2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9793d79](https://github.com/home-lang/craft/commit/9793d79)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f2a1e47](https://github.com/home-lang/craft/commit/f2a1e47)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([76325d0](https://github.com/home-lang/craft/commit/76325d0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c75a4d2](https://github.com/home-lang/craft/commit/c75a4d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4435785](https://github.com/home-lang/craft/commit/4435785)) _(by Chris <chrisbreuer93@gmail.com>)_
- initial commit ([5086dfc](https://github.com/home-lang/craft/commit/5086dfc)) _(by Chris <chrisbreuer93@gmail.com>)_

### 📄 Miscellaneous

- Merge pull request #7 from home-lang/renovate/oven-sh-setup-bun-2.x ([60d7f0b](https://github.com/home-lang/craft/commit/60d7f0b)) _(by [renovate[bot] <29139614+renovate[bot]@users.noreply.github.com>](https://github.com/renovate[bot]))_ ([#7](https://github.com/home-lang/craft/issues/7), [#7](https://github.com/home-lang/craft/issues/7))
- Create ml.zig ([060e4fd](https://github.com/home-lang/craft/commit/060e4fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _[renovate[bot] <29139614+renovate[bot]@users.noreply.github.com>](https://github.com/renovate[bot])_
- _glennmichael123 <gtorregosa@gmail.com>_

### 🧹 Chores

- wip ([9c9579f](https://github.com/home-lang/craft/commit/9c9579f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- release v0.0.2 ([2deedb6](https://github.com/home-lang/craft/commit/2deedb6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([6dc6be5](https://github.com/home-lang/craft/commit/6dc6be5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- release v0.0.2 ([0d72531](https://github.com/home-lang/craft/commit/0d72531)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7ab510d](https://github.com/home-lang/craft/commit/7ab510d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5df3c63](https://github.com/home-lang/craft/commit/5df3c63)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8eda328](https://github.com/home-lang/craft/commit/8eda328)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d2f39bd](https://github.com/home-lang/craft/commit/d2f39bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([567efed](https://github.com/home-lang/craft/commit/567efed)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d3ec5c6](https://github.com/home-lang/craft/commit/d3ec5c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bd6875](https://github.com/home-lang/craft/commit/5bd6875)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1570b94](https://github.com/home-lang/craft/commit/1570b94)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([45b7f2f](https://github.com/home-lang/craft/commit/45b7f2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ccc0d26](https://github.com/home-lang/craft/commit/ccc0d26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a14ea2c](https://github.com/home-lang/craft/commit/a14ea2c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ae94b04](https://github.com/home-lang/craft/commit/ae94b04)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7669cf7](https://github.com/home-lang/craft/commit/7669cf7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0b3136f](https://github.com/home-lang/craft/commit/0b3136f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([10df7fe](https://github.com/home-lang/craft/commit/10df7fe)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4dea542](https://github.com/home-lang/craft/commit/4dea542)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b98ecf4](https://github.com/home-lang/craft/commit/b98ecf4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([883df1c](https://github.com/home-lang/craft/commit/883df1c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4790d89](https://github.com/home-lang/craft/commit/4790d89)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4c2673b](https://github.com/home-lang/craft/commit/4c2673b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e59c9ac](https://github.com/home-lang/craft/commit/e59c9ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a64c5](https://github.com/home-lang/craft/commit/36a64c5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c7e973b](https://github.com/home-lang/craft/commit/c7e973b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2395f0b](https://github.com/home-lang/craft/commit/2395f0b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([962c0b7](https://github.com/home-lang/craft/commit/962c0b7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b8f3c7b](https://github.com/home-lang/craft/commit/b8f3c7b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([18b68ef](https://github.com/home-lang/craft/commit/18b68ef)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ec8a79b](https://github.com/home-lang/craft/commit/ec8a79b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([87ace3f](https://github.com/home-lang/craft/commit/87ace3f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f57af45](https://github.com/home-lang/craft/commit/f57af45)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7389903](https://github.com/home-lang/craft/commit/7389903)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([1a03aec](https://github.com/home-lang/craft/commit/1a03aec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8780f08](https://github.com/home-lang/craft/commit/8780f08)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2003c87](https://github.com/home-lang/craft/commit/2003c87)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([822f28e](https://github.com/home-lang/craft/commit/822f28e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0f9109e](https://github.com/home-lang/craft/commit/0f9109e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dedcd7f](https://github.com/home-lang/craft/commit/dedcd7f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a2ed5](https://github.com/home-lang/craft/commit/36a2ed5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([cd836a0](https://github.com/home-lang/craft/commit/cd836a0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f916bca](https://github.com/home-lang/craft/commit/f916bca)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([139e3e4](https://github.com/home-lang/craft/commit/139e3e4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([eabf49f](https://github.com/home-lang/craft/commit/eabf49f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([435dfea](https://github.com/home-lang/craft/commit/435dfea)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b2b126b](https://github.com/home-lang/craft/commit/b2b126b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e82c573](https://github.com/home-lang/craft/commit/e82c573)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d42239c](https://github.com/home-lang/craft/commit/d42239c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([975b092](https://github.com/home-lang/craft/commit/975b092)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b10788c](https://github.com/home-lang/craft/commit/b10788c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bbb53c](https://github.com/home-lang/craft/commit/5bbb53c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([341831c](https://github.com/home-lang/craft/commit/341831c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7fef9fd](https://github.com/home-lang/craft/commit/7fef9fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4b3a160](https://github.com/home-lang/craft/commit/4b3a160)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a4d3a73](https://github.com/home-lang/craft/commit/a4d3a73)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2c2889a](https://github.com/home-lang/craft/commit/2c2889a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e340937](https://github.com/home-lang/craft/commit/e340937)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([01b733a](https://github.com/home-lang/craft/commit/01b733a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([10f8104](https://github.com/home-lang/craft/commit/10f8104)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3ec38bd](https://github.com/home-lang/craft/commit/3ec38bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1a4fbd8](https://github.com/home-lang/craft/commit/1a4fbd8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d02f1c9](https://github.com/home-lang/craft/commit/d02f1c9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([84cdd45](https://github.com/home-lang/craft/commit/84cdd45)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9431747](https://github.com/home-lang/craft/commit/9431747)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a7972fc](https://github.com/home-lang/craft/commit/a7972fc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f1ebdec](https://github.com/home-lang/craft/commit/f1ebdec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([35a6503](https://github.com/home-lang/craft/commit/35a6503)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([74d5a99](https://github.com/home-lang/craft/commit/74d5a99)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([872fdc8](https://github.com/home-lang/craft/commit/872fdc8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([19582a4](https://github.com/home-lang/craft/commit/19582a4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3835a83](https://github.com/home-lang/craft/commit/3835a83)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([867e95f](https://github.com/home-lang/craft/commit/867e95f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([359387c](https://github.com/home-lang/craft/commit/359387c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([839b51b](https://github.com/home-lang/craft/commit/839b51b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f2e171d](https://github.com/home-lang/craft/commit/f2e171d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([92cf21b](https://github.com/home-lang/craft/commit/92cf21b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a0db486](https://github.com/home-lang/craft/commit/a0db486)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f52347e](https://github.com/home-lang/craft/commit/f52347e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([690d3c3](https://github.com/home-lang/craft/commit/690d3c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e0624a8](https://github.com/home-lang/craft/commit/e0624a8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ecc9aef](https://github.com/home-lang/craft/commit/ecc9aef)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([487f873](https://github.com/home-lang/craft/commit/487f873)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([79ed166](https://github.com/home-lang/craft/commit/79ed166)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5435678](https://github.com/home-lang/craft/commit/5435678)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c211b2f](https://github.com/home-lang/craft/commit/c211b2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ff5f272](https://github.com/home-lang/craft/commit/ff5f272)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([792a81f](https://github.com/home-lang/craft/commit/792a81f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([67fae65](https://github.com/home-lang/craft/commit/67fae65)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a1f00af](https://github.com/home-lang/craft/commit/a1f00af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c73954c](https://github.com/home-lang/craft/commit/c73954c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([136ee60](https://github.com/home-lang/craft/commit/136ee60)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e73633a](https://github.com/home-lang/craft/commit/e73633a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a468722](https://github.com/home-lang/craft/commit/a468722)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([bf73501](https://github.com/home-lang/craft/commit/bf73501)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([43b12f0](https://github.com/home-lang/craft/commit/43b12f0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1557ab8](https://github.com/home-lang/craft/commit/1557ab8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a064f53](https://github.com/home-lang/craft/commit/a064f53)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ee31b3b](https://github.com/home-lang/craft/commit/ee31b3b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([65e4270](https://github.com/home-lang/craft/commit/65e4270)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0bc0e44](https://github.com/home-lang/craft/commit/0bc0e44)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3356ae2](https://github.com/home-lang/craft/commit/3356ae2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4982ced](https://github.com/home-lang/craft/commit/4982ced)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c0beb8b](https://github.com/home-lang/craft/commit/c0beb8b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dfad951](https://github.com/home-lang/craft/commit/dfad951)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f7b2204](https://github.com/home-lang/craft/commit/f7b2204)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([6592531](https://github.com/home-lang/craft/commit/6592531)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([75119f2](https://github.com/home-lang/craft/commit/75119f2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0211031](https://github.com/home-lang/craft/commit/0211031)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([414651c](https://github.com/home-lang/craft/commit/414651c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([080f8e7](https://github.com/home-lang/craft/commit/080f8e7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d4a9c66](https://github.com/home-lang/craft/commit/d4a9c66)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([aa32391](https://github.com/home-lang/craft/commit/aa32391)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([30f6a26](https://github.com/home-lang/craft/commit/30f6a26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6d7e4de](https://github.com/home-lang/craft/commit/6d7e4de)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([440c9e9](https://github.com/home-lang/craft/commit/440c9e9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([85dec09](https://github.com/home-lang/craft/commit/85dec09)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7434672](https://github.com/home-lang/craft/commit/7434672)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8dc77c2](https://github.com/home-lang/craft/commit/8dc77c2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8eec291](https://github.com/home-lang/craft/commit/8eec291)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([07ab769](https://github.com/home-lang/craft/commit/07ab769)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5bebe22](https://github.com/home-lang/craft/commit/5bebe22)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9864be1](https://github.com/home-lang/craft/commit/9864be1)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a19bd0e](https://github.com/home-lang/craft/commit/a19bd0e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7a35a2e](https://github.com/home-lang/craft/commit/7a35a2e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([281e7db](https://github.com/home-lang/craft/commit/281e7db)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([62ffb3c](https://github.com/home-lang/craft/commit/62ffb3c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2e0914f](https://github.com/home-lang/craft/commit/2e0914f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2c0724e](https://github.com/home-lang/craft/commit/2c0724e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([adea193](https://github.com/home-lang/craft/commit/adea193)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d934a44](https://github.com/home-lang/craft/commit/d934a44)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([317657c](https://github.com/home-lang/craft/commit/317657c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([28f58d2](https://github.com/home-lang/craft/commit/28f58d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d27a015](https://github.com/home-lang/craft/commit/d27a015)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([bcdf4bd](https://github.com/home-lang/craft/commit/bcdf4bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([731d6dd](https://github.com/home-lang/craft/commit/731d6dd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2d64f0a](https://github.com/home-lang/craft/commit/2d64f0a)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b5e43bd](https://github.com/home-lang/craft/commit/b5e43bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8863f19](https://github.com/home-lang/craft/commit/8863f19)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([fed5734](https://github.com/home-lang/craft/commit/fed5734)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c0b4837](https://github.com/home-lang/craft/commit/c0b4837)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([51806bb](https://github.com/home-lang/craft/commit/51806bb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d192f85](https://github.com/home-lang/craft/commit/d192f85)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b6f529f](https://github.com/home-lang/craft/commit/b6f529f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e164c51](https://github.com/home-lang/craft/commit/e164c51)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9a415b2](https://github.com/home-lang/craft/commit/9a415b2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0fb5d94](https://github.com/home-lang/craft/commit/0fb5d94)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([edd6c30](https://github.com/home-lang/craft/commit/edd6c30)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f191f5c](https://github.com/home-lang/craft/commit/f191f5c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cc95e2f](https://github.com/home-lang/craft/commit/cc95e2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ab6009b](https://github.com/home-lang/craft/commit/ab6009b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9751414](https://github.com/home-lang/craft/commit/9751414)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5582909](https://github.com/home-lang/craft/commit/5582909)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cf6f9a9](https://github.com/home-lang/craft/commit/cf6f9a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([824b8d3](https://github.com/home-lang/craft/commit/824b8d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a56eab5](https://github.com/home-lang/craft/commit/a56eab5)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3eb3fdf](https://github.com/home-lang/craft/commit/3eb3fdf)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([88a6d9f](https://github.com/home-lang/craft/commit/88a6d9f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5e09c35](https://github.com/home-lang/craft/commit/5e09c35)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([539cafc](https://github.com/home-lang/craft/commit/539cafc)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([af72624](https://github.com/home-lang/craft/commit/af72624)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e623334](https://github.com/home-lang/craft/commit/e623334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([64c00f0](https://github.com/home-lang/craft/commit/64c00f0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6b2c7ac](https://github.com/home-lang/craft/commit/6b2c7ac)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a750334](https://github.com/home-lang/craft/commit/a750334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6cfa448](https://github.com/home-lang/craft/commit/6cfa448)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3ec7d2f](https://github.com/home-lang/craft/commit/3ec7d2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9793d79](https://github.com/home-lang/craft/commit/9793d79)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f2a1e47](https://github.com/home-lang/craft/commit/f2a1e47)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([76325d0](https://github.com/home-lang/craft/commit/76325d0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c75a4d2](https://github.com/home-lang/craft/commit/c75a4d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4435785](https://github.com/home-lang/craft/commit/4435785)) _(by Chris <chrisbreuer93@gmail.com>)_
- initial commit ([5086dfc](https://github.com/home-lang/craft/commit/5086dfc)) _(by Chris <chrisbreuer93@gmail.com>)_

### 📄 Miscellaneous

- Revert "chore: release v0.0.2" ([de610b9](https://github.com/home-lang/craft/commit/de610b9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- Create ml.zig ([060e4fd](https://github.com/home-lang/craft/commit/060e4fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

### 🧹 Chores

- wip ([6dc6be5](https://github.com/home-lang/craft/commit/6dc6be5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- release v0.0.2 ([0d72531](https://github.com/home-lang/craft/commit/0d72531)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7ab510d](https://github.com/home-lang/craft/commit/7ab510d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5df3c63](https://github.com/home-lang/craft/commit/5df3c63)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8eda328](https://github.com/home-lang/craft/commit/8eda328)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d2f39bd](https://github.com/home-lang/craft/commit/d2f39bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([567efed](https://github.com/home-lang/craft/commit/567efed)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d3ec5c6](https://github.com/home-lang/craft/commit/d3ec5c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bd6875](https://github.com/home-lang/craft/commit/5bd6875)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1570b94](https://github.com/home-lang/craft/commit/1570b94)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([45b7f2f](https://github.com/home-lang/craft/commit/45b7f2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ccc0d26](https://github.com/home-lang/craft/commit/ccc0d26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a14ea2c](https://github.com/home-lang/craft/commit/a14ea2c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ae94b04](https://github.com/home-lang/craft/commit/ae94b04)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7669cf7](https://github.com/home-lang/craft/commit/7669cf7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0b3136f](https://github.com/home-lang/craft/commit/0b3136f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([10df7fe](https://github.com/home-lang/craft/commit/10df7fe)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4dea542](https://github.com/home-lang/craft/commit/4dea542)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b98ecf4](https://github.com/home-lang/craft/commit/b98ecf4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([883df1c](https://github.com/home-lang/craft/commit/883df1c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4790d89](https://github.com/home-lang/craft/commit/4790d89)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4c2673b](https://github.com/home-lang/craft/commit/4c2673b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e59c9ac](https://github.com/home-lang/craft/commit/e59c9ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a64c5](https://github.com/home-lang/craft/commit/36a64c5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c7e973b](https://github.com/home-lang/craft/commit/c7e973b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2395f0b](https://github.com/home-lang/craft/commit/2395f0b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([962c0b7](https://github.com/home-lang/craft/commit/962c0b7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b8f3c7b](https://github.com/home-lang/craft/commit/b8f3c7b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([18b68ef](https://github.com/home-lang/craft/commit/18b68ef)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ec8a79b](https://github.com/home-lang/craft/commit/ec8a79b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([87ace3f](https://github.com/home-lang/craft/commit/87ace3f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f57af45](https://github.com/home-lang/craft/commit/f57af45)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7389903](https://github.com/home-lang/craft/commit/7389903)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([1a03aec](https://github.com/home-lang/craft/commit/1a03aec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8780f08](https://github.com/home-lang/craft/commit/8780f08)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2003c87](https://github.com/home-lang/craft/commit/2003c87)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([822f28e](https://github.com/home-lang/craft/commit/822f28e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0f9109e](https://github.com/home-lang/craft/commit/0f9109e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dedcd7f](https://github.com/home-lang/craft/commit/dedcd7f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a2ed5](https://github.com/home-lang/craft/commit/36a2ed5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([cd836a0](https://github.com/home-lang/craft/commit/cd836a0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f916bca](https://github.com/home-lang/craft/commit/f916bca)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([139e3e4](https://github.com/home-lang/craft/commit/139e3e4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([eabf49f](https://github.com/home-lang/craft/commit/eabf49f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([435dfea](https://github.com/home-lang/craft/commit/435dfea)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b2b126b](https://github.com/home-lang/craft/commit/b2b126b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e82c573](https://github.com/home-lang/craft/commit/e82c573)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d42239c](https://github.com/home-lang/craft/commit/d42239c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([975b092](https://github.com/home-lang/craft/commit/975b092)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b10788c](https://github.com/home-lang/craft/commit/b10788c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bbb53c](https://github.com/home-lang/craft/commit/5bbb53c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([341831c](https://github.com/home-lang/craft/commit/341831c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7fef9fd](https://github.com/home-lang/craft/commit/7fef9fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4b3a160](https://github.com/home-lang/craft/commit/4b3a160)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a4d3a73](https://github.com/home-lang/craft/commit/a4d3a73)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2c2889a](https://github.com/home-lang/craft/commit/2c2889a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e340937](https://github.com/home-lang/craft/commit/e340937)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([01b733a](https://github.com/home-lang/craft/commit/01b733a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([10f8104](https://github.com/home-lang/craft/commit/10f8104)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3ec38bd](https://github.com/home-lang/craft/commit/3ec38bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1a4fbd8](https://github.com/home-lang/craft/commit/1a4fbd8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d02f1c9](https://github.com/home-lang/craft/commit/d02f1c9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([84cdd45](https://github.com/home-lang/craft/commit/84cdd45)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9431747](https://github.com/home-lang/craft/commit/9431747)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a7972fc](https://github.com/home-lang/craft/commit/a7972fc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f1ebdec](https://github.com/home-lang/craft/commit/f1ebdec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([35a6503](https://github.com/home-lang/craft/commit/35a6503)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([74d5a99](https://github.com/home-lang/craft/commit/74d5a99)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([872fdc8](https://github.com/home-lang/craft/commit/872fdc8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([19582a4](https://github.com/home-lang/craft/commit/19582a4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3835a83](https://github.com/home-lang/craft/commit/3835a83)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([867e95f](https://github.com/home-lang/craft/commit/867e95f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([359387c](https://github.com/home-lang/craft/commit/359387c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([839b51b](https://github.com/home-lang/craft/commit/839b51b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f2e171d](https://github.com/home-lang/craft/commit/f2e171d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([92cf21b](https://github.com/home-lang/craft/commit/92cf21b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a0db486](https://github.com/home-lang/craft/commit/a0db486)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f52347e](https://github.com/home-lang/craft/commit/f52347e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([690d3c3](https://github.com/home-lang/craft/commit/690d3c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e0624a8](https://github.com/home-lang/craft/commit/e0624a8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ecc9aef](https://github.com/home-lang/craft/commit/ecc9aef)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([487f873](https://github.com/home-lang/craft/commit/487f873)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([79ed166](https://github.com/home-lang/craft/commit/79ed166)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5435678](https://github.com/home-lang/craft/commit/5435678)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c211b2f](https://github.com/home-lang/craft/commit/c211b2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ff5f272](https://github.com/home-lang/craft/commit/ff5f272)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([792a81f](https://github.com/home-lang/craft/commit/792a81f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([67fae65](https://github.com/home-lang/craft/commit/67fae65)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a1f00af](https://github.com/home-lang/craft/commit/a1f00af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c73954c](https://github.com/home-lang/craft/commit/c73954c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([136ee60](https://github.com/home-lang/craft/commit/136ee60)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e73633a](https://github.com/home-lang/craft/commit/e73633a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a468722](https://github.com/home-lang/craft/commit/a468722)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([bf73501](https://github.com/home-lang/craft/commit/bf73501)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([43b12f0](https://github.com/home-lang/craft/commit/43b12f0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1557ab8](https://github.com/home-lang/craft/commit/1557ab8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a064f53](https://github.com/home-lang/craft/commit/a064f53)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ee31b3b](https://github.com/home-lang/craft/commit/ee31b3b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([65e4270](https://github.com/home-lang/craft/commit/65e4270)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0bc0e44](https://github.com/home-lang/craft/commit/0bc0e44)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3356ae2](https://github.com/home-lang/craft/commit/3356ae2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4982ced](https://github.com/home-lang/craft/commit/4982ced)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c0beb8b](https://github.com/home-lang/craft/commit/c0beb8b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dfad951](https://github.com/home-lang/craft/commit/dfad951)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f7b2204](https://github.com/home-lang/craft/commit/f7b2204)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([6592531](https://github.com/home-lang/craft/commit/6592531)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([75119f2](https://github.com/home-lang/craft/commit/75119f2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0211031](https://github.com/home-lang/craft/commit/0211031)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([414651c](https://github.com/home-lang/craft/commit/414651c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([080f8e7](https://github.com/home-lang/craft/commit/080f8e7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d4a9c66](https://github.com/home-lang/craft/commit/d4a9c66)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([aa32391](https://github.com/home-lang/craft/commit/aa32391)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([30f6a26](https://github.com/home-lang/craft/commit/30f6a26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6d7e4de](https://github.com/home-lang/craft/commit/6d7e4de)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([440c9e9](https://github.com/home-lang/craft/commit/440c9e9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([85dec09](https://github.com/home-lang/craft/commit/85dec09)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7434672](https://github.com/home-lang/craft/commit/7434672)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8dc77c2](https://github.com/home-lang/craft/commit/8dc77c2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8eec291](https://github.com/home-lang/craft/commit/8eec291)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([07ab769](https://github.com/home-lang/craft/commit/07ab769)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5bebe22](https://github.com/home-lang/craft/commit/5bebe22)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9864be1](https://github.com/home-lang/craft/commit/9864be1)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a19bd0e](https://github.com/home-lang/craft/commit/a19bd0e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7a35a2e](https://github.com/home-lang/craft/commit/7a35a2e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([281e7db](https://github.com/home-lang/craft/commit/281e7db)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([62ffb3c](https://github.com/home-lang/craft/commit/62ffb3c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2e0914f](https://github.com/home-lang/craft/commit/2e0914f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2c0724e](https://github.com/home-lang/craft/commit/2c0724e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([adea193](https://github.com/home-lang/craft/commit/adea193)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d934a44](https://github.com/home-lang/craft/commit/d934a44)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([317657c](https://github.com/home-lang/craft/commit/317657c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([28f58d2](https://github.com/home-lang/craft/commit/28f58d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d27a015](https://github.com/home-lang/craft/commit/d27a015)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([bcdf4bd](https://github.com/home-lang/craft/commit/bcdf4bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([731d6dd](https://github.com/home-lang/craft/commit/731d6dd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2d64f0a](https://github.com/home-lang/craft/commit/2d64f0a)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b5e43bd](https://github.com/home-lang/craft/commit/b5e43bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8863f19](https://github.com/home-lang/craft/commit/8863f19)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([fed5734](https://github.com/home-lang/craft/commit/fed5734)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c0b4837](https://github.com/home-lang/craft/commit/c0b4837)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([51806bb](https://github.com/home-lang/craft/commit/51806bb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d192f85](https://github.com/home-lang/craft/commit/d192f85)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b6f529f](https://github.com/home-lang/craft/commit/b6f529f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e164c51](https://github.com/home-lang/craft/commit/e164c51)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9a415b2](https://github.com/home-lang/craft/commit/9a415b2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0fb5d94](https://github.com/home-lang/craft/commit/0fb5d94)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([edd6c30](https://github.com/home-lang/craft/commit/edd6c30)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f191f5c](https://github.com/home-lang/craft/commit/f191f5c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cc95e2f](https://github.com/home-lang/craft/commit/cc95e2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ab6009b](https://github.com/home-lang/craft/commit/ab6009b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9751414](https://github.com/home-lang/craft/commit/9751414)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5582909](https://github.com/home-lang/craft/commit/5582909)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cf6f9a9](https://github.com/home-lang/craft/commit/cf6f9a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([824b8d3](https://github.com/home-lang/craft/commit/824b8d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a56eab5](https://github.com/home-lang/craft/commit/a56eab5)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3eb3fdf](https://github.com/home-lang/craft/commit/3eb3fdf)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([88a6d9f](https://github.com/home-lang/craft/commit/88a6d9f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5e09c35](https://github.com/home-lang/craft/commit/5e09c35)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([539cafc](https://github.com/home-lang/craft/commit/539cafc)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([af72624](https://github.com/home-lang/craft/commit/af72624)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e623334](https://github.com/home-lang/craft/commit/e623334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([64c00f0](https://github.com/home-lang/craft/commit/64c00f0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6b2c7ac](https://github.com/home-lang/craft/commit/6b2c7ac)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a750334](https://github.com/home-lang/craft/commit/a750334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6cfa448](https://github.com/home-lang/craft/commit/6cfa448)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3ec7d2f](https://github.com/home-lang/craft/commit/3ec7d2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9793d79](https://github.com/home-lang/craft/commit/9793d79)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f2a1e47](https://github.com/home-lang/craft/commit/f2a1e47)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([76325d0](https://github.com/home-lang/craft/commit/76325d0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c75a4d2](https://github.com/home-lang/craft/commit/c75a4d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4435785](https://github.com/home-lang/craft/commit/4435785)) _(by Chris <chrisbreuer93@gmail.com>)_
- initial commit ([5086dfc](https://github.com/home-lang/craft/commit/5086dfc)) _(by Chris <chrisbreuer93@gmail.com>)_

### 📄 Miscellaneous

- Revert "chore: release v0.0.2" ([de610b9](https://github.com/home-lang/craft/commit/de610b9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- Create ml.zig ([060e4fd](https://github.com/home-lang/craft/commit/060e4fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_

### 🧹 Chores

- wip ([6dc6be5](https://github.com/home-lang/craft/commit/6dc6be5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- release v0.0.2 ([0d72531](https://github.com/home-lang/craft/commit/0d72531)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7ab510d](https://github.com/home-lang/craft/commit/7ab510d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5df3c63](https://github.com/home-lang/craft/commit/5df3c63)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8eda328](https://github.com/home-lang/craft/commit/8eda328)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d2f39bd](https://github.com/home-lang/craft/commit/d2f39bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([567efed](https://github.com/home-lang/craft/commit/567efed)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d3ec5c6](https://github.com/home-lang/craft/commit/d3ec5c6)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bd6875](https://github.com/home-lang/craft/commit/5bd6875)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1570b94](https://github.com/home-lang/craft/commit/1570b94)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([45b7f2f](https://github.com/home-lang/craft/commit/45b7f2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ccc0d26](https://github.com/home-lang/craft/commit/ccc0d26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a14ea2c](https://github.com/home-lang/craft/commit/a14ea2c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ae94b04](https://github.com/home-lang/craft/commit/ae94b04)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7669cf7](https://github.com/home-lang/craft/commit/7669cf7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0b3136f](https://github.com/home-lang/craft/commit/0b3136f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([10df7fe](https://github.com/home-lang/craft/commit/10df7fe)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4dea542](https://github.com/home-lang/craft/commit/4dea542)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b98ecf4](https://github.com/home-lang/craft/commit/b98ecf4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([883df1c](https://github.com/home-lang/craft/commit/883df1c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4790d89](https://github.com/home-lang/craft/commit/4790d89)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4c2673b](https://github.com/home-lang/craft/commit/4c2673b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e59c9ac](https://github.com/home-lang/craft/commit/e59c9ac)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a64c5](https://github.com/home-lang/craft/commit/36a64c5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c7e973b](https://github.com/home-lang/craft/commit/c7e973b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2395f0b](https://github.com/home-lang/craft/commit/2395f0b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([962c0b7](https://github.com/home-lang/craft/commit/962c0b7)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b8f3c7b](https://github.com/home-lang/craft/commit/b8f3c7b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([18b68ef](https://github.com/home-lang/craft/commit/18b68ef)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ec8a79b](https://github.com/home-lang/craft/commit/ec8a79b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([87ace3f](https://github.com/home-lang/craft/commit/87ace3f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f57af45](https://github.com/home-lang/craft/commit/f57af45)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7389903](https://github.com/home-lang/craft/commit/7389903)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([1a03aec](https://github.com/home-lang/craft/commit/1a03aec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([8780f08](https://github.com/home-lang/craft/commit/8780f08)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2003c87](https://github.com/home-lang/craft/commit/2003c87)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([822f28e](https://github.com/home-lang/craft/commit/822f28e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0f9109e](https://github.com/home-lang/craft/commit/0f9109e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dedcd7f](https://github.com/home-lang/craft/commit/dedcd7f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([36a2ed5](https://github.com/home-lang/craft/commit/36a2ed5)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([cd836a0](https://github.com/home-lang/craft/commit/cd836a0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f916bca](https://github.com/home-lang/craft/commit/f916bca)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([139e3e4](https://github.com/home-lang/craft/commit/139e3e4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([eabf49f](https://github.com/home-lang/craft/commit/eabf49f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([435dfea](https://github.com/home-lang/craft/commit/435dfea)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b2b126b](https://github.com/home-lang/craft/commit/b2b126b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e82c573](https://github.com/home-lang/craft/commit/e82c573)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d42239c](https://github.com/home-lang/craft/commit/d42239c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([975b092](https://github.com/home-lang/craft/commit/975b092)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([b10788c](https://github.com/home-lang/craft/commit/b10788c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([5bbb53c](https://github.com/home-lang/craft/commit/5bbb53c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([341831c](https://github.com/home-lang/craft/commit/341831c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([7fef9fd](https://github.com/home-lang/craft/commit/7fef9fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4b3a160](https://github.com/home-lang/craft/commit/4b3a160)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a4d3a73](https://github.com/home-lang/craft/commit/a4d3a73)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([2c2889a](https://github.com/home-lang/craft/commit/2c2889a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e340937](https://github.com/home-lang/craft/commit/e340937)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([01b733a](https://github.com/home-lang/craft/commit/01b733a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([10f8104](https://github.com/home-lang/craft/commit/10f8104)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3ec38bd](https://github.com/home-lang/craft/commit/3ec38bd)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1a4fbd8](https://github.com/home-lang/craft/commit/1a4fbd8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([d02f1c9](https://github.com/home-lang/craft/commit/d02f1c9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([84cdd45](https://github.com/home-lang/craft/commit/84cdd45)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([9431747](https://github.com/home-lang/craft/commit/9431747)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a7972fc](https://github.com/home-lang/craft/commit/a7972fc)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f1ebdec](https://github.com/home-lang/craft/commit/f1ebdec)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([35a6503](https://github.com/home-lang/craft/commit/35a6503)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([74d5a99](https://github.com/home-lang/craft/commit/74d5a99)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([872fdc8](https://github.com/home-lang/craft/commit/872fdc8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([19582a4](https://github.com/home-lang/craft/commit/19582a4)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3835a83](https://github.com/home-lang/craft/commit/3835a83)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([867e95f](https://github.com/home-lang/craft/commit/867e95f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([359387c](https://github.com/home-lang/craft/commit/359387c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([839b51b](https://github.com/home-lang/craft/commit/839b51b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f2e171d](https://github.com/home-lang/craft/commit/f2e171d)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([92cf21b](https://github.com/home-lang/craft/commit/92cf21b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a0db486](https://github.com/home-lang/craft/commit/a0db486)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f52347e](https://github.com/home-lang/craft/commit/f52347e)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([690d3c3](https://github.com/home-lang/craft/commit/690d3c3)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e0624a8](https://github.com/home-lang/craft/commit/e0624a8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ecc9aef](https://github.com/home-lang/craft/commit/ecc9aef)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([487f873](https://github.com/home-lang/craft/commit/487f873)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([79ed166](https://github.com/home-lang/craft/commit/79ed166)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5435678](https://github.com/home-lang/craft/commit/5435678)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c211b2f](https://github.com/home-lang/craft/commit/c211b2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ff5f272](https://github.com/home-lang/craft/commit/ff5f272)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([792a81f](https://github.com/home-lang/craft/commit/792a81f)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([67fae65](https://github.com/home-lang/craft/commit/67fae65)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a1f00af](https://github.com/home-lang/craft/commit/a1f00af)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c73954c](https://github.com/home-lang/craft/commit/c73954c)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([136ee60](https://github.com/home-lang/craft/commit/136ee60)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([e73633a](https://github.com/home-lang/craft/commit/e73633a)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a468722](https://github.com/home-lang/craft/commit/a468722)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([bf73501](https://github.com/home-lang/craft/commit/bf73501)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([43b12f0](https://github.com/home-lang/craft/commit/43b12f0)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([1557ab8](https://github.com/home-lang/craft/commit/1557ab8)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([a064f53](https://github.com/home-lang/craft/commit/a064f53)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([ee31b3b](https://github.com/home-lang/craft/commit/ee31b3b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([65e4270](https://github.com/home-lang/craft/commit/65e4270)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([0bc0e44](https://github.com/home-lang/craft/commit/0bc0e44)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([3356ae2](https://github.com/home-lang/craft/commit/3356ae2)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([4982ced](https://github.com/home-lang/craft/commit/4982ced)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([c0beb8b](https://github.com/home-lang/craft/commit/c0beb8b)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([dfad951](https://github.com/home-lang/craft/commit/dfad951)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([f7b2204](https://github.com/home-lang/craft/commit/f7b2204)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- wip ([6592531](https://github.com/home-lang/craft/commit/6592531)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([75119f2](https://github.com/home-lang/craft/commit/75119f2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0211031](https://github.com/home-lang/craft/commit/0211031)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([414651c](https://github.com/home-lang/craft/commit/414651c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([080f8e7](https://github.com/home-lang/craft/commit/080f8e7)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d4a9c66](https://github.com/home-lang/craft/commit/d4a9c66)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([aa32391](https://github.com/home-lang/craft/commit/aa32391)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([30f6a26](https://github.com/home-lang/craft/commit/30f6a26)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6d7e4de](https://github.com/home-lang/craft/commit/6d7e4de)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([440c9e9](https://github.com/home-lang/craft/commit/440c9e9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([85dec09](https://github.com/home-lang/craft/commit/85dec09)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7434672](https://github.com/home-lang/craft/commit/7434672)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8dc77c2](https://github.com/home-lang/craft/commit/8dc77c2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8eec291](https://github.com/home-lang/craft/commit/8eec291)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([07ab769](https://github.com/home-lang/craft/commit/07ab769)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5bebe22](https://github.com/home-lang/craft/commit/5bebe22)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9864be1](https://github.com/home-lang/craft/commit/9864be1)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a19bd0e](https://github.com/home-lang/craft/commit/a19bd0e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([7a35a2e](https://github.com/home-lang/craft/commit/7a35a2e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([281e7db](https://github.com/home-lang/craft/commit/281e7db)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([62ffb3c](https://github.com/home-lang/craft/commit/62ffb3c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2e0914f](https://github.com/home-lang/craft/commit/2e0914f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2c0724e](https://github.com/home-lang/craft/commit/2c0724e)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([adea193](https://github.com/home-lang/craft/commit/adea193)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d934a44](https://github.com/home-lang/craft/commit/d934a44)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([317657c](https://github.com/home-lang/craft/commit/317657c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([28f58d2](https://github.com/home-lang/craft/commit/28f58d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d27a015](https://github.com/home-lang/craft/commit/d27a015)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([bcdf4bd](https://github.com/home-lang/craft/commit/bcdf4bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([731d6dd](https://github.com/home-lang/craft/commit/731d6dd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([2d64f0a](https://github.com/home-lang/craft/commit/2d64f0a)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b5e43bd](https://github.com/home-lang/craft/commit/b5e43bd)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([8863f19](https://github.com/home-lang/craft/commit/8863f19)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([fed5734](https://github.com/home-lang/craft/commit/fed5734)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c0b4837](https://github.com/home-lang/craft/commit/c0b4837)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([51806bb](https://github.com/home-lang/craft/commit/51806bb)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([d192f85](https://github.com/home-lang/craft/commit/d192f85)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([b6f529f](https://github.com/home-lang/craft/commit/b6f529f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e164c51](https://github.com/home-lang/craft/commit/e164c51)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9a415b2](https://github.com/home-lang/craft/commit/9a415b2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([0fb5d94](https://github.com/home-lang/craft/commit/0fb5d94)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([edd6c30](https://github.com/home-lang/craft/commit/edd6c30)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f191f5c](https://github.com/home-lang/craft/commit/f191f5c)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cc95e2f](https://github.com/home-lang/craft/commit/cc95e2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([ab6009b](https://github.com/home-lang/craft/commit/ab6009b)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9751414](https://github.com/home-lang/craft/commit/9751414)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5582909](https://github.com/home-lang/craft/commit/5582909)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([cf6f9a9](https://github.com/home-lang/craft/commit/cf6f9a9)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([824b8d3](https://github.com/home-lang/craft/commit/824b8d3)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a56eab5](https://github.com/home-lang/craft/commit/a56eab5)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3eb3fdf](https://github.com/home-lang/craft/commit/3eb3fdf)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([88a6d9f](https://github.com/home-lang/craft/commit/88a6d9f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([5e09c35](https://github.com/home-lang/craft/commit/5e09c35)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([539cafc](https://github.com/home-lang/craft/commit/539cafc)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([af72624](https://github.com/home-lang/craft/commit/af72624)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([e623334](https://github.com/home-lang/craft/commit/e623334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([64c00f0](https://github.com/home-lang/craft/commit/64c00f0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6b2c7ac](https://github.com/home-lang/craft/commit/6b2c7ac)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([a750334](https://github.com/home-lang/craft/commit/a750334)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([6cfa448](https://github.com/home-lang/craft/commit/6cfa448)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([3ec7d2f](https://github.com/home-lang/craft/commit/3ec7d2f)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([9793d79](https://github.com/home-lang/craft/commit/9793d79)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([f2a1e47](https://github.com/home-lang/craft/commit/f2a1e47)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([76325d0](https://github.com/home-lang/craft/commit/76325d0)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([c75a4d2](https://github.com/home-lang/craft/commit/c75a4d2)) _(by Chris <chrisbreuer93@gmail.com>)_
- wip ([4435785](https://github.com/home-lang/craft/commit/4435785)) _(by Chris <chrisbreuer93@gmail.com>)_
- initial commit ([5086dfc](https://github.com/home-lang/craft/commit/5086dfc)) _(by Chris <chrisbreuer93@gmail.com>)_

### 📄 Miscellaneous

- Revert "chore: release v0.0.2" ([de610b9](https://github.com/home-lang/craft/commit/de610b9)) _(by glennmichael123 <gtorregosa@gmail.com>)_
- Create ml.zig ([060e4fd](https://github.com/home-lang/craft/commit/060e4fd)) _(by glennmichael123 <gtorregosa@gmail.com>)_

### Contributors

- _Chris <chrisbreuer93@gmail.com>_
- _glennmichael123 <gtorregosa@gmail.com>_
