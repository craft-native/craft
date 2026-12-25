import { useCallback, useState } from 'react'
import { http } from 'craft-native/http'
import { runtime } from 'craft-native/runtime'
import { stripFunctionProps, subscribeCraftEvent } from '../craft-bridge.js'
import { useCraft } from '../index.js'

export interface HttpOptions {
  method?: 'GET' | 'POST' | 'PUT' | 'DELETE' | 'PATCH'
  headers?: Record<string, string>
  body?: any
  timeout?: number
}

export interface DownloadOptions {
  onProgress?: (progress: number) => void
}

export interface UseHttpReturn {
  fetch: <T = any>(url: string, options?: HttpOptions) => Promise<T>
  download: (url: string, path: string, options?: DownloadOptions) => Promise<void>
  upload: (url: string, filePath: string, options?: HttpOptions & DownloadOptions) => Promise<unknown>
  loading: boolean
  error: Error | null
}

/**
 * Hook to make HTTP requests
 */
export function useHttp(): UseHttpReturn {
  const { craft, isReady } = useCraft()
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<Error | null>(null)

  const fetch = useCallback(
    async <T = any>(url: string, options: HttpOptions = {}): Promise<T> => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
      try {
        const cleanOptions = stripFunctionProps(options as Record<string, unknown>)
        if (typeof window !== 'undefined' && window.craft?.http?.fetch) {
          return (await http.fetch(url, cleanOptions as RequestInit)) as unknown as T
        }
        return await runtime.invoke<T>('http.fetch', { url, ...cleanOptions })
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

  const download = useCallback(
    async (url: string, path: string, options: DownloadOptions = {}) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)

      const { onProgress } = options
      if (typeof window !== 'undefined' && window.craft?.http?.download) {
        try {
          await http.download(
            url,
            path,
            onProgress
              ? ({ loaded, total }) => onProgress(total > 0 ? loaded / total : loaded)
              : undefined,
          )
          return
        }
        catch (err) {
          setError(err as Error)
          throw err
        }
        finally {
          setLoading(false)
        }
      }

      const off = onProgress ? subscribeCraftEvent(craft, 'download.progress', onProgress) : null
      try {
        await runtime.invoke('http.download', { url, path })
      }
      catch (err) {
        setError(err as Error)
        throw err
      }
      finally {
        off?.()
        setLoading(false)
      }
    },
    [craft, isReady],
  )

  const upload = useCallback(
    async (url: string, filePath: string, options: HttpOptions & DownloadOptions = {}) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)

      const { onProgress, ...restOptions } = options
      const cleanOptions = stripFunctionProps(restOptions as Record<string, unknown>)

      if (typeof window !== 'undefined' && window.craft?.http?.upload) {
        try {
          const progressCb = onProgress
            ? ({ loaded, total }: { loaded: number; total: number }) => onProgress(total > 0 ? loaded / total : loaded)
            : undefined
          const nativeHttp = window.craft.http as unknown as {
            upload: (
              url: string,
              filePath: string,
              options?: Record<string, unknown>,
              onProgress?: (progress: { loaded: number; total: number }) => void,
            ) => Promise<unknown>
          }
          if (Object.keys(cleanOptions).length > 0 || !progressCb) {
            return await nativeHttp.upload(url, filePath, cleanOptions, progressCb)
          }
          return await http.upload(url, filePath, progressCb)
        }
        catch (err) {
          setError(err as Error)
          throw err
        }
        finally {
          setLoading(false)
        }
      }

      const off = onProgress ? subscribeCraftEvent(craft, 'upload.progress', onProgress) : null
      try {
        return await runtime.invoke('http.upload', { url, filePath, ...cleanOptions })
      }
      catch (err) {
        setError(err as Error)
        throw err
      }
      finally {
        off?.()
        setLoading(false)
      }
    },
    [craft, isReady],
  )

  return {
    fetch,
    download,
    upload,
    loading,
    error,
  }
}
