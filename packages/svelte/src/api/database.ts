import { get } from 'svelte/store'
import { db } from 'craft-native/db'
import { runtime } from 'craft-native/runtime'
import { craft } from '../stores/craft.js'

type NativeDbWithOpen = {
  open?: (path: string) => Promise<void>
  execute?: (sql: string, params?: unknown[]) => Promise<unknown>
  query?: (sql: string, params?: unknown[]) => Promise<unknown[]>
}

export interface DatabaseClient {
  execute(sql: string, params?: any[]): Promise<unknown>
  query<T = any>(sql: string, params?: any[]): Promise<T[]>
}

export function createDatabase(dbPath: string): DatabaseClient {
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

  return {
    async execute(sql: string, params: any[] = []): Promise<unknown> {
      const _$craft = get(craft)
      if (!_$craft) throw new Error('Craft not ready')
      const mode = await resolveDbMode()
      if (mode === 'native-db') {
        return await db.execute(sql, params)
      }
      return await runtime.invoke('db.execute', { path: dbPath, sql, params })
    },

    async query<T = any>(sql: string, params: any[] = []): Promise<T[]> {
      const _$craft = get(craft)
      if (!_$craft) throw new Error('Craft not ready')
      const mode = await resolveDbMode()
      if (mode === 'native-db') {
        return (await db.query(sql, params)) as T[]
      }
      return await runtime.invoke<T[]>('db.query', { path: dbPath, sql, params })
    },
  }
}
