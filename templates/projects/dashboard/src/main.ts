/**
 * {{APP_NAME}} - Dashboard Template
 */

import { runtime } from 'craft-native/runtime'

const SVG_NS = 'http://www.w3.org/2000/svg'

interface NavItem {
  id: string
  label: string
  paths: string[]
}

interface StatCard {
  title: string
  value: string
  change: string
  positive: boolean
  icon: string
  tone: 'emerald' | 'indigo' | 'amber' | 'pink'
}

interface TableRow {
  id: string
  name: string
  email: string
  status: 'active' | 'pending' | 'inactive'
  date: string
}

const navItems: NavItem[] = [
  { id: 'dashboard', label: 'Dashboard', paths: ['M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6'] },
  { id: 'analytics', label: 'Analytics', paths: ['M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z'] },
  { id: 'users', label: 'Users', paths: ['M12 4.354a4 4 0 110 5.292M15 21H3v-1a6 6 0 0112 0v1zm0 0h6v-1a6 6 0 00-9-5.197M13 7a4 4 0 11-8 0 4 4 0 018 0z'] },
  {
    id: 'settings',
    label: 'Settings',
    paths: [
      'M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z',
      'M15 12a3 3 0 11-6 0 3 3 0 016 0z',
    ],
  },
]

const stats: StatCard[] = [
  { title: 'Total Revenue', value: '$45,231', change: '+20.1%', positive: true, icon: '💰', tone: 'emerald' },
  { title: 'Active Users', value: '2,350', change: '+15.3%', positive: true, icon: '👥', tone: 'indigo' },
  { title: 'Pending Orders', value: '12', change: '-4.5%', positive: false, icon: '📦', tone: 'amber' },
  { title: 'Conversion Rate', value: '3.2%', change: '+2.4%', positive: true, icon: '📈', tone: 'pink' },
]

const recentUsers: TableRow[] = [
  { id: '1', name: 'John Doe', email: 'john@example.com', status: 'active', date: '2024-01-15' },
  { id: '2', name: 'Jane Smith', email: 'jane@example.com', status: 'pending', date: '2024-01-14' },
  { id: '3', name: 'Bob Johnson', email: 'bob@example.com', status: 'active', date: '2024-01-13' },
  { id: '4', name: 'Alice Brown', email: 'alice@example.com', status: 'inactive', date: '2024-01-12' },
  { id: '5', name: 'Charlie Wilson', email: 'charlie@example.com', status: 'active', date: '2024-01-11' },
]

let activeNav = 'dashboard'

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

function createIcon(paths: string[]): SVGSVGElement {
  const svg = document.createElementNS(SVG_NS, 'svg')
  svg.setAttribute('fill', 'none')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('stroke', 'currentColor')
  svg.setAttribute('stroke-width', '2')
  for (const d of paths) {
    const path = document.createElementNS(SVG_NS, 'path')
    path.setAttribute('d', d)
    svg.appendChild(path)
  }
  return svg
}

function createStatusBadge(status: TableRow['status']): HTMLSpanElement {
  const classes: Record<TableRow['status'], string> = {
    active: 'badge badge-success',
    pending: 'badge badge-warning',
    inactive: 'badge badge-danger',
  }
  return el('span', classes[status] || 'badge', status)
}

function init(): void {
  const app = document.getElementById('app')
  if (!app) return
  app.dataset.platform = runtime.getHostPlatform()

  const layout = el('div', 'app-layout')

  const sidebar = el('aside', 'sidebar')
  const sidebarHeader = el('div', 'sidebar-header')
  sidebarHeader.appendChild(el('h1', undefined, '{{APP_NAME}}'))

  const nav = el('nav')
  for (const item of navItems) {
    const btn = el('button', `nav-item${item.id === activeNav ? ' active' : ''}`)
    btn.type = 'button'
    btn.setAttribute('data-nav', item.id)
    btn.append(createIcon(item.paths), el('span', undefined, item.label))
    btn.addEventListener('click', () => {
      activeNav = item.id
      document.querySelectorAll('.nav-item').forEach((i) => {
        i.classList.toggle('active', i.getAttribute('data-nav') === item.id)
      })
    })
    nav.appendChild(btn)
  }
  sidebar.append(sidebarHeader, nav)

  const main = el('main', 'main-content')
  const pageHeader = el('div', 'page-header')
  const addBtn = el('button', 'btn btn-primary')
  addBtn.type = 'button'
  addBtn.appendChild(el('span', undefined, '+ Add New'))
  pageHeader.append(el('h2', undefined, 'Dashboard'), addBtn)

  const statsGrid = el('div', 'stats-grid')
  for (const stat of stats) {
    const card = el('div', 'stat-card')
    const cardHeader = el('div', 'stat-card-header')
    cardHeader.append(
      el('span', 'stat-card-title', stat.title),
      el('div', `stat-card-icon stat-card-icon-${stat.tone}`, stat.icon),
    )
    card.append(
      cardHeader,
      el('div', 'stat-card-value', stat.value),
      el(
        'div',
        `stat-card-change ${stat.positive ? 'positive' : 'negative'}`,
        `${stat.positive ? '↑' : '↓'} ${stat.change} from last month`,
      ),
    )
    statsGrid.appendChild(card)
  }

  const usersCard = el('div', 'card')
  const usersHeader = el('div', 'card-header')
  const viewAllBtn = el('button', 'btn btn-primary', 'View All')
  viewAllBtn.type = 'button'
  usersHeader.append(el('span', 'card-title', 'Recent Users'), viewAllBtn)

  const usersBody = el('div', 'card-body card-body-flush')
  const table = el('table', 'table')
  const thead = el('thead')
  const headRow = el('tr')
  for (const heading of ['Name', 'Email', 'Status', 'Date']) {
    headRow.appendChild(el('th', undefined, heading))
  }
  thead.appendChild(headRow)

  const tbody = el('tbody')
  for (const user of recentUsers) {
    const tr = el('tr')
    const statusCell = el('td')
    statusCell.appendChild(createStatusBadge(user.status))
    tr.append(
      el('td', undefined, user.name),
      el('td', undefined, user.email),
      statusCell,
      el('td', undefined, user.date),
    )
    tbody.appendChild(tr)
  }

  table.append(thead, tbody)
  usersBody.appendChild(table)
  usersCard.append(usersHeader, usersBody)

  main.append(pageHeader, statsGrid, usersCard)
  layout.append(sidebar, main)
  app.replaceChildren(layout)
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', init)
}
else {
  init()
}
