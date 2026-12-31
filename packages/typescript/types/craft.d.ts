/**
 * Craft Native Bridge TypeScript Definitions
 * @package craft-native
 */

declare global {
  interface Window {
    craft: CraftBridge;
  }
}

/** The system's share sheet. */
export interface CraftShare {
  /** Share text from a web view. */
  (text: string, title?: string): Promise<boolean>;
  /** Share from a native screen, on iOS and Android. Resolves once the sheet was asked for. */
  present?(payload: { title?: string; text?: string; url?: string; filename?: string }): Promise<boolean>;
}

export interface CraftBridge {
  /** macOS WebView screen, native window, and page capture. */
  screenCapture?: {
    /** macOS only. Capture the page area in normalized, top-left viewport coordinates as a PNG data URL. */
    captureWebView?(rect: { x: number; y: number; width: number; height: number }): Promise<string>;
    /** macOS only. Select an element at a normalized point inside a sandboxed iframe. The returned bounds are relative to that iframe. */
    pickEmbeddedElement?(point: { x: number; y: number }): Promise<{ tag: string; id: string; x: number; y: number; width: number; height: number }>;
    captureScreen(): Promise<string | null>;
    captureWindow(id: number): Promise<string | null>;
    listWindows(): Promise<Array<{ id: number; name: string; ownerName: string; bounds: { x: number; y: number; width: number; height: number } }>>;
  };

  /** macOS direct-download opt-in passive CGEventTap bridge for inline snippet expansion. */
  keystrokeTap?: CraftKeystrokeTapBridge;

  /** Platform identifier: 'ios' | 'android' */
  platform: 'ios' | 'android';

  /** Native capability protocol spoken by WebView-free STX hosts. */
  capabilityProtocolVersion?: 1;

  /** Available capabilities on the current device */
  capabilities: CraftCapabilities;
  crypto?: { randomUUID(): Promise<string> };
  /** Native STX hosts: request speech without moving screen-reader focus. */
  accessibility?: {
    /** iOS queues polite speech by default; Android's accessibility service owns scheduling. */
    announce(text: string, options?: { polite?: boolean }): Promise<void>;
  };

  // ==================== Debug & Error Handling ====================

  /**
   * Enable or disable debug mode
   * When enabled, captures console logs, network requests, and bridge calls
   * @param enabled - Whether to enable debug mode
   */
  setDebugMode(enabled: boolean): void;

  /**
   * Get details about the last error
   * @returns Last error info or null
   */
  getLastError(): CraftErrorDetail | null;

  /**
   * Get bridge call log (only available when debug mode is on)
   * @returns Array of logged calls
   */
  getCallLog(): CraftCallLogEntry[];

  /**
   * Clear the call log
   */
  clearCallLog(): void;

  /**
   * Get error history (up to 50 most recent errors)
   * @returns Array of error details
   */
  getErrorHistory(): CraftErrorDetail[];

  /**
   * Clear error history and last error
   */
  clearErrorHistory(): void;

  /**
   * Get user-friendly error message for an error code
   * @param code - Error code
   * @returns Human-readable error message
   */
  getErrorMessage(code: CraftErrorCode): string;

  /**
   * Get captured console logs (requires debug mode)
   * @returns Array of console log entries
   */
  getConsoleLog(): ConsoleLogEntry[];

  /**
   * Clear captured console logs
   */
  clearConsoleLog(): void;

  /**
   * Get captured network requests (requires debug mode)
   * @returns Array of network request entries
   */
  getNetworkLog(): NetworkLogEntry[];

  /**
   * Clear captured network logs
   */
  clearNetworkLog(): void;

  /**
   * Get full debug report with all captured data
   * @returns Complete debug report
   */
  getDebugReport(): DebugReport;

  // ==================== Performance Profiling ====================

  /**
   * Start performance profiling
   * Tracks bridge call timings and memory usage
   * @returns Profiling start info
   */
  startProfiling(): { started: boolean; timestamp: number };

  /**
   * Stop profiling and get report
   * @returns Profiling report with timing data
   */
  stopProfiling(): Promise<ProfilingReport | null>;

  /**
   * Get current profiling data without stopping
   * @returns Current profiling state or null if not profiling
   */
  getProfilingData(): ProfilingData | null;

  // ==================== Core ====================

  /**
   * Trigger haptic feedback
   * @param style - Feedback style: 'light', 'medium', 'heavy', 'success', 'warning', 'error', 'selection'
   * @returns A promise that rejects with `CAPABILITY_DISABLED` when
   * `enableHaptics` is off. Otherwise it resolves `true` on iOS once UIKit has
   * taken the haptic, and on Android whether the device played it — Android
   * answers `false` for a vibrator that refused, which is not an error
   * because a haptic decorates a flow rather than carries it.
   */
  haptic(style: HapticStyle): Promise<boolean>;

  /**
   * Open the native share sheet.
   *
   * Resolves `true` when the person shares — finishes an activity on iOS,
   * picks an app on Android — and `false` when they dismiss the sheet.
   * Rejects when there is nothing to share, when the sheet cannot open, and on
   * iOS when `enableShare` is off (`CAPABILITY_DISABLED`).
   * @param text - Text to share
   * @param title - Optional title
   */
  share: CraftShare;

  /**
   * Log message to native console (Xcode/Logcat)
   * @param message - Message to log
   */
  log(message: string): void;

  /**
   * Get device information
   */
  getDeviceInfo(): DeviceInfo;

  // ==================== Camera & Media ====================

  /**
   * Open camera to capture photo
   * @returns Base64-encoded image data
   */
  openCamera(): Promise<string>;

  /**
   * Open photo gallery to pick image
   * @returns Base64-encoded image data
   */
  pickImage(): Promise<string>;

  /**
   * Scan QR code or barcode
   * @returns Scanned code content
   */
  scanQRCode(): Promise<string>;

  /**
   * Take screenshot of current view
   * @returns Base64-encoded image data
   */
  takeScreenshot(): Promise<string>;

  // ==================== Audio/Video Recording ====================

  /**
   * Start audio recording
   */
  startAudioRecording(): Promise<void>;

  /**
   * Stop audio recording
   * @returns Base64-encoded audio data
   */
  stopAudioRecording(): Promise<string>;

  /**
   * Start video recording
   * @returns Base64-encoded video data
   */
  startVideoRecording(): Promise<string>;

  // ==================== Speech Recognition ====================

  /**
   * Start speech recognition
   * @returns A promise that resolves `true` once native has taken the
   * request, and rejects with `CAPABILITY_DISABLED` when
   * `enableSpeechRecognition` is off. `true` does not mean audio is flowing:
   * a declined prompt or a missing recognizer still arrives as
   * `craftSpeechError`, and transcripts as `craftSpeechResult`. Android answers
   * the same way, including while it asks for the microphone: it starts once
   * that is granted, and sends `craftSpeechError` when it is not.
   */
  startListening(): Promise<boolean>;

  /**
   * Stop speech recognition
   * @returns A promise that resolves `true`. Never refused on either
   * platform: stopping what an app was built without is a no-op, so a page
   * tearing a screen down need not know which build it is running on.
   */
  stopListening(): Promise<boolean>;

  // ==================== Files ====================

  /**
   * Open file picker
   * @param types - Optional MIME types or declared UTI identifiers. The native
   * runtime rejects an entry it cannot map instead of silently dropping it;
   * use `application/pdf`, not the undeclared `public.pdf` identifier.
   * @returns Selected file with name and base64 data
   */
  pickFile(types?: string[]): Promise<PickedFile>;

  /**
   * Download file from URL
   * @param url - URL to download
   * @param filename - Filename to save as
   */
  downloadFile(url: string, filename: string): Promise<void>;

  /**
   * Save data as file
   * @param base64Data - Base64-encoded file data
   * @param filename - Filename
   * @param mimeType - MIME type
   */
  saveFile(base64Data: string, filename: string, mimeType: string): Promise<void>;

  // ==================== Location ====================

  /**
   * Get current position
   * @returns Position with latitude, longitude, accuracy
   */
  getCurrentPosition(): Promise<Position>;

  /**
   * Watch position for continuous updates
   * @param callback - Function called with new position
   * @returns Watch ID
   */
  watchPosition(callback: (position: Position) => void): number;

  /**
   * Clear position watch
   * @param watchId - Watch ID from watchPosition; omit to clear every active watch
   */
  clearWatch(watchId?: number): void;

  // ==================== Sensors ====================

  /**
   * Start motion sensor updates (accelerometer + gyroscope)
   */
  startMotionUpdates(): void;

  /**
   * Stop motion sensor updates
   */
  stopMotionUpdates(): void;

  // ==================== Contacts ====================

  /**
   * Get all contacts
   * @returns Array of contacts
   */
  getContacts(): Promise<Contact[]>;

  /**
   * Add a new contact
   * @param contact - Contact data
   * @returns New contact ID
   */
  addContact(contact: NewContact): Promise<string>;

  /**
   * Open native contact picker
   * @param options - Picker options
   * @returns Selected contact(s)
   */
  pickContact(options?: { multiple?: boolean }): Promise<Contact | Contact[]>;

  // ==================== Calendar ====================

  /**
   * Get calendar events in date range
   * @param startDate - Start date (timestamp)
   * @param endDate - End date (timestamp)
   * @returns Array of events
   */
  getCalendarEvents(startDate: number, endDate: number): Promise<CalendarEvent[]>;

  /**
   * Create a calendar event
   * @param event - Event data
   * @returns New event ID
   */
  createCalendarEvent(event: NewCalendarEvent): Promise<string>;

  /**
   * Delete a calendar event
   * @param eventId - Event ID
   */
  deleteCalendarEvent(eventId: string): Promise<void>;

  // ==================== Local Notifications ====================

  /** Versioned local-notification API used by WebView-free STX screens. */
  notifications: {
    supportsSilent?: boolean;
    show(notification: NotificationData): Promise<string>;
    schedule(notification: NotificationData): Promise<string>;
    cancel(id: string): Promise<boolean>;
    cancelAll(): Promise<boolean>;
    pending(): Promise<PendingNotification[]>;
  };

  /** Typed biometric API used by WebView-free STX screens. */
  biometrics: {
    isAvailable(): Promise<boolean>;
    getBiometricType(): Promise<'faceId' | 'touchId' | 'fingerprint' | 'none'>;
    authenticate(reason: string): Promise<boolean>;
  };

  /** Typed secure storage API used by WebView-free STX screens. */
  secureStorage: {
    /**
     * The stored string now, without awaiting, or null. **Native screens
     * only** — the shells install it so a screen can read a session token
     * before its first frame.
     */
    getSync?(key: string): string | null;
    set(key: string, value: string): Promise<boolean>;
    get(key: string): Promise<string | null>;
    remove(key: string): Promise<boolean>;
    delete(key: string): Promise<boolean>;
    clear(): Promise<boolean>;
    /**
     * Store `value` only if `key` holds nothing, atomically across every
     * screen: true when this call created it, false when a value was already
     * there (kept, with its protection). **Native screens only**, where
     * `capabilities.secureStorageSetIfAbsent` is set (#612).
     */
    setIfAbsent?(key: string, value: string): Promise<boolean>;
  };

  /**
   * Schedule a local notification
   * @param notification - Notification data
   * @returns Notification ID
   */
  scheduleNotification(notification: NotificationData): Promise<string>;

  /**
   * Cancel a scheduled notification
   * @param id - Notification ID
   */
  cancelNotification(id: string): Promise<void>;

  /**
   * Cancel all scheduled notifications
   */
  cancelAllNotifications(): Promise<void>;

  /**
   * Get pending notifications (iOS only)
   */
  getPendingNotifications(): Promise<PendingNotification[]>;

  // ==================== In-App Purchase ====================

  /**
   * Get product information
   * @param productIds - Array of product IDs
   * @returns Array of products
   */
  getProducts(productIds: string[]): Promise<Product[]>;

  /**
   * Purchase a product
   * @param productId - Product ID
   * @returns Purchase result
   */
  purchase(productId: string): Promise<PurchaseResult>;

  /**
   * Restore previous purchases
   */
  restorePurchases(): Promise<void>;

  // ==================== Auth & Security ====================

  /**
   * Authenticate with biometrics (Face ID / Touch ID / Fingerprint)
   * @param reason - Authentication prompt text
   * @returns true if authenticated
   */
  authenticate(reason: string): Promise<boolean>;

  /**
   * Sign in with Apple (iOS only)
   * @param options.nonce The SHA-256 (hex) of a one-time value the page keeps;
   *   Apple writes it into the identity token's `nonce` claim.
   * @returns User credentials
   */
  signInWithApple(options?: { nonce?: string }): Promise<AppleUser>;

  /**
   * Sign in with Google (Android only)
   * @returns User credentials
   */
  signInWithGoogle(): Promise<GoogleUser>;

  /**
   * Register for push notifications
   * @returns Push token
   */
  registerPush(): Promise<string>;

  // ==================== Secure Storage ====================
  secureStore: {
    /**
     * Store value securely
     * @param key - Key
     * @param value - Value
     */
    set(key: string, value: string): Promise<void>;

    /**
     * Get value from secure storage
     * @param key - Key
     * @returns Value or null
     */
    get(key: string): Promise<string | null>;

    /**
     * Remove value from secure storage
     * @param key - Key
     */
    remove(key: string): Promise<void>;
  };

