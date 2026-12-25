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

export function useNotification(): UseNotificationReturn {
  const { craft, isReady } = useCraft()

  const send = async (options: NotificationOptions) => {
    if (!isReady.value || !craft.value) return
    await notifications.show({
      title: options.title,
      body: options.body ?? '',
      sound: options.silent ? undefined : 'default',
      ...(options.tag ? { data: { tag: options.tag } } : {}),
    })
  }

  const schedule = async (options: NotificationOptions & { scheduleAt?: Date | number }) => {
    if (!isReady.value || !craft.value) return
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
  }

  const requestPermission = async () => {
    if (!isReady.value || !craft.value) return false
    const status = await notifications.requestPermission()
    return status === 'granted'
  }

  return {
    send,
    schedule,
    requestPermission,
  }
}
