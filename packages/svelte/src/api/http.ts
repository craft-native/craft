import { get } from 'svelte/store'
import { http as clientHttp } from 'craft-native/http'
import { runtime } from 'craft-native/runtime'
import { stripFunctionProps } from '../craft-bridge.js'
import { craft } from '../stores/craft.js'

export interface HttpOptions {
  method?: 'GET' | 'POST' | 'PUT' | 'DELETE' | 'PATCH'
  headers?: Record<string, string>
  body?: any
  timeout?: number
}

export const http = {
  async fetch<T = any>(url: string, options: HttpOptions = {}): Promise<T> {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    const cleanOptions = stripFunctionProps(options as Record<string, unknown>)
    if (typeof window !== 'undefined' && window.craft?.http?.fetch) {
      return (await clientHttp.fetch(url, cleanOptions as RequestInit)) as unknown as T
    }
    return await runtime.invoke<T>('http.fetch', { url, ...cleanOptions })
  },

  async download(url: string, path: string): Promise<void> {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    if (typeof window !== 'undefined' && window.craft?.http?.download) {
      await clientHttp.download(url, path)
      return
    }
    await runtime.invoke('http.download', { url, path })
  },

  async upload(url: string, filePath: string, options: HttpOptions = {}): Promise<unknown> {
    const _$craft = get(craft)
    if (!_$craft) throw new Error('Craft not ready')
    const cleanOptions = stripFunctionProps(options as Record<string, unknown>)
    if (typeof window !== 'undefined' && window.craft?.http?.upload) {
      const nativeHttp = window.craft.http as unknown as {
        upload: (url: string, filePath: string, options?: Record<string, unknown>) => Promise<unknown>
      }
      return await nativeHttp.upload(url, filePath, cleanOptions)
    }
    return await runtime.invoke('http.upload', { url, filePath, ...cleanOptions })
  },
}
