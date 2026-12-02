import { get } from 'svelte/store'
import { runtime } from 'craft-native/client'
import { craft } from '../stores/craft.js'

export const filesystem = {
  async readFile(path: string, encoding: 'utf8' | 'binary' = 'utf8') {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
    const result = nativeFs?.readFile && encoding === 'utf8'
      ? await nativeFs.readFile(path)
      : await runtime.invoke('fs.readFile', { path, encoding })
    if (result && typeof result === 'object' && typeof (result as { data?: unknown }).data === 'string') {
      return (result as { data: string }).data
    }
    return result
  },

  async writeFile(path: string, data: string | Uint8Array, encoding: 'utf8' | 'binary' = 'utf8') {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
    if (nativeFs?.writeFile && typeof data === 'string' && encoding === 'utf8') {
      await nativeFs.writeFile(path, data)
    }
    else {
      await runtime.invoke('fs.writeFile', { path, data, encoding })
    }
  },

  async readDir(path: string) {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
    const result = nativeFs?.readDir
      ? await nativeFs.readDir(path)
      : await runtime.invoke('fs.readDir', { path })
    if (result && typeof result === 'object' && Array.isArray((result as { entries?: unknown }).entries)) {
      return (result as { entries: Array<{ name: string; isDirectory: boolean }> }).entries
    }
    return result
  },

  async mkdir(path: string, recursive = false) {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
    if (nativeFs?.mkdir) {
      await nativeFs.mkdir(path)
    }
    else {
      await runtime.invoke('fs.mkdir', { path, recursive })
    }
  },

  async remove(path: string, recursive = false) {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    if (recursive) {
      await runtime.invoke('fs.rmdir', { path, recursive: true })
    }
    else {
      const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
      if (nativeFs?.remove) {
        await nativeFs.remove(path)
      }
      else {
        await runtime.invoke('fs.deleteFile', { path })
      }
    }
  },

  async exists(path: string) {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
    const result = nativeFs?.exists
      ? await nativeFs.exists(path)
      : await runtime.invoke('fs.exists', { path })
    if (result && typeof result === 'object' && typeof (result as { exists?: unknown }).exists === 'boolean') {
      return (result as { exists: boolean }).exists
    }
    return Boolean(result)
  },

  async stat(path: string) {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    return await runtime.invoke('fs.stat', { path })
  },
}
