import { useCallback, useState } from 'react'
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
  loading: boolean
  error: Error | null
}

/**
 * Hook to interact with the file system
 */
export function useFileSystem(): UseFileSystemReturn {
  const { craft, isReady } = useCraft()
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<Error | null>(null)

  const readFile = useCallback(
    async (path: string, encoding: 'utf8' | 'binary' = 'utf8') => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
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
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady],
  )

  const writeFile = useCallback(
    async (path: string, data: string | Uint8Array, encoding: 'utf8' | 'binary' = 'utf8') => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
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
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady],
  )

  const readDir = useCallback(
    async (path: string) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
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
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady],
  )

  const mkdir = useCallback(
    async (path: string, recursive = false) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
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
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady],
  )

  const remove = useCallback(
    async (path: string, recursive = false) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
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
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady],
  )

  const exists = useCallback(
    async (path: string) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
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
        setError(err as Error)
        return false
      }
    },
    [craft, isReady],
  )

  const stat = useCallback(
    async (path: string) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
      try {
        const result = await runtime.invoke('fs.stat', { path })
        return result
      }
      catch (err) {
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady],
  )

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