  // ==================== Persistent Storage ====================
  storage: {
    get<T extends CraftStorageValue = CraftStorageValue>(key: string): Promise<T | null>;
    set(key: string, value: CraftStorageValue): Promise<boolean>;
    remove(key: string): Promise<boolean>;
    clear(): Promise<boolean>;
    keys(): Promise<string[]>;
    compareAndSet(key: string, expectedValue: CraftStorageValue, nextValue: CraftStorageValue): Promise<boolean>;
    setIfAbsent(key: string, value: CraftStorageValue): Promise<boolean>;
    /**
     * The value now, without awaiting. **Native screens only** — the shells
     * install it so a screen can read its state before its first frame.
     */
    getSync?<T extends CraftStorageValue = CraftStorageValue>(key: string): T | null;
    /**
     * Store `value` now; `null` or `undefined` removes the key. **Native
     * screens only.**
     *
     * The two hosts report failure differently, because their transports do.
     * UIKit calls the host directly and **throws** when the write is refused.
     * The Android isolate cannot reach its host synchronously, so it updates
     * its own mirror and posts the write; a refused write arrives later as a
     * change event carrying the previous value, and this call does not throw.
     * Await `set` instead when the outcome has to be known at the call site.
     */
    setSync?(key: string, value: CraftStorageValue): void;
  };

  /**
   * The app's own light/dark selection. **iOS only.** The Android shell does
   * not install this group at all, so every member of it is absent there.
   */
  app?: {
    /**
     * Follow `light`, `dark`, or the device with `system`. Rejects with a
     * `TypeError` for anything else, and with an `Error` when the host
     * refused the change.
     */
    setAppearance(value: 'light' | 'dark' | 'system'): Promise<void>;
    /**
     * The appearance in effect, resolved against the device when the app
     * follows it — so `system` is never answered, only what it resolved to.
     */
    getAppearance(): Promise<'light' | 'dark'>;
    /**
     * Update the app tint color (tab bar and system controls) at runtime, or
     * pass `null` to restore the configured/system tint. Rejects on invalid colors.
     */
    setTintColor?(color: string | null): Promise<void>;
    /**
     * The active runtime or configured tint color, or `null` when using the
     * system default.
     */
    getTintColor?(): Promise<string | null>;
  };

  /**
   * Checkpoints a screen can read before its first frame. **Native screens
   * only** — each is `craft-snapshots/<name>.json` in the app's own storage.
   *
   * Names are letters, digits, `.`, `_`, `-` and `:`, up to 128 characters,
   * and may not begin with a dot. The `:` is the account namespace, so
   * `account:slot` is a legitimate key.
   *
   * This is the native-screen surface on the injected global. The page writes
   * the same store through the SDK's own `snapshots` export, which posts to
   * the shell and answers synchronously with a boolean.
   */
  snapshots?: {
    /** The checkpoint now, without awaiting, or null when there is none. */
    get<T = unknown>(name: string): T | null;
    /** Replace the checkpoint. Rejects when the host refused the write. */
    set(name: string, value: unknown): Promise<void>;
    /** Remove every checkpoint but the names in `keep`, as a sign-out does. */
    clear(keep?: readonly string[]): Promise<void>;
  };

  /**
   * This screen's chrome: the bar above it and the tab bar below.
   *
   * Native screens only. Every key is optional and only the keys given
   * change, so a screen can set its title at mount and its buttons later
   * without restating the rest. The two hosts draw the chrome differently —
   * UIKit's `UINavigationItem` and a `CraftNativeChrome` of plain Android
   * views — and the keys below are the surface they share, with the
   * exceptions marked.
   *
   * Until #493 this was typed nowhere at all, and the two host comments were
   * the only public description of it. That is how `tabBarHiddenWhenPushed`
   * came to be honoured on one host and ignored on the other for as long as
   * it existed.
   */
  navigation?: {
    setOptions(options: CraftNavigationOptions): void;
  };

  /**
   * Native screens (iOS, Android, macOS): animate the next tree/style change
   * (`transform`, `cornerRadius`, `opacity`, `bounds`, `position`,
   * `backgroundColor`, SVG `strokeDashoffset`, shared `transitionID`, and
   * optional multi-stage `keyframes`) on the UI thread (#664).
   */
  animation?: {
    next(options?: CraftAnimationNextOptions): void;
    /**
     * macOS native screens (the `animationTimeline` capability): play keyframes
     * for many views on one clock, drawn by the system at the display's rate
     * even while the app is busy. Resolves `true` when the timeline has ended,
     * `false` when no view has a track's target. A property holds its last
     * value until its view goes or another timeline takes it over.
     */
    play?(timeline: CraftAnimationTimeline): Promise<boolean>;
  };

  /**
   * iOS native screens: draw frames into a `<RenderSurface surface="...">`
   * (#578). Present only on a host that offers the `renderSurface`
   * capability; see docs/guides/native-stx.md, "iOS render surfaces".
   */
  renderSurface?: {
    /**
     * Shows `pixels`, `width × height` 0xAARRGGBB words row by row, scaled to
     * the surface's box with its filter. The words are copied before this
     * returns. `true` when the surface took the frame; `false` while it is
     * not ready yet or lost (draw again after `onReady` or `onRestored`).
     * Throws `TypeError` for a bad frame, and an Error whose `code` is
     * `NOT_FOUND` (no surface of that name on the screen) or `UNAVAILABLE`.
     */
    present(surface: string, pixels: Uint32Array, width: number, height: number): boolean;
  };

  // ==================== Clipboard ====================
  clipboard: {
    /**
     * Write text to clipboard
     * @param text - Text to copy
     */
    write(text: string): Promise<void>;

    /**
     * Read text from clipboard
     * @returns Clipboard text
     */
    read(): Promise<string>;

    /**
     * Copy a picture. Native screens on iOS and Android have it.
     * @param imageBase64 - A PNG in Base64, with or without its `data:` prefix
     * @returns Whether the picture was handed over
     */
    writeImage?(imageBase64: string): Promise<boolean>;
  };

  // ==================== Display ====================

  /** Native screens on iOS and Android have it. */
  display?: {
    /**
     * Keep the screen on, or let it sleep again.
     * @returns Whether the request was handed over
     */
    keepAwake(enabled: boolean): Promise<boolean>;
  };

  // ==================== Database ====================
  db: {
    /**
     * Execute SQL statement
     * @param sql - SQL statement
     * @param params - Optional parameters
     */
    execute(sql: string, params?: DatabaseValue[]): Promise<DatabaseExecuteResult>;

    /**
     * Query database
     * @param sql - SQL query
     * @param params - Optional parameters
     * @returns Query results
     */
    query<T extends Record<string, DatabaseValue> = Record<string, DatabaseValue>>(
      sql: string,
      params?: DatabaseValue[],
    ): Promise<T[]>;

    beginTransaction(): Promise<boolean>;
    commit(): Promise<boolean>;
    rollback(): Promise<boolean>;
  };

  // ==================== Network & Connectivity ====================

  /**
   * Get current network status
   */
  getNetworkStatus(): NetworkStatus;

  /**
   * Listen for network status changes
   * @param callback - Function called on status change
   */
  onNetworkChange(callback: (status: NetworkStatus) => void): void;

  /**
   * Remove network change listener
   */
  offNetworkChange(): void;

  /**
   * Start Bluetooth LE scan
   */
  startBluetoothScan(): void;

  /**
   * Stop Bluetooth LE scan
   */
  stopBluetoothScan(): void;

  /**
   * Scan NFC tag
   * @returns Tag content
   */
  scanNFC(): Promise<string>;

  // ==================== System ====================

  /**
   * Set flashlight on/off
   * @param enabled - Enable or disable
   */
  setFlashlight(enabled: boolean): void;

  /**
   * Toggle flashlight
   */
  toggleFlashlight(): void;

  /**
   * Vibrate with pattern
   * @param pattern - Array of durations in ms [on, off, on, off, ...]
   * @returns A promise that rejects with `CAPABILITY_DISABLED` when
   * `enableHaptics` is off, resolves `true` on iOS once the pattern is
   * scheduled, and on Android whether the device played it.
   */
  vibrate(pattern: number[]): Promise<boolean>;

  /**
   * Open URL in external browser
   * @param url - URL to open
   */
  openURL(url: string): void;

  /**
   * Get current app state
   * @returns 'active', 'inactive', or 'background'
   */
  getAppState(): 'active' | 'inactive' | 'background';

  /** Structured lifecycle API shared with `craft-native/mobile`. */
  lifecycle: {
    getState(): 'active' | 'inactive' | 'background';
    onStateChange(callback: (state: 'active' | 'inactive' | 'background') => void): () => void;
    /** Compatibility alias retained for early native-renderer bundles. */
    onChange(callback: (state: 'active' | 'inactive' | 'background') => void): () => void;
  };

  /**
   * Listen for app state changes
   * @param callback - Function called on state change
   */
  onAppStateChange(callback: (state: 'active' | 'inactive' | 'background') => void): void;

  /**
   * Remove app state change listener
   */
  offAppStateChange(): void;

  /**
   * Set app badge count. **iOS only.** Android reports `appBadge: false` in
   * `craft.capabilities` and throws if this method is called.
   * @param count - Badge count
   */
  setBadge(count: number): void;

  /**
   * Clear app badge. **iOS only.** Android reports `appBadge: false` in
   * `craft.capabilities` and throws if this method is called.
   */
  clearBadge(): void;

  /**
   * Request app review
   */
  requestReview(): Promise<void>;

  /**
   * Set keep screen awake
   * @param enabled - Enable or disable
   */
  setKeepAwake(enabled: boolean): void;

  /** The screen's brightness, 0 to 1. */
  getBrightness?(): Promise<number>;

  /** Set the screen's brightness, 0 to 1 (clamped); resolves with the level the screen reports. */
  setBrightness?(level: number): Promise<number>;

  /** Android: release the app's brightness override, auto-brightness included. */
  resetBrightness?(): Promise<number>;

  /**
   * Native text-to-speech for short spoken cues.
   *
   * Unlike the WebView's own `speechSynthesis`, it ducks the person's music
   * instead of stopping it and plays with the iOS silent switch on.
   */
  speech: CraftSpeech;

  /**
   * The app's crash and error reporter (bughq), present when the app's config
   * has `crashReporting`. Events handed over share the app's on-disk outbox,
   * its session and the device's context, and are sent when online.
   */
  crashReporter?: CraftCrashReporter;

  /**
   * The Music app's song and transport (iOS, `enableAppleMusic`). Sees and
   * steers Apple Music only: iOS gives no app another player's controls.
   */
  music?: CraftMusic;

  /**
   * A Bluetooth heart-rate strap, or a watch broadcasting its heart rate
   * (iOS and Android, `enableHeartRate`): scan, connect, live readings as
   * `craftHeartRate` events, and a recording kept natively.
   */
  heartRate?: CraftHeartRate;

  /**
   * Structured workouts scheduled onto the paired Apple Watch (iOS 17+,
   * `enableScheduledWorkouts`, WorkoutKit's WorkoutScheduler).
   */
  scheduledWorkouts?: CraftScheduledWorkouts;

  /**
   * Lock screen orientation
   * @param orientation - 'portrait' or 'landscape'
   */
  lockOrientation(orientation: 'portrait' | 'landscape'): void;

  /**
   * Unlock screen orientation
   */
  unlockOrientation(): void;

  // ==================== Health/Fitness ====================

  /**
   * Apple Health (iOS, `enableHealthKit`). Typed here: asking for access and
   * heart rate, read and as it arrives. craft-native/mobile's `health` types
   * the rest (workouts, daily statistics, sleep, mindful sessions).
   */
  health?: CraftHealth;

  /** Native platform wallet pass presentation and lookup (`enableWallet`). */
  wallet?: CraftWallet;

  /**
   * Request health data authorization (iOS)
   * @param types - Data types to request
   */
  requestHealthAuthorization(types: string[]): Promise<void>;

  /**
   * Get health data (iOS)
   * @param type - Data type
   * @param startDate - Start date
   * @param endDate - End date
   */
  getHealthData(type: string, startDate: Date, endDate: Date): Promise<any>;

  /**
   * Request fitness authorization (Android)
   */
  requestFitnessAuthorization(): Promise<void>;

  /**
   * Get fitness data (Android)
   * @param type - Data type
   * @param startDate - Start date
   * @param endDate - End date
   */
  getFitnessData(type: string, startDate: Date, endDate: Date): Promise<any>;

  // ==================== Background Tasks ====================
  backgroundTask: {
    /**
     * Register a background task
     * @param taskId - Task identifier
     */
    register(taskId: string): Promise<{ registered: boolean }>;

    /**
     * Schedule a background task
     * @param taskId - Task identifier
     * @param options - Schedule options
     */
    schedule(taskId: string, options: BackgroundTaskOptions): Promise<{ scheduled: boolean }>;

    /**
     * Cancel a background task
     * @param taskId - Task identifier
     */
    cancel(taskId: string): Promise<{ cancelled: boolean }>;

    /**
     * Cancel all background tasks
     */
    cancelAll(): Promise<{ cancelled: boolean }>;
  };

  // ==================== PDF Viewer ====================

  /**
   * Open PDF in native viewer
   * @param source - URL or base64 data
   * @param page - Optional starting page
   */
  openPDF(source: string, page?: number): Promise<{ opened: boolean }>;

  /**
   * Close PDF viewer
   */
  closePDF(): Promise<{ closed: boolean }>;

