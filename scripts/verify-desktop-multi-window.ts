/** Exercise the shipped Linux or Windows binary's page-to-native multi-window bridge. */
import type { ChildProcess } from 'node:child_process'
import { execFileSync, spawn } from 'node:child_process'
import { createServer } from 'node:http'
import type { AddressInfo } from 'node:net'
import { platform } from 'node:os'

const binary = process.argv[2]
if (!binary) throw new Error('usage: bun scripts/verify-desktop-multi-window.ts <craft-binary>')
const isWindows = platform() === 'win32'
const platformName = isWindows ? 'Windows' : 'Linux'

const mainPage = `<!doctype html><script>
(async () => {
  const isWindows = ${isWindows}
  const report = (step) => fetch('/report?step=' + encodeURIComponent(step), { method: 'POST' })
  const waitFor = async (step) => {
    for (let attempt = 0; attempt < 200; attempt++) {
      const status = await (await fetch('/status')).json()
      if (status.steps.includes(step)) return
      await new Promise(resolve => setTimeout(resolve, 100))
    }
    throw new Error('timed out waiting for ' + step)
  }
  const child = (cycle) => window.craft.window.open({
    name: 'settings', title: 'Child ' + cycle,
    url: location.origin + '/child?cycle=' + cycle,
    minWidth: 300, maxWidth: 1200,
  })
  const call = (action, data = {}, id = 'settings') => window.craft.window._call(action, data, id)
  const checkNativeModal = async (parentEnabled, phase, modalPresent = true) => {
    if (!isWindows) return
    const state = await (await fetch('/native-modal-state')).json()
    if (state.error || state.parent !== parentEnabled || state.main !== true ||
      state.attached !== true || state.attachedOwnedByParent !== true ||
      (modalPresent && (state.modal !== true || state.modalOwnedByParent !== true)))
      throw new Error([phase, 'Win32 modality was not parent-scoped:', JSON.stringify(state)].join(' '))
  }
  const waitFocused = async (id, label) => {
    for (let attempt = 0; attempt < 40; attempt++) {
      if ((await call('getState', {}, id)).isFocused) return
      await new Promise(resolve => setTimeout(resolve, 100))
    }
    throw new Error([label, 'window did not receive focus'].join(': '))
  }
  const checkNativeLinuxParent = async () => {
    if (isWindows) return
    let state
    for (let attempt = 0; attempt < 30; attempt++) {
      state = await (await fetch('/native-linux-parent-state')).json()
      if (state.attachedTransientForParent && state.modalTransientForParent &&
        state.attachedAboveParent && state.modalAboveParent) return
      await new Promise(resolve => setTimeout(resolve, 100))
    }
    throw new Error(['Linux transient ownership or stacking was wrong:', JSON.stringify(state)].join(' '))
  }
  const waitSize = async (predicate, label) => {
    let lastSize = null
    for (let attempt = 0; attempt < 40; attempt++) {
      const size = await call('getSize')
      lastSize = size
      if (predicate(size)) return size
      await new Promise(resolve => setTimeout(resolve, 100))
    }
    const details = { lastSize }
    try { details.bounds = await call('getBounds') }
    catch (error) { details.boundsError = String(error) }
    try { details.state = await call('getState') }
    catch (error) { details.stateError = String(error) }
    if (!isWindows) {
      try {
        const title = await call('getTitle')
        const res = await fetch('/native-linux-window-geometry?title=' + encodeURIComponent(title))
        details.linuxGeometry = await res.json()
      }
      catch (error) { details.linuxGeometryError = String(error) }
    }
    throw new Error(label + ': child size never reached expected bounds (' + JSON.stringify(details) + ')')
  }
  const waitWindowEvent = (name, id = 'settings') => new Promise((resolve, reject) => {
    const listener = (event) => {
      if (event.detail.windowId !== id) return
      clearTimeout(timeout)
      window.removeEventListener('craft:window:' + name, listener)
      resolve()
    }
    const timeout = setTimeout(() => {
      window.removeEventListener('craft:window:' + name, listener)
      reject(new Error(name + ' event missing'))
    }, 10000)
    window.addEventListener('craft:window:' + name, listener)
  })
  const checkRacedEvaluation = async (pending, label) => {
    let timer
    const timeout = new Promise((_, reject) => {
      timer = setTimeout(() => reject(new Error(label + ' evaluation never settled')), 10000)
    })
    try {
      const outcome = await Promise.race([
        pending.then(value => ({ value }), error => ({ error })),
        timeout,
      ])
      // Evaluation may win the race. If navigation/close wins, it must reject
      // the surviving creator page, never leave its promise stranded.
      if (outcome.error) {
        if (outcome.error.code !== 'CANCELLED') throw new Error(label + ' rejected with ' + outcome.error.code)
      }
      else if (outcome.value !== 42) throw new Error(label + ' returned a stale result')
    }
    finally { clearTimeout(timer) }
  }
  try {
    if (!window.craft || !window.craft.window || !window.craft.window.open)
      throw new Error('document-start Craft bridge missing')
    await report('main')
    const first = await child(1)
    if (first.name !== 'settings') throw new Error('wrong child handle')
    await waitFor('child-1')
    for (const [name, options] of [
      ['unknown parent was accepted', { name: 'invalid-parent', parent: 'not-open', html: '<!doctype html>' }],
      ['parentless modal was accepted', { name: 'invalid-modal', modal: true, html: '<!doctype html>' }],
      ['global topmost modal was accepted', { name: 'invalid-topmost', parent: 'settings', modal: true, alwaysOnTop: true, html: '<!doctype html>' }],
    ]) {
      let rejected = false
      try { await window.craft.window.open(options) }
      catch (_) { rejected = true }
      if (!rejected) throw new Error(name)
    }
    const attached = await window.craft.window.open({
      name: 'attached', title: 'Attached desktop child', parent: 'settings',
      html: '<!doctype html><title>Attached desktop child</title>',
    })
    if (attached.name !== 'attached' || (await call('getState', {}, attached.name)).isVisible !== true)
      throw new Error('native owned child was not created and shown')
    const modal = await window.craft.window.open({
      name: 'modal', title: 'Parent-scoped modal', parent: 'settings', modal: true,
      html: '<!doctype html><title>Parent-scoped modal</title>',
    })
    if (modal.name !== 'modal' || (await call('getState', {}, modal.name)).isVisible !== true)
      throw new Error('parent-scoped modal was not created and shown')
    await checkNativeModal(false, 'visible')
    if (!isWindows) {
      await checkNativeLinuxParent()
      await call('focus', {}, 'main')
      await waitFocused('main', 'unrelated main window during Linux modal')
      await call('focus', {}, attached.name)
      await waitFocused(attached.name, 'non-modal sibling during Linux modal')
      await call('focus', {}, modal.name)
      await waitFocused(modal.name, 'Linux modal after sibling focus')
    }
    let reparented = false
    try { await window.craft.window.open({ name: 'modal', parent: 'main', modal: true, html: '<!doctype html>' }) }
    catch (_) { reparented = true }
    if (!reparented) throw new Error('live modal accepted a different parent')
    await call('hide', {}, modal.name)
    if ((await call('getState', {}, modal.name)).isVisible !== false)
      throw new Error('modal did not hide')
    await checkNativeModal(true, 'hidden')
    await call('show', {}, modal.name)
    if ((await call('getState', {}, modal.name)).isVisible !== true)
      throw new Error('modal did not reopen')
    await checkNativeModal(false, 'reopened')
    const modalClosed = waitWindowEvent('close', modal.name)
    await call('close', {}, modal.name)
    await modalClosed
    await checkNativeModal(true, 'closed', false)
    let removed = false
    try { await call('getState', {}, modal.name) }
    catch (_) { removed = true }
    if (!removed) throw new Error('closed modal retained a stale handle')
    const bounds = await window.craft.window._call('getBounds', {}, 'settings')
    if (!(bounds.width > 0 && bounds.height > 0)) throw new Error('child bounds not routed to creator')
    const state = await call('getState')
    if (state.isVisible !== true || state.isMinimized !== false || state.isFullscreen !== false
      || state.isAlwaysOnTop !== false || !(state.bounds.width > 0 && state.bounds.height > 0))
      throw new Error('child getState did not describe the addressed native window')
    await call('toggle')
    if ((await call('getState')).isVisible !== false)
      throw new Error('toggle did not hide the addressed child')
    if ((await call('getState', {}, 'main')).isVisible !== true)
      throw new Error('toggling the child hid the main window')
    await call('toggle')
    if ((await call('getState')).isVisible !== true)
      throw new Error('toggle did not show the addressed child again')
    await call('setSize', { width: 100, height: 100 })
    await waitSize(size => size.width >= 280, 'one-axis creation limits')
    await window.craft.window._call('setSize', { width: 640, height: 480 }, 'settings')
    let resized = false
    for (let attempt = 0; attempt < 40; attempt++) {
      const size = await window.craft.window._call('getSize', {}, 'settings')
      if (Math.abs(size.width - 640) <= 40 && Math.abs(size.height - 480) <= 40) {
        resized = true
        break
      }
      await new Promise(resolve => setTimeout(resolve, 100))
    }
    if (!resized) throw new Error('live child resize did not change its size')
    const title = await window.craft.window._call('getTitle', {}, 'settings')
    if (title !== 'Child 1') throw new Error('child title not routed to creator: ' + title)
    const [childTitle, answer, localTitle] = await Promise.all([
      call('executeJavaScript', { code: 'document.title' }),
      call('executeJavaScript', { code: '21 * 2' }),
      call('executeJavaScript', { code: 'document.title' }, 'main'),
    ])
    if (childTitle !== 'Child 1' || answer !== 42 || localTitle === 'Child 1')
      throw new Error('concurrent evaluations answered the wrong requesting page')
    const object = await call('executeJavaScript', { code: '({ nested: [true, "child"] })' })
    if (object?.nested?.[0] !== true || object.nested[1] !== 'child')
      throw new Error('child evaluation lost its JSON result')
    const undefinedResult = await call('executeJavaScript', { code: 'undefined' })
    if (undefinedResult !== null)
      throw new Error('undefined evaluation did not resolve as null: ' + JSON.stringify(undefinedResult))
    let rejected = false
    try { await call('executeJavaScript', { code: 'throw new Error("evaluation failed")' }) }
    catch (error) { rejected = error?.code === 'NATIVE_CALL_FAILED' }
    if (!rejected) throw new Error('a JavaScript exception did not reject the requesting page')

    const mainBefore = await call('getBounds', {}, 'main')
    await call('setBounds', { x: bounds.x + 20, y: bounds.y + 15, width: 700, height: 500 })
    await waitSize(size => Math.abs(size.width - 700) <= 40 && Math.abs(size.height - 500) <= 40, 'setBounds')
    const moved = await call('getBounds')
    if (isWindows && (Math.abs(moved.x - bounds.x - 20) > 16 || Math.abs(moved.y - bounds.y - 15) > 16))
      throw new Error('setBounds did not move the addressed Windows child')
    await call('center')
    const centered = await call('getBounds')
    if (!Number.isFinite(centered.x) || !Number.isFinite(centered.y))
      throw new Error('center returned invalid child coordinates')
    await call('moveBy', { dx: 40.5, dy: 29.5 })
    const movedBy = await call('getBounds')
    if (isWindows && (Math.abs(movedBy.x - centered.x - 41) > 16 || Math.abs(movedBy.y - centered.y - 30) > 16))
      throw new Error('moveBy did not move the addressed Windows child')
    await call('setResizable', { resizable: false })
    if (await call('isResizable') !== false) throw new Error('child stayed resizable')
    await call('setResizable', { resizable: true })
    if (await call('isResizable') !== true) throw new Error('child stayed fixed-size')
    if (await call('isAlwaysOnTop') !== false) throw new Error('child unexpectedly started topmost')
    await call('setAlwaysOnTop', { alwaysOnTop: true })
    if (await call('isAlwaysOnTop') !== true) throw new Error('child did not become topmost')
    if ((await call('getState')).isAlwaysOnTop !== true)
      throw new Error('child getState did not reflect its topmost setting')
    if (await call('isAlwaysOnTop', {}, 'main') !== false)
      throw new Error('child topmost setting leaked to the main window')
    if ((await call('getState', {}, 'main')).isAlwaysOnTop !== false)
      throw new Error('child getState leaked to the main window')
    await call('setAlwaysOnTop', { alwaysOnTop: false })
    if (await call('isAlwaysOnTop') !== false) throw new Error('child stayed topmost')
    await call('flashFrame', { flash: true })
    await call('flashFrame', { flash: false })
    await call('setMinimumSize', { width: 600, height: 420 })
    await call('setMaximumSize', { width: 820, height: 620 })
    await call('setSize', { width: 300, height: 200 })
    await waitSize(size => size.width >= 580 && size.width <= 640 && size.height >= 400 && size.height <= 460, 'minimum size')
    await call('setSize', { width: 1000, height: 800 })
    await waitSize(size => size.width >= 780 && size.width <= 860 && size.height >= 580 && size.height <= 660, 'maximum size')
    await call('setMinSize', { width: 650, height: 460 })
    await call('setMaxSize', { width: 780, height: 570 })
    await call('setSize', { width: 100, height: 100 })
    await waitSize(size => size.width >= 630 && size.width <= 690 && size.height >= 440 && size.height <= 500, 'setMinSize alias')
    await call('setSize', { width: 1000, height: 800 })
    await waitSize(size => size.width >= 740 && size.width <= 820 && size.height >= 530 && size.height <= 610, 'setMaxSize alias')
    await call('setMinSize', { width: 1, height: 1 })
    await call('setMaxSize', { width: 4096, height: 4096 })
    await call('setSize', { width: 700, height: 500 })
    await waitSize(size => Math.abs(size.width - 700) <= 40 && Math.abs(size.height - 500) <= 40, 'restored size')
    if (isWindows) {
      const entered = waitWindowEvent('enter-fullscreen')
      await call('setFullscreen', { fullscreen: true })
      await entered
      const left = waitWindowEvent('leave-fullscreen')
      await call('toggleFullscreen')
      await left
    }
    else {
      // Openbox handles focus and stacking above; fullscreen support varies
      // across virtual-display and window-manager configurations.
      await call('setFullscreen', { fullscreen: true })
      await call('toggleFullscreen')
      await call('setFullscreen', { fullscreen: false })
    }
    const mainAfter = await call('getBounds', {}, 'main')
    if (Math.abs(mainAfter.width - mainBefore.width) > 40 || Math.abs(mainAfter.height - mainBefore.height) > 40)
      throw new Error('child controls changed the main window size')
    await report('controls')

    const navigatingEvaluation = call('executeJavaScript', {
      code: '(() => { const until = Date.now() + 250; while (Date.now() < until) {} return 42 })()',
    })
    await call('loadURL', { url: location.origin + '/child?cycle=1&reload=1' })
    await waitFor('child-1-reloaded')
    await checkRacedEvaluation(navigatingEvaluation, 'navigation')
    if (await call('executeJavaScript', { code: 'document.title' }) !== 'Child 1')
      throw new Error('new child page did not answer after navigation')

    const [queuedA, queuedB] = await Promise.all([
      window.craft.window.open({ name: 'queue-a', title: 'Child queue-a', url: location.origin + '/child?cycle=queue-a', alwaysOnTop: true }),
      window.craft.window.open({ name: 'queue-b', title: 'Child queue-b', url: location.origin + '/child?cycle=queue-b' }),
    ])
    if (queuedA.name !== 'queue-a' || queuedB.name !== 'queue-b')
      throw new Error('concurrent child opens returned the wrong handles')
    await waitFor('child-queue-a')
    await waitFor('child-queue-b')
    if (await call('isAlwaysOnTop', {}, 'queue-a') !== true || await call('isAlwaysOnTop', {}, 'queue-b') !== false)
      throw new Error('creation topmost option did not stay with its own child')
    const ownerResize = waitWindowEvent('resize')
    await call('setSize', { width: 740, height: 530 })
    await ownerResize
    await waitFor('settings-local-resize')
    // The queue pages have installed their listeners before reporting ready.
    // Give an accidentally broadcast event time to reach either one.
    await new Promise(resolve => setTimeout(resolve, 300))
    await report('owned-events')
    const queueClosed = new Set()
    const queueClosedDone = new Promise((resolve, reject) => {
      const timeout = setTimeout(() => reject(new Error('queued child close events missing')), 20000)
      window.addEventListener('craft:window:close', (event) => {
        if (event.detail.windowId !== 'queue-a' && event.detail.windowId !== 'queue-b') return
        queueClosed.add(event.detail.windowId)
        if (queueClosed.size !== 2) return
        clearTimeout(timeout)
        resolve()
      })
    })
    await window.craft.window._call('close', {}, 'queue-a')
    await window.craft.window._call('close', {}, 'queue-b')
    await queueClosedDone
    for (const name of ['queue-a', 'queue-b']) {
      let rejected = false
      try { await window.craft.window._call('getBounds', {}, name) }
      catch (_) { rejected = true }
      if (!rejected) throw new Error('closed queued child still answered a read: ' + name)
    }
    await report('queued-closed')

    const closed = new Promise((resolve, reject) => {
      const timeout = setTimeout(() => reject(new Error('child close event missing')), 20000)
      window.addEventListener('craft:window:close', (event) => {
        if (event.detail.windowId !== 'settings') return
        clearTimeout(timeout)
        resolve()
      })
    })
    const attachedClosed = new Promise((resolve, reject) => {
      const timeout = setTimeout(() => reject(new Error('attached child close event missing')), 20000)
      window.addEventListener('craft:window:close', (event) => {
        if (event.detail.windowId !== 'attached') return
        clearTimeout(timeout)
        resolve()
      })
    })
    const closingEvaluation = call('executeJavaScript', {
      code: '(() => { const until = Date.now() + 250; while (Date.now() < until) {} return 42 })()',
    })
    await window.craft.window._call('close', {}, 'settings')
    await closed
    await attachedClosed
    let attachedForgotten = false
    try { await call('getState', {}, 'attached') }
    catch (_) { attachedForgotten = true }
    if (!attachedForgotten) throw new Error('destroyed parent left its attached child registered')
    await checkRacedEvaluation(closingEvaluation, 'close')
    await report('closed')
    const survivingMain = await window.craft.window._call('getBounds', {}, 'main')
    if (!(survivingMain.width > 0 && survivingMain.height > 0))
      throw new Error('closing child invalidated main controller')
    let staleRejected = false
    try { await window.craft.window._call('getBounds', {}, 'settings') }
    catch (_) { staleRejected = true }
    if (!staleRejected) throw new Error('destroyed child still answered a read')

    const second = await child(2)
    if (second.name !== 'settings') throw new Error('reopened child has wrong handle')
    await waitFor('child-2')
    const attachedAgain = await window.craft.window.open({
      name: 'attached', title: 'Attached after parent recreation', parent: 'settings',
      html: '<!doctype html><title>Attached after parent recreation</title>',
    })
    if (attachedAgain.name !== 'attached' || (await call('getState', {}, attachedAgain.name)).isVisible !== true)
      throw new Error('attached name could not be reused after its original parent was destroyed')
    const reopenedTitle = await window.craft.window._call('getTitle', {}, 'settings')
    if (reopenedTitle !== 'Child 2') throw new Error('reopened child retained stale title')
    await waitFor('grandchild-opened')
    await waitFor('child-grandchild')
    let unrelatedParentRejected = false
    try {
      await window.craft.window.open({
        name: 'invalid-unrelated-parent', parent: 'grandchild', html: '<!doctype html>',
      })
    }
    catch (_) { unrelatedParentRejected = true }
    if (!unrelatedParentRejected) throw new Error('a page parented a window under another page’s child')
    let liveOwnerRejected = false
    try {
      await window.craft.window.open({ name: 'grandchild', title: 'Wrong owner', url: location.origin + '/child?cycle=grandchild' })
    }
    catch (_) { liveOwnerRejected = true }
    if (!liveOwnerRejected) throw new Error('another page acquired a child with a live creator')
    const creatorClosed = waitWindowEvent('close')
    await call('close')
    await creatorClosed
    let repeatedAttachmentForgotten = false
    try { await call('getState', {}, 'attached') }
    catch (_) { repeatedAttachmentForgotten = true }
    if (!repeatedAttachmentForgotten) throw new Error('recreated parent left its attached child registered')
    if (await call('getTitle', {}, 'grandchild') !== 'Child grandchild')
      throw new Error('unparented child did not survive creator destruction')
    const adopted = await window.craft.window.open({ name: 'grandchild', title: 'Child grandchild', url: location.origin + '/child?cycle=grandchild' })
    if (adopted.name !== 'grandchild') throw new Error('orphaned child could not be adopted')
    await call('executeJavaScript', { code: 'window.__expectAdoptedResize = true' }, 'grandchild')
    const adoptedResize = new Promise((resolve, reject) => {
      const listener = (event) => {
        if (event.detail.windowId !== 'grandchild') return
        clearTimeout(timeout)
        window.removeEventListener('craft:window:resize', listener)
        resolve()
      }
      const timeout = setTimeout(() => {
        window.removeEventListener('craft:window:resize', listener)
        reject(new Error('adopted child event did not reach its new creator'))
      }, 10000)
      window.addEventListener('craft:window:resize', listener)
    })
    await call('setSize', { width: 760, height: 540 }, 'grandchild')
    await adoptedResize
    await waitFor('grandchild-local-resize')
    await call('close', {}, 'grandchild')
    await report('orphan-adopted')
    await report('done')
  }
  catch (error) {
    await fetch('/report?error=' + encodeURIComponent(String(error?.message ?? JSON.stringify(error))), { method: 'POST' })
  }
})()
</script>`

