# Craft native macOS

`buildMacOSNative` compiles an AppKit host for the stx native mutation protocol.
It renders controls directly using NSView, NSTextField, NSTextView, NSButton,
NSPopUpButton, NSOutlineView, NSScrollView, NSImageView, and AVPlayerView.
Windows, sheets, menus, file dialogs, previews, clipboard operations, and QR
codes use macOS APIs. The layout ABI and atomic mutation validator are shared
with Craft's mobile hosts.

The script engine is zig-js. Pass its checkout and built public static archive
as `zigJS: { source, library }`, and the pinned Zig compiler as `zig`.
The host imports zig-js's `ZigJS` module and owns its Objective-C bridge objects.
It never links the system JavaScriptCore, and links WebKit only when built with `webkit: true` (see below).
The in-app updater is compiled only when built with `updater: true` (see below).
The build enforces the first half: after linking, it fails if the host imports any
JavaScriptCore function or links `JavaScriptCore.framework`, since a WebKit build sits one
framework away from it and zig-js exports the same C names (`assertZigJsEngine`).

```ts
import { buildMacOSNative } from 'craft-native/macos'

// The pinned toolchain is resolved for you: Zig is installed by Pantry and
// zig-js is fetched at its pinned revision and built once, into
// ~/.cache/craft/toolchain (CRAFT_TOOLCHAIN_DIR moves it, CRAFT_ZIG overrides
// the compiler). `resolveMacOSToolchain()` returns what it resolved.
await buildMacOSNative({ outdir: 'dist/native', nativeBundle: 'dist/native-screen.js' })

// Or hand it a toolchain you manage yourself:
await buildMacOSNative({
  outdir: 'dist/native',
  nativeBundle: 'dist/native-screen.js',
  zig: '/toolchain/zig',
  zigJS: { source: '/sources/zig-js', library: '/sources/zig-js/zig-out/lib/libzig-js.a' },
})
```

## Text wrapping and line limits

Text `numberOfLines: 0` leaves wrapping uncapped; positive values limit the
visible lines, with vertical padding outside the cap. A single line retains
the native field's existing control height. `LayoutChecks.swift` exercises
short and wrapped text, line-limit updates, several font sizes, and padding.
Set `CRAFT_TEXT_METRICS` to a JSON output path to compare native measurements
across a renderer change. The line-height arithmetic uses separately typed
`CGFloat` metrics because the combined expression exceeded an older Swift
compiler's constraint budget (#641). CI includes an Xcode 16.4 job on macOS 15
that checks the full renderer and builds and exercises a production host.

## Scroll position

A native scroll view emits `onScroll` with `nativeEvent.contentOffset`, `contentSize`, and
`layoutMeasurement` in AppKit points. Pass `scrollPosition={{ key, y }}` to set its vertical
offset after layout. Use a new integer `key` for each request. Reusing the key preserves the
user's current scroll. Scroll events echo the applied key as `nativeEvent.scrollPositionKey`.

## Web pages: `<WebView>` and `craft.web`

A browser or help viewer can show web pages beside its native screens. Build
with `webkit: true` and the host links WebKit, advertises the `web` capability,
and renders `<WebView tab="...">` as that tab's `WKWebView`. Without the flag
none of it is compiled, the host links no WebKit, and `WebView` is reported as
an unsupported control.

```ts
await buildMacOSNative({ outdir: 'dist/native', nativeBundle: 'dist/native-screen.js', webkit: true })
```

Tabs are owned by the host, not by the view that shows them, so a page survives
re-renders, split panes and off-screen time. The screen creates and drives them
through `craft.web`, and decides where each appears with `<WebView tab>`:

| Method | Answers |
|---|---|
| `create({ id?, url?, profile?, private?, inspectable? })` | the tab's state |
| `navigate(id, url)`, `back(id)`, `forward(id)`, `reload(id, { ignoreCache? })`, `stop(id)`, `close(id)` | `true` (`back`/`forward`: whether there was history) |
| `state(id)`, `list()` | state |
| `evaluate(id, script, { isolated? })` | the script's JSON value; `isolated` runs it where the page's scripts cannot see it |
| `find(id, text, { backwards?, caseSensitive?, wraps? })` | `{ found }` |
| `setZoom(id, zoom)`, `focus(id)`, `setInspectable(id, on)` | |
| `snapshot(id, { width? })` | a JPEG data URL (tab previews, sleeping tabs) |
| `print(id)` | `true`, once the print sheet is up |
| `setContentRules(identifier, { version, json? })` | `{ cached }`, or `{ missing: true }` when that version was never compiled and no `json` came with it |
| `removeContentRules(identifier)`, `allowContent(hosts)` | |
| `setUserScripts([{ id, hosts, css?, js?, world?, at?, allFrames? }])` | |
| `answerPermission(request, 'grant' \| 'deny' \| 'prompt')` | whether the request was still waiting |
| `clearData({ profile, private?, host?, types? })` | `{ cleared }`; `types` from `cookies`, `storage`, `cache` |
| `cancelDownload(id)`, `revealDownload(path)`, `openDownload(path)` | |
| `scanDownloads(on)` | `true`; while on, each complete download waits for `answerDownload` |
| `answerDownload(id, 'allow' \| 'block', reason?)` | whether that download was waiting for its scan |

