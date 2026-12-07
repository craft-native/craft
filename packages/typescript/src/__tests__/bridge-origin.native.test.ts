import { expect, test } from 'bun:test'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

// Exercise the real WKNavigationDelegate and WKScriptMessageHandler. CI can
// opt in after building the native runtime by setting CRAFT_NATIVE_TEST_BIN.
const nativeTest = process.platform === 'darwin' && process.env.CRAFT_NATIVE_TEST_BIN ? test : test.skip

nativeTest('native bridge accepts its document and rejects child frames and foreign navigation', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'craft-origin-'))
  const seen = new Set<string>()
  const write = (name: string) => `window.webkit.messageHandlers.craft.postMessage({t:'fs',a:'writeFile',d:{path:${JSON.stringify(join(dir, name))},data:'ok'}});`
  const script = (name: string) => `<script>${write(name)}fetch('/seen/${name}').catch(()=>{});</script>`
  const server = Bun.serve({
    hostname: '127.0.0.1',
    port: 0,
    fetch(request): Response {
      const path = new URL(request.url).pathname
      if (path.startsWith('/seen/')) {
        seen.add(path.slice(6))
        return new Response('ok')
      }
      if (path === '/child') return new Response(script('child'), { headers: { 'content-type': 'text/html' } })
      if (path === '/foreign') return new Response(script('foreign'), { headers: { 'content-type': 'text/html' } })
      return new Response(`${script('trusted')}<iframe src="/child"></iframe><iframe src="http://localhost:${server.port}/child"></iframe><script>setTimeout(()=>location.href='http://localhost:${server.port}/foreign',1500)</script>`, { headers: { 'content-type': 'text/html' } })
    },
  })
  const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--headless', '--url', `http://127.0.0.1:${server.port}/`], { stdout: 'ignore', stderr: 'pipe' })
  const stderr = new Response(proc.stderr).text()
  try {
    const deadline = Date.now() + 15000
    while ((!seen.has('trusted') || !seen.has('child')) && Date.now() < deadline) await Bun.sleep(50)
    expect(seen.has('trusted')).toBe(true)
    expect(seen.has('child')).toBe(true)
    await Bun.sleep(2500)
    expect(await readFile(join(dir, 'trusted'), 'utf8')).toBe('ok')
    expect(await Bun.file(join(dir, 'child')).exists()).toBe(false)
    expect(await Bun.file(join(dir, 'foreign')).exists()).toBe(false)
    expect(seen.has('foreign')).toBe(false)
  }
  finally {
    proc.kill()
    await proc.exited
    const output = await stderr
    if (!seen.has('trusted')) console.error(output)
    server.stop(true)
    await rm(dir, { recursive: true, force: true })
  }
}, 25000)

