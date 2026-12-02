import { useCallback, useState } from 'react'
import { db, runtime } from 'craft-native/client'
import { useCraft } from '../index.js'

/**
 * Hook to interact with SQLite database
 */
export function useDatabase(dbPath: string) {
  const { craft, isReady } = useCraft()
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<Error | null>(null)

  const execute = useCallback(
    async (sql: string, params: any[] = []) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
      try {
        if (typeof window !== 'undefined' && window.craft?.db) {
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
    [craft, isReady, dbPath],
  )

  const query = useCallback(
    async <T = any>(sql: string, params: any[] = []): Promise<T[]> => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
      try {
        if (typeof window !== 'undefined' && window.craft?.db) {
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
    [craft, isReady, dbPath],
  )

  const transaction = useCallback(
    async (callback: (tx: { execute: (sql: string, params?: any[]) => Promise<any> }) => Promise<void>) => {
      if (!isReady || !craft) throw new Error('Craft not ready')
      setLoading(true)
      setError(null)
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
        setError(err as Error)
        throw err
      }
      finally {
        setLoading(false)
      }
    },
    [craft, isReady, dbPath],
  )

  return {
    execute,
    query,
    transaction,
    loading,
    error,
  }
}
