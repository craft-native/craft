declare module 'craft-native/bridge' {
  export interface NativeBridge {
    call<T = unknown>(method: string, params?: Record<string, unknown>): Promise<T>
    on(event: string, listener: (payload: unknown) => void): () => void
    off(event: string, listener: (payload: unknown) => void): void
    emit(event: string, payload?: unknown): void
    isAvailable(): boolean
  }
  export function getBridge(): NativeBridge
}

declare module 'craft-native/fs' {
  export interface CraftFs {
    readFile(path: string, encoding?: string): Promise<string>
    writeFile(path: string, content: string): Promise<void>
    exists(path: string): Promise<boolean>
    mkdir(path: string, options?: { recursive?: boolean }): Promise<void>
    readDir(path: string): Promise<string[]>
    remove(path: string, options?: { recursive?: boolean }): Promise<void>
    stat?(path: string): Promise<{ size?: number, mtime?: number, isDirectory?: boolean }>
  }
  export const fs: CraftFs
  export function readBinaryFile(path: string): Promise<Uint8Array>
  export function writeBinaryFile(path: string, data: Uint8Array | ArrayBuffer): Promise<void>
}
