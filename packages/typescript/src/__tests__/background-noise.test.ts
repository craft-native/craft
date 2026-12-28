import { afterEach, beforeEach, describe, expect, it } from 'bun:test'
import { AudioManager } from '../utils/audio'

/** Just enough of Web Audio to record which node feeds which. */
class Param { value = 1 }
class Node {
  outputs: unknown[] = []
  gain = new Param()
  frequency = new Param()
  Q = new Param()
  buffer: unknown
  loop = false
  type = ''
  constructor(readonly kind: string) {}
  connect(target: unknown): void { this.outputs.push(target) }
  start(): void {}
  stop(): void {}
}
class Context {
  static last: Context
  state = 'suspended'
  sampleRate = 100
  resumed = 0
  nodes: Node[] = []
  destination = new Node('destination')
  constructor() { Context.last = this }
  private add(kind: string): Node { const node = new Node(kind); this.nodes.push(node); return node }
  createGain(): Node { return this.add('gain') }
  createOscillator(): Node { return this.add('oscillator') }
  createBiquadFilter(): Node { return this.add('filter') }
  createBufferSource(): Node { return this.add('source') }
  createBuffer(_channels: number, size: number): { getChannelData: () => Float32Array } { return { getChannelData: () => new Float32Array(size) } }
  async resume(): Promise<void> { this.resumed++ }
  async close(): Promise<void> {}
}

const scope = globalThis as { window?: unknown }
const hadWindow = 'window' in scope
const original = scope.window
beforeEach(() => { scope.window = { AudioContext: Context } })
afterEach(() => {
  if (hadWindow) scope.window = original
  else delete scope.window
})

describe('background noise', () => {
  it('resumes a context that starts suspended', () => {
    const audio = new AudioManager()
    audio.playBackgroundNoise('rain')
    expect(Context.last.resumed).toBe(1)
    audio.stopBackgroundNoise()
  })

  it('lets nothing but the volume drive the master gain, so ocean at 0 is silent', () => {
    const audio = new AudioManager()
    audio.playBackgroundNoise('ocean', 0)
    const { nodes, destination } = Context.last
    const master = nodes.find(node => node.outputs.includes(destination))!
    expect(master.gain.value).toBe(0)
    expect(nodes.filter(node => node.outputs.includes(master.gain))).toEqual([])
    audio.stopBackgroundNoise()
  })
})