**Content blockers** (an ad blocker) are WebKit content-rule lists. WebKit
compiles each once and keeps it on disk under its identifier and version, so a
screen first asks for a version without `json` and sends the rules only when the
answer is `missing`. Every tab has its own content controller: a site listed in
`allowContent` (a host covers its subdomains) loads with no list applied, in
that tab only. **User scripts** (Boosts, an ad blocker's page scripts) run on
the hosts they name (none, or `*`, is every site), in an isolated world the
page's scripts cannot see unless `world: 'page'`; CSS lands at document start,
JS at document end unless `at: 'start'`, and pages pick a new set up on their
next load. **Downloads** can
only be revealed or opened inside ~/Downloads, and an app or script is revealed
in Finder rather than run. A download is written to `<name>.part` and takes its
name only once it is complete, so nothing in ~/Downloads looks finished before
it is. The complete file carries `com.apple.quarantine` with the app as its
agent, so macOS asks before opening it, and Finder's "Where from" names the
http(s) URL it came from. With `scanDownloads(true)`, a complete file is reported
`scanning` with its `partialPath` for the app's scanner to read, and waits for
`answerDownload(id, 'allow')`, which gives it its name, or `'block'`, which
removes it; a scan that never answers blocks it after ten minutes. A download
that fails, is cancelled or is blocked leaves no file behind.

Each profile has its own website data store (cookies, storage, cache), found
again on every launch by a UUID derived from its name (macOS 14+; `default` is
WebKit's default store). `private: true` keeps nothing on disk. Pages get
desktop Safari's user-agent suffix.

Events arrive as `CRAFT_EVENT` `craftWebView` with `{ tab, type, ... }`:
`state` (title, url, progress, loading, canGoBack, canGoForward, secure, zoom,
themeColor, camera, microphone; coalesced to one per run-loop turn),
`navigationStart`, `navigationFinish`, `navigationError`, `favicon`, `open`
(`target=_blank` and `window.open` arrive with a ready `child` tab id;
⌘-click arrives with only a `url` and `background`), `close`, `crashed`
(the page's process died and was reloaded), `permission` (a site asks for the
camera or microphone: `{ request, kind, origin }`; answer it with
`answerPermission`, or it is denied after two minutes) and `download` (`started`,
`progress` at most every 250ms, `scanning`, `finished`, `blocked` with the
scan's `message`, `failed`; saved to ~/Downloads under a name that never
overwrites, with `partialPath` while the file is still at `.part`). Links to other apps' schemes (`mailto:`,
`facetime:`) open those apps. JavaScript alerts, confirms, prompts and file
inputs use native sheets on the tab's window. A window that closes closes the
tabs it owns.

## Cookies

Native windows share one in-memory cookie store, which every `fetch` sends and fills, as a browser
does. `fetch(url, { credentials: 'omit' })` leaves it out of that request: no stored cookie is sent, the
response's cookies are not kept, and a `Cookie` header the screen sets goes out as written. Use it for
an API reached with a bearer token.

## In-app updates: `craft.updater`

An app people download (Developer ID, notarized) can update itself. Build the
host with `updater: true` and name the feed in the bundle's
`Contents/Resources/craft-app.json`:

```ts
await buildMacOSNative({ outdir: 'dist/native', nativeBundle: 'dist/native-screen.js', updater: true })
```

```json
"updates": {
  "feedUrl": "https://example.com/api/updates",
  "publicKeys": { "main": "ed25519-public:<base64url SPKI DER>" },
  "channel": "stable",
  "checkEveryHours": 24
}
```

Without `updater: true` nothing of the updater is compiled (`-D CRAFT_UPDATER`
and `CraftMacUpdater.swift` are left out), which is what a Mac App Store build
must do: the Store installs its updates. `craft.updater` is there either way,
so a settings screen needs no branch; in a host without the updater, or with no
`updates` key, every call answers `state: 'unavailable', selfUpdating: false`
with a `reason`.

The host installs `craft.updater` itself, before the screen's bundle runs:

| Method | Answers |
|---|---|
| `status()` | the `UpdateStatus`, synchronously |
| `check()` | a promise of the status after asking the feed; never rejects, a failure is `state: 'error'` |
| `install()` | a promise that resolves at `installed` or `error`: downloads, verifies, swaps the bundle |
| `relaunch()` | quits and starts the installed version; rejects when nothing is installed |
| `onChange(callback)` | every state and progress change, in every window; returns a function that stops it |

```ts
interface UpdateStatus {
  currentVersion: string
  state: 'unavailable' | 'idle' | 'checking' | 'current' | 'available' | 'downloading' | 'installing' | 'installed' | 'error'
  selfUpdating: boolean   // false when this copy cannot replace itself
  reason?: string         // why not, as a sentence for the UI
  version?: string        // the update's version, from `available` on
  notes?: string
  publishedAt?: string
  progress?: number       // 0..1 while downloading
  error?: string
  lastCheckedAt?: string  // ISO time of the last check the feed answered
}
```

The same module answers the capability protocol, for a runtime that wraps it
itself: `API_REQUEST` module `Updater`, methods `status`, `check`, `install`
(each answers an `UpdateStatus`) and `relaunch` (answers `null`, or `API_ERROR`
`UPDATER_ERROR`), no arguments. Every change also reaches every window as
`CRAFT_EVENT` `craftUpdaterChange` with the status as its detail, and a host
built with the updater lists `updater` among its capabilities.

**The feed.** The host asks `GET <feedUrl>/darwin/<arm64|x64>?current=<version>`
(plus `channel=<channel>` unless it is `stable`) when the app has launched and
every `checkEveryHours` after (24 when absent, 0 for never, fractions allowed).
204 means nothing newer. Otherwise the answer is a signed manifest:
`{ version, url, sha256, size, sourceRevision, platform, architecture,
signingKeyId, signature, publishedAt?, notes? }`, the format Stacks'
`buddy release:desktop` publishes. The feed and the download must be HTTPS;
plain HTTP is accepted only for `localhost`, `127.0.0.1` and `::1`, and a
redirect is followed only to an address that passes the same rule.

**What is checked.** An update is installed only when all of this holds:

- the manifest's Ed25519 signature verifies, over exactly the bytes the release
  signed (`JSON.stringify` of the ten fields above without `signature`, in that
  order, the checksum in lower case, `null` for an absent date or notes), with
  the key in `publicKeys` the manifest names;
- it is a `darwin` build for this architecture, and strictly newer
  (`major.minor.patch`; a pre-release tag takes no part in the order);
- the download has the manifest's size and SHA-256;
- the archive (`update.zip`, made with `ditto -c -k --keepParent`, unpacked
  with `ditto -x -k`) holds exactly one `.app`, whose code signature is intact
  in every nested binary, and which has the running app's identifier and comes
  from the running app's developer: a certificate Apple issued to the same
  team (`anchor apple generic and identifier "<id>" and certificate
  leaf[subject.OU] = "<team>"`). The identifier is the app bundle's own, also
  when the host runs as a helper inside it (`Contents/MacOS/craft-runtime`
  beside an agent launcher), whose signature names the helper.

The new bundle is unpacked beside the old one and the two exchange places in
one step (`renamex_np` with `RENAME_SWAP`); on a volume that cannot do that the
old bundle is moved aside and put back if the new one cannot take its place.
Whatever fails, the app that was there is still there, and `state` is `error`
with the reason in `error`. After `installed`, `relaunch()` quits through the
usual path (a screen's `onQuit` still gets its moment) while a detached shell
waits for the process to go and runs `/usr/bin/open -n <app>` with the
arguments this launch had. When the app's own executable started the host, the
shell waits for that process too, so its single-instance lock is free, and
passes no arguments: they were the launcher's.

**When a copy cannot update itself.** `selfUpdating` is false, with a `reason`:

| Copy | `state` | Feed asked |
|---|---|---|
| No `updates` in `craft-app.json`, or a host built without the updater | `unavailable` | never |
| Has an App Store receipt (`Contents/_MASReceipt/receipt`), or runs in the App Sandbox | `unavailable` | never |
| Not an app bundle; translocated by Gatekeeper; on a read-only volume (a disk image); in a folder this account cannot change; not signed by a team (ad hoc) | as checked | yes |

A copy in the last row still learns that an update exists, and `install()`
answers `error` with the reason (move it to Applications). An ad hoc signed app
is replaced only under the test driver (`--test-dir`), by a bundle with an
intact signature and the same identifier, which is how the swap is tested.

## Hosted-API apps

An app with its own local agent (Attic) is launched with `--api-url` and gets its
session cookie from `/native/session`. An app that talks to a hosted API passes
`--no-session` instead: there is no handshake, and `--api-url` is only the origin
relative `fetch` calls resolve against (`craft.app.url`).

`craft.secureStorage` is the macOS Keychain (one generic password per key, service
`<bundle id>.secure`). A signed Mac App Store build uses the data-protection
keychain; an unsigned or ad-hoc build uses the login keychain. `craft.session`
follows the `auth.token` item and sends `SESSION_CHANGED` to every window.
`craft.storage` has synchronous `getSync` and `setSync` over UserDefaults.

A single-line `TextInput` fires `onSubmitEditing` on Return and `onBlur` /
`onEndEditing` on leaving; a multi-line one fires `onBlur` too. A multi-line
`TextInput` with `ghostText` draws an inline completion after the caret and Tab
fires `onAcceptCompletion`; any edit removes it. `Text` honors `line-through` and
`underline`. Menus passed to `craft.desktop.setMenus` land between Edit and Window,
and one titled `File` goes first after the app menu. A screen with a
`craft.desktop.onQuit` handler holds the quit until its promise settles (a final
save), for 3 seconds at most; an app without one quits at once.

Launch the executable with `--api-url`, `--native-bundle`, `--title`, and an
optional `--route`. The HTTP agent's `/native/session` endpoint must establish
the session cookie. URLSession owns that cookie and shares it between windows.

Use `--titlebar-style transparent` to hide the window title on a transparent
title bar. The default keeps the standard AppKit title bar. `--width`,
`--height`, `--min-width` and `--min-height` configure the main window in points.
Additional windows accept `titlebarStyle: 'standard' | 'transparent'` with the
same size options through `craft.desktop.openWindow`, and `floating: true` keeps
one above other windows.

A window other than the main one starts its screen when it opens: the window
waits while the bundle is evaluated, the screen mounts and its tree is laid out.
`Desktop` `preloadWindow` (`craft.desktop.preloadWindow`, with the same options
as `openWindow`) makes that window ahead of time, hidden, with its screen
started and drawn, so opening it only shows it. It is used when the window opens
with the same `route`, `params` and `routeURL`; it keeps the other options it was
made with, such as its size and title. A window opened with other params is made
anew. A preloaded window is kept ready: a second after it closes, the next one
is made, so a reopened Settings window is warm too. Making it costs the main
thread what opening it would have, once, while nothing waits on it. The host
lists `preloadWindow` among its capabilities.

Links and files other apps open with this one arrive as `CRAFT_EVENT`
`craftDesktopOpenURL` `{ urls }`; ones that came before a screen was listening
wait for `craft.desktop.takeOpenedURLs()`. `isDefaultBrowser()` and
`setDefaultBrowser()` (macOS asks the person to confirm) cover a browser that
declares http and https. `craft-app.json` `dockMenu: [{ title, action }]` fills
the Dock icon's menu; each item arrives as a desktop command. A menu command goes
to the window it was chosen in. `craft.desktop.post(message)` reaches the app's
other windows as `craftDesktopMessage` `{ from, message }` (a tab handed from a
small window to the main one).

This is a native control vocabulary, not an HTML renderer. Unsupported controls
produce a diagnostic and an explicit visible error. The native `Sidebar` accepts
sections of `{ id, header?, items: [{ id, label, icon?, badge? }] }` and sends an
`onValueChange` event. Desktop capabilities are exposed through `craft.desktop`.

## WebView pointer lock

The macOS WebView renderer does not support `Element.requestPointerLock()`. WebKit
reports `pointerlockerror` even when the request comes from a trusted click because
its public `WKUIDelegate` has no pointer-lock permission callback. Craft does not
use private WebKit APIs for Store builds. Element fullscreen remains available, so
canvas and game code should detect pointer-lock failure and provide a drag or
fullscreen control fallback. The AppKit native renderer has no DOM pointer-lock
surface and is unaffected by this WebView limitation.

An explicit `--test-dir` enables local file-based AppKit control automation.
It records actual control classes, frames, values, script errors, and view trees.
It is absent during normal launches. Tests should always use isolated data.
Drop `action-<n>.json` files into the directory and each gets a `result-<n>.json`:
`{ "action": "command", "id" }`, `appearance` (`value`: light or dark), `resize`,
`screenshot`, `close`, `quit`, and, aimed at a control by its testID (`target`),
`press`, `type` (`text`), `submit`, `key` (`key`, `shift`) and `hover` (`value`).
The snapshot (`state.json`) carries the updater's status as `updater`. An action
that already has its result file is not run again, so an app that relaunches
into the same directory (after an update) starts with a clean slate.

## Text editing, sidebar and shadows

A multi-line `TextInput` reports the caret and selection with `onSelectionChange`
(`{ start, end }`, UTF-16 offsets) and takes a `selection` prop to move it. With the
`markdown` prop the text stays plain markdown, drawn as Notes would show it:
headings, bold, italic, code, quotes, bullets and checklists with finished items struck
through, restyled after every edit. A heading's `#` marks show, dimmed, on the line the caret is on
and fold away on every other line, so a note reads as Notes shows it while its text stays plain markdown. `NativeSidebar` takes `rowHeight`,
`labelFontSize` and `labelFontWeight` (`regular`, `medium`, `semibold` or `bold`), and two
insets measured from its own edges: `selectionInset`, how far the selection pill stands in
(default 4), and `contentInset`, how far a row's icon and count stand inside the pill (default
20). `rowHeight="24" labelFontSize="14" labelFontWeight="semibold" selectionInset="12"
contentInset="7"` gives a Things-like source list. Section headers scroll with their rows, and
an icon keeps its colour on the selected row. `shadow-*` classes draw a
real layer shadow. With `--test-dir`, the driver's `key` action sends `return`, `tab`,
`escape`, `up`, `down` or `backspace` to a text control as a command, so submit and
accept-completion handlers can be exercised without a keyboard.

A Keychain read never waits on a permission prompt: with user interaction turned off an
item the app is not trusted for fails, and the app signs in again, instead of hanging
with no window behind a dialog.

Escape that reaches a window or a text control unhandled arrives in the screen as the
desktop command `escape` (`craft.desktop.onCommand`), unless a ghost completion is
showing. With `--titlebar-style transparent` the content runs under the title bar
(full-size content view): leave room for the traffic lights.

## Suggestions under a text field

A single-line `TextInput` (the `search` type too) with `suggestions` shows them in a
list anchored under the field: an array of `{ id, title, subtitle?, icon? }`, where
`icon` is an SF Symbol name. The list is a child window of the field's, so it
overlaps the content below and moves with the window; it follows the field when the
window resizes or a scroll view around it scrolls, sits above the field when the
screen has no room below, and is as tall as its rows up to `suggestionsMaxHeight`
(320). Focus stays in the field: ArrowDown and ArrowUp move the highlight
(`onSuggestionHighlight({ id, index })`), Return picks it
(`onSuggestionSelect({ id, index, title })`) and Escape closes the list
(`onSuggestionsDismiss()`); a click picks a row too, and leaving the field closes it.
A picked or dismissed list stays closed until the next edit (or ArrowDown). With
nothing highlighted, Return still fires `onSubmitEditing`.
`suggestionsLoading` shows a "Searching…" row while there are no rows, and
`suggestionsEmptyText` is shown for an empty result once something is typed. Text
changes still arrive through `onChangeText`; the screen fetches and supplies the
rows. VoiceOver hears the number of results and the highlighted row, and the list
is the field's shared-focus element. A field without `suggestions` is unchanged: its
arrows and Tab still reach `onKeyPress`, for a screen that draws its own list.

## Tables: selectable, keyboard-driven lists

A `FlatList` or `SectionList` becomes an `NSTableView` when it asks for a desktop
table: it sets `selectionMode`, `selectedKeys`, `columns` or `table`. Other lists
keep the scrolling column of rows, which supports `autoScrollBottom` and
`scrollPosition`.

- **Row reuse.** Only rows on screen have views; ten thousand rows cost the dozen
  that show. Rows are keyed by their authored `key` (the compiler's `keyExtractor`
  result), or their id.
- **Selection.** `selectionMode` is `single`, `multiple` or `none`. `selectedKeys`
  makes it controlled. `onSelectionChange({ selectedKeys })` fires when the person
  changes it. A selection the screen applies is not reported back, and it follows
  its keys when rows are inserted, removed or reordered. When rows that held
  selected keys go away, `onSelectionChange` fires with
  `{ selectedKeys, removedKeys, reason: 'rowsRemoved' }`, so the screen's own
  state can drop them.
- **Keyboard.** Arrow keys move the selection, Return (or a double-click) fires
  `onRowActivate({ key, index })`, typing selects by `typeSelectText` or `title`,
  and Command-A selects every row in `multiple` mode.
- **Columns.** `columns: [{ key, title, width, minWidth, sortable }]` adds
  headers. A row's children are its cells, matched by their `column` prop or by
  position. A click on a sortable header fires
  `onSortChange({ key, ascending, direction })`; sorting the rows is the
  screen's job. `onRowContextMenu({ key, index, x, y })` fires on right-click.
- **Row height.** Every row is `rowHeight` tall, or as tall as the first row
  measures. `rowHeight="auto"` sizes each row to its content: a row is measured
  when it is first shown and estimated until then, and rows on screen measure
  again after their content or the table's width changes.
- **Sections.** A row with `sectionHeader` is a group row that cannot be selected.

## Split views: draggable panes

`SplitView` is an `NSSplitView`. Its children are its panes, side by side
(`orientation="horizontal"`, the default) or stacked (`orientation="vertical"`),
with a divider between each pair that a person drags. `dividerStyle` is `thin`
(the default), `thick` or `paneSplitter`. On other platforms `SplitView` stays a
flex container.

```html
<SplitView autosaveName="studio" @resize="saveSizes($event)" @collapse-change="sidebarChanged($event)">
  <Sidebar :sections="sections" minSize="180" maxSize="320" initialSize="220" collapsible />
  <View minSize="320"> … </View>
</SplitView>
```

- **Pane rules.** Each child sets its own: `minSize`, `maxSize` and `initialSize`
  (points, or a percentage of the split), or its `minWidth`, `maxWidth` and
  `width` (heights when stacked). A pane without an initial size shares the
  space the others leave. A drag stays inside both neighbours' limits. When the
  window grows or shrinks, panes without an initial size take the difference
  first, and a minimum gives way only when the window is narrower than the
  minimums together.
- **Collapsing.** A `collapsible` pane collapses when dragged under half its
  minimum, or on a double click on its divider. A drag or double click on that
  divider opens it again at its last size. `collapsed` collapses and expands it
  from the screen. A value that has not changed does not undo a person's drag.
  `onCollapseChange({ index, collapsed })` fires once for each change, whatever
  made it.
- **Sidebar item.** The View menu's Hide Sidebar / Show Sidebar item
  (Control-Command-S) collapses the split's `Sidebar` pane, or else its first
  pane, when that pane is collapsible. An app that sets its own View menu with
  `setMenus` replaces this item.
- **Sizes.** `onResize({ sizes })` reports the pane sizes, in points with 0 for
  a collapsed pane, once a drag or resize has settled for 100 ms.
  `autosaveName` keeps the sizes, the collapsed panes and their last open sizes
  in the app's defaults, and a split opened later under the same name starts
  from them.

## Menu-bar apps: status items and global shortcuts

A native-screen app can live in the menu bar and answer system-wide shortcuts.
`craft-app.json` (written from the Stacks desktop config) declares what exists at
launch. Screens change it at run time through `craft.desktop.statusItem` and
`craft.desktop.shortcuts`, which the host advertises as the `statusItem` and
`globalShortcuts` capabilities.

```json
{
  "menuBarOnly": true,
  "statusItems": [{
    "id": "geocode",
    "icon": "mappin.and.ellipse",
    "tooltip": "Quick geocode",
    "popover": { "route": "QuickGeocode", "width": 320, "height": 420 },
    "menu": [{ "id": "open-studio", "label": "Open Studio" }, { "separator": true }, { "id": "quit", "label": "Quit" }]
  }],
  "globalShortcuts": [{ "id": "summon", "accelerator": "cmd+shift+space" }]
}
```

- **Menu-bar-only mode.** `menuBarOnly` (or `--menu-bar-only` in development)
  runs the app as an accessory: no Dock icon and no window at launch. The main
  screen starts when something opens it (`craft.desktop.openWindow`, or the app
  being opened again from Finder when it has no popover). Set `LSUIElement` in
  the bundle's Info.plist too, so the Dock icon never appears for a moment; the
  Stacks build does this.
- **Status items.** `create({ id, title?, icon?, tooltip?, template?, menu?,
  popover?, visible? })` adds one, and creating it again with the same id
  replaces it. `update({ id, ...changes })`, `remove(id)` and `list()` do what
  they say. `icon` is an SF Symbol drawn as a template image (`template: false`
  keeps its own colours), so it follows light, dark and tinted menu bars.
- **Menu or popover.** `menu` takes the `setMenus` item shape, and its choices
  arrive as desktop commands (`craft.desktop.onCommand`). The web-view tray's
  spelling also works (`type: 'separator'`, `enabled: false`). `popover: {
  route, width, height, params?, pinned? }` shows a native screen in a panel
  under the item. With both, a left click opens the popover and a right click
  opens the menu. `show(id)` and `hide(id)` open and close the popover from a
  screen.
- **Dismissal.** The popover closes on Escape, also from a text field in it (an
  open suggestions list closes first), and on a click outside it (in
  another app, or anything that takes its focus). `setPinned(id, true)`, or
  `pinned: true` in `popover`, keeps it open through both.
- **Events.** Every screen hears `onClick`, `onRightClick`, `onPopoverShow` and
  `onPopoverHide` with the item's id.
- **Global shortcuts.** `register(id, accelerator)` (or `register({ id,
  accelerator })`), `unregister(id)`, `unregisterAll()`, `isRegistered(id)` and
  `list()`. The accelerator syntax is the same as menu `shortcut` values and the
  web-view runtime's shortcuts: `cmd+shift+k` or `CommandOrControl+Shift+K`.
  Every screen hears a press through `craft.desktop.onGlobalShortcut(({ id,
  accelerator }) => …)`, whichever app is frontmost.
- **Conflicts.** Registration rejects, with a code and a readable message:
  - `SHORTCUT_TAKEN`: another app holds the combination, macOS itself uses it
    (System Settings › Keyboard › Keyboard Shortcuts), or this app already
    registered it under another id.
  - `INVALID_ACCELERATOR`: an unknown modifier or key, or a key with no cmd,
    ctrl or alt (that would take the key from every app's typing; function keys
    are allowed alone).

  A shortcut from `globalShortcuts` that cannot be registered at launch is kept
  in `list()` with `registered: false` and the reason. Every shortcut is
  released when the app quits.
- **Sandbox and App Store.** Shortcuts use Carbon's `RegisterEventHotKey`, which
  needs no Accessibility or Input Monitoring permission, works in the App
  Sandbox, and is allowed in Mac App Store builds. Registration is exclusive: a
  combination another app has registered is refused, never shared.
- **Differences from the web-view tray.** A popover here hosts a native screen
  by route, not an HTML page. There is one menu-bar mode per app, not per
  window. `TrayClickEvent`'s pointer position and modifier keys are not
  reported. Shortcuts have no `enable`/`disable`: unregister and register
  instead.

## Maps: `<Map>` and its camera

Built with `maps: true`, the host links MapKit and draws `Map` as an
`MKMapView`, with the iOS host's props, children and event payloads, so one
screen draws the same map on both. Without it the host links no MapKit and
`Map` reports itself unsupported.

```ts
await buildMacOSNative({ outdir: 'dist/native', nativeBundle: 'dist/native-screen.js', maps: true })
```

```html
<Map ref="map" fitToBounds :edgePadding="{ top: 24, left: 24, bottom: 24, right: 24 }"
     @press="dropPin($event)" @marker-press="select($event.id)" @region-change-complete="moved($event)">
  <MapMarker id="home" :coordinate="{ latitude: 52.52, longitude: 13.405 }" title="Home" pinColor="purple" @press="openHome" />
  <MapPolyline id="route" :coordinates="route" strokeColor="#2563eb" strokeWidth="4" />
  <MapPolygon id="zone" :coordinates="zone" fillColor="#ef4444" strokeColor="#b91c1c" />
</Map>
```

- **Children.** `MapMarker` (`title`, `subtitle`, `pinColor`, a `bearing` that
  draws a heading chevron, an https `image` with `imageSize` and `imageShape`),
  `MapPolyline` (`strokeColor`, `strokeWidth`, drawn in authored order) and
  `MapPolygon` (`fillColor` at 28% opacity, `strokeColor`, `strokeWidth`) take a
  flat `geometry` or `coordinate` / `coordinates`. They have no views of their
  own: a changed marker moves its pin in place.
- **Map props.** `region` (controlled), `initialRegion` (once) or `fitToBounds`,
  then `cameraPitch`, `cameraHeading`, `edgePadding`, `basemap` (`standard`,
  `outdoors`, `satellite`, `hybrid`) or `mapType`, a raster `tileOverlay`
  (`{ urlTemplate, attribution }`, https, drawn only with its credit, tiles kept
  on disk), `showsCompass`, `showsScale`, `showsZoomControls`,
  `showsUserLocation` (only once location access is granted: a render never
  prompts), and `scrollEnabled`, `zoomEnabled`, `rotateEnabled`, `pitchEnabled`
  for a person's gestures.
- **Events.** `onPress({ latitude, longitude })` for a click on the map,
  a marker's own `onPress` or else the map's `onMarkerPress({ id })`, and
  `onRegionChange` / `onRegionChangeComplete({ center, span, heading, pitch, source })`
  where `source` is `user` for a person's drag, scroll, pinch or keys and `api`
  for a move the screen made. A controlled `region` set without `animated`
  jumps and reports nothing, as before.
- **Sources.** `styleUrl` and `vectorTiles` replace Apple's map with vector
  tiles that Craft decodes and draws (`CraftVectorTiles.swift`, shared with
  the iOS host): fills, lines,
  circles and text. Layers it does not draw (icons, patterns, raster, hillshade)
  are named once through `onError` with `UNSUPPORTED_STYLE`. Apple's map stays
  until the style has loaded, or when it fails with `STYLE_LOAD_FAILED`.
  `requestHeaders` go only to the hosts the map's own props name, and a tile host
  that answers with an error fires `TILE_LOAD_FAILED`. The support matrix for
  every platform is in [docs/guides/native-stx.md](../../docs/guides/native-stx.md).
- **Animated camera.** `animated` on the map animates a `region` change or the
  fit. The `Map` module (capability `mapCamera`) moves a mounted map by node id:
  `flyTo({ center, zoom | span, pitch, heading, duration })` (`zoom` is the web
  map zoom level, `duration` in milliseconds), `fitBounds(bounds, { padding, duration })`
  with `{ north, south, east, west }` or `[[west, south], [east, north]]`, and
  `animateCamera({ center, distance, pitch, heading }, { duration })`. A new move
  replaces the one under way, a person's gesture stops it, and it reports
  `onRegionChangeComplete` once, at its end, with `source: 'api'`. With Reduce
  Motion on, moves jump. MapKit keeps a heading only below about 800 km of
  altitude.

## Parsed bundle cache

The host keeps each screen bundle's parsed tree in
`~/Library/Caches/<bundle id>/zig-js-scripts`, so a launch after the first skips
parsing the bundle. Entries are keyed on the bundle's SHA-256 and the host
executable, so an app update or a new bundle misses once and rewrites its entry;
a damaged entry is discarded. Deleting the folder is always safe.

## Timing a launch

Set `CRAFT_TRACE=1` and the host writes its launch and render phases to
stderr, each with the milliseconds since the process started:

```bash
CRAFT_TRACE=1 ./MyApp.app/Contents/MacOS/craft-runtime 2>&1 | grep 'craft trace'
```

```text
[craft trace]      8.2 main
[craft trace]    331.0 did finish launching
[craft trace]    557.4 window ordered front (65.1 ms)
[craft trace]    840.3 bundle evaluated (282.3 ms)
[craft trace]   1484.0 js API_RESPONSE (597.1 ms)
```

A span shows its own duration: `bundle evaluated` runs the bundle and its
microtasks, `js <TYPE>` delivers one message to the screen, `js timer` fires a
timer, and `native RENDER` / `native MUTATE <n>` apply the screen's tree (they
run inside the JavaScript span that sent them). Message, timer and mutation
spans under 1 ms are left out.

