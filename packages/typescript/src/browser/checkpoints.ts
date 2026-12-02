/**
 * localStorage is a synchronous UI mirror, not an atomic cross-process store.
 * WebKit can grant a Web Lock before another process's storage cache updates.
 * Keep the acknowledged checkpoint in one IndexedDB transaction over a
 * persistent connection, migrating legacy localStorage once and serving
 * read-only queries (`get`/`keys`) in `'readonly'` transactions without
 * rewriting localStorage.
 */

export interface CheckpointRunner {
  <T>(operation: (storage: Storage) => T, signal?: AbortSignal, readOnly?: boolean): Promise<T>
  close: () => void
}

export function createCheckpointStore(mirror: Storage, namespace: string): CheckpointRunner {
  const prefix = `${namespace}:account:`
  const owned = (key: string): boolean => {
    if (!key.startsWith(prefix)) return false
    const scoped = key.slice(prefix.length)
    const separator = scoped.indexOf(':')
    return separator !== -1 && scoped.slice(separator + 1).startsWith('storage:')
  }
  const mirrorKeys = (): string[] => Array.from({ length: mirror.length }, (_, i) => mirror.key(i)).filter((key): key is string => key !== null && owned(key))

  let openDb: IDBDatabase | null = null
  let opening: Promise<IDBDatabase> | null = null
  let migrated = false

  const resetConnection = (): void => {
    const db = openDb
    openDb = null
    opening = null
    migrated = false
    if (db) {
      try { db.close() }
      catch { /* already closed */ }
    }
  }

  const getDatabase = async (signal?: AbortSignal): Promise<IDBDatabase> => {
    signal?.throwIfAborted()
    if (openDb) return openDb

    if (!opening) {
      opening = new Promise<IDBDatabase>((resolve, reject) => {
        const request = indexedDB.open(`${namespace}:checkpoints`, 1)
        request.onupgradeneeded = () => { request.result.createObjectStore('checkpoints') }
        request.onerror = () => {
          opening = null
          reject(request.error)
        }
        request.onblocked = () => {
          opening = null
          reject(new DOMException('Checkpoint database upgrade is blocked', 'InvalidStateError'))
        }
        request.onsuccess = () => {
          const db = request.result
          openDb = db
          db.onversionchange = () => resetConnection()
          db.onclose = () => {
            if (openDb === db) {
              openDb = null
              opening = null
              migrated = false
            }
          }
          resolve(db)
        }
      })
    }

    if (!signal) return opening

    let onAbort!: () => void
    try {
      return await Promise.race([
        opening,
        new Promise<IDBDatabase>((_resolve, reject) => {
          onAbort = () => reject(signal.reason)
          if (signal.aborted) onAbort()
          else signal.addEventListener('abort', onAbort, { once: true })
        }),
      ])
    }
    finally {
      signal.removeEventListener('abort', onAbort)
    }
  }

  const ensureMigrated = async (db: IDBDatabase, signal?: AbortSignal): Promise<void> => {
    if (migrated) return
    signal?.throwIfAborted()
    // Commit legacy import before touching its UI mirror. If the first new
    // save is interrupted, recovery must import neither its partial cache nor
    // a deleted checkpoint from an old page's stale cache.
    await new Promise<void>((resolve, reject) => {
      const transaction = db.transaction('checkpoints', 'readwrite')
      const store = transaction.objectStore('checkpoints')
      const request = store.get('state')
      let failure: unknown
      const abort = (): void => {
        failure = signal?.reason
        try { transaction.abort() } catch { /* A completed transaction cannot be undone. */ }
      }
      signal?.addEventListener('abort', abort, { once: true })
      request.onsuccess = () => {
        if (request.result !== undefined) return
        try { store.put(mirrorKeys().map(key => [key, mirror.getItem(key)!]), 'state') }
        catch (error) { failure = error; transaction.abort() }
      }
      transaction.oncomplete = () => {
        signal?.removeEventListener('abort', abort)
        migrated = true
        resolve()
      }
      transaction.onabort = () => {
        signal?.removeEventListener('abort', abort)
        reject(failure ?? transaction.error ?? new DOMException('Checkpoint migration aborted', 'AbortError'))
      }
    })
  }

  const runner = (async <T>(operation: (storage: Storage) => T, signal?: AbortSignal, readOnly = false): Promise<T> => {
    signal?.throwIfAborted()
    const db = await getDatabase(signal)
    await ensureMigrated(db, signal)
    signal?.throwIfAborted()

    if (readOnly) {
      return await new Promise<T>((resolve, reject) => {
        const transaction = db.transaction('checkpoints', 'readonly')
        const store = transaction.objectStore('checkpoints')
        let result: T
        let failure: unknown
        const abort = (): void => {
          failure = signal?.reason
          try { transaction.abort() } catch { /* A completed transaction cannot be undone. */ }
        }
        signal?.addEventListener('abort', abort, { once: true })
        transaction.oncomplete = () => { signal?.removeEventListener('abort', abort); resolve(result) }
        transaction.onabort = () => {
          signal?.removeEventListener('abort', abort)
          reject(failure ?? transaction.error ?? new DOMException('Checkpoint transaction aborted', 'AbortError'))
        }
        const request = store.get('state')
        request.onsuccess = () => {
          try {
            signal?.throwIfAborted()
            const values = new Map((request.result as [string, string][] | undefined) ?? [])
            const storage: Storage = {
              get length() { return values.size },
              key: index => [...values.keys()][index] ?? null,
              getItem: key => values.get(key) ?? null,
              setItem() { throw new Error('Cannot write inside a readonly checkpoint transaction') },
              removeItem() { throw new Error('Cannot remove inside a readonly checkpoint transaction') },
              clear() { throw new Error('Cannot clear inside a readonly checkpoint transaction') },
            }
            result = operation(storage)
            signal?.throwIfAborted()
          }
          catch (error) { failure = error; transaction.abort() }
        }
      })
    }

    return await new Promise<T>((resolve, reject) => {
      const transaction = db.transaction('checkpoints', 'readwrite')
      const store = transaction.objectStore('checkpoints')
      let result: T
      let failure: unknown
      const before = new Map<string, string | null>()
      const abort = (): void => {
        failure = signal?.reason
        try { transaction.abort() } catch { /* A completed transaction cannot be undone. */ }
      }
      signal?.addEventListener('abort', abort, { once: true })
      transaction.oncomplete = () => { signal?.removeEventListener('abort', abort); resolve(result) }
      transaction.onabort = () => {
        signal?.removeEventListener('abort', abort)
        // A failed checkpoint must not leave a successful-looking local UI
        // mirror. The database remains authoritative if cache repair fails.
        for (const [key, value] of before) {
          try { if (value === null) mirror.removeItem(key); else mirror.setItem(key, value) } catch { /* Storage can become unavailable during rollback. */ }
        }
        reject(failure ?? transaction.error ?? new DOMException('Checkpoint transaction aborted', 'AbortError'))
      }
      const request = store.get('state')
      request.onsuccess = () => {
        try {
          signal?.throwIfAborted()
          const values = new Map((request.result as [string, string][] | undefined) ?? [])
          let dirty = false
          const storage: Storage = {
            get length() { return values.size },
            key: index => [...values.keys()][index] ?? null,
            getItem: key => values.get(key) ?? null,
            setItem(key, value) { values.set(key, String(value)); dirty = true },
            removeItem(key) { dirty = values.delete(key) || dirty },
            clear() { dirty = values.size > 0 || dirty; values.clear() },
          }
          result = operation(storage)
          signal?.throwIfAborted()
          if (dirty) {
            for (const key of new Set([...mirrorKeys(), ...values.keys()])) {
              const previous = mirror.getItem(key)
              const next = values.get(key) ?? null
              if (previous === next) continue
              before.set(key, previous)
              if (next === null) mirror.removeItem(key)
              else mirror.setItem(key, next)
            }
            // Quota/cache failures above abort before acknowledging a new
            // checkpoint. Await transaction completion, never just put.success.
            store.put([...values], 'state')
          }
        }
        catch (error) { failure = error; transaction.abort() }
      }
    })
  }) as CheckpointRunner

  runner.close = resetConnection
  return runner
}