  // ==================== App Shortcuts ====================
  shortcuts: {
    /**
     * Set app shortcuts (3D Touch / long press)
     * iOS native screens and app scripts support at most four unique types.
     * Invalid native input rejects without replacing the existing menu.
     * @param shortcuts - Array of shortcuts
     */
    set(shortcuts: AppShortcut[]): Promise<{ count: number; set?: boolean }>;

    /**
     * Clear all shortcuts
     */
    clear(): Promise<boolean | { cleared: boolean }>;

    /**
     * Listen for shortcut activation
     * @param callback - Function called when shortcut activated
     */
    onShortcut(callback: (shortcut: { type: string }) => void): void;
  };

  // ==================== Shared Keychain ====================
  sharedKeychain: {
    /**
     * Store value in shared keychain/preferences
     * @param key - Key
     * @param value - Value
     * @param group - Optional access group (iOS) or preference file (Android)
     */
    set(key: string, value: string, group?: string): Promise<{ set: boolean }>;

    /**
     * Get value from shared keychain/preferences
     * @param key - Key
     * @param group - Optional access group (iOS) or preference file (Android)
     */
    get(key: string, group?: string): Promise<{ value: string | null }>;

    /**
     * Remove value from shared keychain/preferences
     * @param key - Key
     * @param group - Optional access group
     */
    remove(key: string, group?: string): Promise<{ removed: boolean }>;
  };

  // ==================== Auth Persistence ====================
  authPersistence: {
    /**
     * Enable biometric session persistence
     * @param duration - Duration in seconds
     */
    enable(duration: number): Promise<AuthPersistenceResult>;

    /**
     * Disable biometric session persistence
     */
    disable(): Promise<{ enabled: boolean }>;

    /**
     * Check if session is still valid
     */
    check(): Promise<{ isValid: boolean; remainingSeconds: number }>;

    /**
     * Clear session
     */
    clear(): Promise<{ cleared: boolean }>;
  };

  // ==================== AR (ARKit/ARCore) ====================
  ar: {
    /**
     * Start AR session
     * @param options - AR options
     */
    start(options?: AROptions): Promise<{ started: boolean }>;

    /**
     * Stop AR session
     */
    stop(): Promise<{ stopped: boolean }>;

    /**
     * Place 3D object in AR scene
     * @param model - Model name ('box', 'sphere', 'cylinder', 'cone') or .usdz/.scn URL
     * @param position - Position in 3D space
     */
    placeObject(model: string, position?: ARPosition): Promise<{ objectId: string; placed: boolean }>;

    /**
     * Remove object from AR scene
     * @param objectId - Object ID from placeObject
     */
    removeObject(objectId: string): Promise<{ removed: boolean }>;

    /**
     * Get detected planes
     */
    getPlanes(): Promise<ARPlane[]>;

    /**
     * Listen for plane detection events
     * @param callback - Function called when plane detected/updated/removed
     */
    onPlaneDetected(callback: (plane: ARPlaneEvent) => void): void;
  };

  // ==================== ML (Core ML / ML Kit) ====================
  ml: {
    /**
     * Classify image contents
     * @param imageBase64 - Base64-encoded image
     * @returns Classification results
     */
    classifyImage(imageBase64: string): Promise<ClassificationResult[]>;

    /**
     * Detect objects in image
     * @param imageBase64 - Base64-encoded image
     * @returns Object detection results
     */
    detectObjects(imageBase64: string): Promise<ObjectDetectionResult[]>;

    /**
     * Recognize text in image (OCR)
     * @param imageBase64 - Base64-encoded image
     * @returns Text recognition results
     */
    recognizeText(imageBase64: string): Promise<TextRecognitionResult[]>;
  };

  // ==================== Widgets (WidgetKit / AppWidgetProvider) ====================
  widget: {
    /**
     * Update widget data
     * @param data - Widget data to display
     */
    update(data: WidgetData): Promise<{ updated: boolean }>;

    /**
     * Reload all widgets
     */
    reload(): Promise<{ reloaded: boolean }>;
  };

  // ==================== Siri (iOS only) ====================
  siri: {
    /**
     * Register a Siri shortcut. **iOS only.** Android App Actions are declared
     * statically in `shortcuts.xml` and arrive as `craftVoiceAction` events.
     * @param phrase - The trigger phrase
     * @param action - Action identifier
     */
    register(phrase: string, action: string): Promise<{ registered: boolean; action: string; phrase: string }>;

    /**
     * Remove a Siri shortcut. **iOS only.**
     * @param action - Action identifier to remove
     */
    remove(action: string): Promise<{ removed: boolean; action: string }>;

    /**
     * Listen for Siri shortcut invocations. **iOS only.** Android App Actions
     * dispatch `craftVoiceAction` events on `window` instead.
     * @param callback - Called when shortcut is invoked
     */
    onInvoke(callback: (detail: SiriInvocationEvent) => void): void;
  };

  // ==================== Watch Connectivity ====================
  watch: {
    /**
     * Send message to paired watch
     * @param message - Message data to send
     */
    send(message: Record<string, any>): Promise<Record<string, any>>;

    /**
     * Update application context (synced to watch)
     * @param context - Context data to sync
     */
    updateContext(context: Record<string, any>): Promise<{ updated: boolean }>;

    /**
     * Check if watch is reachable
     */
    isReachable(): Promise<{ reachable: boolean }>;

    /**
     * Listen for messages from watch
     * @param callback - Called when message received
     */
    onMessage(callback: (message: Record<string, any>) => void): void;

    /**
     * Listen for watch reachability changes
     * @param callback - Called when reachability changes
     */
    onReachabilityChange(callback: (status: { reachable: boolean }) => void): void;
  };

  // ==================== Deep Links ====================
  deepLinks: {
    /**
     * Get the URL that launched the app (if any)
     * Returns null if app was not launched via deep link
     */
    getInitialURL(): Promise<DeepLinkData | null>;

    /**
     * Listen for deep links.
     *
     * The first subscriber is also handed, once, every link that arrived
     * before anything was subscribed, including the link that launched the
     * app (`initial: true`). A page that calls `getInitialURL()` before
     * subscribing, in the same tick, or in the same `craftReady` handler, gets
     * the launch link from there instead and not a second time here. A page
     * that calls `getInitialURL()` only later, after an await, gets it from
     * both, and should skip `data.initial` here.
     *
     * @param callback - Called when a deep link is received
     * @returns A function that unsubscribes, on iOS and Android
     */
    onLink(callback: (data: DeepLinkData) => void): (() => void) | void;
  };

  // ==================== OTA Updates ====================
  ota: {
    /**
     * Configure OTA update settings
     */
    configure(options: OTAConfig): void;

    /**
     * Check for available updates
     */
    checkForUpdate(): Promise<OTAUpdateInfo | null>;

    /**
     * Download available update
     * @param options - Download options
     */
    downloadUpdate(options?: { applyOnRestart?: boolean }): Promise<OTADownloadResult>;

    /**
     * Apply downloaded update (restarts app)
     */
    applyUpdate(): Promise<void>;

    /**
     * Rollback to previous bundle version
     */
    rollback(): Promise<OTARollbackResult>;

    /**
     * Get current bundle information
     */
    getCurrentBundle(): OTABundleInfo;

    /**
     * Listen for download progress. Throws while native OTA updates are unavailable.
     */
    onProgress(callback: (progress: OTAProgress) => void): void;

    /**
     * Listen for update status changes. Throws while native OTA updates are unavailable.
     */
    onStatusChange(callback: (status: OTAStatus) => void): void;
  };

  // ==================== Native UI (iOS) ====================
  // Every call settles and none throws: a failure answers with what "nothing
  // happened" means for it (null, false, a cancelled browser).

  /** True once the bridge has announced itself (`craftReady`). */
  ready?: boolean;

  /** Haptics by kind, each on the generator UIKit has for it. */
  haptics?: {
    impact(style?: 'light' | 'medium' | 'heavy' | 'soft' | 'rigid'): Promise<void>;
    notification(type?: 'success' | 'warning' | 'error'): Promise<void>;
    selection(): Promise<void>;
    /** Warm the engine ahead of a haptic that is coming. */
    prepare(kind?: string | null): Promise<void>;
    vibrate(pattern?: number[]): Promise<void>;
  };

  /** The system's alert, confirmation and action sheet. */
  dialog?: {
    alert(options: CraftDialogAlertOptions | string): Promise<void>;
    confirm(options: CraftDialogConfirmOptions | string): Promise<boolean>;
    /** The chosen action's id, or null when dismissed. */
    actionSheet(options: CraftActionSheetOptions): Promise<string | null>;
  };

  /** The system's context menu at a rect: the chosen item's id, or null. */
  contextMenu?: {
    show(options: CraftContextMenuOptions): Promise<string | null>;
  };

  /** SFSafariViewController, or ASWebAuthenticationSession for `auth`. */
  browser?: {
    open(url: string, options?: { mode?: 'safari' | 'auth'; callbackScheme?: string }): Promise<{ url?: string; cancelled: boolean; error?: string }>;
  };

  /** An SF Symbol as a PNG data URL. */
  symbols?: {
    image(name: string, options?: CraftSymbolImageOptions): Promise<string | null>;
  };

  statusBar?: {
    setStyle(style: 'default' | 'light' | 'dark'): Promise<boolean>;
  };

  // ==================== Chrome (iOS only) ====================
  chrome?: {
    /**
     * What shows past the page's edges when it rubber-bands. **iOS only.**
     * WKWebView's `underPageBackgroundColor`; the Android host has no chrome
     * surface, so style the page's own background there instead.
     */
    setUnderPageColor(color: string): Promise<boolean>;
    /**
     * WebKit's bar above the keyboard. **iOS only.** Android's keyboard has no
     * host-owned accessory bar to show or hide.
     */
    setKeyboardAccessory(visible: boolean): Promise<boolean>;
  };

  /** UIRefreshControl on the web view's scroll view; a pull fires `craftRefresh`. */
  refresh?: {
    enable(options?: { tintColor?: string }): Promise<boolean>;
    disable(): Promise<boolean>;
    end(): Promise<boolean>;
    onRefresh(callback: () => void): () => void;
  };

  /** Answer a `craftSilentPush` or `craftBackgroundRefresh`, by id or all pending. */
  background?: {
    /** `id` is the event detail's: that task alone. Without it, every pending task. */
    complete(ok?: boolean, id?: string): Promise<boolean>;
    onRefresh(callback: (detail: CraftBackgroundWorkDetail) => void): () => void;
    onSilentPush(callback: (detail: CraftBackgroundWorkDetail) => void): () => void;
  };

  /** Text size, Reduce Motion, Reduce Transparency, Light or Dark, as last reported. */
  readonly appearance?: CraftAppearance | null;
  onAppearanceChange?(callback: (appearance: CraftAppearance) => void): () => void;

  /**
   * The signed-in account: the sign-in token in secure storage
   * (`sessionTokenKey`, default `auth.token`), and each change of it, made by
   * a native screen, the page or another tab. iOS hybrid pages (a
   * `shareStorage` key mapped to the token), native screens on iOS and
   * Android, and the browser host.
   */
  session?: CraftSession;

  /**
   * Native 1-tap payment sheet bridge (Apple Pay / Google Pay / Stripe PaymentSheet).
   */
  payments?: {
    canMakePayments(): Promise<{
      available: boolean;
      applePay: boolean;
      googlePay: boolean;
      paymentSheet: boolean;
    }>;
    presentPaymentSheet(request: {
      merchantDisplayName: string;
      countryCode: string;
      currencyCode: string;
      totalCents: number;
      clientSecret?: string;
      appleMerchantId?: string;
      lineItems?: Array<{ label: string; amountCents: number; pending?: boolean }>;
      provider?: 'apple_pay' | 'google_pay' | 'payment_sheet';
      collectEmail?: boolean;
      collectPhone?: boolean;
    }): Promise<{
      status: 'authorized' | 'completed' | 'cancelled' | 'unavailable' | 'failed';
      provider?: 'apple_pay' | 'google_pay' | 'payment_sheet';
      token?: string;
      paymentIntentId?: string;
      error?: string;
    }>;
  };

  /**
   * Native receipt and kitchen-ticket printer bridge (ESC/POS TCP + AirPrint / Android Print).
   */
  printer?: {
    printEscPos?(bytes: Uint8Array, target: { host: string; port?: number }): Promise<{ ok: boolean; error?: string }>;
    printHtml?(html: string, jobName?: string): Promise<{ ok: boolean; error?: string }>;
  };

  /**
   * Custom Kotlin bridge extensions registered in Craft Android WebView builds
   * (for example read-only vehicle telemetry or MediaSession readers) (#680).
   */
  extensions?: CraftBridgeExtensions;

  /**
   * On-device camera payment-card entry capability (`enableCardScanner`) (#662).
   * Recognizes card number, expiry, and (when explicitly requested and supported)
   * deliberate back-side printed CVC without storing or charging the card.
   */
  cardScanner?: CraftCardScanner;

  /**
   * Native macOS popup/context menus and application menubar controls (#679).
   */
  menu?: CraftMenuBridge;

  /**
   * Native macOS Settings trigger (`Cmd+,`) and declarative AppKit Settings windows (#679).
   */
  settings?: CraftSettingsBridge;
}

/** Menu item accepted by `window.craft.menu.popup(...)` (#679). */
export interface CraftPopupMenuItem {
  id?: string;
  label?: string;
  title?: string;
  type?: 'standard' | 'separator' | 'submenu';
  separator?: boolean;
  checked?: boolean;
  disabled?: boolean;
  enabled?: boolean;
  icon?: string;
  symbol?: string;
  shortcut?: string;
  submenu?: CraftPopupMenuItem[];
}