const childPage = `<!doctype html><script>
(async () => {
  try {
    const cycle = new URLSearchParams(location.search).get('cycle')
    const reloaded = new URLSearchParams(location.search).has('reload')
    const expectedTitle = ['Child', cycle].join(' ')
    document.title = expectedTitle
    const bounds = await window.craft.window._call('getBounds', {}, 'main')
    const title = await window.craft.window._call('getTitle', {}, 'main')
    if (!(bounds.width > 0 && bounds.height > 0) || title !== expectedTitle)
      throw new Error('child page read targeted another webview')
    const ownTitle = await window.craft.window._call('executeJavaScript', { code: 'document.title' }, 'main')
    if (ownTitle !== expectedTitle)
      throw new Error('child evaluation reply escaped to its creator page')
    const ownedWindows = new Set(cycle === '2' ? ['main', 'grandchild'] : ['main'])
    for (const name of ['focus', 'blur', 'move', 'resize', 'minimize', 'restore', 'enter-fullscreen', 'leave-fullscreen', 'close']) {
      window.addEventListener('craft:window:' + name, event => {
        if (!ownedWindows.has(event.detail.windowId))
          fetch('/report?error=' + encodeURIComponent('unrelated window ' + name + ' reached ' + cycle), { method: 'POST' })
      })
    }
    window.addEventListener('craft:window:resize', event => {
      if (event.detail.windowId !== 'main') return
      if (cycle === '1' && reloaded)
        fetch('/report?step=settings-local-resize', { method: 'POST' })
      if (cycle === 'grandchild' && window.__expectAdoptedResize)
        fetch('/report?step=grandchild-local-resize', { method: 'POST' })
    })
    if (cycle === '2') {
      const grandchild = await window.craft.window.open({
        name: 'grandchild', title: 'Child grandchild', url: location.origin + '/child?cycle=grandchild',
      })
      if (grandchild.name !== 'grandchild') throw new Error('child page opened the wrong grandchild')
      await fetch('/report?step=grandchild-opened', { method: 'POST' })
    }
    await fetch('/report?step=child-' + cycle + (reloaded ? '-reloaded' : ''), { method: 'POST' })
  }
  catch (error) {
    await fetch('/report?error=' + encodeURIComponent(String(error)), { method: 'POST' })
  }
})()
</script>`

