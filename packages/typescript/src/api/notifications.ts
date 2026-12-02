/**
 * Craft Notifications API (`craft-native/notifications`)
 * Cross-platform local and push notifications.
 * @module craft-native/notifications
 */

export { notifications, pushNotifications } from './mobile.js'
export type {
  NotificationOptions,
  NotificationPermissionOptions,
  PendingLocalNotification,
  PermissionStatus,
} from './mobile.js'

export { notifications as default } from './mobile.js'
