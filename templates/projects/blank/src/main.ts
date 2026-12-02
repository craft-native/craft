/**
 * {{APP_NAME}} - Built with Craft
 */

import { runtime } from 'craft-native/client'

// Initialize app
function init(): void {
  const app = document.getElementById('app')
  if (!app) return

  const container = document.createElement('div')
  container.className = 'blank-container'

  const heading = document.createElement('h1')
  heading.className = 'blank-title'
  heading.textContent = '{{APP_NAME}}'

  const subtitle = document.createElement('p')
  subtitle.className = 'blank-subtitle'
  subtitle.textContent = 'Built with Craft'

  const platform = document.createElement('p')
  platform.className = 'blank-platform'
  platform.textContent = `Running on ${runtime.getHostPlatform()}`

  container.append(heading, subtitle, platform)
  app.replaceChildren(container)
}

// Start app
if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', init)
}
else {
  init()
}