nativeTest('external sessions keep their own persistent cookies and have no native bridge', async () => {
  const dataStore = 'external-test-' + crypto.randomUUID()
  const cookies: Array<{ phase: string, own: boolean, parent: boolean }> = []
  const loaded = new Set<string>()
  let result: unknown

  const server = Bun.serve({
    hostname: '127.0.0.1',
    port: 0,
    async fetch(request) {
      const url = new URL(request.url)
      const phase = url.searchParams.get('phase') ?? ''
      if (url.pathname === '/result') {
        result = await request.json()
        return new Response('ok')
      }
      if (url.pathname === '/window-loaded') {
        if (request.method === 'POST') loaded.add(phase)
        return new Response(loaded.has(phase) ? 'ready' : '', { status: loaded.has(phase) ? 200 : 404 })
      }
      if (url.pathname === '/sign-in') {
        const sent = request.headers.get('cookie') ?? ''
        cookies.push({ phase, own: sent.includes('external_fixture=session'), parent: sent.includes('external_parent=private') })
        const readyUrl = '/window-loaded?' + new URLSearchParams({ phase })
        return new Response(`<p id="verified">Signed in</p><script>addEventListener('load', () => fetch(${JSON.stringify(readyUrl)}, { method: 'POST' }))</script>`, {
          headers: {
            'content-type': 'text/html',
            'set-cookie': phase === 'relaunch'
              ? 'external_fixture=; Max-Age=0; HttpOnly; Path=/'
              : 'external_fixture=session; Max-Age=120; HttpOnly; SameSite=Strict; Path=/',
          },
        })
      }

      const options = { name: 'external-test', url: `${url.origin}/sign-in?phase=${phase}`, dataStore, headless: true }
      return new Response(`<script>(async () => {
        const options = ${JSON.stringify(options)};
        const outcome = {};
        let step = 'open';
        try {
          localStorage.setItem('app-only', 'parent');
          await craft.window.openExternal(options);
          step = 'load';
          const readyUrl = '/window-loaded' + location.search;
          const deadline = Date.now() + 8000;
          while (!(await fetch(readyUrl, { cache: 'no-store' })).ok) {
            if (Date.now() >= deadline) throw new Error('Isolated page did not finish loading');
            await new Promise(resolve => setTimeout(resolve, 100));
          }
          step = 'inspect';
          const code = 'JSON.stringify({ loaded: !!document.getElementById("verified"), bridge: typeof window.craft, handler: Boolean(window.webkit?.messageHandlers?.craft), appStorage: localStorage.getItem("app-only") })';
          outcome.child = JSON.parse(await craft.window._call('executeJavaScript', { code }, options.name));
          step = 'reuse';
          outcome.rejectedMode = await craft.window.open(options).then(() => false, () => true);
          outcome.rejectedStore = await craft.window.openExternal({ ...options, dataStore: 'different-store' }).then(() => false, () => true);
        } catch (error) { outcome.error = { step, code: error.code, message: error.message ?? String(error) }; }
        await fetch('/result', { method: 'POST', body: JSON.stringify(outcome) });
        craft.app.quit();
      })();</script>`, {
        headers: {
          'content-type': 'text/html',
          'set-cookie': 'external_parent=private; Max-Age=30; HttpOnly; SameSite=Strict; Path=/',
        },
      })
    },
  })

  try {
    for (const phase of ['launch', 'relaunch']) {
      result = undefined
      const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--persistent-storage', '--url', `${server.url.origin}/?phase=${phase}`], {
        stdout: 'ignore',
        stderr: 'pipe',
      })
      const stderr = new Response(proc.stderr).text()
      const deadline = setTimeout(() => proc.kill(), 15000)
      try {
        expect(await proc.exited).toBe(0)
        expect(result).toEqual({
          child: { loaded: true, bridge: 'undefined', handler: false, appStorage: null },
          rejectedMode: true,
          rejectedStore: true,
        })
      }
      finally {
        clearTimeout(deadline)
        if (proc.exitCode === null) proc.kill()
        await proc.exited
        const output = await stderr
        if (proc.exitCode !== 0 || (result && typeof result === 'object' && 'error' in result)) console.error(output)
      }
    }
    expect(cookies).toEqual([
      { phase: 'launch', own: false, parent: false },
      { phase: 'relaunch', own: true, parent: false },
    ])
  }
  finally {
    server.stop(true)
  }
}, 35000)


nativeTest('an external CLI window opens with no bridge and keeps its own cookie', async () => {
  const dataStore = 'external-cli-' + crypto.randomUUID()
  const observations: Array<{ bridge: string, handler: boolean, ownCookie: boolean }> = []
  const server = Bun.serve({
    hostname: '127.0.0.1',
    port: 0,
    async fetch(request) {
      const path = new URL(request.url).pathname
      if (path === '/report') {
        const state = await request.json() as { bridge: string, handler: boolean }
        observations.push({ ...state, ownCookie: request.headers.get('cookie')?.includes('external_cli=ok') === true })
        return new Response('ok')
      }
      return new Response(`<script>fetch('/report', {
        method: 'POST',
        body: JSON.stringify({ bridge: typeof window.craft, handler: Boolean(window.webkit?.messageHandlers?.craft) })
      })</script>`, {
        headers: new URL(request.url).searchParams.has('first')
          ? { 'content-type': 'text/html', 'set-cookie': 'external_cli=ok; Max-Age=120; HttpOnly; Path=/' }
          : { 'content-type': 'text/html' },
      })
    },
  })
  try {
    for (const phase of [0, 1]) {
      const url = new URL('/', server.url)
      // The first document sets a persistent cookie for the same origin.
      if (phase === 0) url.searchParams.set('first', '1')
      const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--external-webview', dataStore, '--headless', '--url', url.href], { stdout: 'ignore', stderr: 'pipe' })
      const stderr = new Response(proc.stderr).text()
      try {
        const deadline = Date.now() + 20000
        while (observations.length <= phase && proc.exitCode === null && Date.now() < deadline) await Bun.sleep(50)
        expect(observations[phase]).toEqual({ bridge: 'undefined', handler: false, ownCookie: true })
      }
      finally {
        proc.kill()
        await proc.exited
        const output = await stderr
        if (observations.length <= phase) console.error(output)
      }
    }
  }
  finally {
    server.stop(true)
  }
}, 45000)

