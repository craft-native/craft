import { get } from 'svelte/store'
import { db, runtime } from 'craft-native/client'
import { craft } from '../stores/craft.js'

export function createDatabase(dbPath: string) {
  return {
    async execute(sql: string, params: any[] = []) {
      const _$craft = get(craft)
      if (!_$craft) throw new Error('Craft not ready')
      if (typeof window !== 'undefined' && window.craft?.db) {
        return await db.execute(sql, params)
      }
      return await runtime.invoke('db.execute', { path: dbPath, sql, params })
    },

    async query<T = any>(sql: string, params: any[] = []): Promise<T[]> {
      const _$craft = get(craft)
      if (!_$craft) throw new Error('Craft not ready')
      if (typeof window !== 'undefined' && window.craft?.db) {
        return (await db.query(sql, params)) as T[]
      }
      return await runtime.invoke<T[]>('db.query', { path: dbPath, sql, params })
    },
  }
}
