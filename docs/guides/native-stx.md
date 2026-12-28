# Native STX on iOS and Android

## Upload transfers

Hosts advertising `uploadProgress` accept `fetch(url, { method: 'POST', body,
signal, onUploadProgress })`. The observer receives `{ loaded, total }` byte
counts from the native transfer, including multipart framing. Reaching the
total means the request body was sent; continue waiting for the HTTP response
before treating the upload as saved. An aborted signal cancels the owned task,
and progress events are delivered only to the requesting screen.

For code shared with a browser, STX exports `uploadFetch` and `UploadFetchInit`
from `@stacksjs/stx/media/client/upload-fetch`. It uses XHR upload events on the
web and the same native fetch contract in an installed app.

What a `FormData` upload survives on iOS. Each upload runs on its own session,
with no request deadline. It may take up to 6 hours in all, and fails with
`TIMEOUT` after 10 minutes with no bytes moving. A lock or an app switch
mid-upload gets the background time iOS grants, about 30 seconds, sometimes
more. If iOS takes that time back first, the upload is cancelled and rejects
with `code: 'BACKGROUND_EXPIRED'`, so the screen can retry it when the app
returns. Uploads do not survive the app being terminated, and the retry starts
from the beginning. Closing the screen that started an upload, or aborting its
signal, still cancels it. Keep a long queue on a screen that stays in the
stack, and keep the display on with `craft.setKeepAwake(true)`
(`enableKeepAwake`) while it runs. A device that is offline when the upload
starts fails at once with `NETWORK_ERROR` rather than waiting for a
connection. Android has no whole-transfer limit and is not suspended at once
on lock.

To keep an uploading screen in place, set
`craft.navigation.setOptions({ preventRemove: true })` while it sends, and set
it back to `false` when it's done. While it is set, nothing takes the screen out
of its stack, on iOS or Android. That covers Back (the bar button, the system
Back, a back-swipe, the screen's own `navigation.back()`), a tab tapped again,
`popToRoot()`, a replace, and an open or link that would pop to another
screen, close a cover or show a tab's root. The screen hears
`REMOVE_BLOCKED { id, action }` instead, with `action` one of `back`,
`popToRoot`, `tabReselect`, `replace`, `open` or `closeCover`. To let it
happen, for example after the person confirms, it calls
`craft.navigation.proceed(id)`. Only the latest refusal can be carried
through; a stale id, or one from before the option was cleared, does nothing.
A back-swipe does not begin at all, and is reported once as `back`. Pushing
another screen on top, switching tabs, or the app going to the background
never removes the screen, so none of them is refused.

Craft's experimental `native` mobile renderer runs a compiled STX route bundle
without a browser view. iOS evaluates the bundle with JavaScriptCore and creates
UIKit controls. Android evaluates the same bundle with JavaScriptSandbox and
creates Android views. Native mode never creates `WKWebView` or `WebView`, and it
fails visibly when its bundle or JavaScript runtime is unavailable.

The default renderer remains `web`. Opting into native mode does not change an
existing web-rendered application.

## Shared components and release boundaries

Author common UI, state and handlers as stx components and typed TypeScript
composables. stx performs template composition, native IR translation and reactive
bindings; Craft supplies the UIKit and Android controls and device capabilities.
Do not copy native host source into an application to compensate for an unsupported
translation. Fix the reusable behavior in stx or Craft and consume the package.

The same source and signals model make reuse possible; they do not automatically
merge an application's separately written browser and native screen files. Check
both targets with the same route and data, and review compiler diagnostics for
unsupported utilities, elements, styles and events. Browser screenshots cannot
verify native controls, navigation, permissions or background work.

Native screens, imported client helpers and the host ship in the installed app.
Code or capability changes need a new build and release. A website deployment
updates web-rendered pages and server behavior; it does not replace the native
bundle. A native app's configured site URL is its API and navigation origin,
not a remote source for its native UI.

## Build the same bundle for both platforms

Configure routes in `native.config.json`, then compile from the directory that
contains that file with the stx CLI:

```bash
stx native compile --format bundle --output ./native-screen.js

craft ios init MyApp --renderer native --output ./ios
craft ios build --output ./ios --native-bundle ./native-screen.js

craft android init MyApp --package com.example.myapp --renderer native --output ./android
craft android build --output ./android --native-bundle ./native-screen.js
```

Native mode does not accept a web distribution (`--html-path`) or a
development server (`--dev-server`). The bundle must be local at build time:
`--native-bundle`, or `nativeBundle` in the config, which `init` and every
`build` install as `dist/native-screen.js`. `devServerURL` in the config is
still allowed: in native mode it names the app's site (see below).

## Native script and lifecycle semantics

The native compiler runs each route's client script through the shared stx
signals runtime. Use `state`, `derived`, and `effect` in ordinary `<script>`
blocks; bindings update native controls through the mutation protocol. Native
scripts also receive the `globalThis.craft` route, navigation, storage, and
capability APIs from the host.

Native `View`, `Text`, `Button`, and `Link` props also accept `onClick` as a
DOM-compatible alias for `onPress`; `@click` lowers to the same native event.
Maps accept `standard`, `satellite`, or `hybrid` styles and keyed `polylines`
and `markers` arrays on both maintained hosts; child map overlays remain
supported.

Native screens do not run in a browser context. The host supplies the language
runtime, `globalThis.craft`, `fetch`, timers, and the enabled capability APIs,
but it does not provide browser URL or encoding globals. `URL`,
`URLSearchParams`, and `TextEncoder` are installed as named failures when they
are otherwise absent, so a shared helper fails with an actionable message
instead of an unrelated `ReferenceError` after a screen has already started
loading. Use an absolute URL or `encodeURIComponent` for request paths and
query strings, and use a native-supported encoding helper for byte conversion.
This behavior is identical on iOS JavaScriptCore and Android
JavaScriptSandbox; it is not a capability gate and does not change the web
renderer.

The maintained Mobile E2E workflow checks out one released STX compiler version
for both simulator hosts. The workflow-level `STX_COMPILER_VERSION` is the
single source of truth for every native checkout; update that one value when a
new STX release is qualified. The workflow contract test rejects compiler skew
between hosts. The current pin targets `v0.2.608`, which preserves authored reconciliation keys
and explicit grid row tracks in
static and reactive native styles, and keeps template indentation out of native
leaf button labels. Touchable primitives preserve authored accessibility roles
and let the hosts infer link or button semantics from their current destination.
Prepared hidden screens start unfocused before their mount hooks run; their
appearance guards run when the host actually shows them. Scripted component
clones receive independent setup, and retained keyed rows keep their handlers
and local state after reordering. The native fixtures qualify its compiled
properties and mutation metadata together with both native models. Application
releases consume the normally published compiler after qualification.

The host-neutral layout contract lives in Craft's Zig runtime at
`packages/zig/src/native_layout.zig`. It defines the shared row/column flex
and equal-track grid rules for basis, positive growth, negative shrink, gap,
per-edge margins, parent padding, min/max bounds, row/column gaps, justification,
and cross-axis alignment while leaving intrinsic measurement (especially text) to
the platform host. Wrapped tree lines honor per-child `alignSelf`, including
children that override the parent's cross-axis alignment. UIKit and Android
adapters must preserve these values when mounting the resulting frames;
non-finite or negative dimensions are sanitized at the shared boundary. Grid
`alignContent`, including grids with an auto-row minimum, is also resolved in
the shared core so leftover space between rows cannot drift between UIKit and
Android; platform-specific measurement must not fork the distribution rules.

The same module exposes the #334 tree-layout ABI: `LayoutNodeInput` carries a
preorder tree and `craft_native_layout_tree` returns a host-free flat frame list
for the complete tree. `craft_native_layout_tree_v2` is the versioned extension
for reverse main-axis flows; it adds a `reverse` flag without changing the v1
struct stride, so a host can probe the newer symbol and retain the v1 path on an
older runtime. `craft_native_layout_tree_v3` reuses that payload shape with a
separate symbol whose reverse bitmask also supports `wrap-reverse`, so a host
can probe each newer symbol and retain the older path on an older runtime.
The Android JNI table registers all three layout entry points (114 natives in the
current bridge), while each Kotlin wrapper still treats an unavailable symbol as
a normal compatibility fallback.
`Style` accepts host-measured intrinsic width and height as plain
numbers, so font and image measurement remain callbacks at the boundary rather
than becoming UIKit or Android dependencies in Zig. Each entry point rejects
malformed trees and undersized frame buffers without returning partial geometry,
allowing a host to keep its compatibility fallback while an older runtime is in
use. Both iOS and Android hosts now opt eligible definite-size
flex containers and equal-track grids into this complete-tree boundary for direct-
child and eligible nested placement. Each adapter recursively preserves a
nested container's direction, padding, gap, and grid columns with its own
content-box measurements, so parent placement cannot erase those values.
Wrapped flows use the same boundary when both axes use independent row/column gaps; percentage sizes
resolve against the parent content box before entering the shared ABI. Reverse
main-axis flows use the versioned v2 boundary when available, and wrap-reverse
flows use v3; grids with resolved `gridAutoRows` use v4, which appends the
resolved minimum without changing the older payloads. Grids with explicit
`gridTemplateRows` use v5, which appends the equal-track count while retaining
the v4 fields. Absolute children,
missing runtimes, and any malformed ABI result stay on the local compatibility
algorithms. Hosts still measure each grid child locally, but the shared core now
owns the final auto-row minimum and row placement. The iOS root also keeps
a
definite viewport frame for a `flex: 1` screen root, so an absolute sibling of
a `ScrollView` is anchored to the screen rather than to the scroll content.
Android flattens each measured flex line explicitly before serializing the tree,
so line metadata never becomes part of the shared ABI payload.
The iOS layout fixture also covers a plain `View` root with overflowing content;
after scrolling, the sibling's viewport-relative top and trailing edges must be
unchanged. The maintained navigation fixture checks the same invariant on both
hosts.
The Zig contract also exercises a nested preorder tree and checks absolute
descendant frames, so hosts cannot silently flatten a nested container or lose
its padding and gap offsets while applying the shared result. Wrap-reverse,
absolute overlays, missing runtimes, and malformed ABI results stay on the local
compatibility algorithms. The fallback is intentional, so
an SDK-only project never loses native layout. Baseline alignment follows the same
boundary: hosts provide the measured distance to a child's baseline, and Zig
only aligns those numeric metrics.

Use `onMount` and `onDestroy` for route-scoped lifecycle work. Craft disposes
the screen runtime before a native screen is removed or replaced, so effects,
capability requests, and registered cleanup callbacks do not leak into the
next route.

## Current component contract

| STX primitive | iOS | Android |
| --- | --- | --- |
| `View`, `SafeAreaView` | `CraftNativeFlowView` | `CraftNativeFlexLayout` (a `LinearLayout`) |
| `KeyboardAvoidingView` | `CraftNativeKeyboardAvoidingView` | `CraftNativeKeyboardAvoidingView` |
| `Text` | `UILabel` | `TextView` |
| `Button` | `UIButton` | `Button` |
| `Link` | underlined `UIButton` | underlined clickable `TextView` |
| `Pressable`, `TouchableOpacity`, `TouchableHighlight` | `CraftNativeFlowView` | `CraftNativeFlexLayout` |
| `TextInput` | `UITextField` | `EditText` |
| `Checkbox` | `UIButton` with system checkbox symbols | `CheckBox` |
| `Picker` | `UIButton` / `UIMenu` | `Spinner` |
| `DatePicker` | `UIDatePicker` | `DatePicker` / `TimePicker` |
| `Modal` | `CraftNativeModalView` | `CraftNativeModalView` (`FrameLayout`) |
| `Switch` | `UISwitch` | `Switch` |
| `Slider` | `UISlider` | `SeekBar` |
| `ActivityIndicator` | `UIActivityIndicatorView` | `ProgressBar` |
| `StatusBar` | screen status-bar style/visibility | screen status-bar style/visibility |
| `RefreshControl` | attached to its parent `ScrollView` | attached to its parent `ScrollView` |
| `Icon` | `CraftNativeIconView` (`UIImageView`) | `CraftNativeIconView` (`TextView`) |
| `Image` | `UIImageView` | `ImageView` |
| `ImageBackground` | `CraftNativeImageBackgroundView` | `CraftNativeImageBackgroundView` |
| `Video` | `CraftNativeVideoView` (`AVPlayerViewController`) | `CraftNativeVideoView` (`VideoView`) |
| `Map` | `CraftNativeMapView` (`MKMapView`) | `CraftNativeMapView` (native MapLibre or Google Maps) |
| `MapPolyline`, `MapMarker` | overlays inside `CraftNativeMapView` | overlays inside `CraftNativeMapView` |
| `Svg` | `CraftNativeSvgView` | `CraftNativeSvgView` |
| `G`, `SvgText` | drawn inside `CraftNativeSvgView` | drawn inside `CraftNativeSvgView` |
| `ScrollView` | `UIScrollView` | `ScrollView` or `HorizontalScrollView` |
| `SectionList` | `UIScrollView` (slot fallback) | `ScrollView` or `HorizontalScrollView` (slot fallback) |
| `FlatList` | `UICollectionView` | `RecyclerView` |

On iOS, `CraftNativeFlowView` remains a `UIStackView` subclass for source and
accessibility compatibility while supplying the shared wrapping and positioning
rules; Android keeps the corresponding `LinearLayout` compatibility surface.
Both native hosts follow the configured `appearance` (`system`, `light`, or
`dark`) and reapply theme-default controls when the system trait changes without
recreating the screen. When `appearance` is omitted, the legacy `darkMode`
boolean pins the host for compatibility. On Android, set `backgroundColorDark`
to let the generated Material DayNight theme swap the native background when
the system enters night mode; iOS resolves the same color dynamically.
Both generated hosts keep native content inside platform safe-area insets,
including Android system bars and display cutouts.
CI also checks the host-neutral component and fallback contract against both
generated renderers, so a platform can’t silently lose a native primitive.

`Switch` accepts the shared `trackColor` object (`false` and `true` states) and
`thumbColor`; iOS also honors `ios_backgroundColor` for the off-state track.
Use `value` for the controlled state. `checked` is a compatibility alias when
`value` is null, and `value` takes precedence when both are provided.
On iOS, opt in with `<Switch :ios_solid="true" :value="enabled" @value-change="changed($event)" />`
to use a solid native `UIControl` instead of UIKit's translucent switch animation.
The thumb stays opaque during taps and drags. Its position and track color animate
with a short spring, while the value, accessibility state and change event update
immediately. Repeated controlled values do not restart the motion. Reduce Motion,
disabled, hidden, detached and offscreen controls settle without animation.
Colors, disabled state, accessibility activation, keyboard activation,
RTL layout, and controlled/uncontrolled values remain supported. `thumbColor`
keeps its RGB color but its alpha is forced to 1. The default is still `UISwitch`;
Android ignores this iOS-only option. To opt in to the solid switch across both
iOS and Android, pass `<Switch :solid="true" :value="enabled" @value-change="changed($event)" />`:
both hosts render their `CraftNativeSolidSwitch` control with opaque thumb press
squash and spring overshoot settle while respecting Reduce Motion (including
Android's `ValueAnimator.areAnimatorsEnabled()`). Choose the style when mounting: changing
`ios_solid` or `solid` replaces the native control, so supply `value` when changing styles
to retain state. Ordinary value/color mutations retain the same control.
For main-thread scripts, switch value-change callbacks are queued after the
control action returns. Each event retains the value captured by that action,
including rapid successive toggles. Background scripts receive events directly
on their serial script queue. This scheduling does not replace the `ios_solid`
option: the default control still uses UIKit's translucent animation.
The default iOS switch publishes its native accessibility value before the
script callback, including when no handler renders a response. An authored
`accessibilityValue` continues to take precedence.
`Slider` accepts `minimumTrackTintColor`, `maximumTrackTintColor`, and
`thumbTintColor` on both hosts, with `step` snapping values before events are
delivered.
When a `Link`, `Pressable`, `TouchableOpacity`, or `TouchableHighlight` has both
an `href`/`to` target and an authored `onPress`/`onClick` handler, **the handler
owns navigation** on iOS and Android. The host dispatches the handler once and
does not also open the target. Call `craft.navigation.open(...)` from the handler
if it should navigate. Without a handler (including after removing it), the
link opens normally. An empty handler name counts as absent.

This changes the previous link-first behavior, which silently skipped the
handler. It is not synchronous `preventDefault`: the native bridge cannot wait
for the script's decision. Screens that relied on the target winning must remove
the unused handler or explicitly navigate from it.

`Button.color` and `Link.color` set the native action-label color;
`style.color` remains the shared fallback when either prop is omitted.
`Pressable`, `TouchableOpacity`, and `TouchableHighlight` are native flow
containers with `onPress`/`onClick`, long-press, and disabled handling; disabled
containers block both press and long-press callbacks on both hosts. On
`TouchableHighlight`, `underlayColor` temporarily replaces the authored
background during a press and `onShowUnderlay`/`onHideUnderlay` follow the
same lifecycle on iOS and Android.

Anything that can be pressed shows the touch while the finger is on it, not
after it has lifted. A `TouchableOpacity` dims to its `activeOpacity` (0.5
unless set), as does a `Pressable` given an `activeOpacity`; a
`TouchableHighlight` shows its underlay. A `Pressable` without one, as in
React Native, does not dim: like any other view with `onPress`, one that has a
fill or a border (a row, a card, a filled button) is
covered with the grey a system row turns: the label colour at 12%, in the
view's own `borderRadius`, drawn over it so the row's text is not dimmed. One
with no fill or border of its own or inside it (an icon button, a text link, a
pressable `Text`) dims its content instead, by as much as a `TouchableOpacity`,
the way a plain `UIButton` does on iOS. On Android a plain pressable view shows the platform's pressed ripple.
Inside something that scrolls the feedback waits a moment, as a table row's
does, so a list does not flash under a flick; a tap quicker than the wait is
still shown, briefly. When a control or another pressable view inside it is
under the finger, that one shows the touch and the outer view does not.
`pressFeedback={false}` turns it off for a view, such as a backdrop, or one
that draws its own pressed state from `onPressIn`.

The shared `Pressable` contract intentionally omits platform-specific
`hitSlop`, ripple, retention-offset, and long-press-delay options until both
hosts implement them.
Pointer-event routing (`pointerEvents`, `box-none`, and `box-only`) is likewise
outside the maintained native contract; use explicit native layout and enabled
state props instead of relying on DOM hit-testing semantics.
Native `Text` accepts `selectable`. When true, iOS uses a non-editable
`UITextView` and Android uses a selectable `TextView`, so the system copy menu
and selection gestures remain native. The default is false and keeps the
lightweight label path on both hosts; changing the prop during reconciliation
replaces the leaf only when the native control kind must change.
`Picker` is a compact single-choice field (at least 44 points high on iOS),
opening the system menu/dropdown when tapped. On iOS it announces the selected
label, disables unavailable menu choices, and rejects stale menu selections.
It renders option children from `<select>`/`<option>` or the native
primitive, accepts an `items` array or child options plus `value`/`selectedValue`,
and sends the selected option's `value` plus `index` through `onValueChange` or
`onChange`. Numeric option values are normalized to strings consistently on
both hosts.
`DatePicker` keeps the mode, bounds, and minute interval shared across hosts;
its presentation style is platform-default rather than an iOS-only prop.
`Checkbox` accepts `checked`/`value`, `indeterminate`, and `disabled`; when both
controlled values are present, `checked` takes precedence. It delivers a
boolean `nativeEvent.value` through `onValueChange` or `onChange`.
An indeterminate checkbox is announced as `mixed` and becomes checked or
unchecked on the next user toggle.
`ImageBackground` uses the shared image source and load/error lifecycle while
mounting ordinary native children in a flex container over the image. Its
`resizeMode` follows the same `cover`, `contain`, `stretch`, and `center`
semantics as `Image`; native tiling (`repeat`) is intentionally not part of
the native contract. Image presentation is controlled by the shared container
style; there is no separate `imageStyle` prop in the native protocol.

`Map` is the deliberately small native trail-map primitive. Its children may
be `MapPolyline` or `MapMarker`; each overlay carries a flat latitude,
longitude `geometry` array, so a signal update changes the existing native map
without rebuilding the screen. `MapPolyline` also accepts `strokeColor` and a
positive `strokeWidth` in logical points, which are preserved by both map
hosts (the Android hosts convert points to the physical pixels expected by
their map renderers). `Map` accepts a
controlled `region` (with `center` and `span`), an `initialRegion` applied once,
or `fitToBounds`, which recenters only when its overlay geometry changes. Explicit regions use the
authored camera bounds on both hosts; only `fitToBounds` adds framing padding. A marker's `onPress` or
`onMarkerPress` receives `nativeEvent.id`; a marker's own handler wins, and the map-level handler is
used as a fallback when the marker has no non-empty handler.
`MapMarker.image` accepts an HTTPS avatar URL. `imageSize` defaults to 30 logical
points and is clamped to 16–96; `imageShape` is `circle` (default) or `square`.
Photos are center-cropped, drawn upright and centered on the coordinate, and keep
the marker's title and tap ID. Until loading succeeds, or when the URL is absent,
invalid or unavailable, the existing pin/direction marker remains visible.
Changing these props updates the existing annotation; removing a marker cancels
its pending photo. Kept media can supply the original HTTPS URL offline.
The hosts also accept `imagesize`/`imageshape` and `image-size`/`image-shape`,
which current STX template compilers may emit before these names are added to
their canonical prop list. STX's `MapMarkerProps`/`MapMarkerOverlay` TypeScript
interfaces need the corresponding upstream additions for typed programmatic use.
It is backed by MapKit on iOS and the configured native provider on Android.
Set the Craft Android config's `mapProvider` to `maplibre` for a key-free native
GL view; `google` preserves the existing Google Maps host. Only the selected
provider's SDK is included in the generated Android project. These STX map
components do not use the DOM-based `@craft-native/ts-maps` adapter.
`basemap` names a map and the host draws it as well as the platform can,
caches its tiles on the device and shows its credit: `standard` (Apple's
vector map with realistic terrain from iOS 16; OpenFreeMap's vector style on
Android), `outdoors` (topography with contours, drawn over a muted Apple map
so unloaded ground is never an empty grid), `satellite` and `hybrid`. Prefer
it to `mapType`, whose values are `standard`, `satellite`, and `hybrid`, and
to `tileOverlay`, which accepts an HTTPS raster URL template and its visible
provider attribution for a map of your own; `basemap` replaces both when set.
Android's terrain-only style is intentionally not part of the cross-platform
contract. `edgePadding` reserves logical
points around a fitted route for floating controls. `pitchEnabled` controls
tilt gestures; `cameraPitch` and `cameraHeading` set the camera explicitly.
Markers accept `pinColor` for trailheads and inspected profile positions, or
`bearing` for a route-direction chevron; chevrons that would overlap at the
current zoom are hidden by the map and return closer in. The portable system colors
`label` and `secondaryLabel` follow light/dark appearance changes and refresh
retained overlays without moving the camera. Clustering, turn-by-turn
directions, and offline tile downloads remain outside this view contract.
Set `showsUserLocation` to opt into the
platform location dot; the host only enables it when the app's existing
location permission is already granted, and never prompts from a renderer
pass. Android also forwards `MapView` start/stop lifecycle callbacks as map
screens attach and detach.
Coordinates must be finite and within latitude [-90, 90] and longitude
[-180, 180]; invalid overlay points are ignored. Region spans must be
positive, no wider than 360 degrees, no taller than 180 degrees, and must not
cross a pole, so malformed input cannot reach either platform map SDK.

### Map sources, request headers and errors

`styleUrl` (a MapLibre or Mapbox style JSON over https) or `vectorTiles`
(`{ url | tiles, minzoom, maxzoom, attribution, layers }`, where `url` is a
TileJSON and `tiles` are `{z}/{x}/{y}` templates) replace the basemap with
vector tiles. Without `layers`, `vectorTiles` draws plain fills and lines for
the OpenMapTiles schema (the one planetiler and OpenMapTiles builds write),
following light and dark mode; it draws no labels, since a style without
glyphs cannot set text. The credit is the `attribution` prop, or else the
loaded style's own sources' attribution, and stays on the map.

| Source | iOS (MapKit) | macOS (MapKit, `maps: true`) | Android MapLibre | Android Google Maps |
|---|---|---|---|---|
| `basemap` presets | yes | yes | yes | yes |
| raster `tileOverlay` | yes | yes | yes | yes |
| `styleUrl` | yes, see below | yes, see below | yes | refused |
| `vectorTiles` | yes, see below | yes, see below | yes | refused |
| `requestHeaders` | raster tiles, style, tiles and TileJSON | raster tiles, style, tiles and TileJSON | style, tiles and TileJSON | raster tiles |

Refused means the map keeps drawing its basemap and fires `onError` with
`code: 'UNSUPPORTED_SOURCE'` and a message naming the way forward: a raster
`tileOverlay`, or an Android build with `mapProvider: 'maplibre'`.

On iOS and macOS Craft decodes the vector tiles and draws them itself, and MapKit shows
the result under the map's own markers, lines and camera. It draws a style's
`background`, `fill`, `line`, `circle` and `symbol` text layers with their
filters, expressions and zoom functions, in the system font at the style's
weight and slant; `fill-extrusion` is drawn flat. It does not draw icons,
patterns, or `raster`, `hillshade` and `heatmap` layers, and text turns with the
map. What it cannot draw is left out and named once through `onError` with
`UNSUPPORTED_STYLE`; the rest of the style is drawn. Apple's map stays until the
style has loaded, and stays when it does not.

`requestHeaders` (`{ Authorization: 'Bearer …' }`) is for a tile host that
wants a key. It is sent only to the hosts the map's own sources name (its
`styleUrl`, `vectorTiles` and `tileOverlay`) and only over https, never to a
glyph, sprite or other host a style points at. Names must be HTTP tokens and
values printable ASCII on one line; `Host`, `Cookie` and the framing headers
are not set by a map. Refused headers are dropped and reported.

`onError({ code, message, url })` fires once for each distinct problem:
`UNSUPPORTED_SOURCE`, `INVALID_SOURCE` (a `styleUrl` or `vectorTiles` URL that
is not https, or a template without `{z}`, `{x}` and `{y}`), `INVALID_HEADERS`,
`UNSUPPORTED_STYLE` (iOS and macOS: layers of the style that are not drawn),
`STYLE_LOAD_FAILED` (the style or its TileJSON could not be loaded or read; the
message carries the reason) and `TILE_LOAD_FAILED` (a tile host answered with an
error or could not be reached, or on iOS and macOS a vector tile could not be read; a
404 is the edge of a tileset and is not reported).
`KeyboardAvoidingView` responds to the native keyboard/IME inset. Its
`behavior` may be `padding`, `position`, or `height`, and
`keyboardVerticalOffset` subtracts from the overlap on both hosts.
`DatePicker` accepts `mode` (`date`, `time`, `datetime`/`datetime-local`, or
`countdown`), `value`, `minimumDate`, `maximumDate`, `minuteInterval`, and
`disabled`. Its `onValueChange`/`onChange` event includes a local `value`, an
ISO timestamp, and the Unix `timestamp` in milliseconds on both native hosts.
Countdown values are durations: numeric values are seconds and text values use
`HH:mm` or `HH:mm:ss`; their event value is always `HH:mm:ss`, `iso` is an
ISO-8601 duration such as `PT5400S`, and `timestamp` is the duration in
milliseconds. Native countdown controls clamp values to `23:59:59`.
`locale` is a BCP 47 tag such as `de-DE` for an app whose language is not the
device's: the picker writes month and weekday names, the order of a date and
the day a week begins on in that language on both hosts. Without it the
picker follows the device. The value and the event are unchanged by it.
`Modal` is parent-scoped: `visible` controls a native layer around its
children, `transparent` removes the dimming scrim, and hidden modals do not
participate in layout or touch handling. `animationType` accepts `none`,
`fade`, or `slide`; `slide` enters from and exits toward the bottom edge on
both hosts. `onShow` and `onDismiss` fire on visibility transitions,
and `onRequestClose` fires when Android back or the modal blocker requests a
close. Set `nonModal` for a popup that leaves the screen interactive; it is
pass-through by default. Add `dismissOnOutsideTap` when the popup should
consume an outside tap and call `onRequestClose` on both hosts. The default
WebView renderer remains unchanged.
`Text` supports positive `numberOfLines` values and `ellipsizeMode` (`head`,
`middle`, `tail`, or `clip`) on both hosts; omitting the line count keeps the
label intrinsically multiline.
Give `Text` a `spans` list to draw one paragraph in several styles. Each span
has `text` and may set `fontWeight`, `fontStyle`, `fontFamily`, `color`, and
`textDecorationLine`; anything it leaves out comes from the `Text`'s own style.
A span's `href` must be an `http` or `https` address, and opens when the `Text`
is also `selectable`. The spans replace the children, which remain the text for
a host too old to know them:

```html
<Text selectable :text="reply" :spans="[{ text: 'Run ' }, { text: 'bun test', fontFamily: 'monospace' }]"></Text>
```

`ActivityIndicator` accepts `color`, `animating`, `hidesWhenStopped`, and
`size` (`small`, `large`, or a numeric point/unit value). The native host keeps
the indicator visible when animation is stopped only when `hidesWhenStopped` is
false; shared `display: 'none'` still takes precedence on both hosts.
On iOS, `display: 'none'` also stops the indicator's animation. Revealing it
resumes animation unless `animating` is false.

Across iOS, Android, and macOS, `pulse={true}` fades a skeleton view while its
screen is visible, and `pulse="shimmer"` (or shorthand `shimmer={true}`) sweeps
a directional native gradient highlight across the view's rounded bounds
(`CAGradientLayer` on iOS and macOS, `LinearGradient` shader on Android).
Prepared, detached, and off-screen tabs pause the pulse/shimmer and resume it on
focus. Reduce Motion (or disabled Android animators) and `display: 'none'`
suppress it; removing the view releases its animation.

`Image.alt` supplies the native accessibility label when an explicit
`accessibilityLabel` is not provided.

`Icon` is a native leaf with the shared `symbol`/`name` contract. iOS draws
SF Symbols through `UIImageView`; Android uses the maintained dependency-free
glyph map and renders an outlined circle for symbols it does not recognize.
Both hosts preserve the authored size, color, and accessibility metadata, and
neither creates a DOM or WebView fallback for an icon.

`Video` uses the platform player in native mode. Its `source` accepts a URI
string or `{ uri }`, while `autoplay`/`autoPlay`, `paused`, `loop`, `muted`,
`controls`, and `resizeMode` configure playback without creating a DOM video
element. The native player is stopped when its node is removed or replaced;
unsupported or empty sources remain inert instead of falling back to a WebView.
Both native hosts preserve a video paused from its native controls, or a
non-looping video that has ended, across reconciliation unless the
`autoplay`/`autoPlay` or `paused` play intent changes.
`@play`, `@pause`, `@timeupdate`, `@ended`, `@load` and `@error` reach the screen
on both platforms, from the system controls as well as from props; `@play` waits
for the native player to report active playback. A video with sound
plays mixed with the person's music (iOS: the playback session, shared with
speech and sounds; Android: no audio focus). With `pictureInPicture` it carries
on in a floating window when the person leaves the app while it plays, and
comes back into its place with the app; `onPictureInPictureStart` and
`onPictureInPictureStop` report those transitions on both hosts. iOS needs
`enableBackgroundAudio`.

