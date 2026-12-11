import { afterAll, beforeAll, expect, test } from 'bun:test'
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import process from 'node:process'
import { buildMacOSNative } from './index'

const scratch = mkdtempSync(join(tmpdir(), 'craft-macos-standalone-audio-'))
afterAll(() => {
  Bun.spawnSync(['pkill', '-f', scratch])
  rmSync(scratch, { recursive: true, force: true })
}, 30_000)

/** Generate a tiny valid 0.08s PCM WAV buffer for real AVAudioPlayer testing. */
function tinyWav(): Uint8Array {
  const sampleRate = 8000
  const samples = 640
  const dataBytes = samples * 2
  const buf = new ArrayBuffer(44 + dataBytes)
  const view = new DataView(buf)
  const writeStr = (off: number, str: string) => {
    for (let i = 0; i < str.length; i++) view.setUint8(off + i, str.charCodeAt(i))
  }
  writeStr(0, 'RIFF')
  view.setUint32(4, 36 + dataBytes, true)
  writeStr(8, 'WAVE')
  writeStr(12, 'fmt ')
  view.setUint32(16, 16, true)
  view.setUint16(20, 1, true)
  view.setUint16(22, 1, true)
  view.setUint32(24, sampleRate, true)
  view.setUint32(28, sampleRate * 2, true)
  view.setUint16(32, 2, true)
  view.setUint16(34, 16, true)
  writeStr(36, 'data')
  view.setUint32(40, dataBytes, true)
  return new Uint8Array(buf)
}

const bundleSource = `
var route = __stxNativeRoute;
var pending = {};
var seq = 0;
function post(type, payload, id) {
  __stxNativeBridge.postMessage(JSON.stringify({ id: id || ('m-' + (++seq)), type: type, payload: payload }));
}
function ask(module, method, args, cb) {
  var id = 'req-' + (++seq);
  pending[id] = cb;
  post('API_REQUEST', { version: 1, module: module, method: method, args: args || [] }, id);
}

if (route === '__app') {
  var appState = {
    capabilities: __stxNativeBridge.capabilities,
    audioEnded: false,
    traversalError: null,
    launchAtLogin: null,
    receivedFromPopover: null,
    monospacedUpdated: false,
  };
  function publish() {
    ask('Desktop', 'post', [{ type: 'state', state: appState }]);
  }
  __stxNativeBridge.onMessage(function (text) {
    var msg = JSON.parse(text);
    if (msg.type === 'API_RESPONSE' && pending[msg.payload.requestId]) {
      var cb = pending[msg.payload.requestId];
      delete pending[msg.payload.requestId];
      if (cb) cb(null, msg.payload.data);
      return;
    }
    if (msg.type === 'API_ERROR' && pending[msg.payload.requestId]) {
      var cbErr = pending[msg.payload.requestId];
      delete pending[msg.payload.requestId];
      if (cbErr) cbErr(msg.payload);
      return;
    }
    if (msg.type === 'SOUND_EVENT' && msg.payload.event === 'ended') {
      appState.audioEnded = true;
      publish();
      return;
    }
    if (msg.type === 'CRAFT_EVENT' && msg.payload.event === 'craftDesktopMessage') {
      var detail = msg.payload.detail || {};
      if (detail.message && detail.message.type === 'ping') {
        appState.receivedFromPopover = detail.from + ':' + detail.message.text;
        publish();
      } else if (detail.message && detail.message.type === 'sync') {
        publish();
      } else if (detail.message && detail.message.type === 'quit') {
        ask('Desktop', 'quit', []);
      }
    }
  });
  ask('StatusItem', 'update', [{ id: 'timer', title: '25:00', monospacedDigits: true }], function (err) {
    if (!err) appState.monospacedUpdated = true;
    publish();
  });
  ask('Desktop', 'getLaunchAtLogin', [], function (err, data) {
    if (!err) appState.launchAtLogin = data;
    publish();
  });
  ask('Audio', 'play', ['bad', 'bundle://../etc/passwd', {}], function (err) {
    if (err) appState.traversalError = err.code;
    publish();
  });
  ask('Audio', 'play', ['beep', 'bundle://beep.wav', { volume: 0.01 }], function () {});
} else {
  var latest = null;
  function draw() {
    post('RENDER', {
      document: {
        id: 'root',
        type: 'View',
        style: { flexGrow: 1 },
        props: {},
        children: [
          { id: 'out', type: 'Text', style: { fontFamily: 'monospace', fontWeight: 'medium' }, props: { testID: 'out', text: JSON.stringify(latest) }, children: [] },
        ],
      },
    });
  }
  __stxNativeBridge.onMessage(function (text) {
    var msg = JSON.parse(text);
    if (msg.type === 'CRAFT_EVENT' && msg.payload.event === 'craftDesktopMessage') {
      var detail = msg.payload.detail || {};
      if (detail.from === '__app' && detail.message && detail.message.type === 'state') {
        latest = detail.message.state;
        draw();
      }
    }
    if (msg.type === 'CRAFT_EVENT' && msg.payload.event === 'craftDesktopCommand' && msg.payload.detail.id === 'do-quit') {
      ask('Desktop', 'post', [{ type: 'quit' }]);
    }
  });
  draw();
  ask('Desktop', 'post', [{ type: 'ping', text: 'hello-app' }]);
  ask('Desktop', 'post', [{ type: 'sync' }]);
}
`

