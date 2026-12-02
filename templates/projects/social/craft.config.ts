import type { CraftAppConfig } from 'craft-native'

const config: CraftAppConfig & {
  name: string
  version: string
  identifier: string
  entry: string
  capabilities: Record<string, boolean>
} = {
  name: '{{appName}}',
  version: '0.1.0',
  identifier: '{{bundleId}}',

  window: {
    title: '{{appName}}',
    width: 400,
    height: 800,
    resizable: true,
    devTools: false,
  },

  entry: './index.html',
  capabilities: {
    db: true,
  },

  ios: {
    bundleId: '{{bundleId}}',
    appName: '{{appName}}',
    version: '0.1.0',
    buildNumber: '1',
    minimumOSVersion: '15.0',
    deviceFamily: [1, 2],
    orientations: ['portrait'],
    capabilities: {},
  },

  android: {
    packageName: '{{packageName}}',
    appName: '{{appName}}',
    versionCode: 1,
    versionName: '0.1.0',
    minSdkVersion: 24,
    targetSdkVersion: 34,
    compileSdkVersion: 34,
    permissions: ['INTERNET'],
    features: [],
  },

  macos: {
    bundleId: '{{bundleId}}',
    appName: '{{appName}}',
    version: '0.1.0',
    buildNumber: '1',
    minimumOSVersion: '12.0',
    category: 'social-networking',
    sandbox: true,
    entitlements: {},
  },

  windows: {
    appId: '{{packageName}}',
    appName: '{{appName}}',
    publisher: 'CN=Craft',
    publisherDisplayName: 'Craft',
    version: '0.1.0.0',
  },
}

export default config
