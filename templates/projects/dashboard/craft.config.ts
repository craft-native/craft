import type { CraftAppConfig } from 'craft-native'

const config: CraftAppConfig & {
  name: string
  version: string
  identifier: string
  entry: string
  capabilities: Record<string, boolean>
} = {
  name: '{{APP_NAME}}',
  version: '1.0.0',
  identifier: '{{BUNDLE_ID}}',

  window: {
    title: '{{APP_NAME}}',
    width: 1280,
    height: 800,
    resizable: true,
    devTools: false,
  },

  entry: './index.html',
  capabilities: {},

  macos: {
    bundleId: '{{BUNDLE_ID}}',
    appName: '{{APP_NAME}}',
    version: '1.0.0',
    buildNumber: '1',
    minimumOSVersion: '12.0',
    category: 'business',
    sandbox: true,
    entitlements: {},
    infoPlist: {},
  },

  windows: {
    appId: '{{APP_NAME}}',
    appName: '{{APP_NAME}}',
    publisher: 'CN={{AUTHOR}}',
    publisherDisplayName: '{{AUTHOR}}',
    version: '1.0.0.0',
  },
}

export default config
