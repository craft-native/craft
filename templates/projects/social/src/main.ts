/**
 * Social Template - {{appName}}
 * A cross-platform social app built with Craft
 */

import { db, device, haptics, share, win } from 'craft-native/client'

// Types
interface Post {
  id: string
  userId: string
  userName: string
  content: string
  likes: number
  comments: number
  isLiked: boolean
  createdAt: string
}

interface User {
  id: string
  name: string
  username: string
  followers: number
  following: number
}

type ViewName = 'feed' | 'create' | 'profile' | 'notifications'

// State
let posts: Post[] = []
let currentUser: User | null = null
let currentView: ViewName = 'feed'

// Initialize
async function init(): Promise<void> {
  await initDatabase()
  loadMockData()

  await win.setTitle('{{appName}}')
  await win.setSize(400, 800)

  render()
}

async function initDatabase(): Promise<void> {
  await db.execute(`
    CREATE TABLE IF NOT EXISTS posts (
      id TEXT PRIMARY KEY,
      content TEXT NOT NULL,
      createdAt TEXT NOT NULL
    )
  `)
}

function loadMockData(): void {
  currentUser = {
    id: 'user-1',
    name: 'You',
    username: 'you',
    followers: 100,
    following: 50,
  }

  posts = [
    { id: '1', userId: 'user-2', userName: 'John', content: 'Hello world! 👋', likes: 42, comments: 5, isLiked: false, createdAt: new Date(Date.now() - 3600000).toISOString() },
    { id: '2', userId: 'user-3', userName: 'Jane', content: 'Building something cool with Craft! 🚀', likes: 128, comments: 12, isLiked: true, createdAt: new Date(Date.now() - 7200000).toISOString() },
    { id: '3', userId: 'user-4', userName: 'Bob', content: 'Great day for coding ☀️', likes: 23, comments: 2, isLiked: false, createdAt: new Date(Date.now() - 86400000).toISOString() },
  ]
}

// Actions
function toggleLike(postId: string): void {
  const post = posts.find(p => p.id === postId)
  if (post) {
    post.isLiked = !post.isLiked
    post.likes += post.isLiked ? 1 : -1

    if (device.isMobile()) {
      void haptics.impact('light')
    }

    render()
  }
}

async function sharePost(postId: string): Promise<void> {
  const post = posts.find(p => p.id === postId)
  if (post) {
    await share.share({
      text: post.content,
      url: `https://example.com/post/${encodeURIComponent(postId)}`,
    })
  }
}

async function createPost(content: string): Promise<void> {
  if (!currentUser) return
  const post: Post = {
    id: Date.now().toString(),
    userId: currentUser.id,
    userName: currentUser.name,
    content,
    likes: 0,
    comments: 0,
    isLiked: false,
    createdAt: new Date().toISOString(),
  }

  posts.unshift(post)
  await db.execute('INSERT INTO posts (id, content, createdAt) VALUES (?, ?, ?)', [post.id, post.content, post.createdAt])

  if (device.isMobile()) {
    void haptics.notification('success')
  }

  navigate('feed')
}

// Navigation
function navigate(view: ViewName): void {
  currentView = view
  render()
}

// Utilities
function formatTime(timestamp: string): string {
  const diff = Date.now() - new Date(timestamp).getTime()
  if (diff < 60000) return 'now'
  if (diff < 3600000) return `${Math.floor(diff / 60000)}m`
  if (diff < 86400000) return `${Math.floor(diff / 3600000)}h`
  return `${Math.floor(diff / 86400000)}d`
}

// Render using safe DOM APIs (no innerHTML / inline handlers)
function render(): void {
  const app = document.getElementById('app')
  if (!app) return

  const root = document.createElement('div')
  root.className = 'app'

  const header = document.createElement('header')
  header.className = 'header'
  const heading = document.createElement('h1')
  heading.textContent = '{{appName}}'
  header.append(heading)

  const main = document.createElement('main')
  switch (currentView) {
    case 'feed':
      main.append(renderFeed())
      break
    case 'create':
      main.append(renderCreate())
      break
    case 'profile':
      main.append(renderProfile())
      break
    case 'notifications':
      main.append(renderNotifications())
      break
  }

  const nav = document.createElement('nav')
  nav.className = 'bottom-nav'
  const navEntries: Array<{ view: ViewName; label: string }> = [
    { view: 'feed', label: '🏠' },
    { view: 'create', label: '➕' },
    { view: 'notifications', label: '🔔' },
    { view: 'profile', label: '👤' },
  ]
  for (const entry of navEntries) {
    const btn = document.createElement('button')
    btn.type = 'button'
    btn.textContent = entry.label
    if (currentView === entry.view) btn.classList.add('active')
    btn.addEventListener('click', () => navigate(entry.view))
    nav.append(btn)
  }

  root.append(header, main, nav)
  app.replaceChildren(root)
}