/** Options accepted by `window.craft.menu.popup(...)` (#679). */
export interface CraftPopupMenuOptions {
  items: CraftPopupMenuItem[];
  x?: number;
  y?: number;
  selectedId?: string;
  positioning?: 'popup' | 'context';
  minWidth?: number;
  targetId?: string;
  targetType?: string;
}

/** Native menu bridge on `window.craft.menu` (#679). */
export interface CraftMenuBridge {
  /** Display a native popup or context menu (`NSMenu`) and resolve with the chosen item ID or `null`. */
  popup(options: CraftPopupMenuOptions): Promise<string | null>;
  onAction?(callback: (detail: { itemId?: string; action?: string; id?: string }) => void): () => void;
}

/** Presentation style for `window.craft.settings.openNative(...)` (#679). */
export type CraftNativeSettingsStyle = 'preference' | 'sidebar';

/** AppKit control kinds supported in `window.craft.settings.openNative(...)` (#679). */
export type CraftNativeSettingsControlKind =
  | 'switch'
  | 'toggle'
  | 'checkbox'
  | 'popup'
  | 'select'
  | 'text'
  | 'textField'
  | 'segmented'
  | 'slider'
  | 'color'
  | 'colorWell'
  | 'button'
  | 'help'
  | 'helpButton'
  | 'separator'
  | 'section'
  | 'label';

export type CraftNativeSettingsOption =
  | string
  | { value: string; label: string };

export interface CraftNativeSettingsField {
  key?: string;
  id?: string;
  kind: CraftNativeSettingsControlKind;
  label?: string;
  description?: string;
  placeholder?: string;
  value?: string | number | boolean;
  min?: number;
  max?: number;
  options?: CraftNativeSettingsOption[];
  disabled?: boolean;
  prefKey?: string;
}

export interface CraftNativeSettingsPane {
  id: string;
  title: string;
  symbol?: string;
  width?: number;
  height?: number;
  fields: CraftNativeSettingsField[];
}

export interface CraftNativeSettingsOptions {
  name?: string;
  title?: string;
  style?: CraftNativeSettingsStyle;
  width?: number;
  height?: number;
  selectedPane?: string;
  panes: CraftNativeSettingsPane[];
}

export interface CraftNativeSettingsChangeEvent {
  window: string;
  pane: string;
  key: string;
  prefKey?: string;
  value: string | number | boolean;
}

export interface CraftNativeSettingsCloseEvent {
  window: string;
}

/** Native settings bridge on `window.craft.settings` (#679). */
export interface CraftSettingsBridge {
  onOpen(handler: (detail: { source: string }) => void): () => void;
  open(source?: string): Promise<void>;
  openNative(options: CraftNativeSettingsOptions): Promise<{ name: string; pane: string; opened: boolean }>;
  updateNative(options: { name?: string; selectedPane?: string }): Promise<{ updated: boolean }>;
  closeNative(name?: string | null): Promise<{ closed: boolean }>;
  onChange(handler: (detail: CraftNativeSettingsChangeEvent) => void): () => void;
  onClose(handler: (detail: CraftNativeSettingsCloseEvent) => void): () => void;
}

/** Field recognized on device by `craft.cardScanner` (#662). */
export type CraftCardScannerField = 'number' | 'expiry' | 'cvc';

/** Support descriptor returned by `craft.cardScanner.isSupported()` (#662). */
export interface CraftCardScannerSupport {
  supported: boolean;
  fields: CraftCardScannerField[];
  supportsBackSideCvc: boolean;
  reason?: string;
}

/** Options accepted by `craft.cardScanner.scan(options)` (#662). */
export interface CraftCardScanOptions {
  captureCvc?: boolean;
  allowManualFallback?: boolean;
  title?: string;
  backSidePrompt?: string;
  signal?: AbortSignal;
}

/** Normalized payment-card scan result returned by `craft.cardScanner.scan()` (#662). */
export interface CraftCardScanResult {
  cancelled: boolean;
  number?: string;
  expiryMonth?: number;
  expiryYear?: number;
  cvc?: string;
  capturedFields: CraftCardScannerField[];
  partial: boolean;
  manualFallback?: boolean;
}

/** Native camera payment-card scanner bridge (`window.craft.cardScanner`) (#662). */
export interface CraftCardScanner {
  isSupported(): Promise<CraftCardScannerSupport>;
  scan(options?: CraftCardScanOptions): Promise<CraftCardScanResult>;
}

/** Android geolocation backend mode for WebView builds (#680). */
export type CraftAndroidLocationProvider = 'gms' | 'aosp' | 'auto';

/** Custom Android WebView Kotlin bridge extension surface (#680). */
export interface CraftBridgeExtensions {
  /** Return the registered custom extension module names. */
  list(): string[];
  /** Invoke an action on a registered custom Kotlin bridge module. */
  call<T = unknown>(moduleName: string, action: string, payload?: Record<string, unknown>): Promise<T>;
  /** Subscribe to window CustomEvents dispatched by a custom Kotlin bridge extension. */
  on<T = unknown>(eventName: string, callback: (detail: T) => void): () => void;
}

export interface CraftSession {
  /** The secure-storage name followed (`auth.token` unless configured). */
  key?: string;
  /** The sign-in token now, or null. */
  token(): string | null;
  /** Each change, after storage holds it; returns the unsubscribe function. */
  onChange(callback: (token: string | null, previous: string | null) => void): () => void;
}

/** `SESSION_CHANGED`'s payload on a native screen, and `craftsession`'s detail on the page. */
export interface CraftSessionChange {
  key: string;
  token: string | null;
  previous: string | null;
}

// ==================== Native UI types (iOS) ====================

/** A rect in the viewport's CSS pixels, or an element to take one from. */
export type CraftAnchor = { x: number; y: number; width: number; height: number } | Element;

export interface CraftDialogAlertOptions {
  title: string;
  message?: string;
  okLabel?: string;
}

export interface CraftDialogConfirmOptions {
  title: string;
  message?: string;
  confirmLabel?: string;
  cancelLabel?: string;
  /** Paints the confirming button red. */
  destructive?: boolean;
}

export interface CraftActionSheetOptions {
  title?: string;
  message?: string;
  actions: Array<{ id: string; title: string; style?: 'default' | 'destructive' | 'cancel' }>;
  anchor?: CraftAnchor;
}

export interface CraftContextMenuOptions {
  items: Array<{ id: string; title: string; symbol?: string; destructive?: boolean; disabled?: boolean }>;
  anchor: CraftAnchor;
  title?: string;
}

export interface CraftSymbolImageOptions {
  pointSize?: number;
  weight?: 'ultraLight' | 'thin' | 'light' | 'regular' | 'medium' | 'semibold' | 'bold' | 'heavy' | 'black';
  /** A CSS colour. */
  color?: string;
  scale?: 'small' | 'medium' | 'large';
}

export interface CraftAppearance {
  contentSizeCategory: string;
  /** Also `--craft-font-scale` on the root element. */
  fontScale: number;
  /** Also `data-craft-reduce-motion` on the root element. */
  reduceMotion: boolean;
  reduceTransparency: boolean;
  colorScheme: 'light' | 'dark';
}

export interface CraftBackgroundWorkDetail {
  id?: string;
  payload?: Record<string, unknown>;
}

// ==================== Type Definitions ====================

export type HapticStyle = 'light' | 'medium' | 'heavy' | 'soft' | 'rigid' | 'success' | 'warning' | 'error' | 'selection';

export interface CraftError {
  /** Error message */
  message: string;
  /** Error code */
  code: CraftErrorCode;
  /** Timestamp when error occurred */
  timestamp: number;
}

/** Enhanced error detail with stack traces */
export interface CraftErrorDetail {
  /** Error message */
  message: string;
  /** Error code */
  code: CraftErrorCode;
  /** Timestamp when error occurred */
  timestamp: number;
  /** Native stack trace (iOS/Android) - available in debug mode */
  nativeStack?: string;
  /** JavaScript stack trace */
  jsStack?: string;
}

export interface CraftCallLogEntry {
  /** Bridge action that was called */
  action: string;
  /** Parameters passed to the action */
  params?: Record<string, any>;
  /** Timestamp when action was called */
  timestamp: number;
}

/** Console log entry captured in debug mode */
export interface ConsoleLogEntry {
  /** Log level: 'log', 'warn', 'error', 'info', 'debug' */
  level: 'log' | 'warn' | 'error' | 'info' | 'debug';
  /** Array of logged arguments (stringified) */
  args: string[];
  /** Timestamp when logged */
  timestamp: number;
}

/** Network request entry captured in debug mode */
export interface NetworkLogEntry {
  /** Request type: 'fetch' or 'xhr' */
  type: 'fetch' | 'xhr';
  /** Request URL */
  url: string;
  /** HTTP method */
  method: string;
  /** Request start time */
  startTime: number;
  /** HTTP status code or 'error' */
  status: number | 'error' | null;
  /** Request duration in ms */
  duration: number | null;
  /** Error message if request failed */
  error?: string;
}

/** Complete debug report */
export interface DebugReport {
  /** Whether debug mode is currently enabled */
  enabled: boolean;
  /** Last error that occurred */
  lastError: CraftErrorDetail | null;
  /** Recent error history (last 10) */
  errorHistory: CraftErrorDetail[];
  /** Recent bridge calls (last 20) */
  callLog: CraftCallLogEntry[];
  /** Recent network requests (last 20) */
  networkLog: NetworkLogEntry[];
  /** Recent console logs (last 50) */
  consoleLog: ConsoleLogEntry[];
  /** Timestamp when report was generated */
  timestamp: number;
}

/**
 * Canonical Zig bridge wire codes. Kept in parity with
 * packages/zig/src/bridge_error.zig:errorCodeString by the SDK test suite.
 */
export type NativeBridgeErrorCode =
  | 'WINDOW_HANDLE_NOT_SET'
  | 'WEBVIEW_HANDLE_NOT_SET'
  | 'TRAY_HANDLE_NOT_SET'
  | 'UNKNOWN_ACTION'
  | 'MISSING_DATA'
  | 'INVALID_JSON'
  | 'INVALID_PARAMETER'
  | 'INVALID_ARGUMENT'
  | 'RECORDING_CONFLICT'
  | 'RECORDING_ALREADY_ACTIVE'
  | 'RECORDING_NOT_FOUND'
  | 'RECORDING_STORAGE_ERROR'
  | 'BUSY'
  | 'PLATFORM_NOT_SUPPORTED'
  | 'NATIVE_CALL_FAILED'
  | 'ALLOCATION_FAILED'
  | 'CANCELLED'
  | 'NOT_FOUND'
  | 'PERMISSION_DENIED'
  | 'TIMEOUT'
  | 'UNSAFE_COMMAND'
  | 'URL_SCHEME_NOT_ALLOWED'
  | 'CAPABILITY_DISABLED';

/** Native wire codes plus existing mobile/shim names retained for compatibility. */
export type CraftErrorCode = NativeBridgeErrorCode
  | 'RECORDING_OWNERSHIP_UNSUPPORTED'
  | 'RECORDING_INTENT_IDENTITY_UNSUPPORTED'
  | 'NO_ACTIVE_RECORDING'
  // iOS only: the shared-recorder handoff is where a power mode can be
  // refused, and Android's own location recording service always has them.
  /** iOS only. The linked runtime's recorder has no power modes. */
  | 'RECORDING_POWER_MODE_UNSUPPORTED'
  | 'CRYPTO_UNSUPPORTED'
  | 'CRYPTO_INVALID_RESPONSE'
  | 'STORAGE_COMPARE_AND_SET_UNSUPPORTED'
  | 'STORAGE_SET_IF_ABSENT_UNSUPPORTED'
  | 'STORAGE_UNSUPPORTED'
  | 'STORAGE_SCOPE_CHANGED'
  | 'STORAGE_CORRUPT'
  | 'MAP_ERROR'
  | 'CRAFT_ERROR'           // Generic error
  | 'PERMISSION_DENIED'     // Permission not granted
  | 'NOT_AVAILABLE'         // Feature not available on device
  /** @deprecated Nothing emits this. The hosts use `UNSUPPORTED` instead. */
  | 'NOT_SUPPORTED'         // Feature not supported on platform
  | 'CANCELLED'             // User cancelled operation
  | 'TIMEOUT'               // Operation timed out
  | 'NETWORK_ERROR'         // Network-related error
  | 'INVALID_PARAMS'        // Invalid parameters provided
  // Declared but unreachable: nothing in the hosts, the SDK or the Zig bridge
  // constructs these four, so a handler written against them is covering
  // conditions that cannot occur. They stay in the union because removing a
  // member breaks an exhaustive `switch` downstream; the contract test below
  // keeps the list from growing.
  /** @deprecated Nothing emits this. */
  | 'NOT_AUTHENTICATED'     // Authentication required
  /** @deprecated Nothing emits this. */
  | 'NOT_REACHABLE'         // Target not reachable (e.g., watch)
  /** @deprecated Nothing emits this. */
  | 'SESSION_EXPIRED'       // Session has expired
  | 'AUTH_FAILED'           // Authentication failed
  | 'NOT_FOUND'             // Resource not found
  | 'STORAGE_FULL'          // Storage is full

  // Emitted by the native screen hosts' capability dispatchers. These arrived
  // without being declared, so an exhaustive handler could not see them. The
  // contract test below derives this list from the hosts rather than trusting
  // it, and a second one checks each host note below against what the hosts
  // actually construct — the first version of these notes called four codes
  // Android-only and one iOS-only when both hosts emitted every one of them.
  //
  // UNAVAILABLE and UNSUPPORTED are not interchangeable, and both hosts have
  // always drawn the line the same way: UNAVAILABLE is "not here or not right
  // now" and may differ between two devices or two moments (no camera, no
  // barometer, the sensor refused to register); UNSUPPORTED is "this platform
  // never does this" and is the same answer on every device of that kind
  // (Live Activities below iOS 16.2, background barometer recording, step
  // history Android's sensor does not keep). A caller may retry an
  // UNAVAILABLE elsewhere; an UNSUPPORTED is final for that host.
  | 'APP_INACTIVE'          // The capability needs a foreground app
  | 'NEEDS_ACTIVITY'        // The capability needs a visible app
  | 'UNAVAILABLE'           // Not present, or not usable right now
  | 'UNSUPPORTED'           // This platform does not do it at all
  | 'UNSUPPORTED_TARGET'    // The operation does not apply to this node
  | 'VIEW_NOT_FOUND'        // No mounted node with that id
  | 'VIEW_NOT_MOUNTED'      // The node exists but is not mounted
  | 'FOCUS_FAILED'          // The node could not take focus
  // iOS only, and structurally so: UIKit geometry is CGFloat and can come
  // back NaN or infinite, while Android measures in Int pixels that cannot.
  | 'MEASURE_FAILED'        // iOS only: the node had no finite layout
  | 'PRESENTATION_FAILED'   // The screen could not be presented
  | 'POSITION_UNAVAILABLE'  // No position for that node
  | 'IO_ERROR'              // A filesystem operation failed
  // iOS only: there is no Android counterpart because the capability itself
  // does not exist there.
  | 'PASSKEY_FAILED'        // iOS only: the passkey request failed
  // Android only: emitted when Android's permission launcher or request API
  // throws before the system prompt can be presented.
  | 'PERMISSION_ERROR'      // Android only: permission request could not be started
  | 'RECORDING_BUSY'        // Another microphone session is active
  | 'RECORDING_CANCELLED'   // The recording was cancelled
  | 'RECORDING_FAILED'      // The recording could not be completed or read
  // iOS only, and structurally so: AVAudioRecorder's start and stop are
  // asynchronous and can stall, so each is run under a watchdog. Android's
  // MediaRecorder calls are synchronous, so there is nothing to time out —
  // a failure there surfaces as RECORDING_FAILED instead. This is not the
  // maximum length being reached, which both hosts report as a normal stop.
  | 'RECORDING_TIMEOUT'     // iOS only: the encoder or microphone stalled
  | 'EMPTY_RECORDING';      // The recording produced no audio

