/**
 * Todo App Example
 * A functional todo list application showcasing interactivity
 */

import { createApp } from 'craft-native'

const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none'; base-uri 'none'">
  <title>Craft Todo App</title>
  <style>
    * {
      margin: 0;
      padding: 0;
      box-sizing: border-box;
    }

    body {
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
      background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
      min-height: 100vh;
      padding: 2rem;
      color: #333;
    }

    .container {
      max-width: 600px;
      margin: 0 auto;
    }

    .header {
      text-align: center;
      color: white;
      margin-bottom: 2rem;
    }

    h1 {
      font-size: 3rem;
      margin-bottom: 0.5rem;
      text-shadow: 2px 2px 4px rgba(0, 0, 0, 0.2);
    }

    .subtitle {
      font-size: 1.1rem;
      opacity: 0.9;
    }

    .todo-card {
      background: white;
      border-radius: 15px;
      box-shadow: 0 10px 40px rgba(0, 0, 0, 0.1);
      padding: 2rem;
    }

    .input-group {
      display: flex;
      gap: 0.5rem;
      margin-bottom: 1.5rem;
    }

    input[type="text"] {
      flex: 1;
      padding: 0.8rem 1rem;
      border: 2px solid #e0e0e0;
      border-radius: 8px;
      font-size: 1rem;
      outline: none;
      transition: border-color 0.2s;
    }

    input[type="text"]:focus {
      border-color: #667eea;
    }

    button {
      padding: 0.8rem 1.5rem;
      background: #667eea;
      color: white;
      border: none;
      border-radius: 8px;
      font-size: 1rem;
      font-weight: 600;
      cursor: pointer;
      transition: background 0.2s;
    }

    button:hover {
      background: #5568d3;
    }

    .todo-list {
      list-style: none;
    }

    .todo-item {
      display: flex;
      align-items: center;
      padding: 1rem;
      border-bottom: 1px solid #f0f0f0;
      transition: background 0.2s;
    }

    .todo-item:hover {
      background: #f8f9fa;
    }

    .todo-item:last-child {
      border-bottom: none;
    }

    .todo-checkbox {
      width: 20px;
      height: 20px;
      margin-right: 1rem;
      cursor: pointer;
    }

    .todo-text {
      flex: 1;
      font-size: 1rem;
    }

    .todo-item.completed .todo-text {
      text-decoration: line-through;
      opacity: 0.5;
    }

    .delete-btn {
      padding: 0.3rem 0.8rem;
      background: #ff6b6b;
      font-size: 0.9rem;
    }

    .delete-btn:hover {
      background: #ee5a52;
    }

    .empty-state {
      text-align: center;
      padding: 3rem 1rem;
      color: #999;
    }

    .empty-state-icon {
      font-size: 4rem;
      margin-bottom: 1rem;
    }

    .stats {
      margin-top: 1.5rem;
      padding-top: 1.5rem;
      border-top: 1px solid #e0e0e0;
      text-align: center;
      color: #666;
      font-size: 0.9rem;
    }
  </style>
</head>
<body>
  <div class="container">
    <div class="header">
      <h1>✓ Todo List</h1>
      <p class="subtitle">Stay organized with Craft</p>
    </div>

    <div class="todo-card">
      <div class="input-group">
        <input type="text" id="todoInput" placeholder="What needs to be done?" autofocus>
        <button type="button" id="addTodoBtn">Add</button>
      </div>

      <ul class="todo-list" id="todoList"></ul>

      <div class="stats">
        <span id="stats">No tasks yet</span>
      </div>
    </div>
  </div>

  <script>
    let todos = []
    const todoInput = document.getElementById('todoInput')
    const addTodoBtn = document.getElementById('addTodoBtn')
    const list = document.getElementById('todoList')
    const stats = document.getElementById('stats')

    function addTodo() {
      const text = todoInput.value.trim()

      if (text) {
        todos.push({ id: Date.now(), text, completed: false })
        todoInput.value = ''
        render()
      }
    }

    function toggleTodo(id) {
      const todo = todos.find(t => t.id === id)
      if (todo) {
        todo.completed = !todo.completed
        render()
      }
    }

    function deleteTodo(id) {
      todos = todos.filter(t => t.id !== id)
      render()
    }

    function render() {
      if (todos.length === 0) {
        const empty = document.createElement('li')
        empty.className = 'empty-state'

        const icon = document.createElement('div')
        icon.className = 'empty-state-icon'
        icon.textContent = '📝'

        const msg = document.createElement('p')
        msg.textContent = 'No tasks yet. Add one above to get started!'

        empty.append(icon, msg)
        list.replaceChildren(empty)
        stats.textContent = 'No tasks yet'
        return
      }

      const fragment = document.createDocumentFragment()
      for (const todo of todos) {
        const item = document.createElement('li')
        item.className = todo.completed ? 'todo-item completed' : 'todo-item'

        const checkbox = document.createElement('input')
        checkbox.type = 'checkbox'
        checkbox.className = 'todo-checkbox'
        checkbox.checked = todo.completed
        checkbox.addEventListener('change', () => toggleTodo(todo.id))

        const text = document.createElement('span')
        text.className = 'todo-text'
        text.textContent = todo.text

        const deleteBtn = document.createElement('button')
        deleteBtn.type = 'button'
        deleteBtn.className = 'delete-btn'
        deleteBtn.textContent = 'Delete'
        deleteBtn.addEventListener('click', () => deleteTodo(todo.id))

        item.append(checkbox, text, deleteBtn)
        fragment.append(item)
      }

      list.replaceChildren(fragment)

      const active = todos.filter(t => !t.completed).length
      const completed = todos.filter(t => t.completed).length
      stats.textContent = \`\${active} active, \${completed} completed\`
    }

    addTodoBtn.addEventListener('click', addTodo)
    todoInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        addTodo()
      }
    })

    // Initial render
    render()
  </script>
</body>
</html>
`

const app = createApp({
  html,
  window: {
    title: 'Craft Todo App',
    width: 700,
    height: 800,
    resizable: true,
    devTools: false,
  },
})

await app.show()
