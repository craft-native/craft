import { afterEach, describe, expect, it } from 'bun:test'
import {
  continuityCamera,
  coreml,
  handoff,
  menubar,
  midi,
  serial,
  serviceMenu,
  speechRecognition,
  vision,
} from '../api/native-hardware'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
})

describe('native hardware, AI, continuity, and menubar APIs', () => {
  it('delegates vision, speechRecognition, coreml, midi, serial, handoff, continuityCamera, serviceMenu, and menubar', async () => {
    let midiCb: ((e: any) => void) | null = null
    let handoffCb: ((a: any) => void) | null = null
    let collapsed = false

    g.window = {
      craft: {
        vision: {
          recognizeText: async () => [{ text: 'TOTAL $19.99', confidence: 0.99 }],
          detectFaces: async () => [{ bounds: { x: 10, y: 20, width: 100, height: 100 } }],
          detectBarcodes: async () => [{ payload: 'https://craft.dev', symbology: 'qr' }],
        },
        speechRecognition: {
          isAvailable: async () => true,
          start: async () => ({ ok: true }),
          stop: async () => {},
        },
        coreml: {
          loadModel: async () => true,
          unloadModel: async () => {},
          predict: async (_id: string, input: any) => ({ label: 'cat', score: 0.98, input }),
        },
        midi: {
          listSources: async () => [{ index: 0, name: 'MIDI Keyboard' }],
          listDestinations: async () => [{ index: 0, name: 'Synth' }],
          send: async () => ({ ok: true }),
          subscribe: async () => ({ ok: true }),
          unsubscribe: async () => ({ ok: true }),
          onMessage: (cb: (e: any) => void) => {
            midiCb = cb
            return () => { midiCb = null }
          },
        },
        serial: {
          list: async () => [{ path: '/dev/tty.usbserial-1' }],
          open: async (path: string) => ({ id: 'ser-1', path, ok: true }),
          write: async () => ({ bytesWritten: 4 }),
          read: async () => ({ data: 'OK\n' }),
          close: async () => {},
        },
        handoff: {
          startActivity: async () => true,
          updateActivity: async () => true,
          stopActivity: async () => {},
          getCurrentActivity: async () => ({ type: 'dev.craft.editing', title: 'Spec.md' }),
          onIncoming: (cb: (a: any) => void) => {
            handoffCb = cb
            return () => { handoffCb = null }
          },
        },
        continuityCamera: {
          listCameras: async () => [{ id: 'cam-1', name: 'Chris iPhone Camera' }],
        },
        serviceMenu: {
          register: async () => ({ ok: true }),
          unregister: async () => {},
        },
        menubar: {
          init: async () => {},
          destroy: async () => {},
          requestPermission: async () => {},
          collapse: async () => { collapsed = true },
          expand: async () => { collapsed = false },
          toggle: async () => { collapsed = !collapsed },
          getState: async () => ({ collapsed, hasPermission: true, autoCollapseSeconds: 0, separatorHidden: false }),
          setAutoCollapse: async () => {},
          setSeparatorHidden: async () => {},
        },
      },
    }

    expect((await vision.recognizeText('/tmp/receipt.png'))[0].text).toBe('TOTAL $19.99')
    expect(await vision.detectFaces('/tmp/photo.jpg')).toHaveLength(1)
    expect((await vision.detectBarcodes('/tmp/qr.png'))[0].payload).toBe('https://craft.dev')

    expect(await speechRecognition.isAvailable()).toBe(true)
    await speechRecognition.start({ locale: 'en-US', onDevice: true })
    await speechRecognition.stop()

    expect(await coreml.loadModel('classifier', '/models/mobilenet.mlmodelc')).toBe(true)
    const pred = await coreml.predict<{ label: string, score: number }>('classifier', { image: 'x' })
    expect(pred.label).toBe('cat')
    await coreml.unloadModel('classifier')

    expect((await midi.listSources())[0].name).toBe('MIDI Keyboard')
    await midi.send(0, new Uint8Array([0x90, 60, 127]))
    const midiMsgs: number[][] = []
    const offMidi = midi.onMessage(e => midiMsgs.push(e.data))
    midiCb!({ data: [0x80, 60, 0] })
    offMidi()
    expect(midiMsgs).toEqual([[0x80, 60, 0]])

    expect((await serial.list())[0].path).toBe('/dev/tty.usbserial-1')
    const port = await serial.open('/dev/tty.usbserial-1', 115200)
    expect(port.id).toBe('ser-1')
    expect((await serial.read('ser-1')).data).toBe('OK\n')
    await serial.close('ser-1')

    expect(await handoff.startActivity('dev.craft.editing', { title: 'Spec.md' })).toBe(true)
    expect((await handoff.getCurrentActivity())?.title).toBe('Spec.md')
    const incoming: string[] = []
    const offHandoff = handoff.onIncoming(a => incoming.push(a.title ?? ''))
    handoffCb!({ title: 'From iPad' })
    offHandoff()
    expect(incoming).toEqual(['From iPad'])

    expect((await continuityCamera.listCameras())[0].name).toBe('Chris iPhone Camera')
    await serviceMenu.register('Summarize in Craft')
    await serviceMenu.unregister('Summarize in Craft')

    await menubar.collapse()
    expect((await menubar.getState()).collapsed).toBe(true)
    await menubar.toggle()
    expect((await menubar.getState()).collapsed).toBe(false)
  })
})