function renderFeed(): HTMLElement {
  const feed = document.createElement('div')
  feed.className = 'feed'

  for (const post of posts) {
    const article = document.createElement('article')
    article.className = 'post'

    const postHeader = document.createElement('header')
    postHeader.className = 'post-header'

    const avatar = document.createElement('div')
    avatar.className = 'avatar'
    avatar.textContent = post.userName.charAt(0)

    const meta = document.createElement('div')
    meta.className = 'post-meta'

    const author = document.createElement('strong')
    author.textContent = post.userName

    const time = document.createElement('span')
    time.className = 'time'
    time.textContent = formatTime(post.createdAt)

    meta.append(author, time)
    postHeader.append(avatar, meta)

    const body = document.createElement('p')
    body.className = 'post-content'
    body.textContent = post.content

    const footer = document.createElement('footer')
    footer.className = 'post-actions'

    const likeBtn = document.createElement('button')
    likeBtn.type = 'button'
    if (post.isLiked) likeBtn.classList.add('liked')
    likeBtn.textContent = `${post.isLiked ? '❤️' : '🤍'} ${post.likes}`
    likeBtn.addEventListener('click', () => toggleLike(post.id))

    const commentBtn = document.createElement('button')
    commentBtn.type = 'button'
    commentBtn.textContent = `💬 ${post.comments}`

    const shareBtn = document.createElement('button')
    shareBtn.type = 'button'
    shareBtn.textContent = '🔄'
    shareBtn.addEventListener('click', () => {
      void sharePost(post.id)
    })

    footer.append(likeBtn, commentBtn, shareBtn)
    article.append(postHeader, body, footer)
    feed.append(article)
  }

  return feed
}

function renderCreate(): HTMLElement {
  const container = document.createElement('div')
  container.className = 'create-post'

  const header = document.createElement('div')
  header.className = 'create-header'

  const avatar = document.createElement('div')
  avatar.className = 'avatar'
  avatar.textContent = currentUser?.name.charAt(0) ?? ''

  const handle = document.createElement('span')
  handle.textContent = `@${currentUser?.username ?? ''}`

  header.append(avatar, handle)

  const textarea = document.createElement('textarea')
  textarea.id = 'post-content'
  textarea.placeholder = 'What\'s on your mind?'
  textarea.rows = 5

  const submitBtn = document.createElement('button')
  submitBtn.type = 'button'
  submitBtn.textContent = 'Post'
  submitBtn.addEventListener('click', () => {
    const content = textarea.value.trim()
    if (content) {
      void createPost(content)
    }
  })

  container.append(header, textarea, submitBtn)
  return container
}

function renderProfile(): HTMLElement {
  const container = document.createElement('div')
  container.className = 'profile'

  const header = document.createElement('div')
  header.className = 'profile-header'

  const avatar = document.createElement('div')
  avatar.className = 'avatar large'
  avatar.textContent = currentUser?.name.charAt(0) ?? ''

  const name = document.createElement('h2')
  name.textContent = currentUser?.name ?? ''

  const username = document.createElement('p')
  username.textContent = `@${currentUser?.username ?? ''}`

  const stats = document.createElement('div')
  stats.className = 'stats'

  const followersStat = document.createElement('div')
  followersStat.className = 'stat'
  const followersCount = document.createElement('strong')
  followersCount.textContent = String(currentUser?.followers ?? 0)
  const followersLabel = document.createElement('span')
  followersLabel.textContent = 'Followers'
  followersStat.append(followersCount, followersLabel)

  const followingStat = document.createElement('div')
  followingStat.className = 'stat'
  const followingCount = document.createElement('strong')
  followingCount.textContent = String(currentUser?.following ?? 0)
  const followingLabel = document.createElement('span')
  followingLabel.textContent = 'Following'
  followingStat.append(followingCount, followingLabel)

  stats.append(followersStat, followingStat)
  header.append(avatar, name, username, stats)

  const postsHeading = document.createElement('h3')
  postsHeading.textContent = 'Your Posts'

  const userPostsContainer = document.createElement('div')
  userPostsContainer.className = 'user-posts'

  const userPosts = posts.filter(p => p.userId === currentUser?.id)
  if (userPosts.length === 0) {
    const empty = document.createElement('p')
    empty.className = 'empty'
    empty.textContent = 'No posts yet'
    userPostsContainer.append(empty)
  }
  else {
    for (const post of userPosts) {
      const article = document.createElement('article')
      article.className = 'post'

      const content = document.createElement('p')
      content.textContent = post.content

      const time = document.createElement('span')
      time.className = 'time'
      time.textContent = formatTime(post.createdAt)

      article.append(content, time)
      userPostsContainer.append(article)
    }
  }

  container.append(header, postsHeading, userPostsContainer)
  return container
}

function renderNotifications(): HTMLElement {
  const container = document.createElement('div')
  container.className = 'notifications'

  const items = [
    { icon: '❤️', user: 'John', action: ' liked your post', time: '2h' },
    { icon: '👤', user: 'Jane', action: ' started following you', time: '5h' },
    { icon: '💬', user: 'Bob', action: ' commented on your post', time: '1d' },
  ]

  for (const item of items) {
    const row = document.createElement('div')
    row.className = 'notification'

    const icon = document.createElement('span')
    icon.className = 'notif-icon'
    icon.textContent = item.icon

    const message = document.createElement('p')
    const actor = document.createElement('strong')
    actor.textContent = item.user
    message.append(actor, document.createTextNode(item.action))

    const time = document.createElement('span')
    time.className = 'time'
    time.textContent = item.time

    row.append(icon, message, time)
    container.append(row)
  }

  return container
}

// Start app
void init()