export interface CraftSpeechOptions {
  /** Speaking rate, 0.5 to 2. 1 is the voice's normal pace. */
  rate?: number;
  /** BCP-47 language tag, such as 'en-US'. Defaults to the device's language. */
  language?: string;
  /** Stop whatever is being said first. Defaults to true; false queues behind it. */
  interrupt?: boolean;
  /** Voice pitch, 0.5 to 2. 1 is the voice's own; lower sounds calmer. */
  pitch?: number;
  /** Seconds of quiet before the words (up to 5), after whatever was said before them. */
  preDelay?: number;
}

/** Whether the person has let the app see their music. `unavailable` off a phone. */
export type CraftMusicAuthorization = 'authorized' | 'denied' | 'restricted' | 'notDetermined' | 'unavailable';

export type CraftMusicPlaybackState = 'stopped' | 'playing' | 'paused' | 'interrupted' | 'seekingForward' | 'seekingBackward' | 'unknown';

/**
 * What the Music app is playing. Every song field is null without access, with
 * nothing queued, and while another app (Spotify, a podcast) plays - then
 * `otherAudioPlaying` is true.
 */
export interface CraftNowPlaying {
  /** False off a phone, where there is no Music app to ask. */
  available: boolean;
  authorization: CraftMusicAuthorization;
  /** `appleMusic`, or `simulated` for the simulator's stand-in; null without access. */
  source: 'appleMusic' | 'simulated' | null;
  playbackState: CraftMusicPlaybackState;
  isPlaying: boolean;
  itemId: string | null;
  title: string | null;
  artist: string | null;
  album: string | null;
  /** Seconds. */
  duration: number | null;
  /** Seconds into the song when the snapshot was taken (`timestamp`). */
  position: number | null;
  /** A small square JPEG (120 px) as a data URL, when the song has artwork. */
  artworkDataURL: string | null;
  /** Some app is playing audio: Apple Music included, so read it beside `isPlaying`. */
  otherAudioPlaying: boolean;
  /** When the snapshot was taken, in ms since the epoch. */
  timestamp: number;
}

export interface CraftMusic {
  getAuthorizationStatus(): Promise<CraftMusicAuthorization>;
  /** Shows iOS's media library prompt the first time; after that answers from memory. */
  requestAuthorization(): Promise<CraftMusicAuthorization>;
  getNowPlaying(): Promise<CraftNowPlaying>;
  play(): Promise<CraftNowPlaying>;
  pause(): Promise<CraftNowPlaying>;
  togglePlayPause(): Promise<CraftNowPlaying>;
  skipToNext(): Promise<CraftNowPlaying>;
  /** Like the Music app: past `restartAfter` seconds (3) it restarts the song; 0 always goes back. */
  skipToPrevious(options?: { restartAfter?: number }): Promise<CraftNowPlaying>;
  /** Start (or stop) `craftMusicChange` events, each carrying a CraftNowPlaying. */
  observe(enabled?: boolean): Promise<boolean>;
}

/** Whether the person has let the app use Bluetooth. */
export type CraftHeartRateAuthorization = 'authorized' | 'denied' | 'restricted' | 'notDetermined';

/** The phone's Bluetooth radio; `unknown` until something has asked for it. */
export type CraftBluetoothState = 'poweredOn' | 'poweredOff' | 'unauthorized' | 'unsupported' | 'resetting' | 'unknown';

/** A strap is asked for again after it drops out (`reconnecting`) until `disconnect()`. */
export type CraftHeartRateConnection = 'disconnected' | 'connecting' | 'connected' | 'reconnecting';

/** A device advertising the Heart Rate Service (0x180D). */
export interface CraftHeartRateDevice {
  /** Its identifier on this phone: CoreBluetooth's UUID on iOS, its Bluetooth address on Android. */
  id: string;
  name: string;
  /** Signal strength, dBm; 0 for a strap the phone is already connected to. */
  rssi?: number;
}

export interface CraftHeartRateRecordingState {
  id: string | null;
  active: boolean;
  paused: boolean;
  /** ms since the epoch. */
  startedAt: number | null;
  sampleCount?: number;
}

export interface CraftHeartRateState {
  available: boolean;
  bluetooth: CraftBluetoothState;
  authorization: CraftHeartRateAuthorization;
  scanning: boolean;
  connection: CraftHeartRateConnection;
  /** The strap connected, or being connected to. */
  device: CraftHeartRateDevice | null;
  /** The strap `reconnect()` asks for: the last one connected. */
  lastDevice: CraftHeartRateDevice | null;
  /** The latest reading, while it is less than ten seconds old. */
  bpm: number | null;
  lastReadingAt: number | null;
  recording: CraftHeartRateRecordingState;
}

/** One reading as the recording keeps it. */
export interface CraftHeartRateSample {
  /** ms since the epoch. */
  timestamp: number;
  bpm: number;
  /** Milliseconds between beats, when the strap sends them. */
  rr?: number[];
}

export interface CraftHeartRateReading {
  type: 'reading';
  bpm: number;
  /** Milliseconds between beats, oldest first; empty when the strap sends none. */
  rrIntervals: number[];
  /** Whether the strap touches skin; null when it cannot tell. */
  contact: boolean | null;
  /** Kilojoules, from straps that count them. */
  energyExpended: number | null;
  timestamp: number;
  deviceId?: string;
}

export type CraftHeartRateEventDetail =
  | CraftHeartRateReading
  | { type: 'device', device: CraftHeartRateDevice }
  | ({ type: 'state' } & CraftHeartRateState);

export interface CraftHeartRate {
  getState(): Promise<CraftHeartRateState>;
  /**
   * Shows the Bluetooth prompt the first time (iOS's, or Android's Nearby
   * devices; location before Android 12); after that answers from memory.
   */
  requestAuthorization(): Promise<CraftHeartRateAuthorization>;
  /** Look for straps for `timeout` seconds (15); each one found is a `device` event. */
  scan(options?: { timeout?: number }): Promise<CraftHeartRateState>;
  stopScan(): Promise<CraftHeartRateState>;
  /** What the last scan found, strongest signal first. */
  getDevices(): Promise<CraftHeartRateDevice[]>;
  /**
   * Connect and subscribe to its readings; the strap is remembered.
   * Rejects TIMEOUT after 15 s, while the strap is still asked for.
   */
  connect(id: string | { id: string }): Promise<CraftHeartRateState>;
  /** Ask for the remembered strap again, without waiting for it. */
  reconnect(): Promise<CraftHeartRateState>;
  disconnect(options?: { forget?: boolean }): Promise<CraftHeartRateState>;
  /**
   * Keep every reading natively from now on, screen locked or app closed.
   * On Android a foreground service (a notification) keeps it running.
   */
  startRecording(options?: { recordingId?: string }): Promise<CraftHeartRateRecordingState>;
  pauseRecording(options?: { expectedId: string }): Promise<CraftHeartRateRecordingState>;
  resumeRecording(options?: { expectedId: string }): Promise<CraftHeartRateRecordingState>;
  stopRecording(options?: { expectedId: string }): Promise<CraftHeartRateRecordingState & { samples: CraftHeartRateSample[] }>;
  getRecordingState(options?: { expectedId: string }): Promise<CraftHeartRateRecordingState>;
  acknowledgeRecording(options: { expectedId: string }): Promise<boolean>;
  /** The recording so far; only samples after `since` (ms) when given. */
  readRecording(options?: { since?: number; expectedId?: string }): Promise<CraftHeartRateSample[]>;
}

export type CraftScheduledWorkoutsAuthorization = 'authorized' | 'denied' | 'notDetermined' | 'restricted' | 'unsupported';

/**
 * A plan for the Apple Watch's Workout app: plain JSON, SI units. See
 * craft-native/mobile's `AppleWorkoutPlan` for each field.
 */
export interface CraftAppleWorkoutPlan {
  /** A UUID. */
  id: string;
  /** 'YYYY-MM-DD', local. */
  date: string;
  /** Local time of day, 07:00 when not given. */
  hour?: number;
  minute?: number;
  workout: {
    activity: string;
    location: 'indoor' | 'outdoor' | 'unknown';
    swimmingLocation?: 'pool' | 'openWater';
    poolLengthMeters?: number;
    displayName: string;
    warmup?: CraftAppleWorkoutStep;
    cooldown?: CraftAppleWorkoutStep;
    blocks: Array<{ iterations: number; steps: Array<{ purpose: 'work' | 'recovery'; step: CraftAppleWorkoutStep }> }>;
  };
}

export interface CraftAppleWorkoutStep {
  goal:
    | { type: 'open' }
    | { type: 'time'; seconds: number }
    | { type: 'distance'; meters: number }
    | { type: 'energy'; kilocalories: number };
  alert?:
    | { type: 'heartRate' | 'power' | 'speed' | 'cadence'; min: number; max: number }
    | { type: 'heartRateZone' | 'powerZone'; zone: number };
  /** iOS 18+, at most 64 characters. */
  displayName?: string;
}

export interface CraftScheduledWorkout {
  /** Lowercase UUID. */
  id: string;
  date: string;
  hour?: number;
  minute?: number;
  complete: boolean;
}

export interface CraftScheduledWorkouts {
  /** iOS 17+ and WorkoutKit can schedule on this phone. */
  isSupported(): Promise<boolean>;
  authorization(): Promise<CraftScheduledWorkoutsAuthorization>;
  /** Shows iOS's prompt the first time; after that answers from memory. */
  requestAuthorization(): Promise<CraftScheduledWorkoutsAuthorization>;
  list(): Promise<CraftScheduledWorkout[]>;
  /**
   * Rejects naming what WorkoutKit refused (an activity or goal; a refused
   * alert is dropped and listed in `droppedAlerts`), LIMIT_REACHED, or
   * NOT_SCHEDULED when nothing kept it (no paired watch).
   */
  schedule(plan: CraftAppleWorkoutPlan): Promise<{ id: string; droppedAlerts?: string[] }>;
  /** Removes every scheduled occurrence of the plan; true when there was one. */
  remove(id: string): Promise<boolean>;
  /** How many plans the schedule held. */
  removeAll(): Promise<number>;
}

/** One heart-rate sample from Apple Health, in beats per minute. */
export interface CraftHealthHeartRateSample {
  bpm: number;
  /** ms since the epoch. */
  startDate: number;
  /** ms since the epoch; the same as `startDate` for a single reading. */
  endDate: number;
  /** The app that wrote it, e.g. the watch's own name. */
  sourceName: string;
  deviceName?: string;
  deviceModel?: string;
  /** A series of readings (a watch workout) also carries its count, lowest and highest. */
  count?: number;
  min?: number;
  max?: number;
  motionContext?: 'sedentary' | 'active';
}

