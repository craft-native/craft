/**
 * {{APP_NAME}} - Drawer Navigation Template
 */

import { device, haptics } from 'craft-native/client'

const SVG_NS = 'http://www.w3.org/2000/svg'

interface MenuIcon {
  paths?: string[]
  circleFill?: string
}

interface MenuItem {
  id: string
  label: string
  icon: MenuIcon
  badge?: string
}

interface MenuSection {
  title?: string
  items: MenuItem[]
}

const menuSections: MenuSection[] = [
  {
    items: [
      { id: 'home', label: 'Home', icon: { paths: ['M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6'] } },
      { id: 'inbox', label: 'Inbox', icon: { paths: ['M20 13V6a2 2 0 00-2-2H6a2 2 0 00-2 2v7m16 0v5a2 2 0 01-2 2H6a2 2 0 01-2-2v-5m16 0h-2.586a1 1 0 00-.707.293l-2.414 2.414a1 1 0 01-.707.293h-3.172a1 1 0 01-.707-.293l-2.414-2.414A1 1 0 006.586 13H4'] }, badge: '3' },
      { id: 'starred', label: 'Starred', icon: { paths: ['M11.049 2.927c.3-.921 1.603-.921 1.902 0l1.519 4.674a1 1 0 00.95.69h4.915c.969 0 1.371 1.24.588 1.81l-3.976 2.888a1 1 0 00-.363 1.118l1.518 4.674c.3.922-.755 1.688-1.538 1.118l-3.976-2.888a1 1 0 00-1.176 0l-3.976 2.888c-.783.57-1.838-.197-1.538-1.118l1.518-4.674a1 1 0 00-.363-1.118l-3.976-2.888c-.784-.57-.38-1.81.588-1.81h4.914a1 1 0 00.951-.69l1.519-4.674z'] } },
      { id: 'archive', label: 'Archive', icon: { paths: ['M5 8h14M5 8a2 2 0 110-4h14a2 2 0 110 4M5 8v10a2 2 0 002 2h10a2 2 0 002-2V8m-9 4h4'] } },
    ],
  },
  {
    title: 'Labels',
    items: [
      { id: 'personal', label: 'Personal', icon: { circleFill: '#4CAF50' } },
      { id: 'work', label: 'Work', icon: { circleFill: '#2196F3' } },
      { id: 'projects', label: 'Projects', icon: { circleFill: '#FF9800' } },
    ],
  },
  {
    items: [
      {
        id: 'settings',
        label: 'Settings',
        icon: {
          paths: [
            'M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z',
            'M15 12a3 3 0 11-6 0 3 3 0 016 0z',
          ],
        },
      },
      { id: 'help', label: 'Help & Feedback', icon: { paths: ['M8.228 9c.549-1.165 2.03-2 3.772-2 2.21 0 4 1.343 4 3 0 1.4-1.278 2.575-3.006 2.907-.542.104-.994.54-.994 1.093m0 3h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z'] } },
    ],
  },
]

let activePage = 'home'
let isDrawerOpen = false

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

function createIcon(icon: MenuIcon): SVGSVGElement {
  const svg = document.createElementNS(SVG_NS, 'svg')
  svg.setAttribute('fill', 'none')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('stroke', 'currentColor')
  svg.setAttribute('stroke-width', '2')
  if (icon.circleFill) {
    const circle = document.createElementNS(SVG_NS, 'circle')
    circle.setAttribute('cx', '12')
    circle.setAttribute('cy', '12')
    circle.setAttribute('r', '10')
    circle.setAttribute('fill', icon.circleFill)
    circle.setAttribute('stroke', 'none')
    svg.appendChild(circle)
  }
  for (const d of icon.paths ?? []) {
    const path = document.createElementNS(SVG_NS, 'path')
    path.setAttribute('d', d)
    svg.appendChild(path)
  }
  return svg
}

function toggleDrawer(): void {
  isDrawerOpen = !isDrawerOpen

  if (device.isMobile()) {
    void haptics.impact('light')
  }

  document.querySelector('.drawer')?.classList.toggle('open', isDrawerOpen)
  document.querySelector('.drawer-overlay')?.classList.toggle('open', isDrawerOpen)
  document.body.classList.toggle('drawer-open', isDrawerOpen)
}

function closeDrawer(): void {
  if (!isDrawerOpen) return
  isDrawerOpen = false
  document.querySelector('.drawer')?.classList.remove('open')
  document.querySelector('.drawer-overlay')?.classList.remove('open')
  document.body.classList.remove('drawer-open')
}