function infoPlist(): string {
  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.craft.standalone-audio-test</string>
<key>CFBundleName</key><string>StandaloneAudio</string>
<key>CFBundleExecutable</key><string>StandaloneAudio</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
`
}

let built: Awaited<ReturnType<typeof buildMacOSNative>>
if (process.platform === 'darwin') {
  // Cold runners provision the pinned compiler and engine before running the app.
  beforeAll(async () => {
    const bundlePath = join(scratch, 'native-screen.js')
    writeFileSync(bundlePath, bundleSource)
    built = await buildMacOSNative({
      outdir: join(scratch, 'build'),
      nativeBundle: bundlePath,
      audio: true,
      testDriver: true,
      minimumSystemVersion: '13.0',
    })
  }, 360_000)
}

test.skipIf(process.platform !== 'darwin')('standalone menu-bar app runs without apiUrl, plays bundled audio, posts across __app, and quits cleanly', async () => {
  const app = join(scratch, 'StandaloneAudio.app')
  const macosDir = join(app, 'Contents/MacOS')
  const resDir = join(app, 'Contents/Resources')
  mkdirSync(macosDir, { recursive: true })
  mkdirSync(resDir, { recursive: true })
  const executable = join(macosDir, 'StandaloneAudio')
  cpSync(built.executable, executable)
  cpSync(built.bundle, join(resDir, 'native-screen.js'))
  writeFileSync(join(resDir, 'beep.wav'), tinyWav())
  writeFileSync(join(app, 'Contents/Info.plist'), infoPlist())
  // Notice: NO apiUrl at all — standalone offline app!
  writeFileSync(join(resDir, 'craft-app.json'), JSON.stringify({
    title: 'StandaloneAudio',
    session: false,
    menuBarOnly: true,
    nativeApp: '__app',
    statusItems: [{
      id: 'timer',
      title: '25:00',
      monospacedDigits: true,
      icon: 'timer',
      popover: { route: 'Popover', width: 260, height: 180 },
    }],
  }))

  const driverDir = join(scratch, 'driver')
  mkdirSync(driverDir, { recursive: true })
  const child = Bun.spawn([executable, '--test-dir', driverDir], { stdout: 'ignore', stderr: 'pipe' })
  let seq = 0
  const readState = () => {
    try { return JSON.parse(readFileSync(join(driverDir, 'state.json'), 'utf8')) }
    catch { return null }
  }
  const act = async (payload: Record<string, unknown>) => {
    const id = String(++seq).padStart(4, '0')
    writeFileSync(join(driverDir, `action-${id}.json`), JSON.stringify(payload))
    const deadline = Date.now() + 15_000
    while (Date.now() < deadline) {
      try { return JSON.parse(readFileSync(join(driverDir, `result-${id}.json`), 'utf8')) }
      catch { await Bun.sleep(25) }
    }
    throw new Error(`Timed out waiting for action ${id}`)
  }

  try {
    const until = async <T>(fn: () => T | null | undefined | false, label: string, timeout = 20_000): Promise<T> => {
      const deadline = Date.now() + timeout
      while (Date.now() < deadline) {
        const val = fn()
        if (val) return val
        await Bun.sleep(40)
      }
      throw new Error(`Timed out waiting for ${label}`)
    }

    await until(() => readState()?.statusItems?.length === 1, 'status item')
    expect(readState().statusItems[0].title).toBe('25:00')
    expect(readState().webViews).toBe(0)

    // Open popover so it syncs with __app
    await act({ action: 'statusItemClick', id: 'timer' })
    const out = await until(() => {
      const win = readState()?.windows?.find((w: { name: string }) => w.name === 'statusItem:timer')
      const text = win?.nodes?.find((n: { id: string }) => n.id === 'out')?.value
      if (!text || text === 'null') return null
      const parsed = JSON.parse(text)
      return parsed?.audioEnded && parsed?.receivedFromPopover && parsed?.launchAtLogin && parsed?.traversalError ? parsed : null
    }, 'synced __app state with audioEnded, launchAtLogin, and bidirectional post')

    expect(out.capabilities).toContain('audio')
    expect(out.audioEnded).toBe(true)
    expect(out.traversalError).toBe('INVALID_ARGUMENT')
    expect(out.monospacedUpdated).toBe(true)
    expect(out.receivedFromPopover).toBe('statusItem:timer:hello-app')
    expect(typeof out.launchAtLogin.supported).toBe('boolean')
    expect(typeof out.launchAtLogin.enabled).toBe('boolean')

    // Trigger Desktop.quit from __app
    await act({ action: 'command', window: 'statusItem:timer', id: 'do-quit' })
    const exited = await Promise.race([child.exited, Bun.sleep(10_000).then(() => null)])
    expect(exited).toBe(0)
  }
  finally {
    if (child.exitCode === null) child.kill()
  }
}, 180_000)