/** One glucose reading, insulin dose or carb entry from Apple Health or Health Connect. */
export interface CraftHealthQuantitySample {
  /** HealthKit's UUID or Health Connect's record id. */
  id: string;
  /** mg/dL for glucose, IU for insulin, g for carbs. */
  value: number;
  unit: 'mg/dL' | 'IU' | 'g';
  /** ms since the epoch. */
  startDate: number;
  /** ms since the epoch. */
  endDate: number;
  sourceName: string;
  sourceBundleId: string;
  ownApp: boolean;
  deviceName?: string;
  insulinReason?: 'basal' | 'bolus';
  mealTime?: 'beforeMeal' | 'afterMeal' | 'fasting' | 'general';
  specimen?: 'capillaryBlood' | 'interstitialFluid' | 'plasma' | 'serum' | 'tears' | 'wholeBlood';
}

export type CraftHealthLiveWorkoutType = 'running' | 'walking' | 'hiking' | 'cycling' | 'swimming' | 'rowing' | 'elliptical' | 'strength' | 'hiit';
export interface CraftHealthLiveWorkoutOptions {
  type: CraftHealthLiveWorkoutType;
  location?: 'indoor' | 'outdoor' | 'unknown';
}
export interface CraftHealthLiveWorkoutStarted {
  id: string;
  type: CraftHealthLiveWorkoutType;
  startDate: number;
}
export interface CraftHealthLiveWorkoutResult {
  id: string;
  workoutId: string;
  endDate: number;
  durationSeconds: number;
}
export interface CraftHealthLiveWorkoutEvent {
  id: string;
  event: 'state' | 'metrics' | 'error';
  state?: 'notStarted' | 'prepared' | 'running' | 'paused' | 'stopped' | 'ended' | 'unknown';
  date?: number;
  heartRateBpm?: number;
  activeEnergyCalories?: number;
  distanceMeters?: number;
  message?: string;
}

export interface CraftHealth {
  /** `{ write: false }` asks to read only. Waits on the Health sheet for as long as the person takes. */
  requestAuthorization(types: string[], options?: { write?: boolean }): Promise<boolean>;
  /** Every heart-rate reading between two instants (ms), oldest first. */
  getHeartRateSamples?(options?: { startDate?: number, endDate?: number, limit?: number }): Promise<CraftHealthHeartRateSample[]>;
  /** Every `bloodGlucose`, `insulinDelivery` or `dietaryCarbohydrates` sample between two instants (ms), oldest first. */
  getSamples?(type: 'bloodGlucose' | 'insulinDelivery' | 'dietaryCarbohydrates', options?: { startDate?: number, endDate?: number, limit?: number }): Promise<CraftHealthQuantitySample[]>;
  /**
   * Heart rate as Apple Health receives it: the samples since `since` (ms;
   * two minutes ago by default), then each batch as the watch syncs it, as
   * `craftHealthHeartRate` events, until `stopHeartRateUpdates()`. Needs the
   * `heartRate` grant. One stream at a time; starting again replaces it.
   */
  startHeartRateUpdates?(options?: { since?: number }): Promise<boolean>;
  /** True also when no stream ran. */
  stopHeartRateUpdates?(): Promise<boolean>;
  /** Each `craftHealthHeartRateError` detail, when the stream stops; returns the unsubscribe. Present only in builds that send it. */
  onHeartRateError?(callback: (detail: CraftHealthHeartRateErrorEvent['detail']) => void): () => void;
  startWorkout?(options: CraftHealthLiveWorkoutOptions): Promise<CraftHealthLiveWorkoutStarted>;
  pauseWorkout?(): Promise<boolean>;
  resumeWorkout?(): Promise<boolean>;
  endWorkout?(): Promise<CraftHealthLiveWorkoutResult>;
  /** iOS: ends without saving a workout; does not delete already-persisted health samples. */
  discardWorkout?(): Promise<boolean>;
}

export interface CraftWallet {
  /** Whether this device can hand a pass to its platform wallet. */
  isAvailable(): Promise<boolean>;
  /** Whether a pass with this serial number is already present (iOS). Android does not expose local pass lookup. */
  has(serialNumber: string): Promise<boolean>;
  /** Presents a pass: iOS accepts base64 `.pkpass` data or an HTTPS URL; Android accepts an HTTPS Google Wallet save URL or signed JWT. */
  add(source: { data: string } | { url: string } | { jwt: string }): Promise<boolean>;
}

export interface CraftCrashReporter {
  /** Queue an event (the bughq ingest shape). Resolves true when it was queued. */
  capture(event: Record<string, unknown>): Promise<boolean>;
  /** The app's own user id for later events, or null when signed out. Never an email. */
  setUser(id: string | null): Promise<boolean>;
  /** Add to the trail a later crash report carries. */
  addBreadcrumb(breadcrumb: Record<string, unknown>): Promise<boolean>;
  /** Send what is queued now, if online. */
  flush(): Promise<boolean>;
  /** The release, environment, session and device context events carry. */
  context(): Promise<Record<string, unknown>>;
}

export interface CraftSpeech {
  /**
   * Speak `text`. Settles when the utterance ends: `true` when it was spoken,
   * `false` when it was stopped or interrupted. Rejects with
   * `INVALID_ARGUMENT` when `text` is empty.
   */
  speak(text: string, options?: CraftSpeechOptions): Promise<boolean>;

  /** Stop speaking at once. Every pending `speak()` settles `false`. */
  stop(): Promise<void>;
}

export interface CraftCapabilities {
  crypto?: boolean;
  haptics: boolean;
  speechRecognition: boolean;
  share: boolean;
  camera: boolean;
  /** On-device camera payment-card scanning through `craft.cardScanner` (`enableCardScanner`) (#662). */
  cardScanner?: boolean;
  biometric: boolean;
  /** Native platform wallet pass presentation and lookup (`enableWallet`). */
  wallet?: boolean;
  pushNotifications: boolean;
  secureStorage: boolean;
  /** JSON key-value persistence in WebView-free STX screens. */
  storage?: boolean;
  storageCompareAndSet?: boolean;
  storageSetIfAbsent?: boolean;
  /** `secureStorage.setIfAbsent` in WebView-free STX screens (#612). */
  secureStorageSetIfAbsent?: boolean;
  /** SQLite persistence in WebView-free STX screens. */
  localDatabase?: boolean;
  /** Synchronous app state plus change events. */
  lifecycle?: boolean;
  geolocation: boolean;
  /** Android WebView geolocation backend (`'gms'`, `'aosp'` zero-GMS, or `'auto'`) (#680). */
  locationProvider?: CraftAndroidLocationProvider;
  /** Whether Android WebView draws edge-to-edge under system bars (#680). */
  edgeToEdge?: boolean;
  /** Whether Android WebView stays inside persistent system bars / head-unit dock bounds (#680). */
  respectSystemBars?: boolean;
  /** Names of registered custom Android WebView Kotlin bridge extensions (#680). */
  extensions?: string[];
  locationRecordingOwnership?: boolean;
  locationRecordingIntentIdentity?: boolean;
  /** `location.setRecordingPowerMode()` and `powerMode: 'auto'` (the OS power-saving signals). */
  locationRecordingPowerMode?: boolean;
  clipboard: boolean;
  contacts: boolean;
  calendar: boolean;
  localNotifications: boolean;
  inAppPurchase: boolean;
  keepAwake: boolean;
  orientationLock: boolean;
  deepLinks: boolean;
  flashlight: boolean;
  /** Screen brightness through `craft.getBrightness` / `craft.setBrightness`. */
  brightness?: boolean;
  /** The Music app's song and transport through `craft.music` (iOS, `enableAppleMusic`). */
  music?: boolean;
  /** A Bluetooth heart-rate strap through `craft.heartRate` (iOS and Android, `enableHeartRate`). */
  heartRate?: boolean;
  heartRateRecordingOwnership?: boolean;
  heartRateRecordingIntentIdentity?: boolean;
  /** Workouts scheduled onto the Apple Watch through `craft.scheduledWorkouts` (iOS, `enableScheduledWorkouts`). */
  scheduledWorkouts?: boolean;
  /** Native text-to-speech through `craft.speech`. */
  speech: boolean;
  /** Crash and error reporting through `craft.crashReporter` (config `crashReporting`). */
  crashReporter?: boolean;
  network: boolean;
  deviceInfo: boolean;
  badge: boolean;
  appReview: boolean;
}

export type CraftStorageValue = null | boolean | number | string | CraftStorageValue[] | {
  [key: string]: CraftStorageValue;
};

export type DatabaseValue = null | boolean | number | string;

export interface DatabaseExecuteResult {
  rowsAffected: number;
  lastInsertId: number;
}

export interface DeepLinkData {
  /** The full URL string */
  url: string;
  /** URL scheme (e.g., 'https', 'myapp') */
  scheme: string;
  /** Host portion of URL */
  host: string;
  /** Path portion of URL */
  path: string;
  /** Raw query string (without '?') */
  query: string;
  /** Parsed query parameters */
  queryParams?: Record<string, string>;
  /** True for the link that launched the app */
  initial?: boolean;
}

export interface ProfilingCallTiming {
  /** Bridge action that was called */
  action: string;
  /** Start timestamp (Date.now()) */
  startTime: number;
  /** End timestamp (Date.now()) */
  endTime: number;
  /** Duration in milliseconds */
  duration: number;
}

export interface MemoryInfo {
  /** Memory used in megabytes */
  usedMB: number;
  /** Resident size in bytes (iOS) */
  residentSize?: number;
  /** Virtual size in bytes (iOS) */
  virtualSize?: number;
  /** Max heap size in MB (Android) */
  maxMB?: number;
  /** Total heap size in MB (Android) */
  totalMB?: number;
}

export interface ProfilingReport {
  /** Total profiling duration in ms */
  duration: number;
  /** Total number of bridge calls */
  bridgeCalls: number;
  /** Individual call timings */
  callTimings: ProfilingCallTiming[];
  /** Memory usage */
  memory: {
    start: MemoryInfo | null;
    end: MemoryInfo | null;
  };
  /** Average call time in ms */
  avgCallTime: number;
}

export interface ProfilingData {
  /** Whether profiling is currently running */
  running: boolean;
  /** Duration since profiling started (ms) */
  duration: number;
  /** Number of bridge calls so far */
  bridgeCalls: number;
  /** Call timings so far */
  callTimings: ProfilingCallTiming[];
}

// ==================== OTA Update Types ====================

export interface OTAConfig {
  /** URL to check for updates */
  updateUrl: string;
  /** Check for updates on app launch */
  checkOnLaunch?: boolean;
  /** Interval (ms) between automatic checks */
  checkInterval?: number;
  /** Public key for bundle signature verification */
  publicKey?: string;
}

export interface OTAUpdateInfo {
  /** Whether an update is available */
  available: boolean;
  /** Version string of available update */
  version: string;
  /** Build number of available update */
  buildNumber: number;
  /** Release notes */
  releaseNotes?: string;
  /** Whether update is mandatory */
  mandatory: boolean;
  /** Download size in bytes */
  downloadSize: number;
  /** Minimum app version required */
  minAppVersion: string;
  /** When update was published */
  createdAt: string;
}

export interface OTADownloadResult {
  /** Whether download succeeded */
  success: boolean;
  /** Path to downloaded bundle */
  bundlePath?: string;
  /** Whether update will apply on restart */
  applyOnRestart: boolean;
}

export interface OTARollbackResult {
  /** Whether rollback succeeded */
  success: boolean;
  /** Version rolled back to */
  rolledBackTo: string;
}

export interface OTABundleInfo {
  /** Current bundle version */
  version: string;
  /** Current bundle build number */
  buildNumber: number;
  /** Bundle hash (SHA-256) */
  hash: string;
  /** Whether this is the original bundled version */
  isOriginal: boolean;
  /** When this bundle was installed */
  installedAt: string;
}

export interface OTAProgress {
  /** Download progress (0-100) */
  percent: number;
  /** Bytes downloaded */
  bytesDownloaded: number;
  /** Total bytes to download */
  totalBytes: number;
}

export type OTAStatus =
  | 'idle'
  | 'checking'
  | 'downloading'
  | 'installing'
  | 'up-to-date'
  | 'update-available'
  | 'update-ready'
  | 'error';

export interface DeviceInfo {
  model: string;
  manufacturer?: string; // Android
  systemVersion: string;
  screenWidth: number;
  screenHeight: number;
  pixelRatio: number;
  platform: 'ios' | 'android';
  /**
   * The locale the app is running in: its region and formats. On iOS its
   * language is the one of the app's own localizations the system matched,
   * so an app that declares only English reads `en_…` on every phone. To
   * choose a language, read `languages`.
   */
  locale?: string;
  /**
   * The phone's preferred languages, most preferred first, as BCP 47 tags
   * (`['de-DE', 'en-GB']`): what an app chooses its language from before
   * anyone has signed in. Take the first one the app supports.
   */
  languages?: readonly string[];
  /** The phone's time zone, as an IANA name (`Europe/Berlin`). */
  timezone?: string;
}

export interface PickedFile {
  name: string;
  data: string; // Base64
  mimeType?: string;
}

/**
 * A location fix, exactly as the bridge sends it.
 *
 * All eight fields are always present. The native dictionary is built
 * unconditionally from `CLLocation`'s non-optional properties, so there is no
 * path that omits one — and this type previously declared six of them, three
 * of those optional, which left `altitudeAccuracy` and `timestamp` unreachable
 * from TypeScript even though every fix carries them.
 *
 * `heading` and `speed` are `-1` when the device has no fix for them, which is
 * CoreLocation's own sentinel rather than an absent key. Android has no
 * geolocation surface, so nothing else fills this in.
 */