## Profiling a screen's JavaScript

Set `CRAFT_JS_PROFILE` to a file path and the host samples the screen's
JavaScript from the moment its bundle loads, then writes Chrome's
`.cpuprofile` there. Open it in Chrome DevTools (Performance, then Load
profile) or speedscope.

```bash
CRAFT_JS_PROFILE=/tmp/main.cpuprofile CRAFT_JS_PROFILE_MS=8000 ./MyApp.app/Contents/MacOS/craft-runtime
```

- `CRAFT_JS_PROFILE_MS` sets how long it samples (5000 by default); include the
  interaction you are measuring.
- `CRAFT_JS_PROFILE_INTERVAL_US` sets the sampling interval (1000 by default).
- A window other than `Main` writes beside the file, its route in the name.
- Build the screen unminified so the profile names your functions.
- Samples are taken at statement boundaries, so time spent inside one native
  call (rendering, JSON, the network), and idle time before an event, is counted
  at the statement that runs next.

## High-craft transitions, transforms, gestures, and hold-to-confirm

The AppKit native renderer (`CraftMacRenderer.swift` and `CraftMacRuntime.swift`)
advertises `"animation"` in `craft.capabilities` and implements the `#664`–`#667`
native primitives on Core Animation:

- **`craft.animation.next()` transitions and keyframes:** staying views animate
  `position`, `bounds.size`, `transform`, `cornerRadius`, `shadowPath`,
  `opacity`, `backgroundColor`, `borderColor`, and `<Svg>` `strokeDashoffset`
  via `CraftMacSvgLayer` (`@NSManaged craftStrokeProgress`), alongside
  anchor-aware `transitionID` handoff, scalar SMIL `<Animate>` attributes, and
  multi-stage `CAKeyframeAnimation` `keyframes` (2–32 stages). Reduce Motion
  (`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`) suppresses
  spring and keyframe motion cleanly.
