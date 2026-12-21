# Hybrid Native macOS Polish in WebView Apps (`#679`)

Craft provides two macOS desktop hosts:

- **`craft-runtime` (Zig + `WKWebView`)** — renders web-backed Stacks/Craft apps with low binary overhead and direct access to `window.craft.*` native bridges.
- **`packages/macos` (`buildMacOSNative` — Swift + AppKit + `zig-js`)** — renders genuine AppKit views (`NSToolbar`, `NSSplitViewController`, `NSTabView`, `NSBox`, `NSColorWell`, `NSFontPanel`, `NSPopover`) and pairs with `@stacksjs/components`'s `@if($native)` templates.

This guide documents how WebView apps adopt first-party macOS polish — native popup menus and native AppKit Settings windows — and when to pick **Option A** (hybrid native AppKit features inside `craft-runtime`) vs **Option B** (AppKit outer shell hosting web workspaces inside `<WebView>`).

## 1. Native Popup & Context Menus (`craft.menu.popup`)

Web `<select>` dropdowns and custom HTML context menus are clipped to the `WKWebView` viewport and lack authentic macOS vibrancy, checkmark alignment, and keyboard type-ahead.

On macOS, `craft.menu.popup(...)` presents a real `NSMenu` via `popUpMenuPositioningItem:atLocation:inView:` that extends cleanly outside window bounds and resolves with the selected item ID (or `null` if dismissed):

```ts
const rect = triggerEl.getBoundingClientRect()
const selected = await window.craft.menu.popup({
  x: rect.left,
  y: rect.bottom,
  selectedId: currentTheme,
  positioning: 'popup', // aligns the checked item directly over the trigger like NSPopUpButton
  minWidth: rect.width,
  items: [
    { id: 'light', label: 'Light', icon: 'sun.max', shortcut: 'cmd+1' },
    { id: 'dark', label: 'Dark', icon: 'moon', checked: currentTheme === 'dark' },
    { separator: true },
    {
      id: 'advanced',
      label: 'More Options',
      submenu: [
        { id: 'system', label: 'Match System', icon: 'laptopcomputer' },
      ],
    },
  ],
})

if (selected) {
  applyTheme(selected)
}
```

Supported item fields: `id`, `label`, `separator`, `checked`, `disabled`/`enabled`, `icon`/`symbol` (SF Symbols or Craft icon names), `shortcut`, and nested `submenu`. Omit `x`/`y` with `positioning: 'context'` to anchor at the current pointer location.

## 2. Hybrid Architecture Decision: Option A vs Option B

| Criterion | Option A: `craft.settings.openNative(...)` in `craft-runtime` | Option B: `packages/macos` (`webkit: true`) AppKit Shell + `<WebView>` |
| --- | --- | --- |
| **Best for** | Existing WebView / Stacks web apps wanting authentic macOS Preferences (`Cmd+,`), `NSToolbar`, `NSPopover`, and `NSMenu` without changing build pipeline | Apps needing full-height native `NSSplitViewController` sidebars/inspectors, custom Swift/AppKit layouts (`NSTabView`, `NSBox`, `NSFontPanel`, `NSColorWell`), and multi-tab `<WebView>` panes |
| **Settings Window** | Declarative schema (`style: 'preference' \| 'sidebar'`, panes, fields) hosted directly by `craft-runtime` Objective-C AppKit (`macos_native_settings.zig`) | Full STX `@if($native)` `<SettingsWindow>` compiled into `CraftMacRenderer` |
| **Persistence & State** | Streams edits via `craft.settings.onChange` (with optional `prefKey` for `craft.prefs.set`) | Shared `craft.storage` / `craft.secureStorage` / `craft.desktop.post` across native scenes |
| **Migration Cost** | Zero host migration — drop-in `window.craft.*` calls inside existing web code | Build with `buildMacOSNative({ webkit: true })` and mount web workspaces inside `<WebView tab="...">` |

**Recommended progression for Stacks/Craft apps:**

1. Start with **Option A** inside `craft-runtime`: replace web dropdowns/context menus with `craft.menu.popup(...)`, attach native `.unified` / `.preference` `NSToolbar`s via `craft.window.setToolbar(...)`, and wire `Cmd+,` (`craft.settings.onOpen`) to `craft.settings.openNative(...)`.
2. Adopt **Option B** (`packages/macos` with `webkit: true`) when an app needs arbitrary native AppKit view hierarchies across its primary window (e.g. Mail-style full-height `NSSplitViewController` + native `NSTabView`/`NSFontPanel` panes alongside embedded web content).

## 3. Option A Example: Declarative Native AppKit Settings Window

```ts
window.craft.settings.onOpen(async () => {
  const launchAtLogin = (await window.craft.prefs.get('launchAtLogin')) ?? false
  const interval = (await window.craft.prefs.get('checkInterval')) ?? '5m'

  await window.craft.settings.openNative({
    name: 'preferences',
    title: 'Settings',
    style: 'preference', // or 'sidebar'
    width: 540,
    selectedPane: 'general',
    panes: [
      {
        id: 'general',
        title: 'General',
        symbol: 'gearshape',
        fields: [
          { key: 'launchAtLogin', prefKey: 'launchAtLogin', kind: 'switch', label: 'Launch at Login', value: Boolean(launchAtLogin) },
          {
            key: 'checkInterval',
            prefKey: 'checkInterval',
            kind: 'popup',
            label: 'Check for updates',
            value: String(interval),
            options: [
              { value: '1m', label: 'Every minute' },
              { value: '5m', label: 'Every 5 minutes' },
              { value: 'manual', label: 'Manually' },
            ],
          },
          { kind: 'separator' },
          { key: 'help', kind: 'help' },
        ],
      },
      {
        id: 'appearance',
        title: 'Appearance',
        symbol: 'paintbrush',
        fields: [
          { key: 'theme', kind: 'segmented', label: 'Theme', value: 'system', options: ['Light', 'Dark', 'System'] },
          { key: 'accent', kind: 'color', label: 'Accent Color', value: '#3366cc' },
        ],
      },
    ],
  })
})

window.craft.settings.onChange(async ({ pane, key, prefKey, value }) => {
  if (prefKey && (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean')) {
    await window.craft.prefs.set(prefKey, value)
  }
  console.log('Settings updated:', pane, key, value)
})
```

Switching `.preference` toolbar tabs automatically updates the window title and smoothly animates the window's height while pinning the top edge (respecting macOS **Reduce Motion**).

## 4. Option B Integration: `packages/macos` AppKit Shell (`webkit: true`)

For apps that want a full AppKit outer shell around web workspaces, build with `packages/macos` (`webkit: true`), use native `SplitView` (`fullHeightSidebar: true`), `NSToolbar`, and `@if($native)` `<SettingsWindow>` scenes, and embed web pages in `<WebView tab="...">`. Native scenes and web views stay synchronized via `craft.desktop.post(...)` and shared storage.