function navigateTo(pageId: string): void {
  if (activePage === pageId) {
    closeDrawer()
    return
  }

  activePage = pageId

  if (device.isMobile()) {
    void haptics.selection()
  }

  document.querySelectorAll('.drawer-item').forEach((item) => {
    item.classList.toggle('active', item.getAttribute('data-page') === pageId)
  })

  document.querySelectorAll('.page').forEach((page) => {
    page.classList.toggle('active', page.id === `page-${pageId}`)
  })

  const menuItem = menuSections.flatMap(s => s.items).find(item => item.id === pageId)
  const headerTitle = document.querySelector('.header h1')
  if (headerTitle && menuItem) {
    headerTitle.textContent = menuItem.label
  }

  closeDrawer()
}

function buildListItem(icon: string, title: string, subtitle: string, action?: string): HTMLElement {
  const row = el('div', 'list-item')
  const content = el('div', 'list-item-content')
  content.append(el('div', 'list-item-title', title), el('div', 'list-item-subtitle', subtitle))
  row.append(el('div', 'list-item-icon', icon), content)
  if (action) row.appendChild(el('span', 'list-item-action', action))
  return row
}

function buildEmptyState(icon: string, title: string, text: string): HTMLElement {
  const container = el('div', 'empty-state')
  container.append(
    el('div', 'empty-state-icon', icon),
    el('div', 'empty-state-title', title),
    el('div', 'empty-state-text', text),
  )
  return container
}

function renderHomePage(): DocumentFragment {
  const frag = document.createDocumentFragment()
  const welcome = el('div', 'card')
  welcome.append(
    el('h3', undefined, 'Welcome to {{APP_NAME}}'),
    el('p', undefined, 'This is a drawer navigation template built with Craft. Tap the menu icon to open the navigation drawer.'),
  )
  const recent = el('div', 'card')
  recent.append(
    el('h3', undefined, 'Recent Items'),
    buildListItem('📄', 'Project Proposal', 'Modified 2 hours ago', '→'),
    buildListItem('📊', 'Q4 Report', 'Modified yesterday', '→'),
    buildListItem('📝', 'Meeting Notes', 'Modified 3 days ago', '→'),
  )
  frag.append(welcome, recent)
  return frag
}

function renderInboxPage(): DocumentFragment {
  const frag = document.createDocumentFragment()
  const card = el('div', 'card')
  card.append(
    buildListItem('👤', 'New message from Alex', 'Hey! Just wanted to check in about the project...'),
    buildListItem('🔔', 'System notification', 'Your backup completed successfully'),
    buildListItem('📅', 'Meeting reminder', 'Team standup in 30 minutes'),
  )
  frag.appendChild(card)
  return frag
}

function renderSettingsPage(): DocumentFragment {
  const frag = document.createDocumentFragment()
  const togglesList = el('div', 'settings-list')
  const toggleRows: Array<{ label: string; setting: string; on: boolean }> = [
    { label: 'Notifications', setting: 'notifications', on: true },
    { label: 'Dark Mode', setting: 'darkmode', on: false },
    { label: 'Auto-sync', setting: 'autosync', on: true },
  ]
  for (const row of toggleRows) {
    const item = el('div', 'settings-item')
    const toggle = el('div', row.on ? 'toggle on' : 'toggle')
    toggle.setAttribute('data-setting', row.setting)
    toggle.addEventListener('click', () => {
      toggle.classList.toggle('on')
      if (device.isMobile()) {
        void haptics.impact('light')
      }
    })
    item.append(el('span', 'settings-item-label', row.label), toggle)
    togglesList.appendChild(item)
  }

  const infoList = el('div', 'settings-list')
  for (const [label, value] of [['Account', 'user@example.com →'], ['Storage', '2.4 GB used →'], ['Privacy', '→']]) {
    const item = el('div', 'settings-item')
    item.append(el('span', 'settings-item-label', label), el('span', 'settings-item-value', value))
    infoList.appendChild(item)
  }

  frag.append(togglesList, infoList)
  return frag
}

function renderHelpPage(): DocumentFragment {
  const frag = document.createDocumentFragment()
  const gettingStarted = el('div', 'card')
  gettingStarted.append(
    el('h3', undefined, 'Getting Started'),
    el('p', undefined, 'This template demonstrates drawer navigation, commonly used in mobile apps. Swipe from the left edge or tap the menu button to open the drawer.'),
  )
  const support = el('div', 'card')
  support.append(
    el('h3', undefined, 'Contact Support'),
    el('p', undefined, 'Have questions or feedback? We\'d love to hear from you.'),
    buildListItem('📧', 'Email Support', 'support@example.com'),
    buildListItem('💬', 'Live Chat', 'Available 9am - 5pm EST'),
  )
  frag.append(gettingStarted, support)
  return frag
}

