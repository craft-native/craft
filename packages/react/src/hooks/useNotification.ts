import { useCallback } from 'react'
import { notifications } from 'craft-native/notifications'
import { useCraft } from '../index.js'

export interface NotificationOptions {
  title: string
  body?: string
  icon?: string
  silent?: boolean
  tag?: string
  actions?: Array<{ action: string; title: string }>
}

export interface UseNotificationReturn {
  send: (options: NotificationOptions) => Promise<void>
  schedule: (options: NotificationOptions & { scheduleAt?: Date | number }) => Promise<void>
  requestPermission: () => Promise<boolean>
}

/**
 * Hook to send system notifications
 */
export function useNotification(): UseNotificationReturn {
  const { craft, isReady } = useCraft()

  const send = useCallback(
    async (options: NotificationOptions) => {
      if (!isReady || !craft) return
      await notifications.show({
        title: options.title,
        body: options.body ?? '',
        sound: options.silent ? undefined : 'default',
        ...(options.tag ? { data: { tag: options.tag } } : {}),
      })
    },
    [craft, isReady],
  )

  const schedule = useCallback(
    async (options: NotificationOptions & { scheduleAt?: Date | number }) => {
      if (!isReady || !craft) return
      const scheduleAt = options.scheduleAt instanceof Date
        ? options.scheduleAt.getTime()
        : options.scheduleAt
      await notifications.schedule({
        title: options.title,
        body: options.body ?? '',
        sound: options.silent ? undefined : 'default',
        scheduleAt,
        ...(options.tag ? { data: { tag: options.tag } } : {}),
      })
    },
    [craft, isReady],
  )

  const requestPermission = useCallback(async () => {
    if (!isReady || !craft) return false
    const status = await notifications.requestPermission()
    return status === 'granted'
  }, [craft, isReady])

  return {
    send,
    schedule,
    requestPermission,
  }
}
