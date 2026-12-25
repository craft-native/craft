import { ref, type Ref } from 'vue'
import { db } from 'craft-native/db'
import { runtime } from 'craft-native/runtime'
import { useCraft } from '../index.js'

type NativeDbWithOpen = {
  open?: (path: string) => Promise<void>
  execute?: (sql: string, params?: unknown[]) => Promise<unknown>
  query?: (sql: string, params?: unknown[]) => Promise<unknown[]>
  beginTransaction?: () => Promise<void>
  commit?: () => Promise<void>
  rollback?: () => Promise<void>
}

export interface UseDatabaseReturn {
  execute: (sql: string, params?: any[]) => Promise<unknown>
  query: <T = any>(sql: string, params?: any[]) => Promise<T[]>
  transaction: (callback: (tx: { execute: (sql: string, params?: any[]) => Promise<any> }) => Promise<void>) => Promise<void>
  loading: Ref<boolean>
  error: Ref<Error | null>
}

export function useDatabase(dbPath: string): UseDatabaseReturn {
  const { craft, isReady } = useCraft()
  const loading = ref(false)
  const error = ref<Error | null>(null)
  let openedPath: string | null = null

  const resolveDbMode = async (): Promise<'native-db' | 'invoke'> => {
    const nativeDb = typeof window !== 'undefined' ? (window.craft?.db as NativeDbWithOpen | undefined) : undefined
    const hasInvoke = typeof window !== 'undefined' && typeof (window.craft as { invoke?: unknown } | undefined)?.invoke === 'function'
    if (nativeDb && typeof nativeDb.open === 'function') {
      if (openedPath !== dbPath) {
        await nativeDb.open(dbPath)
        openedPath = dbPath
      }
      return 'native-db'
    }
    if (dbPath && hasInvoke) {
      return 'invoke'
    }
    if (nativeDb) {
      return 'native-db'
    }
    return 'invoke'
  }

  const execute = async (sql: string, params: any[] = []) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const mode = await resolveDbMode()
      if (mode === 'native-db') {
        return await db.execute(sql, params)
      }
      return await runtime.invoke('db.execute', { path: dbPath, sql, params })
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const query = async <T = any>(sql: string, params: any[] = []): Promise<T[]> => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const mode = await resolveDbMode()
      if (mode === 'native-db') {
        return (await db.query(sql, params)) as T[]
      }
      return await runtime.invoke<T[]>('db.query', { path: dbPath, sql, params })
    }
    catch (err) {
      error.value = err as Error
      throw err
    }
    finally {
      loading.value = false
    }
  }

  const transaction = async (callback: (tx: { execute: (sql: string, params?: any[]) => Promise<any> }) => Promise<void>) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      const mode = await resolveDbMode()
      const useClientDb = mode === 'native-db'
      if (useClientDb) {
        await db.beginTransaction()
      }
      else {
        await runtime.invoke('db.transaction.begin', { path: dbPath })
      }
      try {
        await callback({
          execute: async (sql: string, params: any[] = []) => {
            if (useClientDb) {
              return await db.execute(sql, params)
            }
            return await runtime.invoke('db.execute', { path: dbPath, sql, params })
          },
        })
        if (useClientDb) {
          await db.commit()
        }
        else {
          await runtime.invoke('db.transaction.commit', { path: dbPath })
        }
      }
      catch (err) {
        if (useClientDb) {
          await db.rollback()
        }
        else {
          await runtime.invoke('db.transaction.rollback', { path: dbPath })
        }
        throw err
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

  return {
    execute,
    query,
    transaction,
    loading,
    error,
  }
}