nativeTest('removes only the chosen named profile after all its views are destroyed', async () => {
  const target = 'erase-' + crypto.randomUUID()
  const keep = 'keep-' + crypto.randomUUID()
  const cookie = 'craft_' + crypto.randomUUID().replaceAll('-', '')
  const observed = new Map<string, string>()
  const storage = new Map<string, string | null>()
  let result: unknown
  const server = Bun.serve({
    hostname: '127.0.0.1',
    port: 0,
    async fetch(request) {
      const url = new URL(request.url)
      const phase = url.searchParams.get('phase') ?? ''
      const current = (request.headers.get('cookie') ?? '').match(new RegExp(`(?:^|; *)${cookie}=([^;]*)`))?.[1] ?? ''
      if (url.pathname === '/result') {
        result = await request.json()
        return new Response('ok')
      }
      if (url.pathname === '/observed') {
        if (request.method === 'POST') {
          const body = await request.json().catch(() => ({})) as { storage?: string | null }
          storage.set(phase, body.storage ?? null)
          observed.set(phase, current)
        }
        return Response.json({ ready: observed.has(phase), value: observed.get(phase), storage: storage.get(phase) })
      }
      if (url.pathname === '/child') {
        const headers = new Headers({ 'content-type': 'text/html', 'cache-control': 'no-store' })
        const value = url.searchParams.get('set')
        if (value) headers.set('set-cookie', `${cookie}=${value}; Max-Age=120; HttpOnly; SameSite=Strict; Path=/`)
        const report = '/observed?' + new URLSearchParams({ phase })
        return new Response(`<script>
          const key = ${JSON.stringify(cookie)}, value = ${JSON.stringify(value)};
          if (value) localStorage.setItem(key, value);
          fetch(${JSON.stringify(report)}, { method: 'POST', body: JSON.stringify({ storage: localStorage.getItem(key) }) });
        </script>`, { headers })
      }
      if (url.pathname === '/settings') {
        return new Response(`<script>(async () => {
          const target = ${JSON.stringify(target)};
          const keep = ${JSON.stringify(keep)};
          const api = craft.window;
          let step = '';
          async function open(profile, phase, set) {
            step = phase;
            const query = new URLSearchParams({ phase });
            if (set) query.set('set', set);
            await api.openExternal({ name: profile, dataStore: profile, headless: true, url: location.origin + '/child?' + query });
            const deadline = Date.now() + 6000;
            while (Date.now() < deadline) {
              const observed = await fetch('/observed?phase=' + phase, { cache: 'no-store' }).then(reply => reply.json());
              if (observed.ready) return { cookie: observed.value, storage: observed.storage };
              await new Promise(resolve => setTimeout(resolve, 50));
            }
            throw new Error('No request from ' + phase);
          }
          const destroy = name => api._call('destroy', undefined, name);
          const outcome = {};
          try {
            outcome.targetBefore = await open(target, 'target-before', 'erase');
            outcome.keepBefore = await open(keep, 'keep-before', 'keep');
            outcome.busy = await api.removeDataStore(target).then(() => null, error => error.code);
            await api._call('close', undefined, target);
            outcome.closedBusy = await api.removeDataStore(target).then(() => null, error => error.code);
            await destroy(target);
            step = 'remove';
            const removing = api.removeDataStore(target);
            const reopening = api.openExternal({
              name: 'during-erasure', dataStore: target, headless: true, url: location.origin + '/child?phase=forbidden',
            }).then(() => null, error => error.code);
            const repeating = api.removeDataStore(target).then(() => null, error => error.code);
            [, outcome.pendingBusy, outcome.repeatBusy] = await Promise.all([removing, reopening, repeating]);
            step = 'remove-again';
            await api.removeDataStore(target);
            outcome.targetAfter = await open(target, 'target-after');
            await destroy(keep);
            outcome.keepAfter = await open(keep, 'keep-after');
            await destroy(target);
            await destroy(keep);
            await Promise.all([api.removeDataStore(target), api.removeDataStore(keep)]);
            outcome.defaultStore = (await fetch('/observed?phase=default-after', { method: 'POST' }).then(reply => reply.json())).value;
          } catch (error) {
            outcome.error = { step, code: error.code, message: error.message };
          }
          await fetch('/result', { method: 'POST', body: JSON.stringify(outcome) });
          craft.app.quit();
        })();</script>`, { headers: { 'content-type': 'text/html' } })
      }
      return new Response(`<script>craft.window.open({ name: 'settings', url: location.origin + '/settings', persistentStorage: true, headless: true })</script>`, {
        headers: { 'content-type': 'text/html', 'set-cookie': `${cookie}=default; Max-Age=30; HttpOnly; SameSite=Strict; Path=/` },
      })
    },
  })
  const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--headless', '--persistent-storage', '--url', server.url.href], {
    stdout: 'ignore',
    stderr: 'pipe',
  })
  const stderr = new Response(proc.stderr).text()
  const deadline = setTimeout(() => proc.kill(), 20_000)
  try {
    expect(await proc.exited).toBe(0)
    expect(result).toEqual({
      targetBefore: { cookie: 'erase', storage: 'erase' },
      keepBefore: { cookie: 'keep', storage: 'keep' },
      busy: 'BUSY',
      closedBusy: 'BUSY',
      pendingBusy: 'BUSY',
      repeatBusy: 'BUSY',
      targetAfter: { cookie: '', storage: null },
      keepAfter: { cookie: 'keep', storage: 'keep' },
      defaultStore: 'default',
    })
    expect(observed.has('forbidden')).toBe(false)
  }
  finally {
    clearTimeout(deadline)
    if (proc.exitCode === null) proc.kill()
    await proc.exited
    const output = await stderr
    if (!result || (typeof result === 'object' && 'error' in result)) console.error(output)
    server.stop(true)
  }
}, 25_000)