A screen's next change can animate instead of cutting:
`craft.animation.next({ duration: 0.35, curve: 'spring' })`, then change the
state. Across iOS, Android, and macOS (which advertises `"animation"` in
`craft.capabilities`), views that stay animate `position`, `bounds.size`,
`transform`, `cornerRadius` (with shadow paths and gradient masks), `opacity`,
`backgroundColor`, and SVG `strokeDashoffset`; new views fade in, removed ones
fade out where they were, and a label whose font size changed scales into it.
Two views with the same `transitionID` prop, one leaving and one arriving, are
one element that moves and scales between the two places. `craft.animation.next`
also accepts `target` (or `testID` / `transitionID`) plus multi-stage UI-thread
`keyframes` (2–32 stages covering `scale`, `scaleX`/`scaleY`, `translateX`/`translateY`,
`rotate`/`rotateZ`/`rotateX`/`rotateY`, `opacity`, `cornerRadius`/`borderRadius`,
and `strokeDashoffset`), either in-place or paired with a state update. The
screen's `backgroundColor` and the bar's hiding animate with it, and the status
bar's style changes in step. With Reduce Motion (or Android animators disabled)
the screen crossfades or settles directly without spring overshoot. Android uses
its framework transitions plus `CraftNativeSurfaceTransition`, matched by
`transitionID`. SVG children also support numeric SMIL `<Animate>` attributes
(`strokeDashoffset`, `strokeWidth`, `opacity`, `strokeOpacity`, `fillOpacity`)
on the UI thread.

A choreographed scene (a launch transition, an intro) hands all of its motion
over in one call. On macOS, where `craft.capabilities` includes
`"animationTimeline"`, `craft.animation.play({ duration, tracks })` plays
keyframes for many views on one clock, drawn by the system at the display's own
rate even while the app is busy. A track names a view by `testID` or
`transitionID` and moves its transform, `opacity`, `cornerRadius` and
`backgroundColor`:

```ts
await craft.animation.play({
  duration: 1.4,
  tracks: [
    { target: 'mark', keyframes: [{ offset: 0.5, translateX: 0 }, { offset: 1, translateX: 88 }] },
    { target: 'title', keyframes: [{ offset: 0.5, opacity: 1 }, { offset: 1, opacity: 0 }] },
  ],
})
```

Values between keyframes are linear, two keyframes at one `offset` are a jump,
and the last value holds until the view goes or another timeline takes it over.
It resolves `true` when the timeline has ended, or `false` at once when no view
has a track's target.

Native screens have Web Audio: the standard `AudioContext` API, so code
written for a page (synthesised music, breath tones, filtered noise) runs
unchanged. On iOS (`CraftWebAudio.swift`) that is `AudioContext`
(`currentTime`, `sampleRate`, `state`, `resume()`/`suspend()`/`close()`,
`statechange`), `AudioParam` (`value`, `setValueAtTime`,
`linearRampToValueAtTime`, `exponentialRampToValueAtTime`, `setTargetAtTime`,
`setValueCurveAtTime`, `cancelScheduledValues`, `cancelAndHoldAtTime`, and a
node connected into a param), `GainNode`, `OscillatorNode` (sine, square,
sawtooth, triangle, `frequency`, `detune`), `AudioBuffer` and
`AudioBufferSourceNode` (`loop`, `loopStart`/`loopEnd`, offset, duration,
`playbackRate`, `detune`), `BiquadFilterNode` (all eight types),
`DelayNode` (in a feedback cycle too), `DynamicsCompressorNode` and
`ConvolverNode` (with the spec's normalisation), `connect()`/`disconnect()`,
`start()`/`stop()` and `onended`. A buffer source's rate (`playbackRate`
times two to the power of `detune` in octaves) is limited to 1024 either side
of zero, and one that is not a number plays at 1, as in WebKit.

The graph renders in 128-frame quanta, as the spec describes, inside one
`AVAudioSourceNode` per context on the screen's `AVAudioEngine`; a step
sequencer's short-lived nodes are freed once the script lets go of them
(`FinalizationRegistry`) and they can no longer sound. The convolver runs its
first 512 taps directly and the rest as partitioned FFT convolution, so it adds
no latency. Approximations, inaudible for synthesis: square and sawtooth are
PolyBLEP band-limited rather than wavetables, a biquad takes its coefficients
once per quantum, the compressor has no look-ahead, and a 4-channel impulse
response uses its first two channels. The session is `.ambient`, mixing with
other audio and muted by the silent switch, as a web view's Web Audio is.
`decodeAudioData` refuses: play a file with `craft.audio`. Android renders the
same native graph shape through `AudioTrack`, including uploaded stereo
`AudioBuffer` channel samples, buffer sources, and the
gain/filter/compressor/convolver chain
used by `useAmbientSound`; its effects are intentionally conservative and file
decoding remains outside the native runtime. Both hosts tear the graph down
with the screen.

Native screens run in JavaScriptCore (iOS) or JavaScriptSandbox (Android), not
in a DOM. To keep browser-safe SDK bridges usable, both hosts alias `globalThis.window`
to `globalThis` before installing the native bridge, so
`window.craft` resolves normally. The alias does not add `document` or DOM
rendering, and routes that do not opt into `native` continue using the WebView
renderer. Web APIs that the native capability contract does not advertise
retain their normal WebView fallback behavior on web routes.

`Svg` is DOM-free in native mode: the compiler emits geometry commands for
shape nodes, `G` inherits fill/stroke paint, and `SvgText` draws text in the
same viewBox. Both hosts preserve inherited opacity, fill/stroke colors, fill
rules, fill/stroke opacity, line caps, joins, miter limits, dash patterns, and
dash offsets; `SvgText` also accepts `dominantBaseline` values for centered or
edge-aligned labels. The iOS host applies those styles to each `CGPath` before
stroking. An SVG string that requires DOM APIs remains a WebView concern.

`key` is scoped to sibling nodes. `testID` is also accepted as an identity for
existing screens. Unkeyed children reconcile by position. A rerender updates an
existing native control when its identity and type are unchanged, preserving
input focus, selection, draft text, and scroll objects. Duplicate sibling keys
fall back to positional identity rather than attaching state to the wrong view.

## Incremental update protocol

Generated native hosts advertise `mutationProtocolVersion: 1` on
`globalThis.__stxNativeBridge`. A current `stx native compile` bundle uses `MUTATE`
batches when that value is present and continues to send the original
whole-document `RENDER` message to older hosts. If a host rejects a mutation
batch, the bundle resynchronizes with `RENDER`, so a bundle can run against
both generations of Craft.

Every batch has one protocol version, a non-empty identifier, consecutive
revisions, and at least one operation:

```json
{
  "type": "MUTATE",
  "payload": {
    "version": 1,
    "batchId": "screen-4",
    "baseRevision": 3,
    "revision": 4,
    "operations": [
      {
        "op": "updateNode",
        "id": "root/key:counter",
        "patch": { "children": ["Count: 4"] }
      }
    ]
  }
}
```

Version 1 supports these operations:

| Operation | Required fields | Effect |
| --- | --- | --- |
| `createNode` | `id`, `node`; optional `root` | Creates a detached node, or the document root when `root` is `true` |
| `updateNode` | `id`, `patch` | Replaces supplied `props`, `style`, `events`, or text `children` fields |
| `insertChild` | `parentId`, `childId`, `index` | Attaches a detached node to a container |
| `moveChild` | `parentId`, `childId`, `index` | Reorders a child within its current parent |
| `removeNode` | `id` | Removes the node and its descendants |

`View`, `SafeAreaView`, `ScrollView`, and `SectionList` are the container node types. Node
children in `createNode` and `updateNode` may contain text only; node
relationships use `insertChild`. Indexes are zero-based and may equal the
current child count when inserting or moving to the end.

`SafeAreaView` accepts an optional `edges` array containing any of `top`,
`right`, `bottom`, and `left`. It applies only those system insets to its
content; omitted `edges` means all four. The maintained iOS and Android hosts
keep a SafeAreaView screen root edge-to-edge so the selected edges are applied
by the node itself, while ordinary roots retain the host's full safe-area
padding. The maintained native-navigation fixture uses `top` and `bottom`
only, so both mobile E2E hosts exercise selective edges rather than just the
default all-edge case.

On iOS, a visible vertical scroller can extend under native navigation and
tab bars, with UIKit providing its content insets. A fixed footer outside
that scroller retains bottom safe-area clearance. Showing or hiding sibling
scroll views and the footer with `:show` recalculates this clearance after
the mutation batch; it does not require remounting the screen. The
[`Footer.stx` navigation fixture](../../packages/ios/fixtures/native-navigation/Footer.stx)
exercises a menu/form switch and a basket action revealed above the tabs.

The host validates the complete batch against a copy of its retained tree. It
commits and advances the revision only if every operation succeeds, then sends:

```json
{
  "type": "MUTATION_ACK",
  "payload": { "version": 1, "batchId": "screen-4", "revision": 4 }
}
```

