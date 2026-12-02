/**
 * E-commerce Template - {{appName}}
 * A cross-platform shopping app built with Craft
 */

import { db, device, haptics, win } from 'craft-native/client'

// Types
interface Product {
  id: string
  name: string
  description: string
  price: number
  image: string
  category: string
  inStock: boolean
}

interface CartItem {
  product: Product
  quantity: number
}

// State
let products: Product[] = []
let cart: CartItem[] = []
let currentView: 'home' | 'cart' | 'product' = 'home'
let selectedProductId: string | null = null

// Initialize
async function init(): Promise<void> {
  await initDatabase()
  await loadProducts()

  await win.setTitle('{{appName}}')
  await win.setSize(400, 800)

  render()
}

async function initDatabase(): Promise<void> {
  await db.execute(`
    CREATE TABLE IF NOT EXISTS cart (
      productId TEXT PRIMARY KEY,
      quantity INTEGER DEFAULT 1
    )
  `)
}

async function loadProducts(): Promise<void> {
  // Sample products - replace with API call
  products = [
    { id: '1', name: 'Product 1', description: 'Description', price: 29.99, image: '', category: 'Category', inStock: true },
    { id: '2', name: 'Product 2', description: 'Description', price: 49.99, image: '', category: 'Category', inStock: true },
    { id: '3', name: 'Product 3', description: 'Description', price: 19.99, image: '', category: 'Category', inStock: false },
  ]
}

// Cart functions
function addToCart(productId: string): void {
  const product = products.find(p => p.id === productId)
  if (!product) return

  const existingItem = cart.find(item => item.product.id === productId)
  if (existingItem) {
    existingItem.quantity++
  }
  else {
    cart.push({ product, quantity: 1 })
  }

  if (device.isMobile()) {
    void haptics.notification('success')
  }

  render()
}

function removeFromCart(productId: string): void {
  cart = cart.filter(item => item.product.id !== productId)
  render()
}

function getCartTotal(): number {
  return cart.reduce((sum, item) => sum + (item.product.price * item.quantity), 0)
}

// Navigation
function navigate(view: typeof currentView, productId?: string): void {
  currentView = view
  selectedProductId = productId || null
  render()
}

// Render using safe DOM APIs (no innerHTML / inline handlers)
function render(): void {
  const app = document.getElementById('app')
  if (!app) return

  const root = document.createElement('div')
  root.className = 'app'

  const header = document.createElement('header')
  header.className = 'header'

  const title = document.createElement('h1')
  title.textContent = '{{appName}}'

  const cartBtn = document.createElement('button')
  cartBtn.type = 'button'
  cartBtn.className = 'cart-btn'
  cartBtn.textContent = `🛒 ${cart.length}`
  cartBtn.addEventListener('click', () => navigate('cart'))

  header.append(title, cartBtn)

  const main = document.createElement('main')
  switch (currentView) {
    case 'home':
      main.append(renderHome())
      break
    case 'cart':
      main.append(renderCart())
      break
    case 'product':
      main.append(renderProduct())
      break
  }

  const nav = document.createElement('nav')
  nav.className = 'bottom-nav'

  const homeBtn = document.createElement('button')
  homeBtn.type = 'button'
  homeBtn.textContent = 'Home'
  if (currentView === 'home') homeBtn.classList.add('active')
  homeBtn.addEventListener('click', () => navigate('home'))

  const navCartBtn = document.createElement('button')
  navCartBtn.type = 'button'
  navCartBtn.textContent = 'Cart'
  if (currentView === 'cart') navCartBtn.classList.add('active')
  navCartBtn.addEventListener('click', () => navigate('cart'))

  nav.append(homeBtn, navCartBtn)
  root.append(header, main, nav)
  app.replaceChildren(root)
}

function renderHome(): HTMLElement {
  const grid = document.createElement('div')
  grid.className = 'products-grid'

  for (const product of products) {
    const card = document.createElement('div')
    card.className = 'product-card'
    card.addEventListener('click', () => navigate('product', product.id))

    const image = document.createElement('div')
    image.className = 'product-image'

    const name = document.createElement('h3')
    name.textContent = product.name

    const price = document.createElement('p')
    price.className = 'price'
    price.textContent = `$${product.price.toFixed(2)}`

    const addBtn = document.createElement('button')
    addBtn.type = 'button'
    addBtn.disabled = !product.inStock
    addBtn.textContent = product.inStock ? 'Add to Cart' : 'Out of Stock'
    addBtn.addEventListener('click', (event) => {
      event.stopPropagation()
      addToCart(product.id)
    })

    card.append(image, name, price, addBtn)
    grid.append(card)
  }

  return grid
}

function renderCart(): HTMLElement {
  if (cart.length === 0) {
    const empty = document.createElement('div')
    empty.className = 'empty-state'
    const msg = document.createElement('p')
    msg.textContent = 'Your cart is empty'
    empty.append(msg)
    return empty
  }

  const container = document.createElement('div')
  container.className = 'cart'

  for (const item of cart) {
    const row = document.createElement('div')
    row.className = 'cart-item'

    const label = document.createElement('span')
    label.textContent = `${item.product.name} x${item.quantity}`

    const subtotal = document.createElement('span')
    subtotal.textContent = `$${(item.product.price * item.quantity).toFixed(2)}`

    const removeBtn = document.createElement('button')
    removeBtn.type = 'button'
    removeBtn.textContent = 'Remove'
    removeBtn.addEventListener('click', () => removeFromCart(item.product.id))

    row.append(label, subtotal, removeBtn)
    container.append(row)
  }

  const totalRow = document.createElement('div')
  totalRow.className = 'cart-total'
  const totalStrong = document.createElement('strong')
  totalStrong.textContent = `Total: $${getCartTotal().toFixed(2)}`
  totalRow.append(totalStrong)

  const checkoutBtn = document.createElement('button')
  checkoutBtn.type = 'button'
  checkoutBtn.className = 'checkout-btn'
  checkoutBtn.textContent = 'Checkout'

  container.append(totalRow, checkoutBtn)
  return container
}

function renderProduct(): HTMLElement {
  const product = products.find(p => p.id === selectedProductId)
  if (!product) {
    const notFound = document.createElement('p')
    notFound.textContent = 'Product not found'
    return notFound
  }

  const detail = document.createElement('div')
  detail.className = 'product-detail'

  const backBtn = document.createElement('button')
  backBtn.type = 'button'
  backBtn.textContent = '← Back'
  backBtn.addEventListener('click', () => navigate('home'))

  const image = document.createElement('div')
  image.className = 'product-image large'

  const name = document.createElement('h2')
  name.textContent = product.name

  const description = document.createElement('p')
  description.textContent = product.description

  const price = document.createElement('p')
  price.className = 'price'
  price.textContent = `$${product.price.toFixed(2)}`

  const addBtn = document.createElement('button')
  addBtn.type = 'button'
  addBtn.disabled = !product.inStock
  addBtn.textContent = product.inStock ? 'Add to Cart' : 'Out of Stock'
  addBtn.addEventListener('click', () => addToCart(product.id))

  detail.append(backBtn, image, name, description, price, addBtn)
  return detail
}

// Start app
void init()
