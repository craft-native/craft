/**
 * Craft Notifications API (`craft-native/notifications`)
 * Cross-platform local and push notifications.
 *
 * Kept self-contained with zero dependency on `api/mobile.ts` so importing
 * `craft-native/notifications` stays minimal.
 *
 * @module craft-native/notifications
 */

/**
 * Permission status reported across native and web hosts.
 */
export type PermissionStatus = 'granted' | 'denied' | 'undetermined' | 'restricted'

/**
 * Notification options.
 */
export interface NotificationOptions {
  /** Notification title */
  title: string
  /** Notification body */
  body?: string
  /** Badge count (iOS) */
  badge?: number
  /** Sound name */
  sound?: string
  /** Deliver this notification without sound on supported bridges. */
  silent?: boolean
  /** Custom data payload */
  data?: Record<string, unknown>
  /** Schedule for future (timestamp) */
  scheduleAt?: number
}

/** A notification as the bridges read it: `delay` in place of `scheduleAt`. */
export type BridgeNotification = Omit<NotificationOptions, 'scheduleAt'> & { delay?: number }

/** A local notification waiting for delivery. */
export interface PendingLocalNotification {
  id: string
  title: string
  body: string
}

export interface NotificationPermissionOptions {
  /** macOS: ask for provisional (quiet) delivery, which needs no prompt. */
  provisional?: boolean
}

function getCraftHost(): any {
  if (typeof window === 'undefined') return undefined
  return (window as any).craft
}

function onCraftEvent(eventName: string, callback: (detail: Record<string, unknown>) => void): () => void {
  if (typeof globalThis === 'undefined' || typeof globalThis.addEventListener !== 'function') return () => {}
  const listener = (event: Event) => callback((event as CustomEvent<Record<string, unknown>>).detail ?? {})
  globalThis.addEventListener(eventName, listener)
  return () => globalThis.removeEventListener(eventName, listener)
}

/**
 * The bridges' spelling of a notification: `scheduleAt` becomes `delay`.
 *
 * Both bridges schedule from `delay`, milliseconds from now, and iOS also from
 * `timestamp`; neither reads `scheduleAt`, so a reminder meant for an hour
 * from now fired at once (#261). `delay` rather than `timestamp` because
 * Android reads only `delay`, and because an interval is what an instant
 * means, where iOS's calendar trigger would move with the device's time zone.
 * A moment already past sends no delay at all, which both bridges deliver
 * now: a zero delay raises inside UserNotifications on the Swift side.
 */
export function bridgeNotification(options: NotificationOptions, now: number = Date.now()): BridgeNotification {
  const { scheduleAt, ...rest } = options
  if (scheduleAt === undefined) return rest
  const wait = Math.ceil(scheduleAt - now)
  return wait > 0 ? { ...rest, delay: wait } : rest
}

/**
 * #590: a status from the host's `craft.notifications.getPermissionStatus`
 * (macOS UNAuthorizationStatus names) or the web's `Notification.permission`,
 * as a PermissionStatus. Provisional and ephemeral delivery count as granted.
 */
export function notificationPermissionStatus(status: unknown): PermissionStatus {
  switch (status) {
    case 'authorized':
    case 'provisional':
    case 'ephemeral':
    case 'granted':
      return 'granted'
    case 'denied':
      return 'denied'
    default:
      return 'undetermined'
  }
}

/**
 * Local notifications API.
 */
