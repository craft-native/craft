import { useCallback, useRef, useState } from 'react'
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
  loading: boolean
  error: Error | null
}

/**
 * Hook to interact with SQLite database
 */
export function useDatabase(dbPath: string): UseDatabaseReturn {
  const { craft, isReady } = useCraft()
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<Error | null>(null)
  const openedPathRef = useRef<string | null>(null)

  const resolveDbMode = useCallback(async (): Promise<'native-db' | 'invoke'> => {
    const nativeDb = typeof window !== 'undefined' ? (window.craft?.db as NativeDbWithOpen | undefined) : undefined
    const hasInvoke = typeof window !== 'undefined' && typeof (window.craft as { invoke?: unknown } | undefined)?.invoke === 'function'
    if (nativeDb && typeof nativeDb.open === 'function') {
      if (openedPathRef.current !== dbPath) {
        await nativeDb.open(dbPath)
        openedPathRef.current = dbPath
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
  }, [dbPath])

  const execute = useCallback(
    async (sql: string, params: any[] = []) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
      try {
        const mode = await resolveDbMode()
        if (mode === 'native-db') {
          return await db.execute(sql, params)
        }
        return await runtime.invoke('db.execute', { path: dbPath, sql, params })
      }
      catch (err) {
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady, dbPath, resolveDbMode],
  )

  const query = useCallback(
    async <T = any>(sql: string, params: any[] = []): Promise<T[]> => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
      try {
        const mode = await resolveDbMode()
        if (mode === 'native-db') {
          return (await db.query(sql, params)) as T[]
        }
        return await runtime.invoke<T[]>('db.query', { path: dbPath, sql, params })
      }
      catch (err) {
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady, dbPath, resolveDbMode],
  )

  const transaction = useCallback(
    async (callback: (tx: { execute: (sql: string, params?: any[]) => Promise<any> }) => Promise<void>) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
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
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady, dbPath, resolveDbMode],
  )

  return {
    execute,
    query,
    transaction,
    loading,
    error,
  }
}
