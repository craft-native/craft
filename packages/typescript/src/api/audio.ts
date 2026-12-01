/**
 * Craft Native Audio Playback & Recording API
 *
 * Play local audio files and OS system sounds (`NSSound` / native audio engine)
 * and record microphone audio to disk, with automatic HTMLAudioElement fallback
 * for playback when running in standard browsers.
 *
 * @module craft-native/api/audio
 */

import { getBridge } from '../bridge/core.js'

/**
 * Options for {@link playAudio}.
 */
export interface AudioPlayOptions {
  /** Playback volume from `0` to `1` */
  volume?: number
  /** Repeat playback continuously */
  loop?: boolean
}

/**
 * Options for {@link startRecordingAudio}.
 */
export interface AudioRecordOptions {
  /** Sample rate in Hz (e.g. 44100 or 48000) */
  sampleRate?: number
  /** Channel count (1 = mono, 2 = stereo) */
  channels?: number
  /** Audio format hint (e.g. `'m4a'`, `'wav'`, `'caf'`) */
  format?: string
}

interface NativeAudioBridge {
  play?: (path: string, opts?: AudioPlayOptions) => Promise<boolean>
  playSystemSound?: (name: string) => Promise<boolean>
  stop?: () => Promise<void>
  isPlaying?: () => Promise<boolean>
  startRecording?: (path: string, opts?: AudioRecordOptions) => Promise<boolean>
  stopRecording?: () => Promise<void>
  isRecording?: () => Promise<boolean>
}

let activeWebAudio: HTMLAudioElement | null = null

function getNativeAudio(): NativeAudioBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.audio) {
    return (window as any).craft.audio as NativeAudioBridge
  }
  return null
}

function hasCraft(): boolean {
  return typeof window !== 'undefined' && Boolean((window as any).craft)
}

/**
 * Play an audio file by local path or URL.
 */
export async function playAudio(path: string, options?: AudioPlayOptions): Promise<boolean> {
  const native = getNativeAudio()
  if (native?.play) {
    return Boolean(await native.play(path, options))
  }
  if (hasCraft()) {
    const res = await getBridge().request<Record<string, unknown>, { ok?: boolean }>('audio.play', { path, ...(options ?? {}) })
    return Boolean(res?.ok)
  }
  if (typeof Audio === 'function') {
    try {
      if (activeWebAudio) {
        activeWebAudio.pause()
        activeWebAudio = null
      }
      const el = new Audio(path)
      if (typeof options?.volume === 'number') el.volume = Math.max(0, Math.min(1, options.volume))
      if (options?.loop) el.loop = true
      activeWebAudio = el
      await el.play()
      return true
    }
    catch {
      return false
    }
  }
  return false
}

/**
 * Play a named OS system sound (e.g. `'Glass'`, `'Hero'`, `'Pop'`, `'Ping'` on macOS).
 */
export async function playSystemSound(name: string): Promise<boolean> {
  const native = getNativeAudio()
  if (native?.playSystemSound) {
    return Boolean(await native.playSystemSound(name))
  }
  if (hasCraft()) {
    const res = await getBridge().request<{ name: string }, { ok?: boolean }>('audio.playSystemSound', { name })
    return Boolean(res?.ok)
  }
  return false
}

/**
 * Stop current audio playback.
 */
export async function stopAudio(): Promise<void> {
  const native = getNativeAudio()
  if (native?.stop) {
    await native.stop()
    return
  }
  if (hasCraft()) {
    await getBridge().request('audio.stop')
    return
  }
  if (activeWebAudio) {
    activeWebAudio.pause()
    activeWebAudio.currentTime = 0
    activeWebAudio = null
  }
}

/**
 * Check whether audio playback is currently active.
 */
export async function isAudioPlaying(): Promise<boolean> {
  const native = getNativeAudio()
  if (native?.isPlaying) {
    return Boolean(await native.isPlaying())
  }
  if (hasCraft()) {
    const res = await getBridge().request<undefined, { value?: boolean } | boolean>('audio.isPlaying')
    return typeof res === 'boolean' ? res : Boolean(res?.value)
  }
  return Boolean(activeWebAudio && !activeWebAudio.paused && !activeWebAudio.ended)
}

/**
 * Start native microphone audio recording to `outputPath`.
 */
export async function startRecordingAudio(outputPath: string, options?: AudioRecordOptions): Promise<boolean> {
  const native = getNativeAudio()
  if (native?.startRecording) {
    return Boolean(await native.startRecording(outputPath, options))
  }
  if (hasCraft()) {
    const res = await getBridge().request<Record<string, unknown>, { ok?: boolean }>('audio.startRecording', { path: outputPath, ...(options ?? {}) })
    return Boolean(res?.ok)
  }
  return false
}

/**
 * Stop active microphone audio recording.
 */
export async function stopRecordingAudio(): Promise<void> {
  const native = getNativeAudio()
  if (native?.stopRecording) {
    await native.stopRecording()
    return
  }
  if (hasCraft()) {
    await getBridge().request('audio.stopRecording')
  }
}

/**
 * Check whether microphone audio recording is currently active.
 */
export async function isAudioRecording(): Promise<boolean> {
  const native = getNativeAudio()
  if (native?.isRecording) {
    return Boolean(await native.isRecording())
  }
  if (hasCraft()) {
    const res = await getBridge().request<undefined, { value?: boolean } | boolean>('audio.isRecording')
    return typeof res === 'boolean' ? res : Boolean(res?.value)
  }
  return false
}

export interface AudioAPI {
  play: typeof playAudio
  playSystemSound: typeof playSystemSound
  stop: typeof stopAudio
  isPlaying: typeof isAudioPlaying
  startRecording: typeof startRecordingAudio
  stopRecording: typeof stopRecordingAudio
  isRecording: typeof isAudioRecording
}

export const audio: AudioAPI = {
  play: playAudio,
  playSystemSound,
  stop: stopAudio,
  isPlaying: isAudioPlaying,
  startRecording: startRecordingAudio,
  stopRecording: stopRecordingAudio,
  isRecording: isAudioRecording,
}

export default audio