// Windows: the Win32 window probe is C# that PowerShell compiles with
// Add-Type. Compiling it costs seconds on a cold runner (once it took longer
// than the 15 s a per-request PowerShell was given, and failed the smoke on
// infrastructure, not on Craft). One PowerShell compiles it before Craft
// starts and then answers each request on stdin with one JSON line; the server
// never blocks on it.
const windowProbeScript = `
$signature = @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
public sealed class CraftNativeWindow {
  public string title { get; set; }
  public long handle { get; set; }
  public long owner { get; set; }
  public bool enabled { get; set; }
}
public static class CraftWindowProbe {
  [return: MarshalAs(UnmanagedType.Bool)]
  public delegate bool EnumWindowsProc(IntPtr window, IntPtr state);
  [DllImport("user32.dll", SetLastError = true)]
  [return: MarshalAs(UnmanagedType.Bool)]
  public static extern bool EnumWindows(EnumWindowsProc callback, IntPtr state);
  [DllImport("user32.dll")]
  public static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)]
  public static extern int GetWindowText(IntPtr window, StringBuilder title, int capacity);
  [DllImport("user32.dll")]
  [return: MarshalAs(UnmanagedType.Bool)]
  public static extern bool IsWindowEnabled(IntPtr window);
  [DllImport("user32.dll")]
  public static extern IntPtr GetWindow(IntPtr window, uint command);

  public static CraftNativeWindow[] Snapshot(uint targetProcess) {
    var rows = new List<CraftNativeWindow>();
    // Enumeration stays inside the compiled callback. A PowerShell script
    // callback enters its runspace once for every window on the desktop,
    // including windows belonging to unrelated processes.
    EnumWindowsProc callback = delegate(IntPtr handle, IntPtr state) {
      uint processId;
      GetWindowThreadProcessId(handle, out processId);
      if (processId == targetProcess) {
        var title = new StringBuilder(512);
        GetWindowText(handle, title, title.Capacity);
        rows.Add(new CraftNativeWindow {
          title = title.ToString(), handle = handle.ToInt64(),
          owner = GetWindow(handle, 4).ToInt64(), enabled = IsWindowEnabled(handle)
        });
      }
      return true;
    };
    if (!EnumWindows(callback, IntPtr.Zero))
      throw new Win32Exception(Marshal.GetLastWin32Error());
    return rows.ToArray();
  }
}
'@
Add-Type -TypeDefinition $signature
[Console]::Out.WriteLine('ready')
[Console]::Out.Flush()
while ($null -ne ($line = [Console]::In.ReadLine())) {
  $script:probeRows = [CraftWindowProbe]::Snapshot([uint32]$line)
  function Enabled([string]$title) {
    $matches = @($script:probeRows | Where-Object { $_.title -eq $title })
    if ($matches.Count -eq 0) { return $null }
    return $matches[0].enabled
  }
  function OwnedBy([string]$childTitle, [string]$parentTitle) {
    $children = @($script:probeRows | Where-Object { $_.title -eq $childTitle })
    $parents = @($script:probeRows | Where-Object { $_.title -eq $parentTitle })
    if ($children.Count -eq 0 -or $parents.Count -eq 0) { return $false }
    return $children[0].owner -eq $parents[0].handle
  }
  $state = @{
    main = (Enabled 'Craft App')
    parent = (Enabled 'Child 1')
    modal = (Enabled 'Parent-scoped modal')
    attached = (Enabled 'Attached desktop child')
    modalOwnedByParent = (OwnedBy 'Parent-scoped modal' 'Child 1')
    attachedOwnedByParent = (OwnedBy 'Attached desktop child' 'Child 1')
    windows = @($script:probeRows)
  }
  [Console]::Out.WriteLine(($state | ConvertTo-Json -Compress -Depth 4))
  [Console]::Out.Flush()
}
`
let windowProbe: ChildProcess | undefined
let windowProbeOutput = ''
const windowProbeLines: string[] = []
const windowProbeWaiters: Array<{ resolve: (line: string) => void, reject: (error: Error) => void }> = []
function nextProbeLine(timeoutMs: number, what: string): Promise<string> {
  const queued = windowProbeLines.shift()
  if (queued !== undefined) return Promise.resolve(queued)
  return new Promise((resolve, reject) => {
    const waiter = {
      resolve: (line: string) => { clearTimeout(timer); resolve(line) },
      reject: (error: Error) => { clearTimeout(timer); reject(error) },
    }
    const timer = setTimeout(() => {
      windowProbeWaiters.splice(windowProbeWaiters.indexOf(waiter), 1)
      reject(new Error(`${what} timed out after ${timeoutMs} ms: ${windowProbeOutput.slice(-2000)}`))
    }, timeoutMs)
    windowProbeWaiters.push(waiter)
  })
}
async function startWindowProbe(): Promise<void> {
  windowProbe = spawn('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', windowProbeScript], {
    stdio: ['pipe', 'pipe', 'pipe'],
  })
  let partial = ''
  windowProbe.stdout!.on('data', (chunk) => {
    partial += chunk.toString()
    let newline = partial.indexOf('\n')
    while (newline >= 0) {
      const line = partial.slice(0, newline).trim()
      partial = partial.slice(newline + 1)
      if (line) {
        const waiter = windowProbeWaiters.shift()
        if (waiter) waiter.resolve(line)
        else windowProbeLines.push(line)
      }
      newline = partial.indexOf('\n')
    }
  })
  windowProbe.stderr!.on('data', (chunk) => { windowProbeOutput = (windowProbeOutput + chunk.toString()).slice(-8000) })
  windowProbe.once('exit', (code) => {
    const error = new Error(`window probe exited (${code}): ${windowProbeOutput.slice(-2000)}`)
    for (const waiter of windowProbeWaiters.splice(0)) waiter.reject(error)
  })
  const ready = await nextProbeLine(120_000, 'compiling the window probe')
  if (ready !== 'ready') throw new Error(`window probe did not start: ${ready}`)
}
let windowProbeQueue: Promise<unknown> = Promise.resolve()
function probeWindows(): Promise<string> {
  const request = windowProbeQueue.then(() => {
    if (!windowProbe || windowProbe.exitCode !== null || !child.pid) throw new Error('window probe is not running')
    windowProbe.stdin!.write(`${child.pid}\n`)
    return nextProbeLine(15_000, 'probing Win32 windows')
  })
  windowProbeQueue = request.catch(() => {})
  return request
}

