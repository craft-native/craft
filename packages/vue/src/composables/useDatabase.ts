import { ref } from 'vue'
import { db, runtime } from 'craft-native/client'
import { useCraft } from '../index.js'

export function useDatabase(dbPath: string) {
  const { craft, isReady } = useCraft()
  const loading = ref(false)
  const error = ref<Error | null>(null)

  const execute = async (sql: string, params: any[] = []) => {
    if (!isReady.value || !craft.value) throw new Error('Craft not ready')
    loading.value = true
    error.value = null
    try {
      if (typeof window !== 'undefined' && window.craft?.db) {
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
      if (typeof window !== 'undefined' && window.craft?.db) {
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
      const useClientDb = typeof window !== 'undefined' && Boolean(window.craft?.db)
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
