import { afterAll, beforeAll, expect, test } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

/**
 * The shipped `CraftNativeWebSockets` compiled for the Mac and pointed at a
 * real server, so what is checked is the handshake URLSession actually sends.
 */
const probe = `
import Foundation

struct CraftNativeActionError: Error {
    let code: String
    let message: String
}

SOURCE

@main struct WebSocketProbe {
    static func main() {
        let port = CommandLine.arguments[1]
        let path = CommandLine.arguments[2]
        let headers = try! JSONSerialization.jsonObject(with: Data(CommandLine.arguments[3].utf8), options: [.fragmentsAllowed])
        let sockets = CraftNativeWebSockets()
        sockets.emit = { event in
            switch event["event"] as? String {
            case "message": print("message \\(event["data"] as? String ?? "")"); exit(0)
            case "close": print("closed"); exit(0)
            default: break
            }
        }
        sockets.open(id: "s1", options: ["url": "ws://127.0.0.1:\\(port)\\(path)", "headers": headers]) { result in
            if case .failure(let error) = result { print(error.code); exit(0) }
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 8))
        print("timed out")
    }
}
`

const darwin = process.platform === 'darwin'
const directory = mkdtempSync(join(tmpdir(), 'craft-ios-ws-headers-'))
const binary = join(directory, 'probe')
const seen: Array<string | null> = []
const server = Bun.serve({
  port: 0,
  hostname: '127.0.0.1',
  fetch(request, host) {
    const url = new URL(request.url)
    if (url.pathname === '/moved') return Response.redirect('/socket', 307)
    seen.push(request.headers.get('authorization'))
    return host.upgrade(request) ? undefined : new Response('no upgrade', { status: 400 })
  },
  websocket: {
    open(socket) { socket.send('ready') },
    message() {},
  },
})

beforeAll(() => {
  if (!darwin) return
  const services = readFileSync(join(import.meta.dir, '../templates/CraftNativeServices.swift'), 'utf8')
  const source = services.slice(services.indexOf('final class CraftNativeWebSockets:'))
  writeFileSync(join(directory, 'probe.swift'), probe.replace('SOURCE', () => source))
  const built = Bun.spawnSync(['swiftc', '-swift-version', '5', '-parse-as-library', join(directory, 'probe.swift'), '-o', binary], { stderr: 'pipe', timeout: 100_000 })
  expect(built.exitCode, built.stderr.toString()).toBe(0)
}, 120_000)

afterAll(async () => {
  await server.stop(true)
  rmSync(directory, { recursive: true, force: true })
})

async function open(path: string, headers: unknown): Promise<string> {
  const child = Bun.spawn([binary, String(server.port), path, JSON.stringify(headers)], { stdout: 'pipe', stderr: 'inherit' })
  return (await new Response(child.stdout).text()).trim()
}

test.skipIf(!darwin)('a native screen can sign its socket in with a header', async () => {
  seen.length = 0
  expect(await open('/socket', { Authorization: 'Bearer craft' })).toBe('message ready')
  expect(seen).toEqual(['Bearer craft'])
}, 20_000)

test.skipIf(!darwin)('headers the handshake owns, and values that could start another header, are refused', async () => {
  seen.length = 0
  const refused = [
    { Host: 'other.example' }, { connection: 'close' }, { 'Sec-WebSocket-Key': 'x' }, { 'bad name': 'x' },
    { Authorization: 'one\r\nX-Injected: yes' }, { 'X-Count': 1 }, 'Bearer craft',
  ]
  for (const headers of refused) expect(await open('/socket', headers), JSON.stringify(headers)).toBe('INVALID_ARGUMENT')
  expect(seen).toEqual([])
}, 60_000)

test.skipIf(!darwin)('a redirected handshake fails instead of carrying the header elsewhere', async () => {
  seen.length = 0
  expect(await open('/moved', { Authorization: 'Bearer craft' })).toBe('closed')
  expect(seen).toEqual([])
}, 20_000)
