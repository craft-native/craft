import { ref, type Ref } from 'vue'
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
  loading: Ref<boolean>
  error: Ref<Error | null>
}

export function useHttp(): UseHttpReturn {
  const { craft, isReady } = useCraft()
  const loading = ref(false)
  const error = ref<Error | null>(null)

  const fetch = async <T = any>(url: string, options: HttpOptions = {}): Promise<T> => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const cleanOptions = stripFunctionProps(options as Record<string, unknown>)
      if (typeof window !== 'undefined' && window.craft?.http?.fetch) {
        return (await http.fetch(url, cleanOptions as RequestInit)) as unknown as T
      }
      return await runtime.invoke<T>('http.fetch', { url, ...cleanOptions })
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const download = async (url: string, path: string, options: DownloadOptions = {}) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null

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
        error.value = err as Error
        throw err
      }
      finally {
        loading.value = false
      }
    }

    const off = onProgress ? subscribeCraftEvent(craft.value, 'download.progress', onProgress) : null
    try {
      await runtime.invoke('http.download', { url, path })
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      off?.()
      loading.value = false
    }
  }

  const upload = async (url: string, filePath: string, options: HttpOptions & DownloadOptions = {}) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null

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
        error.value = err as Error
        throw err
      }
      finally {
        loading.value = false
      }
    }

    const off = onProgress ? subscribeCraftEvent(craft.value, 'upload.progress', onProgress) : null
    try {
      return await runtime.invoke('http.upload', { url, filePath, ...cleanOptions })
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      off?.()
      loading.value = false
    }
  }

  return {
    fetch,
    download,
    upload,
    loading,
    error,
  }
}