export const notifications = {
  /**
   * Whether the app may post notifications.
   *
   * Inside a Craft webview this asks the native host. The page's own
   * `Notification` API doesn't reflect the app's notification permission there
   * (WKWebView reports it denied or lacks it). Linux and Windows need no
   * permission, so they report granted.
   */
  async permission(): Promise<PermissionStatus> {
    const craft = getCraftHost()
    if (craft?.permissions) return craft.permissions.check('notifications')
    if (craft?.notifications?.getPermissionStatus) {
      try {
        return notificationPermissionStatus(await craft.notifications.getPermissionStatus())
      }
      catch (error) {
        if ((error as { code?: unknown } | null)?.code === 'PLATFORM_NOT_SUPPORTED') return 'granted'
        throw error
      }
    }
    if (typeof Notification !== 'undefined') return notificationPermissionStatus(Notification.permission)
    return 'undetermined'
  },

  /**
   * Ask for permission to post notifications. Resolves with the status after
   * the prompt: `granted`, or `denied` when the person declined (or declined
   * before, in which case macOS shows no prompt).
   */
  async requestPermission(options?: NotificationPermissionOptions): Promise<PermissionStatus> {
    const craft = getCraftHost()
    if (craft?.permissions) return craft.permissions.request('notifications')
    if (craft?.notifications?.requestPermission) {
      return (await craft.notifications.requestPermission(options)) ? 'granted' : 'denied'
    }
    if (typeof Notification !== 'undefined') return notificationPermissionStatus(await Notification.requestPermission())
    return 'undetermined'
  },

  /**
   * Show a local notification immediately.
   *
   * @param options - Notification options
   */
  async show(options: NotificationOptions): Promise<void> {
    const craft = getCraftHost()
    if (typeof window !== 'undefined' && craft?.notifications) {
      return craft.notifications.show(options)
    }
    // Web Notifications API fallback
    if (typeof window !== 'undefined' && 'Notification' in window && Notification.permission === 'granted') {
      new Notification(options.title, { body: options.body })
    }
  },

  /**
   * Schedule a notification for the future.
   *
   * @param options - Notification options with scheduleAt
   */
  async schedule(options: NotificationOptions): Promise<void> {
    const craft = getCraftHost()
    if (typeof window !== 'undefined' && craft?.notifications) {
      return craft.notifications.schedule(bridgeNotification(options))
    }
    throw new Error('Scheduled notifications not available in web')
  },

  /**
   * Cancel one scheduled notification.
   */
  async cancel(id: string): Promise<void> {
    const craft = getCraftHost()
    if (typeof window !== 'undefined' && craft?.notifications) {
      return craft.notifications.cancel(id)
    }
    throw new Error('Scheduled notifications not available in web')
  },

  /**
   * Read notifications that have not fired yet.
   */
  async pending(): Promise<PendingLocalNotification[]> {
    const craft = getCraftHost()
    if (typeof window !== 'undefined' && craft?.notifications) {
      return craft.notifications.pending()
    }
    return []
  },

  /**
   * Cancel all scheduled notifications.
   */
  async cancelAll(): Promise<void> {
    const craft = getCraftHost()
    if (typeof window !== 'undefined' && craft?.notifications) {
      return craft.notifications.cancelAll()
    }
  },

  /**
   * Set app badge count (iOS).
   *
   * @param count - Badge count (0 to clear)
   */
  async setBadge(count: number): Promise<void> {
    const craft = getCraftHost()
    if (typeof window !== 'undefined' && craft?.notifications) {
      return craft.notifications.setBadge(count)
    }
  },
}

/**
 * Push notifications API.
 */
export const pushNotifications = {
  async register(): Promise<string> {
    const craft = getCraftHost()
    if (!craft?.registerPush) throw new Error('Push notifications are unavailable')
    return craft.registerPush()
  },
  onToken(callback: (token: string) => void): () => void {
    return onCraftEvent('craftPushToken', detail => callback(String(detail.token ?? '')))
  },
  /**
   * A tap on a notification, with the payload it was sent with.
   *
   * Goes through the bridge's replay where there is one, so a tap that
   * launched the app still reaches a page that subscribes once it has
   * hydrated — rather than only one listening before the bridge was ready.
   */
  onNotification(callback: (data: Record<string, unknown>) => void): () => void {
    const craft = getCraftHost()
    if (craft?.notifications?.onTap) {
      return craft.notifications.onTap((detail: unknown) => {
        callback((detail ?? {}) as Record<string, unknown>)
      }) ?? (() => {})
    }
    return onCraftEvent('craftNotificationResponse', detail => callback(detail))
  },
  /**
   * A notification that arrived while the app was open, with the payload it
   * was sent with — the same shape `onNotification` hands a tap.
   *
   * The banner still shows. This is for a page that wants to react while it
   * is on screen, such as refreshing what the push was about. Live only: an
   * arrival before the page subscribed is not held for it. iOS only for now.
   */
  onReceive(callback: (data: Record<string, unknown>) => void): () => void {
    const craft = getCraftHost()
    if (craft?.notifications?.onReceive) {
      return craft.notifications.onReceive((detail: unknown) => {
        callback((detail ?? {}) as Record<string, unknown>)
      }) ?? (() => {})
    }
    return onCraftEvent('craftNotificationReceived', detail => callback(detail))
  },
}

export default notifications
