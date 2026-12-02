import { ref } from 'vue'
import { runtime } from 'craft-native/client'
import { useCraft } from '../index.js'

export function useFileSystem() {
  const { craft, isReady } = useCraft()
  const loading = ref(false)
  const error = ref<Error | null>(null)

  const readFile = async (path: string, encoding: 'utf8' | 'binary' = 'utf8') => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
      const result = nativeFs?.readFile && encoding === 'utf8'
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
      const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
      if (nativeFs?.writeFile && typeof data === 'string' && encoding === 'utf8') {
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
      const nativeFs = typeof window !== 'undefined' ? window.craft?.fs : undefined
      if (nativeFs?.mkdir) {
        await nativeFs.mkdir(path)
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