Malformed or stale batches leave both the native view tree and revision
unchanged. The reply is `MUTATION_ERROR` with `version`, `batchId`, `code`,
`message`, and, when an operation failed, its zero-based `operationIndex`.
Error codes are deterministic across iOS and Android: `INVALID_BATCH`,
`UNSUPPORTED_VERSION`, `REVISION_MISMATCH`, `INVALID_REVISION`,
`INVALID_OPERATION`, `UNKNOWN_OPERATION`, `INVALID_NODE`, `DUPLICATE_NODE`,
`ROOT_EXISTS`, `INVALID_PATCH`, `UNKNOWN_PARENT`, `UNKNOWN_NODE`,
`INVALID_PARENT`, `NODE_ATTACHED`, `CYCLE`, `INVALID_INDEX`, `NOT_A_CHILD`, and
`MISSING_ROOT`, and `INVALID_TREE`. A successful batch must leave every node
reachable from its single, unattached root.

Stable node IDs are derived from sibling-scoped `key` values, with `testID`
accepted for existing screens and position used as the fallback. Updating a
node keeps its native object, event bindings, accessibility metadata, input
focus and selection. Structural operations reconcile the affected parent
subtree and preserve unrelated controls and scroll views. Root replacement is
the only mutation path that intentionally performs a full native render.

The shared style subset is deliberately smaller than the public `ViewStyle`
type:

- numeric or percentage `width`, `height`, `minWidth`, `maxWidth`, `minHeight`,
  and `maxHeight` (percentages resolve against the parent's content box);
- `flexDirection` (`row`, `column`, and their reverse forms), `alignItems`,
  `alignSelf`, `justifyContent`, `flexWrap: 'wrap' | 'wrap-reverse'`, `gap`, `rowGap`, and
  `columnGap`;

- baseline alignment uses each text view's first baseline; non-text views use
  their bottom edge as the fallback;
- `flex`, `flexGrow`, `flexShrink`, and numeric or percentage `flexBasis` distribute
  remaining or overflowing main-axis space per flex line while preserving
  gaps and margins;
- wrapped containers support `alignContent` (`flex-start`, `center`,
  `flex-end`, `space-between`, `space-around`, `space-evenly`, and `stretch`)
  for cross-axis line distribution;
- `display: 'grid'` with equal tracks from numeric `gridTemplateColumns` and
  `gridTemplateRows` (or CSS-shaped `repeat(N, 1fr)` text), plus numeric
  `gridAutoRows`; grid children fill their track by default, pack in source
  order, and honor `alignSelf`, `columnGap`, and `rowGap`. Explicit row tracks
  divide a definite container height equally; implicit rows retain their
  measured intrinsic height.
- `position: 'relative'` (the default) and `position: 'absolute'` with numeric
  `top`, `right`, `bottom`, and `left` insets;
- `padding`, its four side properties, `paddingHorizontal`, and
  `paddingVertical`;
- `backgroundColor`, `opacity`, `borderWidth`, `borderColor`, `borderRadius`,
  per-edge `borderTop*`/`borderRight*`/`borderBottom*`/`borderLeft*` values,
  `borderStyle` (`solid`, `dashed`, or `dotted`), `overflow: 'hidden'`, and
  `display: 'none'`;
- linear gradients with `gradientDirection` (`to-t`, `to-tr`, `to-r`,
  `to-br`, `to-b`, `to-bl`, `to-l`, or `to-tl`), `gradientFrom`, optional
  `gradientVia`, and `gradientTo`; both hosts follow the same stops and
  direction while retaining authored corners and borders;
- for text: `color`, `fontFamily`, `fontSize`, `fontStyle`, `fontWeight`,
  `letterSpacing`, `lineHeight`, `textAlign`, `textDecorationLine`, and
  `textTransform`;
- for images: `resizeMode` (`contain`, `cover`, `stretch`, or `center`) and
  `tintColor` for template rendering.

`textTransform: 'capitalize'` uppercases the first character of each
space-delimited word while preserving the remaining characters on both hosts.
`fontWeight` accepts `normal`, `bold`, and numeric `100`–`900` values; both
hosts normalize those forms before selecting the closest native type weight.
`textAlign: 'justify'` uses UIKit justification on iOS and inter-word
justification on Android when the platform API supports it.
Explicit `null` image style values are treated as unset, so a prop-level
`resizeMode` remains effective during reconciliation.
Changing `resizeMode` during reconciliation recomputes image clipping from the
current mode and authored overflow/radius styles; a previous `cover` render does
not permanently clip a later `contain` render.

Colors use platform color syntax; hexadecimal colors and `rgb()`/`rgba()` are
portable. On iOS, when the bridge's `capabilities` include `displayP3Colors`, a
colour may also be `color(display-p3 r g b)` or `color(display-p3 r g b / a)`
(channels from 0 to 1 or as percentages), drawn in Display P3 rather than
clamped to sRGB (#579). Send it only behind that flag; older hosts and Android
do not read it. A colour function a host does not read (`oklch()`,
`color-mix()`) is ignored and the property keeps its default. Dimensions,
spacing, and font sizes are points on iOS and density-independent units on
Android. Both hosts use the same line-breaking, gap, min/max clamping, percentage
resolution, wrapped-line distribution, absolute inset, grid-track, and
stretch/center/flex-end rules; text and image intrinsic
sizes are measured by the host-native control, and `Button`/`Link` text uses the
same font, color, alignment, and decoration styles as `Text`. Generated hosts
pin the native screen root to the platform safe-area insets. View transforms
(`translateX/Y`, `scale`, `rotate`, and `skew`) and z-order (`zIndex`) are
applied by both hosts, along with `transformOrigin` (keywords such as
`'top right'`, percentages, point/dp offsets, or `[x, y]` tuples with layout
frame/position compensation) and positive finite 3D `perspective` for
`rotateX`/`rotateY` depth foreshortening across iOS, Android, and macOS. View shadows use `shadowColor`, `shadowOpacity`,
`shadowRadius`, and `shadowOffset`; Android also maps `elevation` to its native
outline/elevation model. Every native component's `style` accepts a nested
`StyleValue` array, so conditional entries can be composed and flattened before
rendering; `null`, `false`, and `undefined` entries are ignored. Unsupported values are ignored rather than interpreted
as CSS. Explicit `null`
layout values, including `alignSelf` and `position`, clear the previous value
and restore the host default during reconciliation.

When the Craft Zig runtime is linked, the mobile hosts use its flat
`craft_native_flex_row` ABI for one-line main-axis distribution and
`craft_native_flex_line_breaks`/`craft_native_flex_line_distribution` for wrapped
lines, plus `craft_native_cross_axis_position` for each item's cross-axis
alignment. These ABIs carry only plain numeric data—never UIKit or Android
types—so an SDK-only project can keep the equivalent host fallback until a
runtime is installed.

The same host-neutral layout core models a complete tree's main-axis
`justifyContent` distribution (`flex-start`, center, `flex-end`,
`space-between`, `space-around`, and `space-evenly`) for deterministic parity
tests. Cross-axis `alignItems` and per-child `alignSelf` use the same
host-neutral rule, including the default stretch behavior. Intrinsic text and
image measurement remains a host responsibility; the shared rule consumes
those measurements as numeric bases. Wrapped flex trees form lines from the
same numeric bases, distribute free cross-axis space, and then recurse into
each child without importing a host view type. `alignContent` controls that
line distribution with the same start, center, end, between, around, and
stretch options used by the mobile hosts. Grid rows use the same cross-axis
alignment rule, so a shorter child is centered or end-aligned inside an
intrinsically measured row instead of being forced to its top edge.
`aspectRatio` derives a missing width or height from the other definite
dimension in both flex and grid trees; invalid, zero, or non-finite ratios are
ignored just like invalid host style values.
Flex and grid siblings also accept numeric `order`; lower values are laid out
first and equal values retain authored order on both maintained hosts.

The same runtime also exports `craft_native_grid` for equal-track grids. It
accepts intrinsic measurements and alignment as plain data, leaving platform
views responsible only for measurement and mounting; hosts may fall back to
their local grid path when no runtime is linked. Both bridges reject
non-finite widths, positions, and frames from a malformed runtime payload and
take that same local fallback, so one bad value cannot poison native layout.

Scroll content is measured with an unbounded scroll-axis constraint, so intrinsic
text and image sizes contribute to the content extent instead of collapsing to
zero when the viewport supplies an unspecified size.

Views also support `onLayout`. The host calls it after the first native layout
and again only when that view's frame changes (including safe-area, rotation, or
responsive-size changes). The callback receives
`{ layout: { x, y, width, height } }`, measured in the view's parent coordinate
space. Values are points on iOS and density-independent units on Android;
removing a node removes its pending layout callback as well.
On iOS, keyboard frame changes are folded into the controller's additional safe
area while a native input is focused, so the same measurement contract updates
as the keyboard animates and returns to the original inset when it hides.

Anchored overlays should remeasure their anchor after every `onLayout` callback
from the anchor or its screen root, and after `onScroll` from any scrolling
ancestor. These callbacks cover safe-area, rotation, responsive-size, and
scroll-offset changes; there is no second host-specific viewport transform to
apply. Recompute `View.measure` and clamp the resulting `left`/`top` against
`viewportWidth`/`viewportHeight` before updating a non-modal popup.

## Images and scrolling

Use either a URI string or `{ uri: value }` for an image source. Dimensions belong in the `Image`
style/layout rather than the source object. `headers` on an object source are
forwarded to HTTPS requests on both hosts. Data-image URIs and HTTPS URLs work on
both platforms. Local development may also use HTTP from loopback hosts
(`localhost`, `127.0.0.1`, `::1`, or Android's `10.0.2.2`); public HTTP, file
URLs, and other schemes are rejected. A source with no URI scheme resolves from
the iOS asset catalog or Android app assets, so the asset must be packaged
separately under the same name for a shared bundle.
Image sources are URI strings, data URLs, or packaged asset paths; numeric
bundled-image IDs are not part of the native contract. Invalid data, missing bundled images, failed HTTPS downloads, and unsupported
schemes clear stale pixels, log a diagnostic, and expose a short accessibility
error value. That value remains stable when the native node is reconciled again;
it is not appended repeatedly. `onLoadStart`, `onLoad`, and `onLoadEnd` report the image lifecycle;
`onError` receives `nativeEvent.error.message` for failures. Route teardown and
node removal cancel outstanding downloads.

Images also prefer the copy saved by `await craft.media.keep(url, { headers })`.
Keep the original HTTPS URL as the image source, not the returned filesystem path.
Both hosts decode the kept file off the UI thread before trying their image cache
or the network, so private photos can display offline without a second request.
Kept image bytes do not enter the public image cache. Clear kept media on sign-out
and unmount private screens; clearing the files does not erase pixels already displayed.
A corrupt kept image reports a load error rather than silently fetching it again.
This does not enable arbitrary file URLs or picker paths as image sources.

For an authenticated attachment, keep the response before assigning the original
URL to the screen's image signal:

```ts
await craft.media.keep(attachmentURL, { headers: { Authorization: `Bearer ${token}` } })
photoURL.set(attachmentURL) // <Image :source="{ uri: photoURL }" />
```

Do not assign `craft.media.path(attachmentURL)` or a `files.download`/`pickImage`
descriptor's path to `source`: the kept-media lookup is keyed by the authored
URL, not an arbitrary file path. Source changes still use the normal native
mutation protocol and must clear the previous image before displaying new bytes.

`ScrollView` uses `horizontal` (or a row flex direction) to choose its axis and
renders its children as native views. `scrollEnabled`, the platform scroll
indicators, and nested scrolling are native; Android forwards the nested-scroll
setting to its underlying platform scroller rather than shadowing the wrapper's
view API. `pagingEnabled` snaps `ScrollView` content to viewport-sized pages on
both hosts. `onScroll` reports
`contentOffset`, `contentSize`, and `layoutMeasurement`; `onScrollBeginDrag`
and `onScrollEndDrag` report the corresponding gesture boundaries.
`keyboardShouldPersistTaps` accepts `"never"` (the default), `"always"`, or
`"handled"`; it controls whether taps inside a scroll host dismiss the active
keyboard, preserving taps on native controls for the handled mode. The same
policy applies to `FlatList`, which inherits the scroll props.
`onMomentumScrollBegin` and `onMomentumScrollEnd` report the native deceleration
interval. `FlatList` forwards the same scroll, drag, and momentum callbacks from
its virtualized collection or recycler host, including the same
`contentOffset`, `contentSize`, and `layoutMeasurement` payload. `FlatList` now
accepts `onRefresh` and controlled
`refreshing`; pull-to-refresh is backed by UIKit's `UIRefreshControl` on iOS and
AndroidX `SwipeRefreshLayout` on Android. Use `ScrollView` for bounded content
and `FlatList` for keyed child rows that
need recycling. The maintained protocol is driven by the shared STX tree, not
by a serialized `data`/`renderItem` callback pair.
The versioned mutation ABI also accepts a `replaceChildren` operation for a
keyed list snapshot: it supplies the parent node and ordered protocol ids in
one atomic batch. Both hosts validate the snapshot before committing it,
discard rows that left the set, and reconcile the list once. STX currently emits
the equivalent keyed child mutations; this operation is reserved for a future
compiler optimization and keeps list updates host-neutral.
When `scrollEnabled={false}`, the list is measured to its full vertical content
height on both hosts, so it can be placed inside an outer native `ScrollView`
without clipping rows.

For a shared refresh configuration, `FlatList` also accepts the typed
`refreshControl` prop. Its `refreshing` state and `tintColor` are applied to the
same native control on both hosts; a top-level `onRefresh` remains the fallback
when the object does not provide an event binding.

`FlatList` also accepts `showsVerticalScrollIndicator`,
`showsHorizontalScrollIndicator`, `bounces`, `alwaysBounceVertical`, and
`alwaysBounceHorizontal`. Indicators default to visible. When the bounce-axis
props are omitted, the list's active axis follows `bounces` and the other axis
does not, so horizontal and vertical lists retain their native direction by
default.
`pagingEnabled` snaps virtualized rows to viewport pages on both hosts. A
`scrollTarget` string or `{ id, animated?, key? }` targets a row by its native
`testID`, `id`, or stable key; the `key` field retriggers the same target after
the data snapshot changes. `stickyHeaderIndices` remains a `ScrollView`-only
capability; list chrome should use the maintained `listRole` slots instead.

`RefreshControl` is a native utility node rather than a visible child: place it
inside a `ScrollView` when the screen wants the React Native-shaped form. Its
`refreshing`, `onRefresh`, and `tintColor` props control the platform refresh
control, and the node is removed from the scroll content so it cannot consume
layout space. Host-specific presentation props are intentionally not part of
the shared contract.
`StatusBar` likewise contributes no layout; its `barStyle` (`default`,
`light-content`, or `dark-content`) and `hidden` props apply to the active
screen while the app-level appearance remains the fallback.

`SectionList` currently follows the same native scroll host as
`ScrollView` for ordinary `.stx` slot children; grouped, virtualized section
data should use `FlatList` until the section-data protocol is added. Section
data props (`sections`, `renderItem`, and `keyExtractor`) and section headers
therefore are not part of the native `SectionList` contract yet.

## Recycling lists

`FlatList` compiles keyed child rows into retained native rows. iOS uses a
diffable `UICollectionView` data source; Android uses `RecyclerView`, stable
IDs, and `DiffUtil`. Inserts, updates, moves, and removals reuse unaffected rows
instead of rebuilding the list. Visible text inputs retain their draft, focus,
accessibility metadata, and event handlers, and keyed updates retain the
viewport anchor. The simulator and emulator suites exercise this contract with
10,000 keyed rows without rebuilding unaffected rows.

```stx
<script>
let people = [{ id: 'ada', name: 'Ada' }, { id: 'grace', name: 'Grace' }]

function loadMore() {
  // Guard duplicate requests while an asynchronous load is in flight.
}
</script>

<FlatList numColumns={2} onEndReached={loadMore} onEndReachedThreshold={0.2}>
  <Text listRole="header">People</Text>
  <View listRole="item" :for="person, index in people" :key="person.id" :accessibilityLabel="person.name">
    <Text>{{ index }}: {{ person.name }}</Text>
  </View>
  <View listRole="separator" style="height: 1" />
  <Text listRole="empty">Nobody here</Text>
  <Text listRole="footer">End of people</Text>
</FlatList>
```

The `listRole="item"` child is expanded by the ordinary STX `:for` binding and
can reference its loop value and zero-based index. Its `:key` must be stable and
unique; moving a row with the same key keeps its native row state. Rows that
repeat a key are still all drawn: each repeat is told apart by a suffix (`#1`,
`#2`), counted on past any row whose own key is that text, so no two rows share
an identity on either host. `horizontal`, `inverted`, and
`numColumns` select the native layout. `numColumns` applies to vertical lists;
header, separator, empty, and footer content span every column. Empty content
is shown only when the keyed row set has no items. Separator content is inserted
between item rows, never before the first or after the last.
List chrome belongs in child slots marked with `listRole`; component props such
as `ListHeaderComponent`, `ItemSeparatorComponent`, `renderItem`, and
render-window tuning are intentionally outside the maintained native protocol.

`onEndReachedThreshold` is the fraction of keyed rows allowed to remain when
`onEndReached` fires. Header, separator, empty, and footer nodes do not count
toward the threshold and a chrome-only list does not fire it. A given child-tree
signature fires at most once; keyed inserts or moves create a new signature and
may fire again if the viewport is still within the threshold. Handlers should
therefore guard concurrent pagination requests.

Item rows participate in the same layout contract as ordinary views. Put an
`onLayout` handler on the `listRole="item"` root to receive measurements for
each materialized row; the callback runs when a row is laid out or its frame
changes after recycling, safe-area, orientation, or responsive-size updates.
Rows that are not materialized do not produce layout events until they become
visible, and recycled rows keep their keyed handler association.

For backward compatibility, a `FlatList` without a `listRole="item"` template
keeps its existing static children. Older compiled bundles also continue to
use whole-document `RENDER`; the native host accepts both that path and the
incremental mutation protocol.

When a keyed node changes its native type during reconciliation, the host
creates a control of the new type instead of reusing an incompatible view. This
keeps a `Button` changed to a `Link` (or another component class) from retaining
the old control's traits, listeners, or accessibility behavior.

When a virtualized Android row leaves the viewport or is removed, its native
interaction listeners are detached before the view can be reused for another
identity. Handler cleanup therefore cannot leak the previous row's closure or
event target into a recycled row.

Native row descendants are scoped by their keyed parent on both hosts, including
rows rendered in an ordinary `ScrollView`. Two rows can therefore use the same
child `testID` or local key without sharing uncontrolled input drafts or retained
native state.

Android scroll hosts also invalidate their callback generation when released, so
queued momentum polling and touch callbacks cannot report events through a
previous screen after the host is recycled.

Video teardown releases its event bridge and picture-in-picture callback on both
hosts as playback stops, so a removed native video cannot retain its screen or
deliver media events after recycling.

Android also clears `VideoView`'s prepared, completion, and error listeners
during that stop, preventing a late platform callback from reaching a released
native node.

Map teardown follows the same rule: iOS releases MapKit delegates, callbacks,
markers, polylines, and tile overlays before a map leaves a row, then restores
the delegate when that native view is adopted by a new row.

Android date pickers clear their value-change bridge during teardown as well, so
the platform picker cannot retain a screen callback after its native view is
released.

The Android refreshable `FlatList` wrapper clears its refresh closure before
the inner recycler is released, keeping a keyed reconciliation from retaining
the previous screen through the outer swipe host.

Android also detaches control-specific listeners from released checkboxes,
switches, sliders, and pickers so a retained native control cannot dispatch the
previous identity's callback during reuse.

Text-input watchers are detached too. A released Android `EditText` therefore
cannot retain the old screen's draft and change handler through a closure after
its row or screen has been recycled; screen disposal also sweeps any watcher
that was not reachable through the retained view tree.

When an iOS screen is popped or replaced, its rendered tree is torn down before
the JavaScript runtime closes. That includes rows kept in a `FlatList` recycle
pool, so UIKit delegates, control targets, media, and map callbacks cannot keep
the old screen alive after navigation.

## Events, accessibility, and navigation

`defaultValue` initializes an uncontrolled `TextInput` once; controlled
`value` continues to win on later renders without replacing the user's draft
when it is omitted. `onPress` and `onClick` deliver an empty `nativeEvent` from buttons and other
pressable native views. `onLongPress` fires once after the native long-press
gesture begins and also delivers an empty `nativeEvent`; removing the handler
releases the platform gesture recognizer. A view with both `onPress` and
`onLongPress` sends one or the other for a touch: a held finger is the long
press, and lifting it afterwards is not a press. `TextInput` accepts `onChange` or `onChangeText` and
delivers `nativeEvent.text`; `onFocus`, `onBlur`, `onEndEditing`, and
`onSubmitEditing` are also native events and include the current text when
the event applies to a `TextInput`. `keyboardType`, `returnKeyType`,
`autoCapitalize`, `autoCorrect`, `secureTextEntry`, `editable`, and `autoFocus`
map to the platform input control. `autoFocus` focuses the input when it mounts with it or when it is turned on
later; while it stays on, a render that changes something else does not take
focus back after the keyboard has been dismissed. A whole-number prop such as
`maxLength`, `numberOfLines`, or `numColumns` given a number outside the 32-bit
integer range (`Number.MAX_VALUE` for "no limit", say) takes the nearest end of
that range on both hosts. A `FlatList` is given at most 1,024 columns and a
grid at most 1,024 column or row tracks, however the count is written
(`gridTemplateRows: 1e30`, `repeat(2147483647, 1fr)`): more than any screen
has room to show, and few enough that the layout does not run out of memory
making them. On iOS a number in a style (a length, a flex factor,
a padding, a radius, a font size, a transform) is held to 33,554,432 either
side of zero, far past any screen, so that no style value can reach UIKit as a
frame it refuses; on Android a transform and an `ActivityIndicator`'s size are
held to the same bound, and a `Slider` whose `minimumValue` and `maximumValue`
are equal, or too large for their difference to be a number, is drawn as a
range one step wide rather than failing. `placeholderTextColor`, `selectionColor`,
positive `maxLength`, `multiline`, and `numberOfLines` values are applied on
both hosts, including keyboard and return-key traits on multiline inputs. Shared
keyboard types are limited to values both hosts implement; iOS-only keyboard
variants and `passwordRules` are intentionally not part of the shared contract.
Shared text styles (`color`, `fontSize`, `fontFamily`, `fontWeight`,
`fontStyle`, `textAlign`, `letterSpacing`, and `lineHeight`) also apply to
native text inputs. When `fontSize` is omitted, text uses the shared 16-point
default on both hosts. Configuration changes are applied only when
their values change, so state reconciliation preserves the focused field and
its keyboard; UIKit text inputs retain their dynamic accessibility value unless
an explicit `accessibilityValue` prop overrides it, and removing that prop
restores UIKit's live value. The host also restores the first responder around synchronous
native event callbacks and after a native tree reconciliation on the main UI
thread. The host keeps a weak anchor to the last focused field so a control
callback restores focus after dispatch and schedules a short delayed main-queue
handoff after UIKit finishes the touch, even if UIKit temporarily clears first
responder status while dispatching the event. `FlatList` supports `onEndReached`.
`ScrollView` and `FlatList` emit the scroll callbacks described above, accept
`bounces`, `alwaysBounceVertical`, and `alwaysBounceHorizontal` to control the
platform overscroll effect, and accept
`keyboardDismissMode="on-drag"` or `"interactive"`; omitting it keeps the
keyboard open while scrolling.

Text input hints use opaque `#666666` in light appearance and `#a6a6a6` in
dark appearance on both hosts. Use `placeholderTextColor` when a custom input
surface needs different ink. Removing it restores the current appearance's
hint color. Removing `selectionColor` restores the system selection color.
Removing `accessibilityState.disabled` restores interaction for retained links
and generic pressable containers.

Changing a keyed `TextInput` between single-line and `multiline` mode recreates
the platform control when its native class or mode is incompatible, while the
reconciler carries forward the current draft value.

Android handles `uiMode` changes in place: the active native document is
reconciled against the new DayNight resources, so theme-default text colors,
safe-area insets, and focused input state survive a light/dark transition.
On iOS, `traitCollectionDidChange` performs the same reconciliation so system
label/tint colors and native accessibility traits follow the new appearance.

`accessibilityLabel`, `accessibilityHint`, `accessibilityValue`,
`accessibilityState`, and `accessibilityRole` map to native accessibility
metadata and traits. The portable roles include `button`, `image`, `header`,
`link`, `search`, `none`, `adjustable`, `checkbox`, `combobox`, `menu`,
`menuitem`, `progressbar`, `radio`, `radiogroup`, `scrollbar`, `spinbutton`,
`switch`, `tab`, `tablist`, `timer`, `toolbar`, `list`, `menubar`, `summary`,
`alert`, and `group`; unknown roles retain the platform control's native class.
`accessibilityState` supports `disabled`, `selected`, and `checked`.

A `View` with an `accessibilityLabel` and only text or pictures inside is one
stop for a screen reader, and the label stands in for what it holds. A
labelled `View` that holds a control is a named group instead: the reader is
told the name and still reaches each button, link and field inside. A view
that is itself pressed stays one stop. `accessibilityRole="group"` makes any
view a group, named when it has a label.

A visible blocking `Modal` contains screen-reader navigation: UIKit marks it
modal, while Android hides the sibling content behind the top blocking modal
from TalkBack. Hiding it or changing it to `nonModal` restores the surrounding
content's authored accessibility roles. Non-modal overlays above it stay
accessible; presented UIKit sheets retain containment too.
The bars around the screen go behind a blocking `Modal` as well, on both
hosts, since a Modal that is not a sheet is drawn inside its screen: the
navigation bar and the tab bar are dimmed with the screen (not for a
`transparent` Modal), take no touch, no tab swipe and no back-swipe, are hidden
from VoiceOver and TalkBack, and the floating tab actions are not drawn while
it is up. System Back still closes the Modal. A `pageSheet` or `formSheet` is
presented over everything by UIKit already.
`accessibilityLanguage` accepts a BCP 47 language tag such as `de-DE`, choosing
the voice for that node without changing the app's locale. Android exposes the
language through text locales and speech spans for text, labels and hints.
Removing the prop restores the system's language.

Native screens can request a spoken status without moving focus:

```ts
await craft.accessibility.announce('Message sent', { polite: true })
```

`polite` defaults to `true`. On iOS, polite messages queue behind current
speech; `false` requests interruptible immediate speech. Android sends a native
announcement event; the accessibility service controls whether and when it is
spoken, so `polite` cannot guarantee Android queue priority. Resolution means
the host accepted the request, not that a screen reader spoke it. Empty text
or malformed options reject with `INVALID_ARGUMENT`. Keep meaningful labels
and state on controls: an announcement does not replace those semantics.

These fields are part of the exported `BaseProps`/`TextInputProps` types, so a
shared screen can keep its accessibility and keyboard contract type-safe before
it is compiled for either native host.

`craft.navigation.push`, `replace`, and `back` use the platform navigation
stack. A pushed route receives `craft.route.params`; `craft.navigation.open`
also accepts an optional second `props` object for a structured handoff. The
host keeps it in `craft.route.props`, separate from path/query params, so a
prop named `id` cannot overwrite a route parameter. Props are delivered with
the initial route and replaced when an existing route is opened again; they
are dropped with that route. Returning to an earlier
route reveals its existing native tree and JavaScript state. Native events are
delivered only to the top route, and route teardown removes its subscriptions
and cancels its in-flight requests. On iOS, a back-swipe that starts on a
horizontal `ScrollView` that can still scroll back (a pager past its first
page, a scrolled carousel or chart) is that scroll view's, from the edge too:
the pager goes back a page. At its first page there is nothing to scroll back
to, and the swipe goes back as usual. A custom horizontal gesture can opt out
of iOS 26's content-wide back-swipe with
`craft.navigation.setOptions({ contentSwipeBack: false })`; the edge-only back
gesture remains available. `swipeBack: false` turns off both, for a screen
whose own Back steps through it (a tour's questions). A screen that should
keep back navigation but own the tab gesture can independently set
`craft.navigation.setOptions({ tabSwipeEnabled: false })`.

`rightButtons` may contain SF Symbol, title, account, and badge buttons. On
iOS, account-style buttons are independent 44-point custom bar items with
their own circular material surface; they opt out of iOS 26's shared bar-item
platter so adjacent buttons cannot merge into one oversized background.

A symbol or title button may carry a `menu` of up to twelve choices, each with
an `id`, a `title` and optionally a `symbol`, `disabled` or `destructive`. The
button then opens a native menu (a `UIMenu` on iOS, a popup on Android) and a
choice is reported as a press of that choice's id.

A chart's `inspection` reading can always be put away: tapping pins the
nearest reading and tapping it again closes it, a touch that starts anywhere
off the chart closes it, and a drag or a hold shows readings only while the
finger is down.

A screen can update one tab without replacing the bar or its navigation stacks.
The iOS and Android shells accept a live `title`, `iconTint`, and `iconPulse`:

```js
craft.navigation.setOptions({
  tabItem: {
    id: '/health',
    title: '123 bpm',
    iconText: null,
    iconTint: '#ff3b30',
    iconPulse: true,
    accessibilityLabel: 'Health, live heart rate, 123 bpm',
  },
})
```

The tab keeps its stable test identifier, `craft-tab-` followed by its id, even
when its caption or accessibility label changes. The configured symbol stays
in place. `iconText` is a separate optional icon
replacement; clear it when showing the symbol. A null `title` restores the
configured caption, a null `iconTint` restores the normal selected/unselected
color, and `iconPulse: false` stops the effect. Pulsing is subtle, stops while
the app is inactive, and honors Reduce Motion on iOS and disabled system
animations on Android. iOS 16 shows a static icon; iOS 17 and later use the
system symbol pulse. Changing the caption does not restart the animation.

Native and hybrid iOS route shells use `UITabBarController`. UIKit owns tab
selection, badge sizing, accessibility and scroll-edge presentation. Tabs stay
expanded while scrolling. On iOS 26, the standard action uses `UITabAccessory`
above the bar. Older iOS versions keep the action above the system tab bar.
Titles, selected symbols, icon tints, text icons and account photos remain
supported. Repeating `iconPulse`/`selectedIconPulse` and custom
`tabBar.selection` shapes/colors do not override this system control; they
still apply to the legacy web-only chrome and Android where supported.
The system indicator follows committed selection rather than Craft's
fractional swipe preview. Native route stacks and swipe cancellation are
retained. This migration does not change the web-only shell.

`tabAccessory` adds one destination button beside the tab pill without adding
it to any tab stack or to the tab-swipe order. Give it an app-local path,
title, and symbol; an optional badge and accessibility label are shared across
the iOS, Android, and browser hosts:

```js
craft.navigation.setOptions({
  tabAccessory: {
    path: '/messages',
    title: 'Messages',
    symbol: 'bubble.left',
    badge: '3',
  },
})
// Remove it when the destination is no longer relevant.
craft.navigation.setOptions({ tabAccessory: null })
```

Add `presentation: 'cover'` to the accessory, or to one of its `companions`,
and a tap opens its path as a cover instead of pushing it: the screen slides
up over everything, the tab bar and the floating actions included, as the
first screen of a navigation stack of its own.

```ts
craft.navigation.setOptions({
  tabAccessory: { path: '/messages', title: 'Messages', symbol: 'message', presentation: 'cover' },
})
```

- Its first screen has a close button where Back would be (a cross; the
  screen's own `backButton` symbol if it sets one). The button, the system's
  Back and `craft.navigation.back()` there all close the cover, and the screen
  underneath is as it was left.
- A path opened from inside the cover pushes inside it, with the usual Back.
- One cover at a time: the same path asked for again is the cover already
  up, and any other path opens inside it.
- Opening a tab closes the cover and shows the tab.
- A path opened without the option (a notification, a link) is pushed as
  before, onto the cover if one is up.

The same key travels with `NAVIGATE_OPEN` (`{ path, props, presentation }`),
so a script bridge that forwards it can ask for a cover from
`craft.navigation.open`.

On the iOS native/hybrid route shell, add `iconOnly: true` for a 48-point
circular trailing action with an overlaid badge. Its title and badge remain
available to VoiceOver. This compact presentation bypasses `UITabAccessory`,
including on iOS 26, and floats above the bar without increasing the native
bottom safe area or the hybrid page's `--craft-tab-bar-height`. A native
screen's vertical `ScrollView`, `SectionList` or `FlatList` that the action
reaches into is given that much room at its end, so its last row can be
scrolled clear of it; see the group below. A web page is told how far the
action reaches up into it, as `--craft-floating-actions-height` on its root
element and the `craftFloatingActionsLayout` event (`{ height, frame }`), apart
from `--craft-tab-bar-height`; pad its end with
`max(var(--craft-tab-bar-height, 0px), var(--craft-floating-actions-height, 0px))`.
Anything that does not scroll is given no room by the host, but a native
screen's script hears the same `craftFloatingActionsLayout` window event
(`{ height, frame }`, in the screen's points; `frame` is null and `height` 0
once nothing floats over it), sent when it changes, so a fixed control can be
moved out from under the action.
Omitting `iconOnly` retains the standard accessory presentation and spacing.
The `@stacksjs/stx/native` navigation/chrome types carry the same `iconOnly`
option; no separate compiler or compact-accessory prop is needed.

For a Maps-style group of floating actions, set `layout: 'vertical'` (or
`'horizontal'`). This implies `iconOnly` and joins the icons in one material
capsule, above the trailing edge of the tab bar. Companions appear first,
then the primary action; omitting `layout` keeps the separate-button style.
The group is one control, as the map controls in Maps are. On iOS 26 it is a
single capsule of interactive Liquid Glass that holds its actions: the glass
lights the action being pressed, keeps each symbol legible over whatever
scrolls beneath, and is shaped by the system, so its rim and shadow are never
clipped. Nothing divides the actions; pass filled symbols (`map.fill`,
`message.fill`) for the weight Maps uses. Before iOS 26 the capsule is the tab
bar's thin material with a hairline. Android uses a native elevated surface,
and the STX browser host the same layout and accessible actions.
The group is 48 points across. As in Maps, its first and last symbols sit at
the centres of the capsule's round ends and symbols are 55 points apart, so
two actions make a 48 by 103 point control; every point of it belongs to the
nearest action. On iOS a symbol is 15 points at medium weight, which leaves
the room around it that the symbols in Maps have. Grouping does not
shrink the tabs or reserve a full-width content inset. A single action
remains a circle, with a 22-point symbol.

The group floats over the trailing end of whatever scrolls behind it, and
content still scrolls behind it. So that the end of a screen is not left under
it, each vertical `ScrollView`, `SectionList` and `FlatList` whose bottom edge
reaches into the group is given room at its end equal to how far the group
reaches into it: for a scroll view that runs to the tab bar, the group's
length plus its lift above the bar (113 points for two actions in a vertical
group on iOS, 108 dp on Android), less what the safe area already keeps clear
above a floating tab bar. The room is added to a list's own
`contentContainerStyle` padding and goes when the group does. A scroll view
that ends above the group gets none, and neither does one that is not behind
it (a scroll view in a sheet presented over the tabs on iOS, or a list or
scroll view inside another that scrolls the same way, which the outer one
brings clear); the viewport, the safe area and the web
inset are unchanged, so nothing that does not scroll moves. An app that padded
its screens by hand for the group can drop that padding to the small gap it
wants above it. Rows still pass behind the group mid-scroll: keep a row's
trailing control clear of the last 70 points of width if that matters.

An action is drawn in the app's tint, filled where its symbol has a fill, and
announced as selected while it is on: when the screen at its `path` is
showing, or when it carries `selected: true` (a mode it switched, as Maps'
location arrow turns blue while tracking). Off, it is the label colour. From STX, `<FloatingActions>` declares the group in a
screen's markup and `floatingActions()` builds it for `setChrome`.

```ts
craft.navigation.setChrome({
  tabAccessory: {
    path: '/messages', title: 'Messages', symbol: 'bubble.left', badge: '3',
    layout: 'vertical',
    companions: [{
      path: '/add', title: 'Add', symbol: 'plus',
      menu: [
        { path: '/habits/new', title: 'Habit', symbol: 'checkmark.circle' },
        { path: '/nutrition', title: 'Nutrition', symbol: 'fork.knife' },
        { path: '/workouts/new', title: 'Workout', symbol: 'dumbbell' },
      ],
    }],
  },
})
```

The Add popup anchors to its own button. Messages, unread badges, menu
dismissal and VoiceOver/TalkBack remain independent of the group material.
Requires a Craft host with grouped-accessory support and the matching STX
`NativeTabAccessory` type; it is native chrome, not an embedded web control.

Paths must begin with one `/` and are handled by the app's native route
resolver. The button is cleared when a pushed screen goes away, so a
destination cannot remain over another route. The browser native renderer
uses the same shape and navigates through its platform adapter.

Both maintained native hosts expose the same tab-swipe contract. In a hybrid
app, the iOS shell's gesture also covers the WebView. Pass
`swipeEnabled: false` to `craft.tabBar.set` when the page owns a horizontal
gesture of its own; native screens can still opt out independently with
`tabSwipeEnabled`.

A screen that closes rather than goes back (an inbox opened over the app)
can draw its Back as its own symbol on both hosts:

```ts
craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close' } })
```

It takes the chevron's place and is still the bar's back button: it shows only
where Back would, a tap does what `craft.navigation.back()` does, the
back-swipe is unchanged, and `leftButtons` still sit beside it. `null`
restores the chevron. `symbol` is an SF Symbol name; Android draws the app's
own icon for it, or its close mark for an `xmark`, and a symbol a host has
nothing for leaves the chevron, so a screen is never left with no way back.
`accessibilityLabel` defaults to "Close" for an `xmark` and "Back" otherwise.
It is drawn in the bar's tint; `variant: 'neutral'` draws it in the label
colour and `color` in a hex colour of its own, as on a header button.

Both native hosts also accept `backgroundColor` in
`craft.navigation.setOptions`. It paints the screen behind its native content;
passing `null` or omitting the option follows the app's light/dark background
resource, while an explicit colour remains the screen's requested fill.

On Android 15 and newer, three-button navigation keeps a system-themed
background only inside its tappable inset so every native button remains
readable, including over a black timer screen. This follows the device's
appearance even when the app chooses a different local theme. The screen and
status inset keep the requested fill; gesture navigation remains edge to edge.

On iOS, a native screen can opt into an opaque navigation bar that uses its
screen background, including the light/dark variant from `craft.config.json`:

```js
craft.navigation.setOptions({ navigationBarSolid: true })
```

This applies to both standard and large-title bars, and remains in place while
the screen is pushed, popped, or revealed by a tab swipe. The default remains
UIKit's translucent material; pass `navigationBarSolid: false` to restore it.
The host reapplies the dynamic app background when the system switches between
Light and Dark mode, so the bar does not need to be set again.

A screen's content stays inside the safe area. To colour the strips under the
status bar and the home indicator too, such as a black full-screen timer with
the bar hidden, set `craft.navigation.setOptions({ hidden: true,
backgroundColor: '#000000' })`; `backgroundColor: null` gives the app's colour
back. A screen whose first view is its `ScrollView` runs edge to edge under the
bar, as a large-title screen does: its content scrolls up under the bar
behind iOS's scroll edge effect, and on down under the floating tab bar.
On iOS, the first visible, enabled vertical `ScrollView` or `FlatList` that
fills the screen's bottom extends its viewport behind a visible tab bar. It
can sit inside positioning/screen wrappers or below a fixed header. Empty or
hidden siblings do not prevent bottom clearance, and scrollers inside modals
are excluded. Navigation-title tracking keeps its separate leading-scroll
rules. UIKit adds the bar and standard accessory clearance to the adjusted
content/scroll-indicator insets
once, so the background reaches the bottom while the last row can scroll clear
of the bar. Do not add the tab bar's height again in `contentContainerStyle`.
This updates when the bar or accessory changes; keyboard overlap excludes any
clearance already supplied by UIKit. Plain screens, sheets, bounded
scrollers and screens with a fixed footer keep their safe-area bottom; an
explicit root `SafeAreaView` retains its existing edge handling.

On iOS 26, content extends beneath the navigation bar and floating tab bar,
behind and beyond the floating button groups. Craft uses UIKit's soft
top scroll-edge effect to separate the status bar and navigation title from
scrolled content, rather than leaving them over sharp text or adding an opaque
bar. The bottom full-width wash stays hidden behind a visible floating tab bar;
the tab pill retains its own material. Buttons and bars keep their size and
position. This also works with nested wrappers and empty leading placeholders. An explicit
`navigationBarSolid: true` still requests an opaque navigation region;
`navigationBarSolid: false` returns to the soft top effect. These
settings do not remove safe-area clearance or change the chrome's layout.
After upgrading Craft, regenerate the iOS shell before rebuilding: existing
generated Swift sources do not change just because the package version changed.

### Text field suggestions

A one-line `TextInput` with `suggestions` shows them in a list anchored under the
field on macOS, iOS and Android: an array of `{ id, title, subtitle?, icon? }`
(`TextInputSuggestion`; a number `id` is reported as its text, and `icon` is an SF
Symbol name, mapped to the bundled icon of that name on Android). Setting the prop,
even to an empty array, turns the list on; the screen supplies the rows, usually from
`onChangeText`, and nothing is fetched by the host.

```html
<TextInput :value="query" placeholder="Address"
  :suggestions="results" :suggestionsLoading="searching" suggestionsEmptyText="No matches"
  @input="search" @suggestion-select="pick" @suggestions-dismiss="results = []" />
```

| | macOS | iOS | Android |
|---|---|---|---|
| List | child window of the field's window | view on the screen, above the content | `ListPopupWindow` anchored to the field |
| Follows the field | window resize and move, enclosing scroll views | enclosing scroll views, layout, keyboard | scroll and layout of the field |
| Keyboard | arrows, Return, Escape | hardware arrows, Return, Escape | hardware arrows, Enter, Escape |

The list sits below the field (above it when there is no room below, the keyboard
counted), is as wide as the field and no narrower than 220 (macOS) or 260 points,
and grows with its rows up to `suggestionsMaxHeight` (320). The field keeps focus
and the keyboard throughout. `onSuggestionHighlight({ id, index })` reports the
highlight, which wraps through "nothing highlighted"; `onSuggestionSelect({ id,
index, title })` reports a tap, click or Return on a row and closes the list;
`onSuggestionsDismiss()` reports Escape, leaving the field, or the system closing
it (a tap outside on Android). A picked or dismissed list stays closed until the
next edit or focus, so a screen that writes the picked title back into `value`
does not reopen it. Return with nothing highlighted still fires
`onSubmitEditing`. `suggestionsLoading` shows a "Searching…" row while there are
no rows; `suggestionsEmptyText` is shown for an empty result once something has
been typed, and without it an empty list hides. VoiceOver and TalkBack hear the
number of results when it changes and the highlighted row as it moves; rows are
labelled with their title and subtitle and their position. A field without
`suggestions` is unchanged, and on macOS its arrows and Tab still reach
`onKeyPress` for a screen that draws its own list.

## An all-native iOS app: paths, tabs and an app script

On its own, `renderer: "native"` is one screen and the stack it pushes. Add
`nativeScreens` (and, optionally, `tabs`) and the app gets the same shell a
hybrid app has (tab stacks, path routing, deep links) with no web view at
all: no `WKWebView` is ever created.

```json
{
  "renderer": "native",
  "devServerURL": "https://hq.training/m",
  "nativeScreens": {
    "/m": "Today",
    "/m/calendar": "Calendar",
    "/m/workout/:id": "Workout"
  },
  "tabs": [
    { "id": "/m", "title": "Today", "symbol": "sun.max" },
    { "id": "/m/calendar", "title": "Calendar", "symbol": "calendar" }
  ],
  "nativeBundle": "./native-screen.js",
  "nativeApp": "__app"
}
```

- `devServerURL` is the app's site. Its path is the path the app starts on
  (`/` without one), and the bundle reads it as `__stxNativeBridge.appURL`.
- Every tab id and the start path must be drawn by a native screen; `init` and
  `build` refuse the config otherwise, because there is no web view to fall
  back to.
- `craft.navigation.open(path, props?)` opens a tab (switching to it), a native screen
  (pushed onto the visible tab, or popped back to if it is already in the
  stack), or, for a path no screen draws, the in-app browser
  (`SFSafariViewController`) at that path on the site's origin. A full `http(s)`
  address on the site's host is treated as its path; one on any other host
  opens in the in-app browser. With no `devServerURL`, a path no screen draws
  is logged and ignored.
- A deep link to a native path opens its screen in the tab that owns it. A
  universal link to the site's host that no screen draws opens in the in-app
  browser. Anything else reaches the screens as `DEEP_LINK`. A link that
  launched the app waits for the shell. A link is described whatever its
  sender wrote: `query` keeps percent-encoding (preserving encoded `&` and `=`
  delimiters), `queryParams` gives the decoded first value of a parameter named
  more than once on both native screens and the page bridge, and a link written
  without `//` (`myapp:open?x=1`) has its path and parameters read the same way
  on both hosts.
- Tab taps and completed left/right swipes switch stacks natively. In a hybrid
  app the gesture works over both native screens and the WebView; the page can
  disable it with `craft.tabBar.set(tabs, { swipeEnabled: false })`. A swipe
  switches tabs only on a tab's first screen (deeper, a swipe to the right is
  Back) and not while a screen has put the tab bar away (`tabBarHidden`). Swipes
  yield to a horizontal native scroll view or a screen that sets
  `contentSwipeBack: false` or `tabSwipeEnabled: false`; the tab bar provides selection feedback when a
  swipe changes tabs. A screen that throws before its first frame
  keeps its own error, since there is no page to stand in for it.
- GPS (fixes, watches, the background route recorder and its relaunch
  restore) and Apple Music work here too: the app holds the web view's service
  coordinator without a web view, so `geolocation` and `music` are among the
  capabilities whenever `enableGeolocation` / `enableAppleMusic` are set. The
  single-screen native app (no `nativeScreens`) gets them as well.

### Generated project customization

Generated native sources are owned by Craft and may be replaced on the next
build. Use typed configuration for common chrome changes, and declare a hook
only for app-owned source changes that Craft does not model yet:

```json
{
  "tabBar": {
    "selection": { "cornerRadius": 8, "color": "#123456" }
  },
  "postGenerate": {
    "command": "bun",
    "args": ["run", "scripts/customize-native.ts"]
  }
}
```

The `tabBar.selection` option is shared by the iOS and Android builders. Its
`cornerRadius` is in points on iOS and dp on Android; `color` is `#RRGGBB`.
It styles Android and the legacy web-only iOS chrome. Native and hybrid iOS
route shells use the system tab indicator and do not override its shape or
fill. Omitted values preserve each host's default selection appearance.

`postGenerate` runs after `craft ios build` or `craft android build` generates
the native project. The command runs with the generated project as its working
directory and is launched directly from `command` plus `args` (no shell
interpolation). Craft provides `CRAFT_PROJECT_ROOT`, `CRAFT_PLATFORM`, and
`CRAFT_GENERATE_PHASE=build`. Missing executables, malformed options, and
non-zero exits fail the build and include the hook's stderr, so a source patch
cannot silently stop applying after a template change.

### iOS home-screen quick actions

Native iOS screens and the `nativeApp` script expose `craft.shortcuts.set(items)`
and `craft.shortcuts.clear()` through the `shortcuts` capability. They update
the app-wide UIKit long-press menu without a WebView. `set` replaces the entire
dynamic menu and resolves `{ count }`; `clear` removes it and resolves `true`.

```ts
await craft.shortcuts.set([
  { type: 'saved', title: 'Saved trails', iconName: 'heart.fill' },
  { type: 'record', title: 'Record a trail', subtitle: 'Start recording' },
])
```

Provide at most four items, each with a unique, non-empty `type` and non-empty
`title`. Optional `subtitle` and `iconName` must be strings. Optional `userInfo`
is an object containing property-list-compatible JSON values (strings, finite
numbers, booleans, arrays and nested objects; no `null`). Invalid input rejects
with `INVALID_ARGUMENT` before changing the previous menu. UIKit decides how
many actions it displays. A disposed screen's queued request cannot replace
another screen's menu; once applied, actions outlive the registering screen.

Configured `appShortcuts` still seed the menu at launch and generate App Intents;
dynamic `set`/`clear` does not add or remove Siri/Spotlight intents. A later cold
launch reapplies configured shortcuts. Registration is best owned by `nativeApp`
when it depends on the signed-in account.

Activation uses the existing `craftShortcut` app event with `{ type }`, including
taps queued before the app script is ready. Handle it in the app script and run
the usual sign-in/authorization checks before navigating. Registration does not
automatically navigate, and `userInfo` is not added to the activation payload.
The page's `onShortcut` helper is not a new native-screen event subscription.

This capability is implemented by the iOS native host; it does not claim an
Android native implementation. Cross-platform callers should check the host's
advertised capabilities and report unsupported on hosts without `shortcuts`.

### iOS animation frames

Native iOS `requestAnimationFrame` callbacks receive the display link's
monotonic timestamp in milliseconds relative to the screen controller's
creation. The host captures this before queuing background JavaScript work;
changing `Date.now` or `performance.now` does not change frame timestamps.
Ticks before the controller's time origin, non-finite values, and duplicate or
backward times leave the pending callbacks waiting for a valid display tick;
they are not clamped to zero or replaced with synthetic time increments.
Accepted timestamps strictly increase between frames (the first can be zero).
Callbacks in the same frame receive the same timestamp. A frame requested while
hidden waits until shown, but elapsed time includes that hidden interval: this is not a
paused simulation clock, and games should apply their own resume/delta policy.

`cancelAnimationFrame` also cancels a callback that has already been selected
for the current frame but has not started yet. Callbacks requested from inside
a frame run on a subsequent display frame; throwing callbacks do not prevent
the other callbacks from running. These guarantees apply in both main-thread
and background-thread script modes.

Closing a screen invalidates display-frame delivery still waiting on its
background script queue. Delivery already admitted on that queue is not
preempted; disposal prevents later queued batches from entering the script.

On Android a screen's callbacks receive milliseconds from that screen's first
delivered frame, so its first is `0`. The app script started with no activity,
for a background refresh or a silent push, counts from its own first frame the
same way; nothing is drawn there, so its frames come about ten a second.

### iOS render surfaces

A `RenderSurface` is a box that shared TypeScript draws into, frame by frame,
with no WebView (#578). The host draws it with Metal; a frame is a pixel
upload, the CPU graphics core's `0xAARRGGBB` words, not a GPU command stream.

```ts
// <RenderSurface surface="map" filter="nearest" style="flex: 1" @ready="start" />
const frame = new Uint32Array(width * height) // 0xAARRGGBB, row by row
requestAnimationFrame(function draw() {
  paint(frame)
  craft.renderSurface.present('map', frame, width, height)
  requestAnimationFrame(draw)
})
```

- **Props.** `surface` is the name a script addresses it by, unique on the
  screen; a second live surface of a name already taken sends `onError` with
  `DUPLICATE` and stays blank while the first keeps drawing. `filter` is
  `nearest` (the default, for pixel art) or `linear`; `opaque` defaults to
  `true` (a surface that is not opaque takes premultiplied alpha).
- **Size.** The box takes its size from layout like any view. A frame of any
  size up to 8192 pixels a side is scaled to the box's pixels with the filter,
  so a resize crossing a frame never drops it, and a game can draw below the
  display's resolution.
- **`craft.renderSurface.present(surface, pixels, width, height)`** is the
  host's own function, not a message: the words of the `Uint32Array` (a
  `subarray` view included) are copied once, where the script runs. The last
  frame given before the next display frame is the one shown. It answers `true`
  when the surface took the frame and `false` while it is not ready yet or is
  lost. It throws `TypeError` for anything but a `Uint32Array` of exactly
  `width × height` words, whole sizes from 1 to 8192 and a name; an Error with
  `code: 'NOT_FOUND'` for a name no surface on the screen holds (before its
  mount, and from its removal on); and `code: 'UNAVAILABLE'` on a host without
  the capability.
- **Events.** `onReady` the first time the box has a size in a window, then
  `onResize` on each change, both `{ width, height, scale, pixelWidth,
  pixelHeight }`. `onLost` (`{ reason: 'background' }`) when the app goes to the
  background and `onRestored` (the metrics again) when it returns; nothing is
  kept across a loss, so draw again. `onError` with `UNAVAILABLE` or
  `DUPLICATE`. There is no destroy event: the script removed the node, and from
  then on `present` throws `NOT_FOUND`; a new mount of the same name is a new
  surface with its own `onReady`.
- **Capability.** `renderSurface` is in the bridge's `capabilities` only on a
  device with a Metal GPU. Without it the node still mounts, draws nothing and
  sends `onError` with `UNAVAILABLE`.

Android has no `RenderSurface` yet (#393).

### The app script (`nativeApp`)

`nativeApp` names a bundle route that has no screen (Stacks names it `__app`).
It runs once for the app's whole life, in its own JavaScriptCore context,
beside the screens, in a hybrid app or a native one. It is loaded after the
first screen's first frame is committed, so it never delays it. If background
work (a silent push or a background refresh) is waiting for it, it is loaded
at once instead, because a launch in the background draws no frame. Otherwise
it is loaded 1.5 seconds after launch at the latest.

- It gets every `APP_STATE`, not only while on top of a stack, and no
  `DEEP_LINK`.
- The app's events go to it instead of to the page, as the bridge message
  `CRAFT_EVENT { event, detail }`, which the stx runtime dispatches as a
  `CustomEvent` on the script's global: `craftNotificationResponse`,
  `craftNotificationReceived`, `craftSilentPush`, `craftBackgroundRefresh`,
  `craftShortcut` and `craftSiriShortcut`. Events that arrive before it has run
  its bundle (a notification tap that launched the app) are held and delivered
  in order once it has. Without an app script they go to the page as before;
  an all-native app with neither logs and drops them, and answers any
  background work at once.
- `craft.navigation.open(path, props?)` opens in the shell as above, so
  `craft.navigation.open('/m/workout/5', { workout })` opens that screen in the
  visible tab and makes the structured value available as `craft.route.props`.
  and a tab path switches tabs. Opens made before the shell exists are held
  for it. `push`, `replace`, `back`, `popToRoot`, `setOptions` and
  `tabBarHidden` do nothing: it has no stack and no bar.
- A failure while loading is logged; nothing falls back.
- It answers background work with `craft.background.complete(ok, id?)`: the
  `Background.complete` capability with args `[ok, id?]` (no id finishes
  everything pending). The `background` capability is present when
  `backgroundRefresh.enabled` or `enablePushNotifications` is set. The `id`
  comes in the `craftSilentPush` / `craftBackgroundRefresh` detail; iOS is
  answered by itself after 25 seconds.

```js
addEventListener('craftNotificationResponse', (event) => {
  if (event.detail.path) craft.navigation.open(event.detail.path)
})
addEventListener('craftSilentPush', async (event) => {
  const ok = await sync().then(() => true, () => false)
  craft.background.complete(ok, event.detail.id)
})
```

### What every screen knows of the app

`__stxNativeBridge` carries `appURL` (the `devServerURL`, or `""`),
`appVersion` (`CFBundleShortVersionString`), `appBuild`
(`CFBundleVersion`) and `sessionTokenKey` (the config's, or `auth.token`),
beside `platform`, `capabilities`, `initialAppState` and `colorScheme`.

### The signed-in account

`craft.session.token()` (sync) reads the sign-in token under `sessionTokenKey`;
`craft.session.onChange((token, previous) => ...)` hears each change of it,
whoever made it: this screen, another screen, the app script, a sign-out's
`secureStorage.clear()`, or the page's own sign-in through a `shareStorage`
key. Each change also reaches every screen as
`SESSION_CHANGED { key, token, previous }`, after secure storage holds the new
token. Like the snapshot functions, the host's `craft.session` survives the
runtime assigning its own. See the [Session API](../api/mobile/session.md).

```js
let account = craft.session.token()
craft.session.onChange((token) => {
  if (token === account) return
  account = token
  resetScreen()
})
```

### App updates (macOS)

On the AppKit host, `craft.updater` updates an app people download: `status()`
(sync), `check()`, `install()`, `relaunch()` and `onChange(callback)`, around an
`UpdateStatus` whose `state` runs `idle`, `checking`, `current`, `available`,
`downloading`, `installing`, `installed`, or `error`. The host installs it
itself, like `craft.session`, and it is there in every build: a Mac App Store
build, or an app with no `updates` in its `craft-app.json`, answers
`state: 'unavailable', selfUpdating: false` with a `reason`. Each change also
reaches every window as `CRAFT_EVENT` `craftUpdaterChange`. The feed, the
checks an update has to pass and the build flag are in the
[macOS host's README](../../packages/macos/README.md#in-app-updates-craftupdater).

```js
const stop = craft.updater.onChange((status) => {
  if (status.state === 'available') offer(status.version, status.notes)
  if (status.state === 'downloading') showProgress(status.progress)
  if (status.state === 'installed') askToRelaunch(() => craft.updater.relaunch())
  if (status.state === 'error') show(status.error)
})
if (craft.updater.status().state === 'available') await craft.updater.install()
```

### Snapshots

`craft.snapshots.get(name)` (sync) and `craft.snapshots.set(name, value)` (a
promise) read and write `Application Support/craft-snapshots/<name>.json`, the
same files a hybrid page's snapshots use. `craft.snapshots.clear(keep?)` (a
promise) deletes every snapshot except the names in the optional `keep` array,
for a sign-out: `await craft.snapshots.clear(['app'])`. Every removal reaches
every screen as `SNAPSHOT_CHANGED`. The host functions survive the runtime
assigning its own `craft.snapshots` object; a key the runtime defines itself
wins.

On iOS, valid snapshot writes are admitted and queued under one lock, then
written atomically on a serial queue. Concurrent callers have no promised
caller-start order; admission order determines disk writes and completion
delivery. Once all writes settle, the cached value and the value recovered
from disk agree. A read before completion can see a pending value and is not
confirmation that it was persisted. Await `set` before treating a save as
complete. This is not a guarantee of survival through device power loss.

The maintained iOS recovery fixture queues 32 public `craft.snapshots.set`
calls, checks their completion order, saves again on the real background
lifecycle event, then terminates and relaunches the app. It validates the full
64-KiB payload from a new process and verifies that an acknowledged deletion
also survives relaunch. Run it on an owned, booted simulator with:

```sh
CRAFT_NATIVE_RENDER_SIMULATOR=<simulator-uuid> \
CRAFT_ONLY_TESTING=NativeRenderUITests/NativeRenderUITests/testCheckpointBurstBackgroundSaveAndDeletionSurviveProcessRelaunch \
CRAFT_NATIVE_RENDER_RESULT=/tmp/checkpoint-recovery.xcresult \
bun packages/ios/scripts/test-native-render.ts
```

That test checks acknowledged-save recovery and background handling. A separate
simulator test, `testCheckpointInterruptedBeforeAtomicReplacementPreservesPreviousAndCanRetry`
in the same UI test class, interposes Foundation's actual file replacement in
the generated test app only. It pauses the snapshot worker before rename,
validates the complete staged 256-KiB payload and unchanged previous checkpoint,
then terminates the app while the write is still in flight. A new process must
recover the previous complete value; a subsequent save must also survive another
relaunch. The production writer is unchanged, and neither the interposer nor its
control screen is included in shipped hosts. A missing interception fails the
test rather than silently substituting an acknowledged-save relaunch.

These fixtures do not establish OS eviction under memory pressure or device
power-loss durability. The native unit suite separately exercises concurrent
writers, failed-write preservation/retry, and disposal.

Android has a maintained [checkpoint interruption fixture](../../packages/android/fixtures/checkpoint-interruption/README.md)
using the same public native-screen snapshot promises and unchanged generated
backend. Its debug-only preload holds the real worker immediately before atomic
replacement. The runner requires complete staged and previous payloads, a pending
acknowledgement with responsive native controls, process termination, recovery of
the previous checkpoint in a fresh process, and persistent acknowledged retry.
A pass-through negative control distinguishes that boundary from ordinary
save/reload. Android's stock WebView provider supplies the JavaScriptSandbox
script engine; the fixture UI is native Android controls, without a WebView.
The required Mobile E2E `android-checkpoints` job retains original execution and
failure artifacts. Its local arm64 evidence does not establish hosted x86_64
acceptance or the remainder of the checkpoint matrix.

## Capability bridge

The generated iOS and Android hosts advertise a versioned capability bridge on
`globalThis.__stxNativeBridge`:

```ts
globalThis.craft.platform // 'ios' or 'android'
globalThis.craft.capabilityProtocolVersion // 1
globalThis.craft.capabilities.storage // true when enabled
globalThis.craft.capabilities.secureStorage // true when enabled
globalThis.craft.capabilities.biometric // true when enabled
```

The shared asynchronous surface is:

```ts
await craft.storage.set('profile', { name: 'Ada' })
const profile = await craft.storage.get('profile')
await craft.db.execute('CREATE TABLE IF NOT EXISTS notes (text TEXT)')
const notes = await craft.db.query('SELECT text FROM notes')
await craft.db.beginTransaction()
await craft.db.commit() // or await craft.db.rollback()

const stopState = craft.lifecycle.onStateChange((state) => console.log(state))
const state = craft.lifecycle.getState() // synchronous current state
const initial = await craft.deepLinks.getInitialURL()
const stopLinks = craft.deepLinks.onLink((link) => console.log(link.url))
const id = await craft.notifications.schedule({ title: 'Reminder', delay: 60_000 })
await craft.notifications.cancel(id)

// null when the picker is dismissed. On iOS that includes a picker that goes
// because the sheet it opened over was closed; one that could not be shown at
// all rejects with PICKER_ERROR. Neither keeps later picks from opening.
const photo = await craft.files.pickImage({ source: 'library' })
const attachments = await craft.files.pickFile({
  contentTypes: ['application/pdf', 'csv', 'gpx', 'fit'],
  maxSelections: 4,
  maxBytes: 20 * 1024 * 1024,
}) // [{ path, name, type, size }], or [] when dismissed
const form = new FormData()
form.append('photo', photo)
const upload = await fetch('https://api.example.com/upload', {
  method: 'POST',
  body: form,
})
const exportFile = await craft.files.write('route.csv', 'name,distance\nLoop,5', { type: 'text/csv' })
await craft.files.remove(exportFile.path)

await craft.secureStorage.set('session-token', 'secret')
const token = await craft.secureStorage.get('session-token')
await craft.secureStorage.delete('session-token')
const available = await craft.biometrics.isAvailable()
const biometricType = await craft.biometrics.getBiometricType()
if (available) await craft.biometrics.authenticate('Unlock WildLoop')

#### Pedometer intervals and step counters

`enablePedometer: true` opts iOS native screens into Core Motion, including
`NSMotionUsageDescription`. The `pedometer` capability exposes the `Pedometer`
module: `getAvailability`, `getPermissionStatus`, `requestPermission`, `start`,
`stop`, and `query`. Availability describes hardware support, not a permission
grant. Permission states are `granted`, `denied`, `restricted`, `notDetermined`,
or `unavailable`. Denial is an error, never a zero step count.

On iOS, `start` takes optional `[{ startDate, background: false }]`, where
`startDate` is Unix milliseconds and defaults to now. `query` takes
`[{ startDate, endDate }]` with `endDate` defaulting to now. The host rejects
future, reversed, empty and older-than-seven-day query intervals. Queries do
not depend on the app having been running during the requested interval.

An iOS sample or query result has `{ state: 'sample', kind: 'interval', startDate,
endDate, steps }`, with optional `distanceMeters`, `cadenceStepsPerSecond`,
`paceSecondsPerMeter`, `averageActivePaceSecondsPerMeter`, `floorsAscended`, and
`floorsDescended`. Missing measurements remain absent. In particular, a history
query does not invent a current cadence or pace. This count is for its stated
interval; it is not a counter since boot or a HealthKit daily total.

Live updates arrive as `craftPedometerUpdate`. Background streaming is explicitly
unsupported: app pause ends live updates and emits a `stopped` event with reason
`background`; restart is explicit. Historical queries are separately tracked,
and cancellation or route disposal suppresses late results. Requesting motion
permission uses a short Core Motion query, not HealthKit authorization. Actual
historical coverage depends on the device, sensor availability and permission.

#### Barometer samples

iOS and Android native hosts support opt-in `enableBarometer: true` and advertise
`barometer`. The `Barometer` module accepts `getAvailability` with no args,
`start` with `[{ intervalMs: 100, background: false }]` (options optional), and
`stop` with no args. Availability reports `relativeAltitude`, `absoluteAltitude`
and `background` booleans; both currently support only relative altitude
when the hardware exists. iOS also reports `permissionDenied`. A missing sensor rejects `start` with
`UNAVAILABLE`. The requested period must be an integer from 5 to 60000 ms.

`craftBarometerUpdate` events contain `{ state: 'sample', pressureHpa,
relativeAltitudeMeters, referencePressureHpa, timestampMs }`. Android uses the
first pressure sample of each successful start as the reference and calculates
relative altitude with `SensorManager.getAltitude`. Timestamps are monotonic
milliseconds since boot. No elevation-gain smoothing, cumulative gain, or
weather correction is applied; the value is not GPS or calibrated absolute
altitude. Invalid replacements leave a running session intact.

On iOS, `CMAltimeter` supplies relative altitude directly and its pressure in
kPa is converted to hPa. iOS omits Android's `referencePressureHpa` field.
Core Motion chooses the hardware cadence; `intervalMs` only limits the output
rate and cannot force faster sampling. `enableBarometer` compiles the motion
implementation and supplies `NSMotionUsageDescription`. A denied or restricted
motion authorization rejects with `PERMISSION_DENIED`; initial access may
prompt the user, and a later refusal emits a `permissionDenied` stop event.
A successful start means updates were requested, not that authorization or a
first sample has already arrived. STX's native adapter exposes this versioned
host contract as `craft.barometer` when advertised by the host.

This foreground stream explicitly rejects `background: true`. App pause stops
it and emits `{ state: 'stopped', reason: 'background' }`, so consumers can mark
a recording gap instead of silently undercounting climb. Explicit stop emits
`requested`; malformed sensor data emits `sensorError`. Restart after resume
begins a new reference. Route disposal unregisters the listener and discards
late callbacks. Background route recording remains a separate capability;
this API must not be represented as continuous screen-off recording.

Android additionally advertises `locationRecordingBarometer` when both
`enableBarometer` and `enableBackgroundLocation` are enabled. Opt a route into
native pressure recording with `craft.location.startRecording({ barometer: true })`.
Check that capability first; older hosts and iOS do not implement this option.
This is owned by the location foreground service, independent of the screen,
WebView, and JavaScript event listeners. The ordinary `craft.barometer` stream
and its `background: false` contract remain unchanged.

The recorder requests one pressure sample per second and journals accepted
samples to private app storage. `stopRecording()` includes `barometerEvents`;
recover them with `getRecordingState({ expectedId, includeBarometerSamples: true })`.
`readRecording()` continues returning GPS points. Acknowledging the recording
deletes both journals, and starting another recording preserves the old owner's
pressure data until it is acknowledged. Pressure failures stop the recording
and expose `barometerError` rather than silently continuing GPS-only.

Each pressure sample has `recordingId`, `segmentId`, `pressureHpa`,
`referencePressureHpa`, `relativeAltitudeMeters`, monotonic `timestampMs`, and
wall-clock receipt `timestamp`. Segment events mark start/recovery and gaps over
three seconds; pause and stop produce explicit stopped events. Every new segment
has a new reference. Do not accumulate altitude differences across segment IDs
or use wall-clock receipt time as the measurement time. No gain smoothing or
weather correction is performed by the host.

Wake-up pressure hardware is preferred. A non-wake-up sensor requires a partial
wake lock while the opted-in recording is running; the builder adds `WAKE_LOCK`
only for this combination of flags (or an independent `enableKeepAwake` opt-in).
Pause, stop, service destruction, and sensor/storage failure release the listener
and lock. This costs battery and does not defeat user force-stop or OS process
termination. A restored service starts a new segment. Native instrumentation
covers journal and lifecycle logic with injected pressure; continuous screen-off
hardware delivery still needs device validation. iOS recording-owned pressure
remains a separate follow-up.


#### Raw Android motion sensors

Native Android screens can opt in with `enableMotionSensors: true`. The host
advertises `rawMotionSensors` and accepts these version-1 `API_REQUEST`s:

| Module | Method | Args | Result |
| --- | --- | --- | --- |
| `MotionSensors` | `getAvailability` | `[]` | Boolean per sensor name |
| `MotionSensors` | `start` | `[{ sensor, intervalMs: 100 }]` | `true`, or an error |
| `MotionSensors` | `stop` | `[sensor]` | Whether a stream was stopped |
| `MotionSensors` | `stopAll` | `[]` | `true` |

Sensor names are `accelerometer`, `gyroscope`, `magnetometer`, and
`rotationVector`. Each `CRAFT_EVENT` named `craftRawMotionUpdate` carries
`{ sensor, values, unit, timestampMs, accuracy }`. Acceleration includes gravity
in m/s², gyroscope values are angular velocity in rad/s, and magnetic field is
in µT, all in Android's device coordinate axes. Rotation vectors become a
quaternion `{ w, x, y, z }` relative to Android's East-North-Up reference frame;
they are not Euler angles. `timestampMs` is monotonic time since boot, not a
Unix timestamp. `accuracy` is Android's sensor accuracy code.

`intervalMs` defaults to 100 and must be an integer from 5 through 60000.
It requests a sampling period, not a guaranteed delivery cadence. This API
does not request the high-sampling-rate permission. Missing hardware or a
rejected registration returns `UNAVAILABLE`; disabled builds return
`CAPABILITY_DISABLED`. Invalid replacement requests preserve the existing
stream. Each route owns its registrations and discards late samples after
replacement, stop, or teardown. Activity pause stops all streams; applications
must explicitly restart them after returning to the foreground. Headless and
background starts are rejected. This is not background fitness recording.

This raw API deliberately differs from the legacy WebView `craftMotionUpdate`
and iOS's fused `CMDeviceMotion` stream; it does not claim that raw acceleration
or angular velocity is equivalent to gravity-free acceleration or attitude.
These requests define the host contract for STX's `callNativeAPI` adapter.
STX exposes this as `craft.rawMotionSensors`, keeping it distinct from iOS's
fused motion API. Stacks maps Android `motionSensors` to `enableMotionSensors`
and checks the selected builder's sensor support before generating the app.

#### Mounted-view operations

Shared overlays use the screen-owned `View` capability rather than reaching
into a DOM. The STX adapter sends an `API_REQUEST` with `module: 'View'` and
one of these argument shapes:

```ts
await nativeCall('View', 'focus', [{ nodeId, mode: 'keyboard' }])
await nativeCall('View', 'focus', [{ nodeId, mode: 'accessibility' }])
const box = await nativeCall('View', 'measure', [{ nodeId }])
const offset = await nativeCall('View', 'scrollTo', [{ nodeId, x: 0, y: 240, animated: true }])
```

`focus` resolves to `true`. Keyboard focus is supported for mounted text
inputs; accessibility focus posts the platform's layout-change notification
for the mounted node. When a modal becomes visible, its host captures the
currently focused opener before modal content can autofocus; closing it
restores that opener only if it is still mounted. `measure` resolves to `{ x, y, width, height,
viewportWidth, viewportHeight, unit, coordinateSpace }`. The coordinate space
is the native screen viewport, with an origin at its top-left and values in
logical units (`points` on iOS and density-independent `dp` on Android).
Coordinates therefore move as a scroll view moves, include the screen's safe
area and exclude any window chrome outside the native screen root. Calls made
after reconciliation but before layout settle on the host's main/UI thread.
An anchored popup must treat the anchor's `onLayout`, the screen root's
`onLayout`, and each ancestor `onScroll` event as placement invalidations; the
next `measure` response is the authoritative position in `screenViewport`.

`scrollTo` targets a mounted native `ScrollView`. Its `x` and `y` values are
optional logical offsets (`points` on iOS and density-independent `dp` on
Android); omitted axes retain their current offset. The host clamps requested
offsets to the scrollable content range and resolves to the resulting
`{ x, y, unit }`. `animated` defaults to `false`.

Unknown or removed node ids reject with `VIEW_NOT_FOUND`; detached nodes reject
with `VIEW_NOT_MOUNTED`; unsupported focus targets reject with
`UNSUPPORTED_TARGET`. `scrollTo` rejects non-scroll-view targets with the same
code and rejects non-finite coordinates with `INVALID_ARGUMENT`. The
`viewFocus`, `viewMeasure`, and `viewScroll` capability flags are advertised
independently so shared components can gate these operations on older Craft
hosts. Hosts that support the viewport-owned, non-blocking popup contract also
advertise `viewNonModalPresentation`. Gate `Modal` usage with
`nonModal: true` and `dismissOnOutsideTap: true` on that capability; an older
host may only understand the blocking modal behavior. The flag covers viewport
promotion, outside-tap dismissal, and nested overlay teardown together.

// Native iOS passkeys (capability `passkeys`). The server still creates and
// verifies the WebAuthn challenge; Craft presents Apple's credential sheet and
// returns the standard WebAuthn response fields. `rpId` must be one of the
// app's `webcredentials:` associated domains.
if (craft.capabilities.passkeys && await craft.passkeys.isAvailable()) {
  const credential = await craft.passkeys.get({
    rpId: 'login.example.com',
    challenge: authenticationOptions.challenge,
    allowCredentials: authenticationOptions.allowCredentials,
  })
  await verifyOnServer(credential)
}

// iOS app-icon badge (the capability is advertised only on iOS).
if (craft.capabilities.badge) {
  await craft.badge.set(3)
  await craft.badge.clear()
}
```

Storage is JSON-serializable and survives process termination. A queued native
Storage operation cancelled before it starts leaves the saved value unchanged
and sends no completion. Cancelling an operation that has already started cannot
undo its atomic commit. Android host disposal also stops queued storage work and
pending completions; new calls to that closed host reject with `HOST_CLOSED`.
iOS screen disposal cancels pending requests before controller deallocation and
rejects later requests from that closed runtime. Flush a final checkpoint before
disposing its screen or host.
Individual storage operations are atomic. A sequence of reads and writes is not
a transaction: use `setIfAbsent` or `compareAndSet` when sessions can compete for
the same checkpoint, and handle a `false` result as a conflict.
A stored value that cannot be read rejects with `STORAGE_CORRUPT` from `get`
and from `compareAndSet` on every host; `STORAGE_ERROR` is the disk failing.
Start that value again with `set` or `remove`. A corrupt value does not stop
`keys` or `clear` from working, and `clear` takes it with the rest.

SQLite is stored
in the app's persistent data directory and supports typed string, number,
boolean, and null parameters. `execute` resolves to `{ rowsAffected,
lastInsertId }`; transaction methods resolve to `true` on success. Local
notification schedules are persisted by the OS on iOS and through
`AlarmManager` on Android, so they do not depend on a running JavaScript
process. The Android receiver is registered only for native-renderer projects.
A notification that could not be saved or handed to the system rejects with
`NOTIFICATION_ERROR` and is not scheduled; on Android so does a `cancel` or
`cancelAll` whose removal did not reach the disk, and what could not be
removed stays scheduled.

`enableLocalDatabase`, `enableLocalNotifications`, and `enableDeepLinks` are
explicit configuration gates. The local database is one connection shared by
every screen. A second `beginTransaction` while one is open rejects with
`DATABASE_ERROR` on both hosts, and a transaction whose screen closes before
it commits or rolls back is rolled back, so it cannot hold later writes from
other screens. On Android the app script started with no activity has a
connection of its own to the same file; a host that closes mid-transaction,
that script or an activity being destroyed, rolls it back as well, so the
next host does not find the database locked. `enableSecureStorage` and `enableBiometric` gate
the corresponding secure-storage and biometric methods. Secure storage accepts
string values and persists them in the iOS Keychain or Android encrypted
preferences. A secure write that does not reach the store, a removal or a
clear included, rejects with `SECURE_STORAGE_ERROR` on both hosts and changes
nothing: the value stays readable as it was and no screen is told the session
moved, so a sign-out that failed is not shown as one. The `badge` capability is iOS-only and does not request notification
authorization; `craft.badge.set(count)` and `craft.badge.clear()` update the app
icon without requiring local notifications.
On Android, `enableHealthConnect` keeps the HealthKit-shaped workout methods on
the foreground Health Connect lifecycle and writes the finished session back
through Health Connect. Native apps that need live sensors can additionally set
`enableHealthServices: true`. Craft retains `ExerciseClient` in a foreground
service, checks device capabilities before starting, and sends the same typed
`craftHealthWorkout` events as iOS, including `heartRateBpm`,
`activeEnergyCalories`, and `distanceMeters` metrics. The adapter supports
running, walking, hiking, and cycling. Pair it with `enableHealthConnect` when
the finished session should be written as an `ExerciseSessionRecord` with its
distance and active-energy totals; without Health Connect the native session
still ends and returns the typed result. Unsupported devices and exercise
types produce an `error` event rather than silently upgrading the fallback.

On iOS, `health.discardWorkout()` (native protocol: `Health.discardWorkout`)
ends the current live session without saving a workout. `endWorkout()` still
ends **and saves** it. Use `health.supports('discardWorkout')` before offering
discard on older hosts or Android; never fall back to `endWorkout()` when the
intent is not to save. Discard resolves to `true`, rejects with `NO_WORKOUT`
when no live session exists, and rejects with `WORKOUT_ENDING` if a save is
already in progress. It does not delete existing HealthKit samples or promise
to undo activity-ring contributions. For a mindful session, discard the live
workout first, then explicitly save the intended `saveMindfulSession` record.
This option does not change authorization or device requirements for starting
a live workout or guarantee Apple Watch sample timing.

A native passkey screen requires both `enablePasskeys: true` and at least one
`webcredentials:<host>` entry in `associatedDomains`; otherwise the host does
not advertise `passkeys`. `craft.passkeys.isAvailable()` is a configuration
and OS-version check and does not display a sheet. `create(options)` expects a
base64url `challenge`, `user.name`, and base64url `user.id`; `get(options)`
expects a base64url `challenge` and optional `allowCredentials`. Both accept an
explicit `rpId` (or `rp.id`) only when it exactly matches a configured
`webcredentials:` host, preventing a native screen from presenting credentials
for another relying party. Results contain `id`, `rawId`, `type: 'public-key'`,
and the standard registration or assertion `response` fields, all base64url
encoded. The sheet is presented on the main thread and is cancelled with the
screen's capability request token when the route is torn down.
A missing key resolves to `null`. Biometric availability is a
device check, so an enabled simulator or emulator may still report `false`.
A disabled or unavailable capability rejects with
`CAPABILITY_DISABLED` or `NOT_SUPPORTED`; malformed keys, SQL, or notification
arguments reject with `INVALID_ARGUMENT`. Every request has a 30-second native
deadline. A timeout rejects with `TIMEOUT`, sends `API_CANCEL`, and native route
teardown cancels any remaining work. Unsupported protocol versions reject with
`UNSUPPORTED_VERSION`.

`deepLinks.getInitialURL()` claims the launch URL once for the headless app
script and once for the visible navigator. These claims are independent, so
an authentication check in the app script cannot consume the navigator's
startup link, or vice versa. A visible route may claim it, but later visible
routes receive `null`. A URL delivered through `deepLinks.onLink` is marked
`initial: true`. URLs received
through a resumed activity or scene are marked `initial: false` and remain
available to subscribers even after the launch URL has been claimed. Android
persists both launch claims across activity recreation, so rotation and process
handoff do not replay a stale intent.

The old flat notification methods (`scheduleNotification`,
`cancelNotification`, `cancelAllNotifications`, and `getPendingNotifications`)
remain available as aliases. Existing device info, clipboard, haptics,
mutation, and legacy web-renderer behavior are unchanged. To migrate a web
screen, keep the existing `craft-native/mobile` calls and use the nested
capability methods only where persistence or native lifecycle behavior is
needed; browser-rendered apps continue using their existing web fallbacks.

The `files` capability keeps picked, downloaded, and generated files in an
app-owned temporary directory that survives Activity recreation; stale entries
are swept after a day. `craft.files.remove` refuses paths outside that
directory. On iOS and Android, it resolves `true` only when the requested file
was actually removed; missing or permission-denied files resolve `false`.
Unowned paths resolve `false` on iOS and reject with `INVALID_ARGUMENT` on Android.
Directories cannot be removed through this file API. A refused deletion can
be retried after the underlying restriction is lifted. Cleanup
removes only that file, preserving siblings and the shared temporary root.
Removing its empty parent directory is best effort and does not change a
successful file-removal result. Cancelled-import cleanup uses the same bounded
removal path; it does not override filesystem permissions or promise cleanup
when the OS refuses deletion. When the host advertises `files`, its `FormData`
implementation accepts text fields and those file descriptors;
`Network.fetch` assembles the multipart body natively, so file bytes do not
pass through JavaScriptCore as base64. Without that capability, native
`FormData` is not installed and the text-only fetch contract below remains
unchanged. `craft.files.download` resolves a kept file as its descriptor with
`ok: true` and the response `status`, and a non-2xx response as
`{ ok: false, status, body }`, so `result.ok` tells the two apart on every
host; transport failures still reject with the native network error codes and
leave no partial file behind. The file is kept under the `name` option, else
the server's `Content-Disposition` name, else the address's last path segment
with its percent-encoding decoded. A name is cut to what the disk takes and
keeps its extension. `craft.files.write` takes its name and its contents as
strings and its `encoding` as `'utf8'` (the default, also when given as
`null`) or `'base64'`. Anything else rejects with `INVALID_ARGUMENT` on every
host and writes nothing: a number, `null`, or bytes handed over as they are,
which cross the bridge as an object and not as bytes, so encode those as
base64 first. `craft.files.write` with `encoding: 'base64'` reads its
contents as `atob` does on every host: the standard alphabet, ASCII white space
ignored and padding optional. Anything else, URL-safe base64 included, rejects
with `INVALID_ARGUMENT` and writes nothing.

`craft.files.exportVideo(file, options)` converts a clip on the device before
it is uploaded, where the host advertises `videoExport`: every iOS app, and
Android apps built with `enableVideoExport: true` (it adds Media3 Transformer,
so it is off by default). A phone films HEVC,
often HDR, portrait through a rotation matrix, up to 4K60, and many browsers
and PCs can't play that. The export is a small MP4 any browser plays:

```ts
const clip = await craft.files.pickVideo()
const { video, poster, width, height, duration, bytes } = await craft.files.exportVideo(clip, {
  maxBox: [1280, 720],   // the default; portrait clips fit 720x1280, never upscaled
  fps: 30,               // the default; a cap, so a 15 fps clip stays 15
  bitrateKbps: 3000,     // the default; a ceiling
  poster: { at: 1 },     // the default is min(1 s, duration / 3); false for none
  onProgress: fraction => setProgress(fraction),
})
```

The video is H.264 High with AAC, in BT.709 SDR: HDR is tone-mapped, not left
tagged. The rotation is drawn into the pixels, there is no metadata (no
location, device or creation date), and the moov atom comes first. `width`,
`height`, `duration`, `frameRate` and `bytes` are measured from the file as
written. The poster is a JPEG taken from the exported video, the same size.
The original is untouched. `video` and `poster` are ordinary craft files: send
them in `FormData`, then `craft.files.remove` them.

It is cancelled like a fetch: by the request, by `API_CANCEL`, and when the
screen goes away. A cancelled export keeps no files. Android tone-maps HDR with
OpenGL (or in the decoder, where OpenGL can't) and encodes portrait clips
portrait, so there is no orientation hint. It asks for H.264 High and takes
the encoder's best profile on a device without it;
a device that can't do either rejects with `EXPORT_FAILED`. On iOS it holds background
time while it runs; if iOS takes that back, it rejects with
`BACKGROUND_EXPIRED`. Other codes: `UNSUPPORTED_SOURCE` (no video it can
read), `EXPORT_FAILED`, `CANCELLED`, and `INVALID_ARGUMENT` for a file craft
didn't make or an option out of range. The host reports progress as
`FILES_EXPORT_PROGRESS { id, progress }` for the `progressId` the runtime
sends. Without `videoExport`, upload the original.

Both maintained native hosts implement `craft.files.pickFile`. Android maps the
shared MIME, UTI, and common extension filters to `ACTION_OPEN_DOCUMENT`, copies
each selected document into the same app-owned directory, and enforces the
shared 512 MiB default/per-file limit before publishing a descriptor. A
dismissed picker resolves with an empty array; a canceled or oversized copy
never leaves a partial file behind. The same cancellation cleanup applies while
Android is decoding a picked image or copying a video, so a request canceled
after the picker closes cannot publish or leak an app-owned file. Use this for
GPX, TCX, FIT, PDF, or other documents that are not photos or videos. On iOS,
failed photo JPEG creation or finalization also removes its staging directory,
so a rejected image import does not accumulate orphaned temporary files.
Android picker launches use distinct result codes, preserved across Activity
recreation. Cancellation and host teardown finish only the matching external
picker and release its slot; late or duplicate results cannot complete a newer
request or start importing its files. User cancellation resolves `[]` for
documents and `null` for images/videos. The reserved 16-bit code range is never
reused within a process/restored Activity session; exhaustion returns
`PICKER_UNAVAILABLE` instead of risking a stale-result collision. Instrumented
tests cover request matching and the system document picker's cancel/retry flow.
iOS document and video imports copy regular local files in at most 64 KiB
chunks. Directories, symbolic links, and special files are refused; general
documents still accept arbitrary content types, while videos retain the
MP4/M4V/MOV/WebM extension allowlist. The per-file byte limit is enforced on
bytes read, not just initial metadata, so a growing source cannot exceed it.
Cancellation (including screen teardown) stops the copy at a chunk boundary,
cleans partial staging, and rolls back earlier files in a multi-document
selection. Cancelling a request or disposing its screen dismisses an open iOS
document, photo/video library, or camera picker and releases its busy slot. Library
providers receive cancellation through their `Progress`; if a provider ignores
it, a late result cannot reach the disposed screen and any newly owned file is
removed. User dismissal still resolves `[]` for documents and `null` for media.
Cancellation does not interrupt an in-flight OS read or ImageIO conversion.
Camera callbacks after cancellation are ignored; a JPEG produced before
cancellation but not yet delivered is removed. Duplicate capture/cancel
callbacks settle only once. Simulator tests cover the camera delegate and real
JPEG/file cleanup with an injected presentation boundary; camera hardware and
permission-prompt behavior still require device verification. Cleanup remains
best effort if the filesystem denies deletion.
If an iOS or Android file picker, write, or download finishes after its request is
cancelled (including screen teardown), the delivery boundary removes its
undelivered app-owned files and their staging directories. Already delivered
files and the persistent `media.keep` cache are not removed by this cleanup.
Android checks screen closure during document/video copying even after request
cancellation bookkeeping has been cleared. A denied document read rolls back
the entire selection, including earlier successful copies, and a denied image
read settles with `READ_ERROR` instead of leaving a pending request. The Android
capability instrumentation covers these paths with a debug-only content provider
and real file streams; it does not automate the system picker's permission UI.

`craft.audio` playback is screen-owned on both hosts. Android requests audio
focus before preparing a player, reports a denied request as `AUDIO_FOCUS_DENIED`,
pauses on a transient interruption and resumes on focus gain, ducks during a
duckable interruption, and releases focus when the last sound ends or the
screen closes. Android keeps ducking
active through volume changes and fades, restoring the current requested volume
on focus gain. Explicit `resume()` returns `false` during transient focus loss;
a user-paused sound remains paused when focus returns. iOS observes
`AVAudioSession` interruptions and resumes sounds
automatically only when the system grants the `shouldResume` option. Explicit
iOS `resume()` returns `false` while the interruption is active, including
after a user pause. Interruption state is shared across screens: once sound
services are initialized, observation continues between screen lifetimes without
retaining those services. Sounds submitted during an observed interruption,
including from a newly opened screen, may prepare but do not start playback
until it ends. Without `shouldResume`,
they remain paused and can be resumed explicitly afterward. A permanent Android
focus loss releases every player and sends each sound's error event; replacement,
decode failure, cancellation, interruption, and teardown also release their
player resources.
On iOS and Android, stopping, replacing, or closing a sound while it is still
loading rejects that pending play request with `CANCELLED` exactly once.
A late readiness callback cannot report success for a removed sound or affect
another sound that reuses its id; decode failures retain `AUDIO_ERROR`.
Android validates replacement input before stopping an existing sound. A rejected
non-finite `volume` or invalid `fadeIn` leaves the current player, pending load,
volume and cancellation handle intact; a valid replacement still cancels the old
load exactly once. This does not roll back a replacement after preparation or
OS audio-focus admission fails.
Control calls resolve `false` when their sound id is not owned by the screen,
matching the browser host instead of reporting a false success.
`stop` and `stopAll` always stop a sound the screen owns: a `fadeOut` that is
not a positive number, a negative one or one given as text, is no fade and the
sound stops at once. `setVolume` with a volume that is not a finite number, or
with a negative `fade`, resolves `false` and leaves the sound as it was. These
hold on iOS, Android and the browser host.

The Android capability fixture exercises transient interruption through the real
`AudioManager` focus stack using a second owned client in its foreground app. It
checks two interruption/recovery cycles with overlapping native players and
retains a user pause across focus gain. This emulator coverage does not establish
physical interruption events or captured audible output; ducking and denial
still have separate deterministic callback/decision tests.

Checkpoint names use the same bounded filename contract on both native hosts:
letters, digits, `.`, `_`, and `-`, up to 128 characters, without a leading
dot. Non-JSON values and invalid names are rejected before a write is posted;
the previous confirmed checkpoint remains available after a failed or
interrupted replacement. If a screen closes while a checkpoint is still being
written, its promise rejects instead of hanging; the host's later worker
completion cannot publish a second result for that request. iOS also reports a
failed result when its writer completes after the screen runtime is disposed or
has already been deallocated.
On iOS, a retained context cannot start new snapshot reads, writes, deletions,
or clears after its screen closes: those calls fail with `SCREEN_CLOSED`
before touching the shared checkpoint cache or disk. The genuine synchronous
unmount callback retains its storage-cleanup allowance; work queued after it
does not. Writes already admitted before close may still finish on disk, so a
rejected completion is not a rollback guarantee. Await the final checkpoint
before leaving the screen when persistence must be confirmed.

Hosts advertising `media-cache-key` separate a private file's identity from its
short-lived authorized source. STX exposes `craft.media.cacheKeys` for feature
detection. Call `keep(fullSignedUrl, { cacheKey: 'account:7:lesson:4:version:a' })`
and `path(fullSignedUrl, { cacheKey })`; pass `{ url: fullSignedUrl, cacheKey }`
entries to `prune`. Include the service, account, resource and prepared version
in every private key. A URL renewal reuses a complete copy, while account or
version changes get different files. The full URL and headers still go to the
network. These calls do not revalidate cached authorization: applications must
refresh access online, remove denied sources, and `clear` on sign-out. Older hosts reject keyed operations through STX instead of silently
falling back to a shared URL identity.

Hosts advertising `media-remove` support durable selective revocation. Check
`craft.media.selectiveRemoval`, then call `await craft.media.remove(url)` or
`await craft.media.remove('', { cacheKey })`. It resolves the number of removed
files and leaves other identities available offline. Removing an absent identity
is safe. It retires that identity's queued and running transfers before deleting
files, so an obsolete completion cannot restore a revoked copy after restart.
An unlink or ownership-journal error rejects the call; the application must
report or retry that failure. A persisted retirement hides the copy even if
unlink fails. Only a new explicitly authorized `keep` may re-grant that identity;
it first removes retired bytes, and old transfers remain obsolete. Applications
still own entitlement checks. On older hosts, retain a safe whole-cache fallback
for definitive revocation; do not claim that `prune` establishes durable transfer
retirement.

The `media` capability (iOS) keeps video and audio on the phone for offline,
in Application Support rather than the temporary directory, left out of
iCloud backups. `craft.media.keep(url, { headers })` downloads the file once
and resolves `{ ok: true, url, path, size }` (a copy already there answers at
once, and two calls for one address share a download); a non-2xx answer
resolves `{ ok: false, url, status }` and keeps nothing.
`craft.media.path(url)` is the kept copy's path or `null`,
`craft.media.prune(urls)` removes every copy not in `urls` and resolves how
many went, and `craft.media.usage()` is `{ files, bytes }`. A native `Video`
given an address with a kept copy plays the copy, so a screen keeps its
videos and passes the same URLs as before. A `Video` whose source has no
scheme (`/videos/a.mp4`) cannot load on a native screen and fires `onError`.

On iOS the downloads run on the app's background URL session, so a video
being kept carries on while the app is suspended or closed, and iOS
relaunches the app in the background to store it. `{ cellular: false }` keeps
a download off cellular, hotspots and Low Data Mode. When the phone cannot
fetch the file now (no connection, or only a metered one for a Wi-Fi-only
keep), `keep` resolves at once with `{ ok: false, url, reason: 'offline' |
'cellular', queued: true }` and the transfer stays queued with iOS: it
finishes when it can, and the next `keep` of that address answers from the
copy. `prune` stops the transfers for addresses it does not keep, and
`clear` (sign-out) stops them all, so none lands afterwards.

Android does the same with WorkManager: each download is a job named by its
address, run when its network is there (an unmetered one for `{ cellular:
false }`), so it carries on after Android stops the app. A partly downloaded
file is resumed with a Range request on the next attempt, and the queued
answer has the same shape as on iOS.

```ts
await craft.media.keep('https://example.com/videos/squat.mp4')
await craft.media.prune(['https://example.com/videos/squat.mp4'])
```

### Network requests and timers

JavaScriptCore has no `fetch` and no timers. The iOS host supplies both, and
advertises `fetch` in `__stxNativeBridge.capabilities`; a current `stx native compile`
bundle then installs a global `fetch` with the familiar subset:

```ts
const response = await fetch('https://api.example.com/today', {
  method: 'POST', // default GET
  headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
  body: JSON.stringify({ days: 7 }), // a string, or omitted
})
if (response.ok) today = await response.json() // or await response.text()
response.status // also statusText, url, redirected, headers.get(name)
```

Each call is one `Network.fetch` capability request served by a `URLSession`
data task, so it shares the 30-second deadline, `API_CANCEL`, and route
teardown cancellation of the other capabilities: a closed screen cancels its
transfers. Only absolute `http` and `https` URLs are accepted (plain HTTP still
needs an App Transport Security exception, as the template has for
`localhost`); bodies are UTF-8 text both ways, a `GET` or `HEAD` with a body is
rejected, and a response larger than 8 MB rejects with `RESPONSE_TOO_LARGE`.
Transport failures reject with a `TypeError` whose `code` is `NETWORK_ERROR` or
`TIMEOUT` (or, for a `FormData` upload iOS stopped in the background,
`BACKGROUND_EXPIRED`; see Upload transfers); HTTP error statuses resolve normally with `ok: false`. Streaming
bodies, `AbortSignal`, and arbitrary binary bodies are not part of the subset.
`FormData` is supported only when the host advertises `files`; it is limited
to text fields and files created by `craft.files`. Cookies use the app's
shared `HTTPCookieStorage`.

Hosts that advertise `webSocket` install a global `WebSocket` for `ws://` and
`wss://` addresses, with the browser's events and `send` and `close`. The second
argument is a subprotocol, a list of them, or an object that may also carry
request headers, since a native screen has no page cookie to sign in with:

```ts
const socket = new WebSocket('wss://api.example.com/live', {
  headers: { Authorization: `Bearer ${token}` },
})
socket.onmessage = event => apply(JSON.parse(event.data))
```

Header values must be strings. The handshake's own headers (`Host`, `Upgrade`,
`Connection`, `Content-Length` and `Sec-WebSocket-*`) and values with control
characters are refused, and a redirected handshake fails, so the headers only
reach the address you named. Messages arrive as text. The socket closes with
its screen; keep one that several screens share in the app script.

`setTimeout` and `clearTimeout` are installed when the context lacks them. The
callbacks stay in JavaScript, the deadline runs on the main queue, and route
teardown cancels every pending timer.

## Controlled text edits

TextInput change events carry a per-control `nativeEvent.eventCount`. A runtime
that controls `value` echoes that count in `mostRecentEventCount` in the same
update as the value. Both native hosts reject an update acknowledging an older
edit, so delayed bridge delivery cannot erase later characters. A reset or
formatted value acknowledging the current edit still applies. stx handles this
handshake automatically; application inputs do not maintain counters.

Older runtimes without acknowledgements keep the bounded pending-value fallback
on either script thread. UIKit also retains its composition and selection
protection, and removed controls release their counters with their handlers.

## Verification

The repository exercises the same compiled multi-route fixture on both
platforms:

```bash
bun packages/ios/scripts/test-native-render.ts
bun packages/ios/scripts/test-native-navigation.ts
bun packages/android/scripts/test-native-navigation.ts
cd benchmarks && bun run bench:native-mutations
```

The iOS commands require macOS and a bootable simulator. The native-render
runner keeps XCTest output visible so interaction failures include their
assertion messages and source lines in CI. The Android command requires
`ANDROID_HOME`, `adb`, Gradle, and a running emulator. CI is the source
of truth when those platform prerequisites are unavailable locally. The
host-neutral benchmark includes 100, 1,000, and 10,000-node full renders and
single-node mutations; the platform suites separately verify native recycling,
capability persistence across relaunch, and notification cancellation.

Android 15 navigation-bar acceptance retains screenshots and measurements in
the `native-navigation-bars` artifact directory. A missing bottom inset remains
a failure; its `*-missing-insets.txt` receipt records visible and hidden inset
geometry, window focus, rotation, size and navigation mode, with a screenshot
when capture is available. Inspect that evidence before changing a timeout or
assuming an app background/contrast defect. Swift fixture compilation must also
pass on CI's selected Xcode: a newer local compiler accepting an expression is
not evidence that the CI compiler can type-check the same fixture.

When a style or color prop is removed during reconciliation, reused native
controls reset that value to the platform default instead of retaining stale
state. Detaching a retained iOS child also clears its cached layout style and
invalidates the parent measurement cache before the next responsive pass.

## The browser service host

Use `craft-native/browser` with stx’s `compileBrowserScreen` or
`renderBrowserScreen` to run the same portable screen in a browser. The entrypoint
exports `createBrowserPlatform(options)` and contains no desktop packaging APIs.

Options include `namespace`, `tokenKey`, `locale` and application `urlSchemes`.
The configured token key can match an existing website session. Snapshots and
ordinary storage are scoped by a SHA-256 account identifier; an account change
clears the previous account’s retained data, files and media. Cross-tab account
changes reload the screen so old controllers cannot continue under a new login.
If account cleanup or identity hashing fails, the operation rejects and retained
account reads remain blocked. A subsequent account check retries cleanup; the
new session is announced only after cleanup and hashing succeed. Storage calls
captured during the transition still reject with `STORAGE_SCOPE_CHANGED` instead
of silently moving an old operation into the new account.
Browser storage retains browser security semantics; it does not become Keychain
or Android encrypted storage.

The adapter provides real HTML dialogs, file pickers, multipart-capable File
objects, downloads, image/file sharing and saving, clipboard, speech, wake locks,
audio with fades, and account-scoped CacheStorage media where available. File
descriptors cross the stx JSON protocol and materialize back into File objects
before they reach application FormData. Disposal aborts service work and releases
object URLs, media and listeners.

Capabilities describe actual browser support. Health stores, push registration,
Bluetooth services and background recording are not advertised by this adapter.
Wi-Fi-only media downloads wait when the browser cannot identify its network;
applications may let the account explicitly allow other networks. Website
updates replace the browser bundle; installed native bundles still require an
app release.

### Pointer targeting on native screens

The iOS and Android hosts accept `pointerEvents` on a node's props or style. A non-null
prop wins over style; clearing the prop falls back to style, and clearing both
restores `auto`. An invalid value uses `auto`.

- `auto` keeps native hit testing, including hidden and disabled controls.
- `none` excludes the node and its descendants, allowing a sibling behind it to receive the touch.
- `box-none` allows authored descendants to receive touches but passes through empty space in the node.
- `box-only` targets the node rather than its authored descendants.

These boundaries are STX nodes, not a platform control's private subviews: a
picker's wheels and a text field's editing views still belong to that control.
Policy changes retain the native views and do not change `disabled`, visibility,
scroll enablement, or gesture recognizers. Overflow and clipping retain their
normal rules. Pointer targeting does not disable keyboard or accessibility actions.

The SDK exports the `PointerEvents` union on shared component props and styles.
For a floating overlay with interactive children, set `pointerEvents="box-none"`;
for an entirely decorative overlay, use `pointerEvents="none"`. Keep its z-order
above the content it overlays; pointer policy does not reorder native siblings.

### Explicit Image fit and position

`Image` and `ImageBackground` accept `objectFit` and `objectPosition` in props or
style. Non-null props take precedence; null/absent props fall back to style.
`objectFit` supports `fill`, `contain`, `cover`, `none`, and `scale-down`. A
position does not choose a fit: with `objectPosition` and no `objectFit`, the
fit is the one `resizeMode` already asks for (`cover`, `contain`, `center` as
`none`, `stretch` as `fill`), and `fill` when there is no `resizeMode` either,
so `class="object-cover"` with an `objectPosition` crops rather than stretches. `contain` may upscale; `scale-down`
uses the intrinsic size when it fits and otherwise contains it, never upscaling.
`none` keeps intrinsic size. All explicit modes clip pixels to the image box.

`objectPosition` defaults to center. It accepts one or two whitespace-separated
keywords (`left`, `right`, `top`, `bottom`, `center`) or percentages, such as
`right top`, `bottom`, or `25% 75%`. Percentages position the remaining space:
`x = (boxWidth - renderedWidth) * percentage`, including negative space when
`cover` crops. Values outside 0–100% are allowed. Pixel offsets and three/four-token
edge-offset syntax are not supported; invalid positions reset to center and
invalid fit values reset to fill.

Removing both properties restores the legacy `resizeMode` path, including its
existing platform defaults (iOS aspect-fit can upscale; Android center-inside
cannot). Source loading, retained view identity and `source` remain unchanged.
Geometry recomputes after load, source replacement, layout and property changes;
changing fit or position does not restart an unchanged image request.

#### Android step counters and permission

`enablePedometer: true` adds `ACTIVITY_RECOGNITION` and the `pedometer`
capability. Call `Pedometer.requestPermission` from an active screen before
starting. On API 29+ this opens the system activity-recognition prompt. A
cancelled screen request does not consume another screen's permission result.

`start([{ sensor: 'counter' }])` emits `kind: 'counter'` with `stepsSinceBoot`;
`start([{ sensor: 'detector' }])` emits `kind: 'step'` with `count: 1`.
`timestampMs` is monotonic time since boot. These are raw sensor measurements,
not iOS interval history. `query` rejects `UNSUPPORTED`; availability explicitly
reports no history, cadence, pace, floors or background streaming. On pause,
the registration stops and emits a `background` gap. Restart explicitly when
active; do not silently infer steps across that gap.

The typed STX adapter exposes these methods as `craft.pedometer` only when the
host advertises it. Permission requests use the person-facing untimed protocol;
ordinary reads retain the usual cancellation and timeout behavior.

### iOS background HealthKit delivery

Enable `enableHealthKit` and `enableHealthKitBackground`, declare
`healthKitBackgroundTypes` (`steps`, `heartRate`, `restingHeartRate`,
`heartRateVariability`, `activeEnergy`, `distance`, `bodyMass`, `sleep`,
`workouts`), and optionally set `healthKitBackgroundFrequency` to `immediate`,
`hourly` (default), `daily`, or `weekly`. The builder signs the HealthKit
background-delivery entitlement and keeps the existing health privacy purposes.
Request read authorization for those same types through `craft.health`.

Observers are registered at launch, including background launches. The native
host reads additions and deletions in pages, persists each delta together with
its new anchor, then acknowledges HealthKit without waiting for JavaScript.
Frequency is a hint, not a real-time guarantee. Background delivery requires a
signed physical-device test; the simulator tests validate persistence and
callback ownership, not actual HealthKit wake scheduling.

The shared Zig configuration validator also validates these sensor settings,
including builds that still dispatch the native operation to Swift. Use JSON
booleans for `enableBarometer`, `enablePedometer`, and `enableHealthKitBackground`,
a string array for `healthKitBackgroundTypes`, and a string for its frequency.
A wrongly typed setting invalidates the shared configuration rather than
silently leaving unrelated native permissions enabled. The page SDK types the
`craftHealthBackground` event's `detail.type`; the event is a drain hint, not the
batch itself or a guarantee that JavaScript ran while the app was suspended.

The `healthBackground` capability exposes module `HealthBackground`:

- `status()` returns declared types, frequency, pending batch count, and errors.
  Registration errors remain under `<type>.registration` even if a foreground
  read succeeds. Reads have a native 20-second acknowledgement deadline; a late
  result cannot advance the retained anchor.
- `pending()` returns up to 20 durable batches `{ id, type, samples, deleted }`.
- `acknowledge([ids])` removes only the batches your app has successfully handled.
- `refresh()` retries registration and reads after a transient failure.

Samples use Unix milliseconds for `startDate`/`endDate`; quantities include
HealthKit's explicit `unit`, sleep records include their native `category`, and
workouts include `workoutActivity` and `durationSeconds`. Deletions carry sample
UUIDs. Treat batches as at-least-once delivery: deduplicate by sample UUID and
acknowledge only after your local or server transaction commits. An app script
can listen for `craftHealthBackground` and drain the outbox while running; the
native host does not promise a background network upload or keep JavaScript
alive indefinitely. Drain on launch too, because notifications are only hints.

The protected, backup-excluded outbox is capped at 8 MiB. A full outbox, query
failure or locked/corrupt storage retains the old anchor for a later retry;
there is no silent reset. Unconsumed batches remain across restarts and account
changes: applications must assign them to the device HealthKit owner and must
not blindly upload them under whichever account signs in next.

#### Wear OS passive daily steps

When both `enablePedometer` and `enableHealthServices` are enabled, the native
Android host also advertises `pedometerPassive`. Module `PedometerPassive`
provides `availability`, `start`, `stop`, and `history`, all with no arguments.
Request activity-recognition permission with `Pedometer.requestPermission`
first. `availability` checks Health Services' actual supported data types;
ordinary phones without that provider return `UNAVAILABLE`.

This uses a signature-permission-protected `PassiveListenerService`, not a
route's sensor registration, so collection can continue without an open screen.
Explicit registration intent is saved and restored by WorkManager after boot.
A temporary provider failure retains that intent for the bounded retry; a
permission denial or an explicit stop clears it. `availability.enabled` is
saved intent, not a guarantee that the provider is currently delivering.
`stop` clears intent before unregistering; late callbacks cannot add records.
`history` retains up to eight provider day/time-zone totals, with `kind: 'daily'`,
`source: 'healthServices'`, Unix-millisecond interval timestamps, and `steps`.
Newer totals replace the same day's earlier total rather than being summed.
This is only data delivered since registration, not seven-day iOS backfill.

The phone emulator validates the service manifest and durable daily-total
semantics. Actual passive delivery and reboot restoration require a Wear OS
device with Health Services and the declared sensor support.

### Native context menus

On iOS and Android, a node can declare `contextMenu: [{ id, title, symbol?, destructive?, disabled? }]`
and an `onContextMenuAction` handler receiving `nativeEvent.id`. UIKit anchors the
menu to that native view and supplies its standard lifted-view presentation; no
page coordinates or custom preview controller are needed. Android uses a native
`PopupMenu` anchored to the same view, with disabled items and destructive titles;
symbols use the app's `craft-icons.json` catalog where available. A configured menu owns
the hold instead of also calling `onLongPress`. Removing or disabling the node
removes the interaction. Changing the items or handler invalidates old choices;
unrelated renders preserve an open menu. On iOS this also covers UIKit's deferred
request for menu contents: if the items or handler change, or the node is removed,
before that callback runs, the old request returns no menu. A new interaction can
show the current items.

Ordinary `.stx` templates can use the existing compiler event mapping:

```html
<View :contextMenu="actions" @contextmenu="chooseAction">
  <Text>Hold for actions</Text>
</View>
```

STX currently emits `contextmenu` and `onLongPress` for that markup. Both hosts
accept these spellings: with menu items present, the handler runs on selection
with `nativeEvent.id`, not when the hold begins. An explicit `onContextMenuAction`
handler in the native protocol takes precedence.
Use `accessibilityActions` / `onAccessibilityAction` for the corresponding
VoiceOver and TalkBack actions in the native protocol. They remain independent of
menu presentation; these newer event/prop names still need STX compiler support
before they can be authored directly as template attributes.

The typed component contract uses the same item ids for touch and accessibility:

```ts
const actions = [{ id: 'copy', title: 'Copy message', symbol: 'doc.on.doc' }]
const bubble: TextProps = {
  contextMenu: actions,
  onContextMenuAction: event => copyMessage(event.nativeEvent.id),
  accessibilityActions: actions.map(item => ({ name: item.id, label: item.title })),
  onAccessibilityAction: event => copyMessage(event.nativeEvent.actionName),
}
```

An empty menu or a missing menu handler leaves `onLongPress` available. Item ids
must be nonempty and unique (the first duplicate wins); malformed items are
omitted. Disabling an individual item keeps it visible but unselectable.
Android shows catalog icons on API 29 and later; older versions retain the titles.

### Notification actions and inline replies

Declare `notificationCategories` in Craft config, before delivery. Native apps
must also configure `nativeApp` so actions have a listener even without a screen.
Each category has an `id` and one to three actions with `id`, `title`, and optional
`foreground`, `destructive`, `authenticationRequired`, and
`textInput: { buttonTitle, placeholder? }`. Foreground defaults to false.

```ts
notificationCategories: [{
  id: 'message',
  actions: [
    { id: 'reply', title: 'Reply', textInput: { buttonTitle: 'Send', placeholder: 'Your reply' } },
    { id: 'open', title: 'Open', foreground: true },
  ],
}]
```

Schedule with `categoryId: 'message'`. Local notifications also accept
`threadIdentifier` and `interruptionLevel: 'passive' | 'active' | 'timeSensitive'`.
For remote APNs, the server supplies `aps.category`, `aps.thread-id`, and
`aps.interruption-level`; Craft registers the category actions at launch.

The app script receives `craftNotificationAction` with
`{ id, actionId, notificationId, categoryId, data, userText? }`. `data` contains
the original payload; it cannot overwrite the action metadata. After handling,
call `craft.background.complete(true, detail.id)` (false on failure). Ordinary
notification taps keep the existing `craftNotificationResponse` payload shape.
iOS bounds response completion to its existing 25-second host deadline. Android
uses WorkManager and retries failed/unacknowledged actions, retaining a stable
`id`; deduplicate side effects by that id. Delivery is not an exactly-once
transaction with your server.

Android support is for the native renderer. For remote action buttons, send an
FCM **data-only** message with `categoryId`, `title`, and `body`; optional
`notification_id`, `threadIdentifier`, and `interruptionLevel` are supported.
An FCM `notification` block is rendered by Firebase while backgrounded, so it
cannot receive Craft's action buttons. Android uses notification channels for
interruption levels; the user controls their final alert behavior. Authentication
requirements are enforced from API 31; those actions are omitted on older Android
versions rather than offered without authentication. The OS owns the reply send
button's label on Android.

On the iOS native renderer, `craft.notifications.schedule` also accepts
`attachments: [{ id: 'photo', path: photo.path }]`, where `photo` is a file
returned by `craft.files`. Enable `enableLocalNotifications` as usual. Supply
at most ten entries with unique, nonempty ids and existing owned file paths;
remote URLs and arbitrary filesystem paths are rejected. Craft copies the files
before handing them to iOS, preserving your originals for reuse or removal.
The copies live until scheduling finishes, then Craft clears its staging folder
on success or failure. Cancelling a pending notification uses the existing
`craft.notifications.cancel(id)` API; iOS owns the scheduled attachment's lifetime.

Files must be nonempty and no larger than 50 MiB. iOS additionally validates
supported image, audio, and video formats and their format-specific size limits;
an invalid attachment rejects the entire schedule request. This does not add
attachments to Android or the legacy WebView notification API.

### Remote notification attachments (iOS)

Set `enablePushNotifications: true` and `enableNotificationAttachments: true`
in the iOS Craft config. Craft generates and embeds a separate
`<AppName>NotificationService.appex` with bundle identifier
`<app-bundle-id>.notificationservice`. This works with native, hybrid, and WebView
apps; it does not load the app's JavaScript or Zig runtime. The extension inherits
the project's version, build number, and signing team. Device distribution needs
an extension App ID/provisioning profile as well as the app's profile (or Xcode
automatic signing). No App Group is needed.

Send an APNs **alert** with `mutable-content: 1` inside `aps`, and the media list
in the top-level `craftAttachments` field:

```json
{
  "aps": {
    "alert": { "title": "New route", "body": "Your trail photo is ready" },
    "mutable-content": 1,
    "category": "message",
    "thread-id": "trail-123"
  },
  "craftAttachments": [
    { "id": "photo", "url": "https://media.example.com/trail.png" }
  ],
  "routeId": "123"
}
```

Supply at most ten entries with unique nonempty ids (up to 128 UTF-8 bytes).
URLs and redirects must use HTTPS without embedded credentials. Signed CDN URLs
work; the extension sends no app cookies or stored credentials. The server must
return HTTP 200 and a supported media Content-Type: JPEG/PNG/GIF, MP3/M4A/WAV/AIFF,
or MP4/MPEG/AVI. Downloads stream to disk, with a **10 MiB total budget** per
notification, including responses without Content-Length. iOS still applies its
own media validation and lower audio limit.

The extension has a 25-second overall deadline. Invalid input, a failed download,
unsupported media, excess bytes, or expiration returns the original notification
exactly once, preserving its alert, category, thread, and custom data. A failed
batch discards all its staged files. Successful files remain available after the
content handler returns because iOS validates and moves them afterward; later
extension invocations sweep staging folders older than a day. Silent pushes do
not invoke a Notification Service Extension. Apple documents the required
[APNs payload and extension lifecycle](https://developer.apple.com/documentation/usernotifications/modifying-content-in-newly-delivered-notifications).

Run `craft ios build` to regenerate the Xcode project after changing the flag.
Existing generated projects gain a `CraftNotificationService.yml` include while
preserving other targets/settings; disabling the flag empties that generated
spec so the next build no longer embeds the extension. If a customized project
uses an inline `include` value, add the generated spec to that include list first.
This feature does not implement Android remote attachments.

### Inspecting native vector charts

An `Svg` can opt into Craft's native chart readout with an `inspection` prop:

```stx
<svg viewBox="0 0 320 200" preserveAspectRatio="none" class="h-56 w-full"
  :inspection="{ title: 'Heart rate', points: readings }"
  accessibilityLabel="Heart rate through the day">
  <path :d="line" fill="none" stroke="#007aff" />
</svg>
```

Each reading has a stable `key`, an `x` fraction between 0 and 1, a localized
`label`, and `rows: [{ label, value, color? }]`. Optional `y` (also 0–1) and
`color` locate the selected dot. Coordinates describe the entire stretched
plot; keep axes and their labels outside it. Supply measured points only,
including zero values; missing data should stay absent. Plain SVGs retain
their existing behavior.

UIKit and Android draw the dotted guide, marker and themed readout locally.
Tap to select, drag horizontally to scrub, or hold to inspect. Vertical drags
remain available to the parent scroll view. VoiceOver adjustment and TalkBack
forward/back actions step through the readings; accessibility escape/dismiss
closes the readout. Values are available as accessible text even when a long
visual label is truncated. A changed dataset clears selection, and detaching
a chart cancels its pending gesture work. No WebView or per-move JS callback
is involved. Give the chart enough height for its number of readout rows.

### High-craft transitions, gestures, and hold-to-confirm

Craft exposes the UI-thread animation, transform, gesture, and press-progress
primitives across iOS, Android, and macOS without per-frame JavaScript timers:

#### Skeleton-to-content handoff with `craft.animation.next()`

Pair directional gradient shimmer (`pulse="shimmer"` or `shimmer={true}`) with
`craft.animation.next()` and shared `transitionID` values so loading
placeholders morph smoothly into loaded cards instead of snapping:

```stx
<View :if="loading" style="gap: 12">
  <View transitionID="hero-card" pulse="shimmer" style="height: 160; borderRadius: 16; backgroundColor: '#e5e7eb'" />
  <View transitionID="hero-title" :shimmer="true" style="height: 22; width: 180; borderRadius: 8; backgroundColor: '#e5e7eb'" />
</View>
<View :else style="gap: 12">
  <View transitionID="hero-card" style="height: 200; borderRadius: 20; backgroundColor: '#111827'; padding: 16">
    <Text transitionID="hero-title" style="fontSize: 20; color: '#ffffff'">Ready</Text>
  </View>
</View>
```

Call `craft.animation.next({ duration: 0.35, curve: 'spring', bounce: 0.15 })`
immediately before flipping `loading = false`. Outgoing shimmer layers stop
automatically on detach, shared `transitionID` views interpolate bounds and
`cornerRadius` together, and Reduce Motion collapses the transition cleanly.

#### Multi-stage UI-thread keyframes and SVG stroke transitions

`craft.animation.next()` clamps `duration` to `0.1..1` seconds (default `0.35`),
`bounce` to `0..0.5` (default `0`), and `keyframes` to `2..32` finite stages
(with monotonic normalized `offset` in `0..1`, or evenly distributed when
omitted):

```ts
// Elastic pop on a staying view without round-tripping per-frame JS timers
craft.animation.next({
  target: 'like-heart',
  duration: 0.42,
  curve: 'spring',
  keyframes: [
    { offset: 0, scale: 1 },
    { offset: 0.35, scaleX: 1.24, scaleY: 0.84 },
    { offset: 0.7, scale: 1.12 },
    { offset: 1, scale: 1 },
  ],
})
```

Changing an `<Svg>` shape's `strokeDashoffset` inside a `craft.animation.next()`
state update interpolates the stroke smoothly on the UI thread across iOS,
Android, and macOS (string and array `strokeDasharray` forms are both accepted).
Standalone repeating or frozen SVG attribute animations can also use numeric
SMIL `<Animate>` children targeting `strokeDashoffset`, `strokeWidth`,
`opacity`, `strokeOpacity`, or `fillOpacity` with `from`/`to`, `values`,
`easing`, `repeatCount`, and `fill="freeze"`.

#### Origin-aware transforms and 3D perspective

Set `transformOrigin` alongside `style.transform` to anchor menus, popovers, or
hinged cards to a corner or edge (`'top right'`, `'0% 100%'`, `'20px 10px'`, or
`[0.5, 0]`). iOS and macOS compensate `layer.anchorPoint` with frame/position
adjustments and Android updates `pivotX`/`pivotY` without shifting laid-out
geometry. Add a positive finite `perspective` (in points/dp, either on `style`
or inside the `transform` array) so `rotateX` and `rotateY` render with depth
foreshortening (`CATransform3D.m34 = -1 / perspective` on Apple hosts,
density-scaled `cameraDistance` on Android).

#### Continuous pan and pointer-move gestures

Interactive views (`View`, `Pressable`, `TouchableOpacity`, `TouchableHighlight`)
accept continuous gesture callbacks across iOS, Android, and macOS:

- `onPan` reports `{ state, translationX, translationY, velocityX, velocityY, x, y, normalizedX, normalizedY, width, height }`
  in logical points/dp and points/dp per second with `state` in
  `'began' | 'changed' | 'ended' | 'cancelled'`.
- `panAxis` (`'both' | 'horizontal' | 'vertical'`) locks recognition to one axis
  so orthogonal `ScrollView` / `FlatList` scrolling, row swipe reveal, and tab
  swiping keep working without fighting the pan gesture; `panEnabled={false}`
  temporarily disables recognition without detaching the handler.
- `onHoverMove` and `onPointerMove` report `{ state, x, y, normalizedX, normalizedY, width, height, pointerType }`
  where `normalizedX`/`normalizedY` are clamped to `[0, 1]` and `pointerType` is
  `'mouse' | 'touch' | 'pen' | 'unknown'`. `onHoverChange` also includes pointer
  coordinates when available (macOS `NSTrackingArea` `.mouseMoved`, iPadOS
  `UIHoverGestureRecognizer`, Android `ACTION_HOVER_MOVE`, plus active touch
  tracking for `onPointerMove`).

#### Native hold-to-confirm progress

Add `holdProgress` (`true` / `'linear'` for a horizontal fill sweep, or
`'radial'` for an expanding circular fill) to `View`, `Pressable`,
`TouchableOpacity`, or `TouchableHighlight` to render press-and-hold progress on
the UI thread:

- `holdDuration` (alias `delayLongPress`) sets the hold time in milliseconds,
  clamped to `100..10000` ms (defaults to `800` ms when `holdProgress` is set,
  or `500` ms for a plain long-press).
- `holdProgressColor` tints the native overlay clipped to the view's rounded
  bounds; `holdHaptic` triggers platform confirmation feedback on completion
  (defaults to `true` when `holdProgress` is active).
- `onHoldComplete` (falling back to `onLongPress`) fires once when the hold
  reaches 100%; `onHoldCancel` fires if released early or dragged outside touch
  slop (`16` pt on Apple hosts, `scaledTouchSlop` on Android), smoothly rolling
  the fill back over `180` ms.
- With Reduce Motion enabled (or Android animators disabled), the fill displays
  a static `0.35` hold indicator while held instead of animating continuously,
  and cancels cleanly on detach or screen transition.
