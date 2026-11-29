# Live Activities API

Craft exposes Live Activities through the browser-safe `craft-native/mobile`
entrypoint. Enable `enableLiveActivities` in the iOS app configuration before
using this API.

## Start and retain a handle

`start` returns a handle bound to the ActivityKit activity that was created.
Its `update` and `end` methods cannot affect another activity.

```ts
import { liveActivities } from 'craft-native/mobile'

const recordingActivity = await liveActivities.start({
  activityId: recording.id,
  title: 'WildLoop',
  status: 'Recording',
  distanceMeters: 0,
  durationSeconds: 0,
})

await recordingActivity.update({
  distanceMeters: 1609,
  durationSeconds: 480,
})

await recordingActivity.end({ status: 'Saved' })
```

Persist `recordingActivity.id` when the app must restore the association after
a background transition. The same activity can then be addressed explicitly:

```ts
await liveActivities.update(savedActivityId, { distanceMeters: 2400 })
await liveActivities.end(savedActivityId, { status: 'Saved' })
```

Several handles may be active at once. Each handle and explicit ID call targets
only its matching ActivityKit activity.

## Migrating singleton calls

The former singleton forms remain available for one release, but are
deprecated:

```ts
await liveActivities.update({ progress: 0.5 })
await liveActivities.end()
```

Keep the handle returned from `start`, or persist its `id`, and migrate to one
of the scoped forms above. Singleton calls select the first active activity and
cannot safely be used when more than one activity exists.

## Native STX screens and session timers

With `enableLiveActivities`, native screens expose `craft.liveActivity` over the
same process-owned ActivityKit service as the web bridge. `isAvailable()` checks
OS support and the user's current authorization; `list()` returns existing IDs.
Starting the same application `activityId` reattaches instead of creating a duplicate.
No activity is fabricated on an unsupported host.

`timerStartedAt` and `timerEndsAt` are Unix epoch **milliseconds**. The widget uses
SwiftUI's system-rendered dates, so elapsed time and countdowns advance while the
app is suspended. Send updates at meaningful state transitions and for changing
metrics, rather than every timer tick. A paused presentation uses the supplied
`durationSeconds` or `remainingSeconds`; clear timer anchors with `null` and set
`paused: true`. Resuming supplies new anchors with paused time removed.

```ts
if (await liveActivities.isAvailable()) {
  const activity = await liveActivities.start({
    activityId: 'practice-123',
    title: 'Evening unwind',
    detail: 'Relax · Sleep',
    status: 'Time remaining',
    symbol: 'moon.stars.fill',
    tint: '#30b0c7',
    deepLink: 'myapp://relax/123',
    timerStartedAt: Date.now(),
    timerEndsAt: Date.now() + 180_000,
    staleAt: Date.now() + 180_000,
    staleStatus: 'Open app to update',
    showsDistance: false,
  })
  // End when the session completes, is discarded, or its account signs out.
  await activity.end()
}
```

`deepLink` opens the session from the Lock Screen and every Dynamic Island
presentation. `symbol` is an SF Symbol; `tint` accepts a six-digit hex color.
Distance uses the device's measurement formatting, and `showsDistance: false`
hides it for sessions without GPS. Optional `heartRate` is marked privacy-sensitive.

A timer does not give JavaScript background execution or schedule future step
updates. Use `staleAt` and localized `staleStatus` when the current step may have
ended while the app was suspended. Reconcile `list()` after relaunch and end
orphaned sessions. Ending dismisses the presentation immediately.

## Staged progress: orders, deliveries, bookings

An activity that moves through stages has no clock to show. Give it `steps` and
it is drawn as a staged activity instead of a timed session: `status` is the
headline, `detail` the line under it, a segmented bar shows the stage reached,
and up to two `actions` sit below as buttons.

```ts
import { liveActivities } from 'craft-native/mobile'

const order = await liveActivities.start({
  activityId: `order-${order.id}`,
  title: 'Lupes Burritos',
  status: 'Preparing your order',
  detail: 'Arrives 12:09-12:36 PM',
  symbol: 'bag.fill',
  tint: '#c2410c',
  deepLink: 'myapp://orders/42',
  steps: 5,
  step: 2,
  stepProgress: 0.35,
  trailingText: '49-76 min',
  actions: [
    { label: 'Add items', deepLink: 'myapp://orders/42/items' },
    { label: 'Edit address', deepLink: 'myapp://orders/42/address' },
  ],
})

await order.update({ status: 'Heading your way', step: 4, trailingText: '8 min' })
await order.end({ status: 'Delivered', step: 5 })
```

| Field | Meaning |
| --- | --- |
| `steps` | Segments in the bar, 2 to 12. `null` returns to the timed presentation. |
| `step` | The stage reached, counted from 1. Segments before it are full, later ones empty; 0 fills none. |
| `stepProgress` | How much of the current segment is filled, 0 to 1. Left out, it is full. |
| `trailingText` | The compact island's trailing text, at most 16 characters. Without it the island shows `step/steps`. |
| `actions` | At most two `{ label, deepLink }` buttons; a label holds 24 characters. |
| `detailAccent` | A few words before `detail` in a tone of their own, at most 24 characters: "On-time" before "Arriving now". |
| `detailAccentTone` | `positive` (green, the default) or `warning` (orange). |
| `rating` | `{ max, value }`: a row of `max` stars (1 to 5) in place of the bar, `value` of them filled (0 when left out). |

Where each part appears:

- **Lock Screen and banner**: `title` as a small name, the headline, the detail,
  the symbol in a tinted disc, the bar, then the actions.