const steps = new Set<string>()
const requests: string[] = []
let x11Display = ''
let x11Authority = ''
let resolveDone!: () => void
let rejectDone!: (error: Error) => void
const done = new Promise<void>((resolve, reject) => {
  resolveDone = resolve
  rejectDone = reject
})
let startedAt = Date.now()

function snapshotWindowsProcesses(): string {
  if (!isWindows) return ''
  try {
    const out = execFileSync('powershell.exe', [
      '-NoProfile', '-NonInteractive', '-Command',
      "Get-CimInstance Win32_Process -Filter \"Name='craft.exe' OR Name='msedgewebview2.exe'\" | Select-Object ProcessId,ParentProcessId,Name,CreationDate | ConvertTo-Json -Compress",
    ], { encoding: 'utf8', timeout: 5_000 }).trim()
    return out || '[]'
  }
  catch (error) {
    return `unavailable (${String(error)})`
  }
}

const server = createServer((request, response) => {
  const url = new URL(request.url ?? '/', 'http://127.0.0.1')
  requests.push(`+${Date.now() - startedAt}ms ${url.pathname}`)
  if (url.pathname === '/main' || url.pathname === '/child') {
    response.setHeader('content-type', 'text/html; charset=utf-8')
    response.end(url.pathname === '/main' ? mainPage : childPage)
  }
  else if (url.pathname === '/status') {
    response.setHeader('content-type', 'application/json')
    response.end(JSON.stringify({ steps: [...steps] }))
  }
  else if (url.pathname === '/native-modal-state' && isWindows) {
    probeWindows().then((output) => {
      response.setHeader('content-type', 'application/json')
      response.end(output)
    }, (error) => {
      response.writeHead(500, { 'content-type': 'application/json' })
      response.end(JSON.stringify({ error: String(error) }))
    })
  }
  else if (url.pathname === '/native-linux-parent-state' && !isWindows) {
    try {
      if (!/^:\d+(?:\.\d+)?$/.test(x11Display) || !x11Authority)
        throw new Error('Openbox display context was not reported by the launcher')
      const env = { ...process.env, DISPLAY: x11Display, XAUTHORITY: x11Authority }
      const x11 = (args: string[]) => execFileSync(args[0]!, args.slice(1), {
        encoding: 'utf8', env, timeout: 10_000,
      })
      const managed = x11(['wmctrl', '-l'])
      const windowId = (title: string) => {
        const row = managed.split(/\r?\n/).find(line => line.trimEnd().endsWith(` ${title}`))
        const id = row?.match(/^\s*(0x[0-9a-f]+)/i)?.[1]
        if (!id) throw new Error(`Openbox did not list ${title}: ${managed}`)
        return BigInt(id)
      }
      const parent = windowId('Child 1')
      const attached = windowId('Attached desktop child')
      const modal = windowId('Parent-scoped modal')
      const transientFor = (id: bigint) => {
        const property = x11(['xprop', '-id', `0x${id.toString(16)}`, 'WM_TRANSIENT_FOR'])
        const owner = property.match(/0x[0-9a-f]+/i)?.[0]
        return owner ? BigInt(owner) : null
      }
      const stack = x11(['xprop', '-root', '_NET_CLIENT_LIST_STACKING'])
        .match(/0x[0-9a-f]+/gi)?.map(id => BigInt(id)) ?? []
      const parentIndex = stack.indexOf(parent)
      response.setHeader('content-type', 'application/json')
      response.end(JSON.stringify({
        attachedTransientForParent: transientFor(attached) === parent,
        modalTransientForParent: transientFor(modal) === parent,
        attachedAboveParent: parentIndex >= 0 && stack.indexOf(attached) > parentIndex,
        modalAboveParent: parentIndex >= 0 && stack.indexOf(modal) > parentIndex,
        managed,
        stack: stack.map(id => `0x${id.toString(16)}`),
      }))
    }
    catch (error) {
      response.writeHead(500, { 'content-type': 'application/json' })
      response.end(JSON.stringify({ error: String(error) }))
    }
  }
  else if (url.pathname === '/native-linux-window-geometry' && !isWindows) {
    try {
      if (!/^:\d+(?:\.\d+)?$/.test(x11Display) || !x11Authority)
        throw new Error('Openbox display context was not reported by the launcher')
      const env = { ...process.env, DISPLAY: x11Display, XAUTHORITY: x11Authority }
      const x11 = (args: string[]) => execFileSync(args[0]!, args.slice(1), {
        encoding: 'utf8', env, timeout: 10_000,
      })
      const title = url.searchParams.get('title') || 'Child 1'
      const managed = x11(['wmctrl', '-lG'])
      const row = managed.split(/\r?\n/).find(line => line.trimEnd().endsWith(` ${title}`))
      const id = row?.match(/^\s*(0x[0-9a-f]+)/i)?.[1] ?? null
      const hints = id ? x11(['xprop', '-id', id, 'WM_NORMAL_HINTS', '_NET_WM_STATE']).trim() : null
      response.setHeader('content-type', 'application/json')
      response.end(JSON.stringify({ title, windowId: id, wmctrlRow: row ?? null, hints, managed: managed.trim() }))
    }
    catch (error) {
      response.writeHead(500, { 'content-type': 'application/json' })
      response.end(JSON.stringify({ error: String(error) }))
    }
  }
  else if (url.pathname === '/report') {
    const error = url.searchParams.get('error')
    const step = url.searchParams.get('step')
    if (error) rejectDone(new Error(error))
    if (step) steps.add(step)
    response.end('ok')
    if (step === 'done') {
      const required = ['main', 'child-1', 'controls', 'child-1-reloaded', 'child-queue-a', 'child-queue-b', 'settings-local-resize', 'owned-events', 'queued-closed', 'closed', 'child-2', 'grandchild-opened', 'child-grandchild', 'grandchild-local-resize', 'orphan-adopted', 'done']
      if (required.every(name => steps.has(name))) resolveDone()
      else rejectDone(new Error(`incomplete smoke steps: ${[...steps].join(', ')}`))
    }
  }
  else {
    response.writeHead(404).end()
  }
})

