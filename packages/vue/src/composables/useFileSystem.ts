import { ref, type Ref } from 'vue'
import { runtime } from 'craft-native/runtime'
import { base64ToUint8, uint8ToBase64 } from 'craft-native/fs'
import { useCraft } from '../index.js'

type NativeFsWithBinary = {
  readFile?: (path: string) => Promise<unknown>
  writeFile?: (path: string, data: string) => Promise<void>
  readBinaryFile?: (path: string) => Promise<Uint8Array | string | { data?: string }>
  writeBinaryFile?: (path: string, data: Uint8Array) => Promise<void>
  readDir?: (path: string) => Promise<unknown>
  mkdir?: (path: string, options?: { recursive?: boolean }) => Promise<void>
  remove?: (path: string) => Promise<void>
  exists?: (path: string) => Promise<unknown>
}

function decodeBinaryPayload(result: unknown): Uint8Array {
  if (result instanceof Uint8Array) return result
  if (typeof result === 'string') return base64ToUint8(result)
  if (result && typeof result === 'object' && typeof (result as { data?: unknown }).data === 'string') {
    return base64ToUint8((result as { data: string }).data)
  }
  return new Uint8Array(0)
}

export interface UseFileSystemReturn {
  readFile: (path: string, encoding?: 'utf8' | 'binary') => Promise<unknown>
  writeFile: (path: string, data: string | Uint8Array, encoding?: 'utf8' | 'binary') => Promise<void>
  readDir: (path: string) => Promise<unknown>
  mkdir: (path: string, recursive?: boolean) => Promise<void>
  remove: (path: string, recursive?: boolean) => Promise<void>
  exists: (path: string) => Promise<boolean>
  stat: (path: string) => Promise<unknown>
  loading: Ref<boolean>
  error: Ref<Error | null>
}

export function useFileSystem(): UseFileSystemReturn {
  const { craft, isReady } = useCraft()
  const loading = ref(false)
  const error = ref<Error | null>(null)

  const readFile = async (path: string, encoding: 'utf8' | 'binary' = 'utf8') => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const nativeFs = typeof window !== 'undefined' ? (window.craft?.fs as NativeFsWithBinary | undefined) : undefined
      if (encoding === 'binary') {
        if (typeof nativeFs?.readBinaryFile === 'function') {
          return decodeBinaryPayload(await nativeFs.readBinaryFile(path))
        }
        const result = await runtime.invoke('fs.readBinaryFile', { path })
        return decodeBinaryPayload(result)
      }
      const result = nativeFs?.readFile
        ? await nativeFs.readFile(path)
        : await runtime.invoke('fs.readFile', { path, encoding })
      if (result && typeof result === 'object' && typeof (result as { data?: unknown }).data === 'string') {
        return (result as { data: string }).data
      }
      return result
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const writeFile = async (path: string, data: string | Uint8Array, encoding: 'utf8' | 'binary' = 'utf8') => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const nativeFs = typeof window !== 'undefined' ? (window.craft?.fs as NativeFsWithBinary | undefined) : undefined
      if (encoding === 'binary' || data instanceof Uint8Array) {
        const bytes = data instanceof Uint8Array ? data : new TextEncoder().encode(data)
        if (typeof nativeFs?.writeBinaryFile === 'function') {
          await nativeFs.writeBinaryFile(path, bytes)
        }
        else {
          await runtime.invoke('fs.writeBinaryFile', {
            path,
            _binary: true,
            data: uint8ToBase64(bytes),
          })
        }
      }
      else if (nativeFs?.writeFile) {
        await nativeFs.writeFile(path, data)
      }
      else {
        await runtime.invoke('fs.writeFile', { path, data, encoding })
      }
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const readDir = async (path: string) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
      const result = nativeFs?.readDir
        ? await nativeFs.readDir(path)
        : await runtime.invoke('fs.readDir', { path })
      if (result && typeof result === 'object' && Array.isArray((result as { entries?: unknown }).entries)) {
        return (result as { entries: Array<{ name: string; isDirectory: boolean }> }).entries
      }
      return result
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const mkdir = async (path: string, recursive = false) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const nativeFs = typeof window !== 'undefined' ? (window.craft?.fs as NativeFsWithBinary | undefined) : undefined
      if (nativeFs?.mkdir) {
        await nativeFs.mkdir(path, { recursive })
      }
      else {
        await runtime.invoke('fs.mkdir', { path, recursive })
      }
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const remove = async (path: string, recursive = false) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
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
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const exists = async (path: string) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    try {
      const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
      const result = nativeFs?.exists
        ? await nativeFs.exists(path)
        : await runtime.invoke('fs.exists', { path })
      if (result && typeof result === 'object' && typeof (result as { exists?: unknown }).exists === 'boolean') {
        return (result as { exists: boolean }).exists
      }
      return Boolean(result)
    }
    catch (err) {
      error.value = err as Error
      return false
    }
  }

  const stat = async (path: string) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const result = await runtime.invoke('fs.stat', { path })
      return result
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  return {
    readFile,
    writeFile,
    readDir,
    mkdir,
    remove,
    exists,
    stat,
    loading,
    error,
  }
}