- **Expanded island**: the same, with `title` beside the camera and
  `trailingText` opposite it.
- **Compact island**: the symbol leading, `trailingText` trailing.
- **Minimal island**: a ring filled to the stage reached.

An update sends only what changed. A field left out keeps its value; `null`
clears `stepProgress`, `trailingText`, `actions`, `detailAccent` and `rating`.
A stale activity shows `staleStatus` as its headline, as a timed one does, and
drops the accent: "On-time" is not a thing to say about news that has gone old.

### Arriving, and the last word

The detail line can lead with an accent. The whole line stays one line:

```ts
await order.update({
  status: 'Almost here!',
  detailAccent: 'On-time',        // or 'Running late' with detailAccentTone: 'warning'
  detail: 'Arriving now',
  step: 5,
  stepProgress: 0.5,
  trailingText: 'Now',
  actions: [
    { label: 'Call', deepLink: 'myapp://orders/42/call' },
    { label: 'Message', deepLink: 'myapp://orders/42/messages' },
  ],
})
```

`step` equal to `steps` with `stepProgress: 1` (or left out) fills every
segment. A "Call" action is still a link into the app, which then opens the
dialer: a widget's link always opens its own app, whatever scheme it carries.

Ending an activity removes it at once. To leave its final state on the Lock
Screen, say for how long, and give it a `rating` to turn the bar into stars
that invite a tap:

```ts
await order.end(
  {
    status: 'Order delivered at 12:27 PM',
    detail: 'Tap to rate Lupes Burritos',
    detailAccent: null,
    rating: { max: 5 },
    actions: null,
    trailingText: 'Delivered',
  },
  { dismissAfterSeconds: 30 * 60 },
)
```

`dismissAfterSeconds` is capped at the four hours the system allows; left out
or 0, the activity leaves immediately, as it always did. The same works by id:
`liveActivities.end(id, finalState, { dismissAfterSeconds })`. A page calling
the bridge directly may also put `dismissAfterSeconds` in the final state:
`craft.liveActivity.end(id, { status: 'Saved', dismissAfterSeconds: 60 })`. The stars are a
picture, not five controls: the card opens the app at `deepLink` wherever it is
tapped, so point `deepLink` at the rating screen before ending (the link is
fixed when the activity starts; route it in the app by the order's state). The
compact island shows `trailingText`, and the minimal island a star in place of
the ring. An ended activity that is still on the Lock Screen is no longer in
`list()`, and starting its `activityId` again makes a new one.

Actions are links. A widget runs none of the app's code, so a button opens the
app at its `deepLink` and the app does the work: declare the scheme in
`urlSchemes` and handle the link as any other. An action whose link is missing
or uses `javascript:`, `data:` or `file:` is left out. The mark beside the
headline is the SF Symbol in the activity's tint: a widget cannot fetch a remote
image, and a picture per activity would need an App Group shared with the
extension.

## Updates from a server

An order changes while the app is suspended, and a suspended app sends no
updates. Start the activity with `remoteUpdates: true` and ActivityKit issues a
push token for it:

```ts
const order = await liveActivities.start({ activityId: 'order-42', title: 'Lupes Burritos', steps: 5, step: 1, remoteUpdates: true })
const token = await order.pushToken()
if (token) await fetch('/api/orders/42/live-activity', { method: 'POST', body: JSON.stringify({ token }) })
```

`pushToken()` answers the token as hex, or `null` when the app has no push
entitlement (`enablePushNotifications`), the activity was started without
`remoteUpdates`, or no token arrived within eight seconds. ActivityKit may
replace a token, so read it again when the app returns to the foreground and
send it if it changed. `liveActivities.pushToken(id)` does the same for a saved
activity id.

The server sends an APNs request with `apns-push-type: liveactivity` and
`apns-topic: <bundle id>.push-type.liveactivity` to that token. The
`content-state` is the whole state, not a patch, with the same names as here.
`status`, `distanceMeters`, `durationSeconds` and `progress` are required:

```json
{
  "aps": {
    "timestamp": 1764446400,
    "event": "update",
    "content-state": {
      "status": "Heading your way",
      "detail": "Arrives 12:20-12:30 PM",
      "distanceMeters": 0,
      "durationSeconds": 0,
      "progress": 0,
      "showsDistance": false,
      "steps": 5,
      "step": 4,
      "stepProgress": 0.5,
      "trailingText": "8 min",
      "actions": [{ "label": "Edit address", "deepLink": "myapp://orders/42/address" }]
    },
    "stale-date": 1764450000
  }
}
```

Use `"event": "end"` with a `dismissal-date` to finish the activity. Times in
the APNs envelope are seconds; times inside `content-state` are milliseconds.

`detailAccent`, `detailAccentTone` and `rating` are optional members of the
same `content-state`, so a payload written before they existed still decodes.
A pushed state is drawn as it arrives, without the app's trimming: keep the
accent short, and `rating.max` between 1 and 5. The delivered state that stays
half an hour, sent from a server:

```json
{
  "aps": {
    "timestamp": 1764448020,
    "event": "end",
    "dismissal-date": 1764449820,
    "content-state": {
      "status": "Order delivered at 12:27 PM",
      "detail": "Tap to rate Lupes Burritos",
      "distanceMeters": 0,
      "durationSeconds": 0,
      "progress": 1,
      "showsDistance": false,
      "steps": 5,
      "step": 5,
      "trailingText": "Delivered",
      "rating": { "max": 5 }
    }
  }
}
```