export interface Position {
  latitude: number;
  longitude: number;
  /** Horizontal accuracy in metres. */
  accuracy: number;
  altitude: number;
  /** Vertical accuracy in metres. */
  altitudeAccuracy: number;
  /** Course over ground in degrees, or `-1` when unavailable. */
  heading: number;
  /** Metres per second, or `-1` when unavailable. */
  speed: number;
  /** Milliseconds since the Unix epoch. */
  timestamp: number;
}

export interface Contact {
  id: string;
  displayName: string;
  givenName?: string; // iOS
  familyName?: string; // iOS
  phoneNumbers: string[];
  emailAddresses: string[];
}

export interface NewContact {
  displayName?: string;
  givenName?: string;
  familyName?: string;
  phone?: string;
  email?: string;
}

export interface CalendarEvent {
  id: string;
  title: string;
  location?: string;
  notes?: string; // iOS
  description?: string; // Android
  startDate: number;
  endDate: number;
  isAllDay: boolean;
}

export interface NewCalendarEvent {
  title: string;
  location?: string;
  notes?: string;
  description?: string;
  startDate: number;
  endDate: number;
  isAllDay?: boolean;
}

export interface NotificationData {
  /** Id registered in notificationCategories. */
  categoryId?: string;
  threadIdentifier?: string;
  interruptionLevel?: 'passive' | 'active' | 'timeSensitive';
  id?: string;
  title: string;
  body: string;
  badge?: number;
  timestamp?: number;
  delay?: number;
  /** Deliver this notification without sound on supported bridges. */
  silent?: boolean;
  /** Handed back to the page when the notification is tapped or arrives. */
  data?: Record<string, any>;
}

export interface PendingNotification {
  id: string;
  title: string;
  body: string;
}

export interface Product {
  id: string;
  title: string;
  description: string;
  price: string;
  priceLocale?: string;
}

export interface PurchaseResult {
  transactionId?: string;
  purchaseToken?: string;
  productId: string;
}

export interface AppleUser {
  userId: string;
  /** Only on the first sign-in to this app; Apple never sends it again. */
  email?: string;
  /** Only on the first sign-in to this app, as "Given Family". */
  name?: string;
  identityToken: string;
  /** Apple's one-use code (five minutes) for the server to redeem at its token endpoint. */
  authorizationCode?: string;
}

export interface GoogleUser {
  userId: string;
  email: string;
  displayName?: string;
  idToken: string;
}

export interface NetworkStatus {
  isConnected: boolean;
  type: 'wifi' | 'cellular' | 'none' | 'unknown';
}

export interface BackgroundTaskOptions {
  delay?: number;
  requiresNetwork?: boolean;
  requiresCharging?: boolean;
}

export interface AppShortcut {
  type: string;
  title: string;
  subtitle?: string;
  iconName?: string; // SF Symbol (iOS) or Android drawable name
  /** iOS property-list metadata; null and non-JSON values are not supported. */
  userInfo?: { [key: string]: AppShortcutMetadata };
}

export type AppShortcutMetadata = string | number | boolean | AppShortcutMetadata[] | { [key: string]: AppShortcutMetadata };

export interface AuthPersistenceResult {
  enabled: boolean;
  duration: number;
  expiresAt: number;
}

export interface AROptions {
  planeDetection?: boolean;
}

export interface ARPosition {
  x: number;
  y: number;
  z: number;
}

export interface ARPlane {
  id: string;
  alignment: 'horizontal' | 'vertical';
  center: { x: number; y: number; z: number };
  extent: { width: number; height: number };
}

export interface ARPlaneEvent extends ARPlane {
  type: 'added' | 'updated' | 'removed';
}

export interface ClassificationResult {
  label: string;
  confidence: number;
  index?: number;
}

export interface ObjectDetectionResult {
  labels: ClassificationResult[];
  boundingBox: {
    x: number;
    y: number;
    width: number;
    height: number;
  };
  confidence?: number;
  trackingId?: number;
}

export interface TextRecognitionResult {
  text: string;
  confidence: number;
  boundingBox?: {
    x: number;
    y: number;
    width: number;
    height: number;
  };
}

export interface WidgetData {
  /** Widget title */
  title?: string;
  /** Widget subtitle */
  subtitle?: string;
  /** Primary value to display */
  value?: string;
  /** SF Symbol name (iOS) or drawable name (Android) */
  icon?: string;
}

export interface SiriInvocationEvent {
  /** Action identifier that was invoked */
  action: string;
  /** Additional data from the invocation */
  data?: Record<string, any>;
}

export interface WatchMessage {
  [key: string]: any;
}

// ==================== Events ====================

export interface CraftReadyEvent extends CustomEvent {
  detail: CraftBridge;
}

export interface CraftSpeechStartEvent extends CustomEvent {
  detail: {};
}

export interface CraftSpeechResultEvent extends CustomEvent {
  detail: {
    transcript: string;
    isFinal: boolean;
  };
}

export interface CraftSpeechEndEvent extends CustomEvent {
  detail: {};
}

export interface CraftSpeechErrorEvent extends CustomEvent {
  detail: {
    error: string;
  };
}

export interface CraftMotionUpdateEvent extends CustomEvent {
  detail: {
    accelerometer: { x: number; y: number; z: number };
    gyroscope: { x: number; y: number; z: number };
  };
}

export interface CraftBluetoothDeviceEvent extends CustomEvent {
  detail: {
    name: string;
    address?: string; // Android
    uuid?: string; // iOS
    rssi: number;
  };
}

export interface CraftARPlaneEvent extends CustomEvent {
  detail: ARPlaneEvent;
}

/**
 * A home-screen quick action being tapped.
 */
export interface CraftShortcutEvent extends CustomEvent {
  detail: {
    type: string;
  };
}

/**
 * A donated Siri shortcut being invoked.
 */
export interface CraftSiriShortcutEvent extends CustomEvent {
  detail: SiriInvocationEvent;
}

export interface CraftWatchMessageEvent extends CustomEvent {
  detail: WatchMessage;
}

export interface CraftWatchReachabilityEvent extends CustomEvent {
  detail: {
    reachable: boolean;
  };
}

export interface CraftWatchContextEvent extends CustomEvent {
  detail: Record<string, any>;
}

export interface CraftLocationUpdateEvent extends CustomEvent {
  detail: Position;
}

export interface CraftLocationErrorEvent extends CustomEvent {
  detail: {
    message: string;
  };
}

export interface CraftNetworkChangeEvent extends CustomEvent {
  detail: NetworkStatus;
}

export interface CraftPushTokenEvent extends CustomEvent {
  detail: {
    token: string;
  };
}

/**
 * The `userInfo` of the notification the user acted on, forwarded verbatim.
 * The bridge does not reshape it, so its keys are whatever was scheduled.
 */
export interface CraftNotificationResponseEvent extends CustomEvent {
  detail: Record<string, any>;
}

/** A registered action, including cold/background delivery. Acknowledge using background.complete. */
export interface CraftNotificationActionEvent extends CustomEvent {
  detail: {
    id: string;
    actionId: string;
    notificationId: string;
    categoryId: string;
    userText?: string;
    data: Record<string, any>;
  };
}

/** A notification that arrived while the app was open, in the same shape as a tap. iOS. */
export interface CraftNotificationReceivedEvent extends CustomEvent {
  detail: Record<string, any>;
}

export interface CraftWatchUserInfoEvent extends CustomEvent {
  detail: Record<string, any>;
}

/**
 * An incoming Google Assistant App Action intent. **Android only.** App
 * Actions are declared statically in `shortcuts.xml`; the bridge does not
 * register them at runtime.
 */
export interface CraftVoiceActionEvent extends CustomEvent {
  detail: {
    action: string;
    data?: string;
  };
}

/**
 * Foreground/background transitions. **Android only** — dispatched by
 * `startAppStateMonitoring`, which iOS answers through `getAppState` polling
 * instead.
 */
export interface CraftAppStateChangeEvent extends CustomEvent {
  detail: {
    state: string;
  };
}

export interface CraftErrorEvent extends CustomEvent {
  detail: CraftError;
}

export interface CraftDeepLinkEvent extends CustomEvent {
  detail: DeepLinkData;
}

/** At start (with craftReady) and whenever the reading or motion settings change. iOS. */
export interface CraftAppearanceEvent extends CustomEvent {
  detail: CraftAppearance;
}

/** The Music app changed song or playback state (`craft.music.observe(true)`). iOS. */
export interface CraftMusicChangeEvent extends CustomEvent {
  detail: CraftNowPlaying;
}

/** A heart-rate strap's reading, a device a scan found, or a change of connection. iOS. */
export interface CraftHeartRateEvent extends CustomEvent {
  detail: CraftHeartRateEventDetail;
}

/** New heart-rate samples Apple Health received, oldest first, each once. iOS, after `craft.health.startHeartRateUpdates()`. */
export interface CraftHealthHeartRateEvent extends CustomEvent {
  detail: { samples: CraftHealthHeartRateSample[] };
}

/**
 * The heart-rate stream from `craft.health.startHeartRateUpdates()` stopped
 * (iOS, #580). After `DATABASE_INACCESSIBLE` (the device locked) it runs
 * again by itself once the device is unlocked; after any other code it stays
 * stopped until started again.
 */
export interface CraftHealthHeartRateErrorEvent extends CustomEvent {
  detail: { code: 'DATABASE_INACCESSIBLE' | 'AUTHORIZATION_DENIED' | 'HEALTH_UNAVAILABLE' | 'HEALTH_ERROR'; message: string };
}

/** A live HealthKit workout changed state or reported an error (iOS). */
export interface CraftHealthWorkoutEvent extends CustomEvent {
  detail: CraftHealthLiveWorkoutEvent;
}

/** The app came back to the foreground. iOS. */
export interface CraftResumeEvent extends CustomEvent {
  detail: { backgroundedMs: number };
}

/** A content-available push, or iOS's scheduled refresh: answer with `craft.background.complete`. iOS. */
export interface CraftBackgroundWorkEvent extends CustomEvent {
  detail: CraftBackgroundWorkDetail;
}

/**
 * The signed-in account changed: a sign-in, a sign-out or another account.
 * The iOS hybrid page script dispatches it (CraftHybrid.swift), like
 * `craftsharedstorage`; it stays out of `WindowEventMap`, which the iOS
 * conformance test holds to what CraftApp.swift itself dispatches, so a
 * listener reads it as `(event as CraftSessionEvent).detail`.
 */
export interface CraftSessionEvent extends CustomEvent {
  detail: CraftSessionChange;
}

/** The native tab bar's current height in CSS pixels. iOS. */
export interface CraftTabBarLayoutEvent extends CustomEvent {
  detail: {
    height: number;
  };
}

/**
 * iOS: where the compact tab actions (`tabAccessory` with `iconOnly`) float
 * over the page or native screen. `height` is how far they reach up from its
 * bottom edge (on a web page, the same value as
 * `--craft-floating-actions-height`); `frame` is in the page's CSS pixels or
 * the screen's points, or null while nothing floats over it.
 */
export interface CraftFloatingActionsLayoutEvent extends CustomEvent {
  detail: {
    height: number;
    frame: { x: number; y: number; width: number; height: number } | null;
  };
}

// Augment WindowEventMap for better event listener typing
declare global {
  interface WindowEventMap {
    craftReady: CraftReadyEvent;
    craftSpeechStart: CraftSpeechStartEvent;
    craftSpeechResult: CraftSpeechResultEvent;
    craftSpeechEnd: CraftSpeechEndEvent;
    craftSpeechError: CraftSpeechErrorEvent;
    craftMotionUpdate: CraftMotionUpdateEvent;
    craftBluetoothDevice: CraftBluetoothDeviceEvent;
    craftARPlane: CraftARPlaneEvent;
    craftLocationUpdate: CraftLocationUpdateEvent;
    craftLocationError: CraftLocationErrorEvent;
    craftNetworkChange: CraftNetworkChangeEvent;
    craftPushToken: CraftPushTokenEvent;
    craftNotificationResponse: CraftNotificationResponseEvent;
    craftNotificationAction: CraftNotificationActionEvent;
    craftNotificationReceived: CraftNotificationReceivedEvent;
    craftWatchMessage: CraftWatchMessageEvent;
    craftWatchReachability: CraftWatchReachabilityEvent;
    craftWatchContext: CraftWatchContextEvent;
    craftWatchUserInfo: CraftWatchUserInfoEvent;
    // Android-only. This file is the cross-platform surface, so it carries the
    // union of what either bridge dispatches, not one platform's set.
    craftVoiceAction: CraftVoiceActionEvent;
    craftAppStateChange: CraftAppStateChangeEvent;
    craftError: CraftErrorEvent;
    craftDeepLink: CraftDeepLinkEvent;
    craftShortcut: CraftShortcutEvent;
    craftSiriShortcut: CraftSiriShortcutEvent;
    craftTabBarLayout: CraftTabBarLayoutEvent;
    craftFloatingActionsLayout: CraftFloatingActionsLayoutEvent;
    craftAppearance: CraftAppearanceEvent;
    // iOS, after `craft.music.observe(true)`.
    craftMusicChange: CraftMusicChangeEvent;
    // iOS, from `craft.heartRate`.
    craftHeartRate: CraftHeartRateEvent;
    // iOS, after `craft.health.startHeartRateUpdates()`.
    craftHealthHeartRate: CraftHealthHeartRateEvent;
    // iOS, when that stream stops.
    craftHealthHeartRateError: CraftHealthHeartRateErrorEvent;
    // iOS, while a live HealthKit workout is active.
    craftHealthWorkout: CraftHealthWorkoutEvent;
    /** Durable HealthKit batches are available; drain them again on launch. */
    craftHealthBackground: CustomEvent<{ type: string }>;
    craftResume: CraftResumeEvent;
    craftMemoryWarning: CustomEvent<Record<string, never>>;
    craftSilentPush: CraftBackgroundWorkEvent;
    craftBackgroundRefresh: CraftBackgroundWorkEvent;
    craftRefresh: CustomEvent<Record<string, never>>;
  }
}