- **`craft.animation.play(timeline)`** (`"animationTimeline"`): keyframes for
  many views on one clock, given to the window server in one call, so a
  choreographed scene keeps the display's frame rate while the app is busy.
  Each track names a `testID` or `transitionID` and moves `transform`,
  `opacity`, `cornerRadius` and `backgroundColor`. Values between keyframes are
  linear, two keyframes at one `offset` are a jump, and the last value holds
  until the view goes or another timeline takes it over. The promise resolves
  when the timeline has ended. With Reduce Motion, views go straight to where
  they end up and only the fades play.
- **Origin-aware 3D transforms:** `style.transformOrigin` adjusts
  `layer.anchorPoint` with frame/position compensation, and positive finite
  `perspective` sets `CATransform3D.m34 = -1 / perspective` for
  `rotateX`/`rotateY`.
- **Continuous pan and pointer gestures:** `onPan` (`panAxis`, `panEnabled`)
  streams translation, velocity, and normalized coordinates; `onHoverMove`,
  `onPointerMove`, and `onHoverChange` stream local and `[0, 1]` normalized
  coordinates from `NSTrackingArea` (`.mouseMoved`) and active drag events.
- **Shimmer skeletons and hold-to-confirm:** `pulse="shimmer"` (`shimmer={true}`)
  and flat `pulse={true}` run on Core Animation (`CraftMacShimmerLayer`) and
  pause on detach, hidden state, and Reduce Motion (pair with `transitionID`
  and `craft.animation.next()` for skeleton-to-content handoff). `holdProgress`
  (`true` / `'linear'` / `'radial'`), `holdDuration` (`delayLongPress`),
  `holdProgressColor`, `holdHaptic` (`NSHapticFeedbackManager`),
  `onHoldComplete`, and `onHoldCancel` run UI-thread hold progress with 16 pt
  slop cancellation, 180 ms rollback, and static `0.35` Reduce Motion fill.