nativeTest('app-directed inline HTML retains access to its native bridge', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'craft-inline-'))
  const marker = join(dir, 'inline')
  const html = `<script>window.webkit.messageHandlers.craft.postMessage({t:'fs',a:'writeFile',d:{path:${JSON.stringify(marker)},data:'ok'}})</script>`
  const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--headless', '--html', html], { stdout: 'ignore', stderr: 'pipe' })
  const stderr = new Response(proc.stderr).text()
  try {
    const deadline = Date.now() + 15000
    while (!await Bun.file(marker).exists() && Date.now() < deadline) await Bun.sleep(50)
    expect(await Bun.file(marker).exists()).toBe(true)
    expect(await readFile(marker, 'utf8')).toBe('ok')
  }
  finally {
    proc.kill()
    await proc.exited
    const output = await stderr
    if (!await Bun.file(marker).exists()) console.error(output)
    await rm(dir, { recursive: true, force: true })
  }
}, 20000)


nativeTest('a normal tray app does not manage other menu bar items until explicitly enabled', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'craft-tray-opt-in-'))
  const marker = join(dir, 'state.json')
  const html = `<script>(async () => {
    const before = await craft.menubar.getState();
    await craft.menubar.init();
    const after = await craft.menubar.getState();
    await craft.fs.writeFile(${JSON.stringify(marker)}, JSON.stringify({before, after}));
    craft.app.quit();
  })();</script>`
  const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--headless', '--system-tray', '--html', html], { stdout: 'ignore', stderr: 'pipe' })
  const stderr = new Response(proc.stderr).text()
  const timeout = setTimeout(() => proc.kill(), 15000)
  try {
    expect(await proc.exited).toBe(0)
    const result = JSON.parse(await readFile(marker, 'utf8'))
    expect(result.before.initialized).toBe(false)
    expect(result.before.collapsed).toBe(false)
    expect(result.after.initialized).toBe(true)
    expect(result.after.collapsed).toBe(false)
  }
  finally {
    clearTimeout(timeout)
    if (proc.exitCode === null) proc.kill()
    await proc.exited
    const output = await stderr
    if (proc.exitCode !== 0) console.error(output)
    await rm(dir, { recursive: true, force: true })
  }
}, 20000)


nativeTest('tray setters reach the actual status button and clearing its title preserves its icon', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'craft-tray-state-'))
  const marker = join(dir, 'state.json')
  const html = `<script>(async () => {
    await craft.tray.setIcon('moon.fill');
    await craft.tray.setTitle('Quiet "now"');
    await craft.tray.setTooltip('A little peace of mind');
    const titled = await craft.tray.getState();
    await craft.tray.setTitle('');
    const iconOnly = await craft.tray.getState();
    await craft.fs.writeFile(${JSON.stringify(marker)}, JSON.stringify({titled, iconOnly}));
    craft.app.quit();
  })().catch(async error => {
    await craft.fs.writeFile(${JSON.stringify(marker)}, JSON.stringify({error: String(error)}));
    craft.app.quit();
  });</script>`
  const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--tray-popover', '--html', html], { stdout: 'ignore', stderr: 'pipe' })
  const stderr = new Response(proc.stderr).text()
  const timeout = setTimeout(() => proc.kill(), 15000)
  try {
    expect(await proc.exited).toBe(0)
    const result = JSON.parse(await readFile(marker, 'utf8'))
    expect(result.error).toBeUndefined()
    expect(result.titled).toMatchObject({title: 'Quiet "now"', tooltip: 'A little peace of mind', visible: true, hasIcon: true, template: true, imagePosition: 7})
    expect(result.iconOnly).toMatchObject({title: '', tooltip: 'A little peace of mind', visible: true, hasIcon: true, template: true, imagePosition: 1})
    expect(result.iconOnly.imageWidth).toBeGreaterThan(0)
    expect(result.iconOnly.imageHeight).toBeGreaterThan(0)
  }
  finally {
    clearTimeout(timeout)
    if (proc.exitCode === null) proc.kill()
    await proc.exited
    const output = await stderr
    if (proc.exitCode !== 0) console.error(output)
    await rm(dir, { recursive: true, force: true })
  }
}, 20000)

