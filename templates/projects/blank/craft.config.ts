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
    width: 800,
    height: 600,
    resizable: true,
    devTools: false,
  },

  entry: './index.html',
  capabilities: {},
}

export default config
