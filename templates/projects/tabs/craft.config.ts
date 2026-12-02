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
    width: 400,
    height: 700,
    resizable: true,
    devTools: false,
  },

  entry: './index.html',
  capabilities: {},

  ios: {
    bundleId: '{{BUNDLE_ID}}',
    appName: '{{APP_NAME}}',
    version: '1.0.0',
    buildNumber: '1',
    minimumOSVersion: '15.0',
    deviceFamily: [1, 2],
    orientations: ['portrait', 'landscapeLeft', 'landscapeRight'],
    capabilities: {},
    infoPlist: {},
  },

  android: {
    packageName: '{{BUNDLE_ID}}',
    appName: '{{APP_NAME}}',
    versionCode: 1,
    versionName: '1.0.0',
    minSdkVersion: 24,
    targetSdkVersion: 34,
    compileSdkVersion: 34,
    permissions: [],
    features: [],
  },
}

export default config