nativeTest('native visibility keeps a compact control and disables without a legacy fallback', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'craft-native-visibility-'))
  const marker = join(dir, 'state.json')
  const html = `<script>(async () => {
    const before = await craft.menubar.getState();
    await craft.menubar.init({backend:'nativeVisibility'});
    const initialized = await craft.menubar.getState();
    await craft.menubar.init({backend:'nativeVisibility',preserveSystemItems:false});
    const configured = await craft.menubar.getState();
    await craft.menubar.collapse();
    await craft.menubar.expand();
    await new Promise(resolve => setTimeout(resolve, 100));
    const expanded = await craft.menubar.getState();
    await craft.menubar.destroy();
    const destroyed = await craft.menubar.getState();
    await craft.fs.writeFile(${JSON.stringify(marker)}, JSON.stringify({before, initialized, configured, expanded, destroyed}));
    craft.app.quit();
  })();</script>`
  const proc = Bun.spawn([process.env.CRAFT_NATIVE_TEST_BIN!, '--headless', '--system-tray', '--html', html], { stdout: 'ignore', stderr: 'pipe' })
  const stderr = new Response(proc.stderr).text()
  const timeout = setTimeout(() => proc.kill(), 15000)
  try {
    expect(await proc.exited).toBe(0)
    const result = JSON.parse(await readFile(marker, 'utf8'))
    expect(result.before.initialized).toBe(false)
    expect(result.initialized.backend).toBe('nativeVisibility')
    expect(result.initialized.preserveSystemItems).toBe(true)
    expect(result.configured.preserveSystemItems).toBe(false)
    expect(typeof result.initialized.authorized).toBe('boolean')
    expect(typeof result.initialized.available).toBe('boolean')
    expect(result.initialized.initialized).toBe(result.initialized.available)
    expect(result.initialized.markerWidth).toBe(result.initialized.available ? 20 : 0)
    expect(result.expanded).toMatchObject({collapsed: false, busy: false, hiddenAppCount: 0})
    expect(result.expanded.preserveSystemItems).toBe(false)
    expect(result.expanded.markerWidth).toBe(result.initialized.markerWidth)
    expect(result.destroyed.initialized).toBe(false)
    expect(result.destroyed.collapsed).toBe(false)
  }
  finally {
    clearTimeout(timeout)
    if (proc.exitCode === null) proc.kill()
    await proc.exited
    const output = await stderr
    if (proc.exitCode !== 0) console.error(output)
    await rm(dir, { recursive: true, force: true })
  }
}, 20000)

nativeTest('native visibility lifecycle rejects stale replies and restores icons after every failure', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'craft-visibility-lifecycle-'))
  try {
    const fixture = join(import.meta.dir, '../../../zig/test/menubar_visibility.m')
    const executable = join(dir, 'visibility-test')
    const compile = Bun.spawnSync(['xcrun', 'clang', '-fobjc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror', '-framework', 'Cocoa', '-framework', 'ApplicationServices', '-framework', 'Security', fixture, '-o', executable])
    expect(compile.stderr.toString()).toBe('')
    expect(compile.exitCode).toBe(0)
    const signed = Bun.spawnSync(['codesign', '--force', '--sign', '-', '--identifier', 'dev.craft.visibility.fixture.runtime', executable])
    expect(signed.exitCode).toBe(0)
    const run = Bun.spawnSync([executable], { timeout: 15000 })
    expect(run.exitCode, `Native visibility fixture (${run.signalCode || 'normal exit'}):\n${run.stdout.toString()}\n${run.stderr.toString()}`).toBe(0)
    expect(run.stdout.toString()).toContain('permission revocation, errors, timeout and quit passed')
  }
  finally {
    await rm(dir, { recursive: true, force: true })
  }
}, 30000)