/**
 * A button in the screen's navigation bar (`leftButtons`, `rightButtons`).
 * `id` identifies it in the `navButton` event; a button without one is
 * dropped. A button needs a `symbol` or a `title` to be drawn at all.
 */
export interface CraftNavigationButton {
  /** Sent back as the `navButton` event's `id` when the button is tapped. */
  id: string;
  title?: string;
  /** An SF Symbol name. Android maps the common ones onto its own icons. */
  symbol?: string;
  /** Defaults to `title`, then to `id`. */
  accessibilityLabel?: string;
  /**
   * `neutral` draws in the label colour rather than the app accent.
   * `accent` and `account` are **iOS only**: a round account button that can
   * carry `image` and a badge. Android draws every variant as a bar button.
   */
  variant?: 'neutral' | 'accent' | 'account';
  /** A hex colour that overrides the variant's tint. */
  color?: string;
  /** A count. Zero or absent draws none. */
  badge?: number;
  /** `dot` draws a mark rather than the number. */
  badgeStyle?: 'dot' | 'count';
  /**
   * **iOS only.** An `https` picture drawn round, as iOS draws an account
   * button. The symbol or title shows until it has loaded, and stays if it
   * cannot be.
   */
  image?: string;
}

/**
 * Changes to this screen's own entry in the tab bar (`tabItem`). Only the
 * keys given change; `null` clears one back to the tab's declared value.
 */
export interface CraftTabItemOptions {
  /** Which tab to change. A tab that is not in the bar is ignored. */
  id: string;
  /** Up to 40 characters; `null` restores the declared title. */
  title?: string | null;
  symbol?: string | null;
  /** The symbol drawn while this tab is the selected one. */
  selectedSymbol?: string | null;
  /** Up to 8 characters drawn in place of the symbol. */
  iconText?: string | null;
  /** A hex colour for the icon. */
  iconTint?: string | null;
  selectedIconTint?: string | null;
  /** Draw attention to the icon until something else changes it. */
  iconPulse?: boolean;
  selectedIconPulse?: boolean | null;
  accessibilityLabel?: string | null;
}

/**
 * An extra entry beside the tabs (`tabAccessory`), for a destination that is
 * not one of the app's tabs — a conversation, a live session. `path` must be
 * absolute and single-slashed, and a `title` is required; anything else is
 * ignored and takes the accessory off.
 *
 * A screen that has not mentioned the key leaves the accessory as it is. Pass
 * `null` to take it off.
 */
export interface CraftTabAccessory {
  path: string;
  title: string;
  symbol?: string;
  /** Up to 8 characters. */
  badge?: string;
  accessibilityLabel?: string;
  /**
   * What VoiceOver and TalkBack read after the label, instead of the badge.
   * For a label that already says the count ("Add, 3 unread messages"); `''`
   * reads nothing. Omitted, the badge is read.
   */
  accessibilityValue?: string;
  /** Draw the symbol without the title. */
  iconOnly?: boolean;
  /**
   * Where the actions sit.
   * - `'vertical'` or `'horizontal'`: one shared capsule above the trailing
   *   end of the tab bar, the companions and then this action.
   * - `'beside'`: this action alone (companions are not drawn), a round
   *   button in the tab bar's own row at its trailing end, as tall as the bar
   *   and of its material. The bar narrows to make room. Content needs only
   *   the bar's own inset: `craftFloatingActionsLayout` reports the button's
   *   frame with a height of 0.
   * - Omitted: separate floating buttons.
   */
  layout?: 'vertical' | 'horizontal' | 'beside';
  /**
   * Up to twelve destinations. With a menu, a tap opens it, from the button,
   * instead of opening `path`; the badge still shows on the button.
   */
  menu?: readonly CraftTabMenuItem[];
  /** Up to two further destinations drawn beside it, icon-only. */
  companions?: readonly CraftTabAccessoryCompanion[];
  /**
   * `'cover'`: a tap opens `path` over everything (the tab bar and these
   * actions included), sliding up, first in a navigation stack of its own
   * with a close button. Paths opened from it push inside it; Back from its
   * first screen closes it. Omitted, the path is pushed as before.
   */
  presentation?: 'cover';
}

export interface CraftTabAccessoryCompanion {
  path: string;
  title: string;
  symbol?: string;
  accessibilityLabel?: string;
  /** As on the accessory: `'cover'` opens `path` over everything. */
  presentation?: 'cover';
  /** Up to twelve destinations; a tap opens them instead of `path`. */
  menu?: readonly CraftTabMenuItem[];
}

/** One choice in a tab accessory's menu. */
export interface CraftTabMenuItem {
  /** Absolute and single-slashed; a choice without one is left out. */
  path: string;
  title: string;
  symbol?: string;
  /**
   * What TalkBack reads instead of the title, and VoiceOver in the web shell.
   * In the iOS native shell VoiceOver reads the title and then the badge: a
   * UIKit menu item has no accessibility label of its own.
   */
  accessibilityLabel?: string;
  /** Up to 8 characters beside the title: an unread count, say. */
  badge?: string;
  /** `'cover'` opens `path` over everything, as the accessory's own can. */
  presentation?: 'cover';
}

/**
 * `craft.navigation.setOptions` — this screen's bar and tab bar. Every key is
 * optional and only the keys given change.
 */
export interface CraftNavigationOptions {
  title?: string;
  /** A hex colour for the title. */
  titleColor?: string;
  /** Draw the title large, collapsing as the screen scrolls. */
  largeTitle?: boolean;
  /** Take the navigation bar away entirely for this screen. */
  hidden?: boolean;
  /** The screen's own colour, under the status bar and home indicator too. */
  backgroundColor?: string;
  leftButtons?: readonly CraftNavigationButton[];
  rightButtons?: readonly CraftNavigationButton[];
  tabItem?: CraftTabItemOptions;
  tabAccessory?: CraftTabAccessory | null;
  /** Take the app's tab bar away while this screen shows. */
  tabBarHidden?: boolean;
  /**
   * Take the tab bar away only once this screen has something pushed on top
   * of it — UIKit's `hidesBottomBarWhenPushed` idiom. Both hosts read the
   * screen's own depth in its stack: zero keeps the bar, deeper takes it away.
   */
  tabBarHiddenWhenPushed?: boolean;
  /** Whether the shell's horizontal tab-switch gesture may begin here. */
  tabSwipeEnabled?: boolean;
  /**
   * **iOS only.** The back button's own title on the screen pushed from here.
   */
  backTitle?: string | null;
  /**
   * What this screen's Back is drawn with, in place of the chevron: `{ symbol:
   * 'xmark', accessibilityLabel: 'Close' }` for a screen that closes rather
   * than goes back. It is still the bar's back button: it shows only where
   * Back would, a tap does what `navigation.back()` does, and the back-swipe
   * is unchanged. `null` restores the chevron.
   *
   * `symbol` is an SF Symbol name. Android draws the app's own icon for it,
   * or its close mark for an `xmark`; a symbol a host has nothing for leaves
   * the chevron. `accessibilityLabel` defaults to "Close" for an `xmark` and
   * to "Back" otherwise.
   */
  backButton?: {
    symbol: string;
    accessibilityLabel?: string;
    /** `'neutral'` draws it in the label colour instead of the bar's tint, as on a header button. */
    variant?: 'neutral';
    /** A hex colour for the symbol; wins over `variant`. */
    color?: string;
  } | null;
  /**
   * **iOS only.** Whether a back-swipe may leave this screen at all, the
   * screen edge's included. A screen that steps through its own pages with a
   * Back of its own would otherwise lose its place to a stray swipe.
   */
  swipeBack?: boolean;
  /**
   * **iOS only.** Whether iOS 26's content-wide back-swipe may begin here.
   * Setting it false leaves the 32-point edge gesture.
   */
  contentSwipeBack?: boolean;
  /**
   * **iOS only.** Fill the navigation bar with the screen's own background
   * colour instead of UIKit's material.
   */
  navigationBarSolid?: boolean;
  /**
   * **iOS only.** What is drawn behind the clock and the bar's buttons while
   * content scrolls under them, on a screen that runs edge to edge (a large
   * title, or a scroll view first) without `navigationBarSolid`.
   * - `'system'` (the default): iOS's own scroll edge effect.
   * - `'fade'`: a blur band, dark in dark mode and light in light mode, from
   *   the top of the screen to 12 points below the bar's buttons, fading out
   *   downward. It is not there at rest; it fades in as content scrolls under
   *   it, fully by 24 points.
   * - `'none'`: nothing.
   * Android's header bar is opaque, so it has nothing to do there.
   */
  topEdge?: 'fade' | 'system' | 'none';
  /**
   * Start the screen's content at the top of the window, behind the status
   * bar and the (transparent) bar, for a hero photo. The bar's buttons stay;
   * the bottom inset for the tab bar is kept. iOS: the leading scroll view's
   * top inset is dropped, and its edge effect (or `topEdge: 'fade'`) waits
   * until content scrolls under the bar. Android: the bar is drawn over the
   * content. Both send `craftNavigationBarInset` with `{ height }` (status
   * bar plus bar, in points/dp) so a hero can size its top shade.
   */
  contentUnderBar?: boolean;
  /**
   * **iOS only.** Lay the screen out across the whole view, under the status
   * bar and the home indicator, instead of inside the safe area. For an
   * immersive screen whose own background should reach every edge; wrap its
   * controls in a `SafeAreaView` to keep them clear of the insets.
   */
  edgeToEdge?: boolean;
  /**
   * Keep this screen in its stack while set, for example while it uploads,
   * which leaving would cancel. Back, a back-swipe, a tab tapped again,
   * `popToRoot()`, a replace, and an open that would pop past it or close
   * its cover are refused. The screen hears `REMOVE_BLOCKED { id, action }`
   * instead and can carry the latest one through with
   * `craft.navigation.proceed(id)`. iOS and Android.
   */
  preventRemove?: boolean;
}

/**
 * One stage in a multi-stage `craft.animation.next({ keyframes })` sequence (#664).
 */
export interface CraftAnimationKeyframe {
  /** Normalized progress in `0..1`. Omitted offsets distribute evenly. */
  offset?: number;
  scale?: number;
  scaleX?: number;
  scaleY?: number;
  translateX?: number;
  translateY?: number;
  rotate?: number | string;
  rotateZ?: number | string;
  rotateX?: number | string;
  rotateY?: number | string;
  opacity?: number;
  cornerRadius?: number;
  borderRadius?: number;
  /** Target SVG `strokeDashoffset` at this keyframe stage. */
  strokeDashoffset?: number;
}

/**
 * Options for `craft.animation.next(options)` (#664).
 */
export interface CraftAnimationNextOptions {
  /** Duration in seconds (clamped to `0.1..1`, default `0.35`). */
  duration?: number;
  /** Timing curve (`'spring'` default, `'easeInOut'`, or `'linear'`). */
  curve?: 'spring' | 'easeInOut' | 'linear';
  /** Spring overshoot factor in `0..0.5` (default `0`). */
  bounce?: number;
  /** Optional target view (`testID` / `accessibilityIdentifier` / `transitionID`) for in-place keyframes. */
  target?: string;
  /** Alias for `target`. */
  testID?: string;
  /** Alias for `target`. */
  transitionID?: string;
  /** Multi-stage UI-thread keyframes (`>= 2`, up to 32 stages). */
  keyframes?: readonly CraftAnimationKeyframe[];
}

/**
 * One keyframe of a `craft.animation.play(timeline)` track. Values between two
 * keyframes are linear; two keyframes at one `offset` are a jump.
 */
export interface CraftAnimationTimelineKeyframe extends Omit<CraftAnimationKeyframe, 'strokeDashoffset'> {
  backgroundColor?: string;
}

/**
 * What `craft.animation.play(timeline)` plays: up to 128 tracks of 2 to 256 keyframes.
 */
export interface CraftAnimationTimeline {
  /** Duration in seconds, up to `30`. */
  duration: number;
  tracks: ReadonlyArray<{
    /** The view's `testID` or `transitionID`. */
    target: string;
    keyframes: readonly CraftAnimationTimelineKeyframe[];
  }>;
}

export interface CraftKeystrokeModifiers {
  cmd?: boolean;
  ctrl?: boolean;
  alt?: boolean;
  shift?: boolean;
}

export interface CraftKeystrokeEvent {
  key: string;
  keyCode?: number;
  modifiers?: CraftKeystrokeModifiers;
  synthetic?: boolean;
  secureInput?: boolean;
  timestamp?: number;
}

export interface CraftKeystrokeTapStartResult {
  ok: boolean;
  active?: boolean;
  reason?: string;
}

export interface CraftKeystrokeTapStatus {
  active: boolean;
  available?: boolean;
  sandboxed?: boolean;
  accessibilityGranted?: boolean;
  inputMonitoringGranted?: boolean;
  secureInput?: boolean;
}

export interface CraftKeystrokeTapBridge {
  start(): Promise<CraftKeystrokeTapStartResult>;
  stop(): Promise<void>;
  status(): Promise<CraftKeystrokeTapStatus>;
  onKeystroke(callback: (event: CraftKeystrokeEvent) => void): () => void;
}

export {};
