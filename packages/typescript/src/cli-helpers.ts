import { createHash } from 'node:crypto'
import { existsSync, readFileSync, realpathSync, statSync } from 'node:fs'
import { dirname, extname, relative, resolve, sep } from 'node:path'

export const DEV_MIME_TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.htm': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.gif': 'image/gif',
  '.ico': 'image/x-icon',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.wasm': 'application/wasm',
}

export const STRICT_CSP_BASE = `default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none'; base-uri 'none'`

/**
 * Escape text for safe interpolation into HTML content or quoted attributes.
 */
export function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#x27;')
}

/**
 * Compute a CSP `'sha256-...'` source expression for an inline script or style body.
 */
export function computeCspSha256Hash(content: string): string {
  const digest = createHash('sha256').update(content, 'utf8').digest('base64')
  return `'sha256-${digest}'`
}

/**
 * Merge CSP hashes into an existing `<meta http-equiv="Content-Security-Policy">`
 * tag's `script-src` and `style-src` directives. Uses callback replacers so
 * `$`-sequences in the HTML never corrupt output.
 */
export function mergeCspHashes(html: string, scriptHashes: string[], styleHashes: string[]): string {
  if (scriptHashes.length === 0 && styleHashes.length === 0) return html

  const metaRe = /<meta\b[^>]*http-equiv=["']Content-Security-Policy["'][^>]*>/i
  const match = metaRe.exec(html)
  if (!match) return html

  const metaTag = match[0]
  const contentRe = /(\bcontent=)(["'])([\s\S]*?)\2/i
  const contentMatch = contentRe.exec(metaTag)
  if (!contentMatch) return html

  const [, attrPrefix, quote, rawPolicy] = contentMatch
  const order: string[] = []
  const directives = new Map<string, string[]>()

  for (const rawPart of rawPolicy.split(';')) {
    const trimmed = rawPart.trim()
    if (!trimmed) continue
    const tokens = trimmed.split(/\s+/)
    const name = tokens[0]!.toLowerCase()
    const values = tokens.slice(1)
    if (!directives.has(name)) {
      order.push(name)
      directives.set(name, values)
    }
    else {
      const existing = directives.get(name)!
      for (const tok of values) {
        if (!existing.includes(tok)) existing.push(tok)
      }
    }
  }

  const addHashes = (directive: 'script-src' | 'style-src', hashes: string[]): void => {
    if (hashes.length === 0) return
    let values = directives.get(directive)
    if (!values) {
      const fallback = directives.get('default-src') ?? ['\'self\'']
      values = fallback.filter(tok => tok !== '\'none\'')
      if (values.length === 0) values.push('\'self\'')
      order.push(directive)
      directives.set(directive, values)
    }
    else if (values.length === 1 && values[0] === '\'none\'') {
      values.length = 0
    }
    for (const hash of hashes) {
      if (!values.includes(hash)) values.push(hash)
    }
  }

  addHashes('script-src', scriptHashes)
  addHashes('style-src', styleHashes)

  const serialized = order
    .map((name) => {
      const values = directives.get(name)!
      return values.length > 0 ? `${name} ${values.join(' ')}` : name
    })
    .join('; ')

  const updatedMeta = metaTag.replace(contentRe, () => `${attrPrefix}${quote}${serialized}${quote}`)
  return html.replace(metaTag, () => updatedMeta)
}

/**
 * Verify that `candidatePath` stays contained within `projectDir` both lexically
 * and after resolving symlinks via `realpathSync`.
 */
export function assertContainedPath(candidatePath: string, projectDir: string, label: string = 'Asset'): string {
  const realRoot = realpathSync(projectDir)
  const rootPrefix = realRoot.endsWith(sep) ? realRoot : `${realRoot}${sep}`
  const resolvedCandidate = resolve(candidatePath)
  const lexicalRoot = resolve(projectDir)
  const lexicalPrefix = lexicalRoot.endsWith(sep) ? lexicalRoot : `${lexicalRoot}${sep}`

  if (resolvedCandidate !== lexicalRoot && !resolvedCandidate.startsWith(lexicalPrefix)) {
    throw new Error(`Refused ${label} outside project root: ${candidatePath}`)
  }

  const realCandidate = realpathSync(resolvedCandidate)
  if (realCandidate !== realRoot && !realCandidate.startsWith(rootPrefix)) {
    throw new Error(`Refused ${label} resolving outside project root: ${candidatePath}`)
  }

  return realCandidate
}

/**
 * Bundle a web entry (`.html`, `.ts`, `.tsx`, `.js`, `.jsx`) into a single
 * self-contained HTML string with strict CSP `'sha256-...'` hashes for every
 * inlined `<script>` and `<style>` block and strict `realpathSync` containment
 * against `projectDir`.
 */
export async function bundleWebEntryToHtml(
  entryPath: string,
  projectDir: string,
  minify: boolean,
): Promise<string> {
  if (entryPath.includes('\0')) {
    throw new Error('Entry path must not contain NUL bytes')
  }
  const absEntry = resolve(projectDir, entryPath)
  if (!existsSync(absEntry)) {
    throw new Error(`Entry file not found: ${absEntry}`)
  }
  const realEntry = assertContainedPath(absEntry, projectDir, 'entry file')

  const ext = extname(realEntry).toLowerCase()
  if (ext === '.ts' || ext === '.tsx' || ext === '.js' || ext === '.jsx') {
    const built = await Bun.build({
      entrypoints: [realEntry],
      target: 'browser',
      format: 'esm',
      minify,
    })
    if (!built.success) {
      throw new Error(built.logs.map(l => l.message).join('\n') || `Failed to bundle ${realEntry}`)
    }
    const js = (await built.outputs[0]!.text()).replace(/<\/script>/gi, () => '<\\/script>')
    const scriptHash = computeCspSha256Hash(js)
    const csp = `default-src 'self'; script-src 'self' ${scriptHash}; style-src 'self'; object-src 'none'; base-uri 'none'`
    return `<!DOCTYPE html>\n<html lang="en">\n<head><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1.0"><meta http-equiv="Content-Security-Policy" content="${csp}"></head>\n<body><div id="app"></div><script type="module">${js}</script></body>\n</html>\n`
  }

  const realRoot = realpathSync(projectDir)
  const realRootPrefix = realRoot.endsWith(sep) ? realRoot : `${realRoot}${sep}`
  const entryDir = dirname(realEntry)
  let html = readFileSync(realEntry, 'utf-8')
  const scriptHashes: string[] = []
  const styleHashes: string[] = []

  const resolveLocalAsset = (rawRef: string, kind: string): string | null => {
    if (/^(?:https?:|data:|blob:|\/\/)/i.test(rawRef)) return null
    const cleanPath = rawRef.split(/[?#]/, 1)[0] ?? ''
    if (!cleanPath) return null
    if (cleanPath.includes('\0')) {
      throw new Error(`Refused ${kind} with NUL byte: ${rawRef}`)
    }
    const primary = cleanPath.startsWith('/')
      ? resolve(realRoot, cleanPath.slice(1))
      : resolve(entryDir, cleanPath)
    const fallback = resolve(realRoot, cleanPath.replace(/^\//, ''))

    // Check lexical containment against realRoot before probing disk so traversal paths always fail closed.
    if (primary !== realRoot && !primary.startsWith(realRootPrefix)) {
      throw new Error(`Refused ${kind} outside project root: ${rawRef}`)
    }

    const candidate = existsSync(primary) ? primary : fallback
    if (candidate !== realRoot && !candidate.startsWith(realRootPrefix)) {
      throw new Error(`Refused ${kind} outside project root: ${rawRef}`)
    }
    if (!existsSync(candidate)) return null

    return assertContainedPath(candidate, realRoot, `${kind} (${rawRef})`)
  }

  // Inline local <script src="..."> tags by bundling & minifying via Bun.build.
  const scriptMatches = [...html.matchAll(/<script\b([^>]*)src=["']([^"']+)["']([^>]*)>\s*<\/script>/gi)]
  for (const match of scriptMatches) {
    const [fullMatch, before, src, after] = match
    const scriptFile = resolveLocalAsset(src, 'script')
    if (!scriptFile) continue
    const built = await Bun.build({
      entrypoints: [scriptFile],
      target: 'browser',
      format: 'esm',
      minify,
    })
    if (!built.success) {
      throw new Error(built.logs.map(l => l.message).join('\n') || `Failed to bundle ${scriptFile}`)
    }
    const code = (await built.outputs[0]!.text()).replace(/<\/script>/gi, () => '<\\/script>')
    scriptHashes.push(computeCspSha256Hash(code))
    const isModule = /\btype=["']module["']/i.test(`${before} ${after}`)
    html = html.replace(fullMatch, () => `<script${isModule ? ' type="module"' : ''}>${code}</script>`)
  }

  // Inline local <link rel="stylesheet" href="..."> tags using Bun.build for string-safe CSS minification.
  const linkMatches = [...html.matchAll(/<link\b([^>]*)href=["']([^"']+)["']([^>]*)>/gi)]
  for (const match of linkMatches) {
    const [fullMatch, before, href, after] = match
    if (!/\brel=["']stylesheet["']/i.test(`${before} ${after}`)) continue
    const cssFile = resolveLocalAsset(href, 'stylesheet')
    if (!cssFile) continue
    let css: string
    if (minify) {
      const builtCss = await Bun.build({
        entrypoints: [cssFile],
        target: 'browser',
        minify: true,
        external: ['*'],
      })
      if (!builtCss.success) {
        throw new Error(builtCss.logs.map(l => l.message).join('\n') || `Failed to bundle stylesheet ${cssFile}`)
      }
      css = await builtCss.outputs[0]!.text()
    }
    else {
      css = readFileSync(cssFile, 'utf-8')
    }
    const safeCss = css.replace(/<\/style>/gi, () => '<\\/style>')
    styleHashes.push(computeCspSha256Hash(safeCss))
    html = html.replace(fullMatch, () => `<style>${safeCss}</style>`)
  }

  return mergeCspHashes(html, scriptHashes, styleHashes)
}

const ALLOWED_DEV_HOST_RE = /^(?:127\.0\.0\.1|localhost|\[::1\])(?::\d+)?$/i

/**
 * Validate `Host` header for the local dev server to prevent DNS rebinding attacks.
 */
export function isAllowedDevHost(hostHeader: string | null): boolean {
  if (!hostHeader) return false
  return ALLOWED_DEV_HOST_RE.test(hostHeader.trim())
}

function hasDotfileSegment(relPath: string): boolean {
  if (!relPath) return false
  const normalized = relPath.replace(/\\/g, '/')
  return normalized.split('/').some(seg => seg.length > 0 && seg.startsWith('.'))
}

const DEV_SECURITY_HEADERS: Record<string, string> = {
  'X-Content-Type-Options': 'nosniff',
  'Cross-Origin-Resource-Policy': 'same-origin',
  'Cache-Control': 'no-store',
}

type TsBuildResult = { ok: true; code: string } | { ok: false; error: string }

const MAX_TS_CACHE_ENTRIES = 64
const RELATIVE_IMPORT_RE = /(?:import|export)\s+(?:[^'"]*?\s+from\s+)?['"](\.[^'"]+)['"]|import\s*\(\s*['"](\.[^'"]+)['"]\s*\)/g
const RESOLVE_EXTENSIONS = ['', '.ts', '.tsx', '.mts', '.js', '.jsx', '.mjs', '/index.ts', '/index.tsx', '/index.js']

function collectTransitiveDeps(entryRealPath: string, rootPrefix: string): Map<string, number> {
  const deps = new Map<string, number>()
  const queue = [entryRealPath]
  const seen = new Set<string>([entryRealPath])

  while (queue.length > 0 && deps.size < 256) {
    const current = queue.shift()!
    let source: string
    try {
      source = readFileSync(current, 'utf-8')
    }
    catch {
      continue
    }
    const baseDir = dirname(current)
    RELATIVE_IMPORT_RE.lastIndex = 0
    for (const match of source.matchAll(RELATIVE_IMPORT_RE)) {
      const spec = match[1] || match[2]
      if (!spec) continue
      const stripped = spec.replace(/\.js$/, '')
      const candidates = [spec, ...(stripped !== spec ? [stripped] : [])]
      let resolvedDep: string | null = null
      for (const baseSpec of candidates) {
        for (const ext of RESOLVE_EXTENSIONS) {
          const tryPath = resolve(baseDir, `${baseSpec}${ext}`)
          if (existsSync(tryPath)) {
            try {
              const realDep = realpathSync(tryPath)
              if (realDep.startsWith(rootPrefix) && statSync(realDep).isFile()) {
                resolvedDep = realDep
                break
              }
            }
            catch { /* ignore unreadable dep */ }
          }
        }
        if (resolvedDep) break
      }
      if (resolvedDep && !seen.has(resolvedDep)) {
        seen.add(resolvedDep)
        try {
          deps.set(resolvedDep, statSync(resolvedDep).mtimeMs)
          queue.push(resolvedDep)
        }
        catch { /* ignore */ }
      }
    }
  }
  return deps
}

function areDepsFresh(deps: Map<string, number>): boolean {
  for (const [depPath, recordedMtime] of deps) {
    try {
      if (statSync(depPath).mtimeMs !== recordedMtime) return false
    }
    catch {
      return false
    }
  }
  return true
}

/**
 * Create the hardened `fetch` handler for `craft dev`.
 *
 * - Enforces `Host` header allowlist (`127.0.0.1`, `localhost`, `[::1]`)
 * - Enforces `realpathSync` root containment (blocks traversal & symlink escapes)
 * - Blocks dotfiles (`.env*`, `.git/*`, etc.) and directory reads
 * - Sets `X-Content-Type-Options: nosniff` and `Cross-Origin-Resource-Policy: same-origin`
 * - Caches on-the-fly `.ts`/`.tsx`/`.jsx`/`.mts` builds by mtime + transitive local imports
 *   with bounded LRU/FIFO eviction and in-flight deduplication
 */
export function createDevServerFetchHandler(
  projectDir: string,
  entryFile: string,
): (request: Request) => Promise<Response> {
  const realRoot = realpathSync(projectDir)
  const rootPrefix = realRoot.endsWith(sep) ? realRoot : `${realRoot}${sep}`
  const tsCache = new Map<string, { mtimeMs: number; deps: Map<string, number>; code: string }>()
  const inFlightBuilds = new Map<string, Promise<TsBuildResult>>()

  const compileTs = (realPath: string, mtimeMs: number): Promise<TsBuildResult> => {
    const cached = tsCache.get(realPath)
    if (cached && cached.mtimeMs === mtimeMs && areDepsFresh(cached.deps)) {
      return Promise.resolve({ ok: true, code: cached.code })
    }
    const existing = inFlightBuilds.get(realPath)
    if (existing) return existing

    const work = (async (): Promise<TsBuildResult> => {
      try {
        const deps = collectTransitiveDeps(realPath, rootPrefix)
        const built = await Bun.build({
          entrypoints: [realPath],
          target: 'browser',
          format: 'esm',
          sourcemap: 'inline',
        })
        if (!built.success) {
          return { ok: false, error: built.logs.map(l => l.message).join('\n') || `Failed to build ${realPath}` }
        }
        const code = await built.outputs[0]!.text()
        tsCache.delete(realPath)
        tsCache.set(realPath, { mtimeMs, deps, code })
        while (tsCache.size > MAX_TS_CACHE_ENTRIES) {
          const oldest = tsCache.keys().next().value
          if (oldest === undefined) break
          tsCache.delete(oldest)
        }
        return { ok: true, code }
      }
      finally {
        inFlightBuilds.delete(realPath)
      }
    })()

    inFlightBuilds.set(realPath, work)
    return work
  }

  return async (request: Request): Promise<Response> => {
    const hostHeader = request.headers.get('host')
    if (!isAllowedDevHost(hostHeader)) {
      return new Response('Forbidden', { status: 403, headers: DEV_SECURITY_HEADERS })
    }

    const reqUrl = new URL(request.url)
    let pathname: string
    try {
      pathname = decodeURIComponent(reqUrl.pathname)
    }
    catch {
      return new Response('Bad Request', { status: 400, headers: DEV_SECURITY_HEADERS })
    }

    if (pathname.includes('\0')) {
      return new Response('Forbidden', { status: 403, headers: DEV_SECURITY_HEADERS })
    }

    const isRootRequest = pathname === '/' || pathname === ''
    if (!isRootRequest && hasDotfileSegment(pathname)) {
      return new Response('Forbidden', { status: 403, headers: DEV_SECURITY_HEADERS })
    }

    let filePath = isRootRequest
      ? resolve(entryFile)
      : resolve(projectDir, `.${pathname}`)

    // Lexical check before touching the filesystem.
    const lexicalRoot = resolve(projectDir)
    const lexicalPrefix = lexicalRoot.endsWith(sep) ? lexicalRoot : `${lexicalRoot}${sep}`
    if (filePath !== lexicalRoot && !filePath.startsWith(lexicalPrefix)) {
      return new Response('Forbidden', { status: 403, headers: DEV_SECURITY_HEADERS })
    }

    // Resolve extensionless or .js imports to .ts/.tsx sources on the fly.
    if (!existsSync(filePath)) {
      const base = filePath.endsWith('.js') ? filePath.slice(0, -3) : filePath
      const tsCandidate = ['.ts', '.tsx', '.jsx', '.mts'].map(e => `${base}${e}`).find(p => existsSync(p))
      if (tsCandidate) filePath = tsCandidate
    }

    if (!existsSync(filePath)) {
      return new Response('Not Found', { status: 404, headers: DEV_SECURITY_HEADERS })
    }

    let realPath: string
    try {
      realPath = realpathSync(filePath)
    }
    catch {
      return new Response('Not Found', { status: 404, headers: DEV_SECURITY_HEADERS })
    }

    // Enforce realpath containment to block symlink escapes.
    if (realPath !== realRoot && !realPath.startsWith(rootPrefix)) {
      return new Response('Forbidden', { status: 403, headers: DEV_SECURITY_HEADERS })
    }

    // Also block symlinks pointing to dotfiles inside projectDir.
    const relFromRoot = relative(realRoot, realPath)
    if (!isRootRequest && hasDotfileSegment(relFromRoot)) {
      return new Response('Forbidden', { status: 403, headers: DEV_SECURITY_HEADERS })
    }

    let stats
    try {
      stats = statSync(realPath)
    }
    catch {
      return new Response('Not Found', { status: 404, headers: DEV_SECURITY_HEADERS })
    }

    if (stats.isDirectory()) {
      return new Response('Forbidden', { status: 403, headers: DEV_SECURITY_HEADERS })
    }

    const ext = extname(realPath).toLowerCase()
    if (ext === '.ts' || ext === '.tsx' || ext === '.jsx' || ext === '.mts') {
      const result = await compileTs(realPath, stats.mtimeMs)
      if (!result.ok) {
        return new Response(`console.error(${JSON.stringify(result.error)});`, {
          status: 500,
          headers: { ...DEV_SECURITY_HEADERS, 'Content-Type': 'text/javascript; charset=utf-8' },
        })
      }
      return new Response(result.code, {
        headers: { ...DEV_SECURITY_HEADERS, 'Content-Type': 'text/javascript; charset=utf-8' },
      })
    }

    const contentType = DEV_MIME_TYPES[ext] || 'application/octet-stream'
    return new Response(Bun.file(realPath), {
      headers: { ...DEV_SECURITY_HEADERS, 'Content-Type': contentType },
    })
  }
}

const INIT_NAME_FORBIDDEN_RE = /[/\\\u0000-\u001F\u007F;&|$`'"()<>*?{}[\]!~#]/

/**
 * Validate `craft init <name>` project names against path traversal,
 * dotfiles, control chars, and shell metacharacters.
 */
export function validateInitProjectName(name: string): void {
  if (typeof name !== 'string' || name.trim().length === 0) {
    throw new Error('Project name must be a non-empty string')
  }
  if (name.length > 214) {
    throw new Error('Project name must be 214 characters or fewer')
  }
  if (name.startsWith('.') || name.startsWith('-')) {
    throw new Error(`Project name must not start with "." or "-" (got: ${JSON.stringify(name)})`)
  }
  if (name.includes('..')) {
    throw new Error(`Project name must not contain ".." (got: ${JSON.stringify(name)})`)
  }
  if (INIT_NAME_FORBIDDEN_RE.test(name)) {
    throw new Error(`Project name contains disallowed characters: ${JSON.stringify(name)}`)
  }
  if (name !== name.trim()) {
    throw new Error(`Project name must not have leading or trailing whitespace: ${JSON.stringify(name)}`)
  }
}

export function validateBundleId(bundleId: string): void {
  if (typeof bundleId !== 'string' || bundleId.length === 0 || bundleId.length > 255) {
    throw new Error('Bundle ID must be between 1 and 255 characters')
  }
  if (bundleId.includes('..') || !/^[A-Za-z][A-Za-z0-9._-]*$/.test(bundleId)) {
    throw new Error(`Invalid bundle ID: ${JSON.stringify(bundleId)}`)
  }
}

function escapeForFileKind(value: string, ext: string): string {
  const lower = ext.toLowerCase()
  if (lower === '.html' || lower === '.htm' || lower === '.xml' || lower === '.svg') {
    return escapeHtml(value)
  }
  if (lower === '.json' || lower === '.ts' || lower === '.tsx' || lower === '.js' || lower === '.mjs' || lower === '.cjs') {
    return JSON.stringify(value).slice(1, -1)
  }
  return value
}

/**
 * Replace `{{APP_NAME}}` / `{{appName}}` / etc. placeholders safely using
 * context-appropriate escaping and callback replacers.
 */
export function replaceTemplateVars(
  content: string,
  vars: { name: string; appNameSlug: string; bundleId: string; author?: string },
  ext: string = '',
): string {
  const author = vars.author ?? 'Developer'
  const safeName = escapeForFileKind(vars.name, ext)
  const safeSlug = escapeForFileKind(vars.appNameSlug, ext)
  const safeBundleId = escapeForFileKind(vars.bundleId, ext)
  const safeAuthor = escapeForFileKind(author, ext)

  return content
    .replace(/\{\{APP_NAME\}\}/g, () => safeName)
    .replace(/\{\{APP_NAME_SLUG\}\}/g, () => safeSlug)
    .replace(/\{\{BUNDLE_ID\}\}/g, () => safeBundleId)
    .replace(/\{\{AUTHOR\}\}/g, () => safeAuthor)
    .replace(/\{\{appName\}\}/g, () => safeName)
    .replace(/\{\{projectName\}\}/g, () => safeSlug)
    .replace(/\{\{bundleId\}\}/g, () => safeBundleId)
    .replace(/\{\{packageName\}\}/g, () => safeBundleId)
    .replace(/\{\{author\}\}/g, () => safeAuthor)
}

/**
 * Build spawn argument lists for `craft preview`, strictly bound to `host` (default `127.0.0.1`).
 */
export function buildPreviewSpawnArgs(
  host: string = '127.0.0.1',
  port: number = 3456,
  servePath: string = '.',
): { host: string; port: number; bunxArgs: string[]; pythonArgs: string[] } {
  const trimmedHost = String(host || '127.0.0.1').trim()
  if (!/^[A-Za-z0-9.:[\]-]+$/.test(trimmedHost)) {
    throw new Error(`Invalid --host value: ${JSON.stringify(host)}`)
  }
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error(`--port must be an integer between 1 and 65535 (got: ${port})`)
  }
  return {
    host: trimmedHost,
    port,
    bunxArgs: ['--bun', 'serve', '-l', `tcp://${trimmedHost}:${port}`, servePath],
    pythonArgs: ['-m', 'http.server', String(port), '--bind', trimmedHost, '--directory', servePath],
  }
}

export interface AndroidInitCliOptions {
  renderer?: string
  profile?: string
  locationProvider?: string
  edgeToEdge?: boolean
  respectSystemBars?: boolean
}

export interface AndroidInitConfigOverrides {
  renderer?: 'web' | 'native'
  locationProvider?: 'gms' | 'aosp' | 'auto'
  edgeToEdge?: boolean
  respectSystemBars?: boolean
  enableGeolocation?: boolean
}

/**
 * Normalize CLI flags for `craft android init` into `@craft-native/android`
 * `init({ config })` overrides, including the `--profile automotive` preset
 * for Android 10 zero-GMS head units (#680).
 */
export function buildAndroidInitConfig(options?: AndroidInitCliOptions): AndroidInitConfigOverrides | undefined {
  if (!options) return undefined

  const config: AndroidInitConfigOverrides = {}

  if (options.profile !== undefined) {
    const profile = String(options.profile).trim().toLowerCase()
    if (profile !== 'automotive') {
      throw new Error(`Unknown Android profile: ${options.profile}. Supported profiles: automotive.`)
    }
    config.renderer = 'web'
    config.locationProvider = 'aosp'
    config.edgeToEdge = false
    config.respectSystemBars = true
    config.enableGeolocation = true
  }

  if (options.renderer !== undefined) {
    const renderer = String(options.renderer).trim()
    if (renderer !== 'web' && renderer !== 'native') {
      throw new Error(`Unknown Android renderer: ${options.renderer}. Expected web or native.`)
    }
    if (options.profile && renderer !== 'web') {
      throw new Error('Android profile "automotive" requires renderer "web" for Android 10 zero-GMS head units.')
    }
    config.renderer = renderer
  }

  if (options.locationProvider !== undefined) {
    const provider = String(options.locationProvider).trim()
    if (provider !== 'gms' && provider !== 'aosp' && provider !== 'auto') {
      throw new Error(`Unknown Android locationProvider: ${options.locationProvider}. Expected gms, aosp, or auto.`)
    }
    config.locationProvider = provider
  }

  if (options.respectSystemBars === true || options.edgeToEdge === false) {
    config.edgeToEdge = false
    config.respectSystemBars = true
  }

  return Object.keys(config).length > 0 ? config : undefined
}