await new Promise<void>((resolve, reject) => {
  server.once('error', reject)
  server.listen(0, '127.0.0.1', resolve)
})
const port = (server.address() as AddressInfo).port
if (isWindows) await startWindowProbe()
startedAt = Date.now()
const child = spawn(isWindows ? binary : 'timeout', isWindows
  ? ['--url', `http://127.0.0.1:${port}/main`]
  : ['110s', 'sh', 'scripts/run-linux-with-wm.sh', binary, '--url', `http://127.0.0.1:${port}/main`], {
  detached: !isWindows,
  env: isWindows ? { ...process.env, CRAFT_WINDOWS_STARTUP_TRACE: '1' } : { ...process.env, CRAFT_X11_CONTEXT: '1' },
  stdio: ['ignore', 'pipe', 'pipe'],
})
let output = ''
child.stdout.on('data', chunk => {
  output = (output + chunk.toString()).slice(-16_000)
  const context = output.match(/CRAFT_X11_CONTEXT\t([^\t\r\n]+)\t([^\r\n]+)/)
  if (context) {
    x11Display = context[1]!
    x11Authority = context[2]!
    output = output.replace(context[0], 'CRAFT_X11_CONTEXT [redacted]')
  }
})
child.stderr.on('data', chunk => { output = (output + chunk.toString()).slice(-16_000) })
child.once('error', error => rejectDone(error))
child.once('exit', (code, signal) => rejectDone(new Error(`Craft exited before smoke completed (${code ?? signal}, ${Date.now() - startedAt} ms)`)))
const timer = setTimeout(() => rejectDone(new Error(`${platformName} multi-window smoke timed out`)), 100_000)

try {
  await done
  console.log(`${platformName} multi-window smoke passed: ${[...steps].join(', ')}`)
}
catch (error) {
  const procState = `pid=${child.pid ?? 'none'} exit=${child.exitCode ?? 'running'} signal=${child.signalCode ?? 'none'}`
  const winProcesses = isWindows ? `\nWindows processes: ${snapshotWindowsProcesses()}` : ''
  throw new Error(`${String(error)}\nElapsed: ${Date.now() - startedAt} ms\nChild: ${procState}\nHTTP requests: ${requests.join(', ')}${winProcesses}\nCraft output:\n${output}`)
}
finally {
  clearTimeout(timer)
  if (child.pid) {
    try {
      if (isWindows) child.kill()
      else process.kill(-child.pid, 'SIGTERM')
    }
    catch { /* The process group may have already exited. */ }
  }
  windowProbe?.stdin?.end()
  windowProbe?.kill()
  await new Promise<void>(resolve => server.close(() => resolve()))
}
