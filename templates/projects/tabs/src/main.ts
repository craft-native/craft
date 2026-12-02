/**
 * {{APP_NAME}} - Tab-based Navigation Template
 */

import { device, haptics } from 'craft-native/client'

const SVG_NS = 'http://www.w3.org/2000/svg'

interface Tab {
  id: string
  label: string
  pathD: string
}

const tabs: Tab[] = [
  { id: 'home', label: 'Home', pathD: 'M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6' },
  { id: 'search', label: 'Search', pathD: 'M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z' },
  { id: 'favorites', label: 'Favorites', pathD: 'M4.318 6.318a4.5 4.5 0 000 6.364L12 20.364l7.682-7.682a4.5 4.5 0 00-6.364-6.364L12 7.636l-1.318-1.318a4.5 4.5 0 00-6.364 0z' },
  { id: 'profile', label: 'Profile', pathD: 'M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z' },
]

let activeTab = 'home'

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className?: string,
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag)
  if (className) node.className = className
  if (text !== undefined) node.textContent = text
  return node
}

function createIcon(pathD: string): SVGSVGElement {
  const svg = document.createElementNS(SVG_NS, 'svg')
  svg.setAttribute('fill', 'none')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('stroke', 'currentColor')
  svg.setAttribute('stroke-width', '2')
  const path = document.createElementNS(SVG_NS, 'path')
  path.setAttribute('d', pathD)
  svg.appendChild(path)
  return svg
}

function switchTab(tabId: string): void {
  if (activeTab === tabId) return

  activeTab = tabId

  if (device.isMobile()) {
    void haptics.impact('light')
  }

  document.querySelectorAll('.tab-item').forEach((item) => {
    item.classList.toggle('active', item.getAttribute('data-tab') === tabId)
  })

  document.querySelectorAll('.tab-content').forEach((content) => {
    content.classList.toggle('active', content.id === `tab-${tabId}`)
  })

  const tab = tabs.find(t => t.id === tabId)
  const heading = document.querySelector('.header h1')
  if (heading) heading.textContent = tab?.label || ''
}

function buildListItem(title: string, options: { icon?: string; subtitle?: string; chevron?: boolean } = {}): HTMLElement {
  const row = el('div', 'list-item')
  if (options.icon) {
    row.appendChild(el('div', 'list-item-icon', options.icon))
  }
  const content = el('div', 'list-item-content')
  content.appendChild(el('div', 'list-item-title', title))
  if (options.subtitle) {
    content.appendChild(el('div', 'list-item-subtitle', options.subtitle))
  }
  row.appendChild(content)
  if (options.chevron) {
    row.appendChild(el('span', 'list-item-chevron', '→'))
  }
  return row
}

function renderHome(): DocumentFragment {
  const frag = document.createDocumentFragment()

  const welcome = el('div', 'card')
  welcome.append(
    el('h3', undefined, 'Welcome to {{APP_NAME}}'),
    el('p', undefined, 'This is a tab-based navigation template built with Craft.'),
  )

  const recent = el('div', 'card')
  recent.append(
    el('h3', undefined, 'Recent Activity'),
    buildListItem('New feature added', { icon: '📱', subtitle: '2 hours ago' }),
    buildListItem('UI update deployed', { icon: '🎨', subtitle: 'Yesterday' }),
  )

  frag.append(welcome, recent)
  return frag
}

function renderSearch(): DocumentFragment {
  const frag = document.createDocumentFragment()
  const bar = el('div', 'search-bar')
  const input = el('input', 'search-input')
  input.type = 'search'
  input.placeholder = 'Search...'
  bar.appendChild(input)

  frag.append(bar, el('p', 'search-empty', 'Search for something...'))
  return frag
}

function renderFavorites(): DocumentFragment {
  const frag = document.createDocumentFragment()
  const card = el('div', 'card')
  card.append(
    el('h3', undefined, 'Your Favorites'),
    el('p', undefined, 'Items you\'ve marked as favorite will appear here.'),
  )
  frag.appendChild(card)
  return frag
}

function renderProfile(): DocumentFragment {
  const frag = document.createDocumentFragment()
  const header = el('div', 'profile-header')
  header.append(
    el('div', 'profile-avatar', '👤'),
    el('h2', 'profile-name', 'User Name'),
    el('p', 'profile-email', 'user@example.com'),
  )

  const card = el('div', 'card')
  card.append(
    buildListItem('Settings', { chevron: true }),
    buildListItem('Help & Support', { chevron: true }),
    buildListItem('About', { chevron: true }),
  )

  frag.append(header, card)
  return frag
}

function init(): void {
  const app = document.getElementById('app')
  if (!app) return

  const header = el('header', 'header')
  header.appendChild(el('h1', undefined, 'Home'))

  const main = el('main', 'content')
  const tabPanels: Array<{ id: string; render: () => DocumentFragment }> = [
    { id: 'home', render: renderHome },
    { id: 'search', render: renderSearch },
    { id: 'favorites', render: renderFavorites },
    { id: 'profile', render: renderProfile },
  ]
  for (const panel of tabPanels) {
    const container = el('div', `tab-content${panel.id === activeTab ? ' active' : ''}`)
    container.id = `tab-${panel.id}`
    container.appendChild(panel.render())
    main.appendChild(container)
  }

  const nav = el('nav', 'tab-bar')
  for (const tab of tabs) {
    const btn = el('button', `tab-item${tab.id === activeTab ? ' active' : ''}`)
    btn.type = 'button'
    btn.setAttribute('data-tab', tab.id)
    btn.append(createIcon(tab.pathD), el('span', undefined, tab.label))
    btn.addEventListener('click', () => switchTab(tab.id))
    nav.appendChild(btn)
  }

  app.replaceChildren(header, main, nav)
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', init)
}
else {
  init()
}