function renderPageContent(pageId: string): Node {
  switch (pageId) {
    case 'home': return renderHomePage()
    case 'inbox': return renderInboxPage()
    case 'starred': return buildEmptyState('⭐', 'No starred items', 'Items you star will appear here for quick access.')
    case 'archive': return buildEmptyState('📦', 'Archive is empty', 'Archived items will be stored here.')
    case 'personal': return buildEmptyState('🏷️', 'No Personal items', 'Items labeled as Personal will appear here.')
    case 'work': return buildEmptyState('🏷️', 'No Work items', 'Items labeled as Work will appear here.')
    case 'projects': return buildEmptyState('🏷️', 'No Projects items', 'Items labeled as Projects will appear here.')
    case 'settings': return renderSettingsPage()
    case 'help': return renderHelpPage()
    default: return document.createDocumentFragment()
  }
}

function init(): void {
  const app = document.getElementById('app')
  if (!app) return

  const allPages = menuSections.flatMap(s => s.items).map(item => item.id)

  const overlay = el('div', 'drawer-overlay')
  overlay.addEventListener('click', closeDrawer)

  const drawer = el('aside', 'drawer')
  const drawerHeader = el('div', 'drawer-header')
  drawerHeader.append(
    el('div', 'drawer-header-avatar', '👤'),
    el('div', 'drawer-header-title', 'User Name'),
    el('div', 'drawer-header-subtitle', 'user@example.com'),
  )

  const drawerNav = el('nav', 'drawer-content')
  menuSections.forEach((section, index) => {
    if (index > 0) drawerNav.appendChild(el('div', 'drawer-divider'))
    const secEl = el('div', 'drawer-section')
    if (section.title) secEl.appendChild(el('div', 'drawer-section-title', section.title))
    for (const item of section.items) {
      const btn = el('button', `drawer-item${item.id === activePage ? ' active' : ''}`)
      btn.type = 'button'
      btn.setAttribute('data-page', item.id)
      btn.append(createIcon(item.icon), el('span', 'drawer-item-label', item.label))
      if (item.badge) btn.appendChild(el('span', 'drawer-item-badge', item.badge))
      btn.addEventListener('click', () => navigateTo(item.id))
      secEl.appendChild(btn)
    }
    drawerNav.appendChild(secEl)
  })

  const drawerFooter = el('div', 'drawer-footer')
  drawerFooter.appendChild(el('div', 'drawer-footer-version', '{{APP_NAME}} v1.0.0'))
  drawer.append(drawerHeader, drawerNav, drawerFooter)

  const header = el('header', 'header')
  const menuBtn = el('button', 'header-menu-btn')
  menuBtn.type = 'button'
  menuBtn.setAttribute('aria-label', 'Open menu')
  menuBtn.appendChild(createIcon({ paths: ['M4 6h16M4 12h16M4 18h16'] }))
  menuBtn.addEventListener('click', toggleDrawer)

  const searchBtn = el('button', 'header-action')
  searchBtn.type = 'button'
  searchBtn.setAttribute('aria-label', 'Search')
  searchBtn.appendChild(createIcon({ paths: ['M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z'] }))

  header.append(menuBtn, el('h1', undefined, 'Home'), searchBtn)

  const main = el('main', 'content')
  for (const pageId of allPages) {
    const pageEl = el('div', `page${pageId === activePage ? ' active' : ''}`)
    pageEl.id = `page-${pageId}`
    pageEl.appendChild(renderPageContent(pageId))
    main.appendChild(pageEl)
  }

  const fab = el('button', 'fab')
  fab.type = 'button'
  fab.setAttribute('aria-label', 'Add new')
  fab.appendChild(createIcon({ paths: ['M12 4v16m8-8H4'] }))
  fab.addEventListener('click', () => {
    if (device.isMobile()) {
      void haptics.impact('medium')
    }
    alert('Add new item')
  })

  app.replaceChildren(overlay, drawer, header, main, fab)

  let touchStartX = 0
  let touchStartY = 0

  document.addEventListener('touchstart', (e) => {
    touchStartX = e.touches[0].clientX
    touchStartY = e.touches[0].clientY
  }, { passive: true })

  document.addEventListener('touchend', (e) => {
    const touchEndX = e.changedTouches[0].clientX
    const touchEndY = e.changedTouches[0].clientY
    const deltaX = touchEndX - touchStartX
    const deltaY = Math.abs(touchEndY - touchStartY)

    if (touchStartX < 30 && deltaX > 50 && deltaY < 50 && !isDrawerOpen) {
      toggleDrawer()
    }
    else if (isDrawerOpen && deltaX < -50 && deltaY < 50) {
      closeDrawer()
    }
  }, { passive: true })

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && isDrawerOpen) {
      closeDrawer()
    }
  })
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', init)
}
else {
  init()
}
