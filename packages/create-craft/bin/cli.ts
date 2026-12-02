#!/usr/bin/env bun

/**
 * create-craft - Scaffold a new Craft desktop app project
 */

import { CLI } from '@stacksjs/clapp'
import { spawn } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import process from 'node:process'

// Read the current version from the package's own package.json (which stays in sync via bumpx --recursive)
const craftVersion: string = JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf-8')).version

const STRICT_CSP = `default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none'; base-uri 'none'`

const cli = new CLI('create-craft')

/**
 * Validate a project name against npm's package-name rules so the generated
 * package.json is always parseable by npm/bun and free of shell metacharacters
 * that could leak into commands like `bun install <name>`.
 *
 * Rules (subset of validate-npm-package-name):
 *   - 1..214 characters
 *   - lowercase letters, digits, and `-`, `_`, `.`
 *   - must start with letter or digit (no leading dot/underscore)
 *   - no whitespace, slashes, or path separators
 */
function validateProjectName(name: string): void {
  if (typeof name !== 'string' || name.length === 0) {
    throw new Error('Project name must be a non-empty string')
  }
  if (name.length > 214) {
    throw new Error('Project name must be 214 characters or fewer')
  }
  if (!/^[a-z0-9][a-z0-9._-]*$/.test(name)) {
    throw new Error(
      `Invalid project name "${name}". `
      + 'Use lowercase letters, digits, dot, underscore, and dash only; must start with a letter or digit.',
    )
  }
}

function writeCommonProjectFiles(
  projectPath: string,
  projectName: string,
  windowConfig: { width: number; height: number },
  hasScript: boolean = false,
): void {
  const buildScript = hasScript
    ? `bun build src/index.ts --outdir dist --target bun --minify && bun build src/main.ts --outdir dist --target browser --format esm --minify && bun -e "const{copyFileSync}=require('node:fs');copyFileSync('src/styles.css','dist/styles.css');copyFileSync('src/main.ts','dist/main.ts')"`
    : `bun build src/index.ts --outdir dist --target bun --minify && bun -e "const{copyFileSync}=require('node:fs');copyFileSync('src/styles.css','dist/styles.css')"`

  const packageJson = {
    name: projectName,
    version: '0.0.1',
    type: 'module',
    private: true,
    scripts: {
      doctor: 'craft --version',
      dev: 'bun run src/index.ts',
      build: buildScript,
      'build:app': 'craft build',
    },
    dependencies: {
      'craft-native': `^${craftVersion}`,
    },
    devDependencies: {
      '@types/bun': 'latest',
    },
  }

  writeFileSync(
    join(projectPath, 'package.json'),
    `${JSON.stringify(packageJson, null, 2)}\n`,
  )

  const tsconfig = {
    compilerOptions: {
      target: 'ESNext',
      module: 'ESNext',
      moduleResolution: 'bundler',
      strict: true,
      noEmit: true,
      skipLibCheck: true,
      types: ['bun'],
    },
    include: ['src', 'craft.config.ts'],
  }

  writeFileSync(
    join(projectPath, 'tsconfig.json'),
    `${JSON.stringify(tsconfig, null, 2)}\n`,
  )

  const bundleId = `com.example.${projectName.replace(/[^a-z0-9]/g, '') || 'app'}`
  const craftConfig = `import type { CraftAppConfig } from 'craft-native'

const config: CraftAppConfig & {
  name: string
  version: string
  identifier: string
  entry: string
  capabilities: Record<string, boolean>
} = {
  name: ${JSON.stringify(projectName)},
  version: '0.0.1',
  identifier: ${JSON.stringify(bundleId)},
  entry: './index.html',
  window: {
    title: ${JSON.stringify(projectName)},
    width: ${windowConfig.width},
    height: ${windowConfig.height},
    resizable: true,
    devTools: false,
  },
  // Least-privilege default: opt in only to the native capabilities this app needs.
  capabilities: {},
}

export default config
`

  writeFileSync(join(projectPath, 'craft.config.ts'), craftConfig)

  const gitignore = `node_modules
dist
zig-out
zig-cache
.DS_Store
`

  writeFileSync(join(projectPath, '.gitignore'), gitignore)
}

/**
 * Generate the Bun desktop launcher (`src/index.ts`) that loads `index.html`,
 * inlines `src/styles.css` and optional `src/main.ts`, and injects exact
 * `'sha256-...'` CSP hashes so both `bun run dev` and `bun run build:app`
 * (`craft build`) work cleanly under strict CSP with zero `'unsafe-inline'`.
 */
function buildLauncherSource(
  projectName: string,
  windowConfig: { width: number; height: number },
  hasScript: boolean,
): string {
  const scriptSection = hasScript
    ? `const built = await Bun.build({
  entrypoints: [fileURLToPath(new URL('./main.ts', import.meta.url))],
  target: 'browser',
  format: 'esm',
})
if (!built.success) {
  throw new Error(built.logs.map(log => log.message).join('\\n') || 'Failed to bundle src/main.ts')
}
const js = (await built.outputs[0]!.text()).replace(/<\\/script>/gi, () => '<\\\\/script>')
const scriptHash = \`'sha256-\${createHash('sha256').update(js, 'utf8').digest('base64')}'\`
`
    : ''

  const replaceScript = hasScript
    ? `  .replace(
    /<script\\b[^>]*src=["']\\.\\/src\\/main\\.ts["'][^>]*>\\s*<\\/script>/i,
    () => \`<script type="module">\${js}</script>\`,
  )\n`
    : ''

  const cspScriptDirective = hasScript
    ? `script-src 'self' \${scriptHash}`
    : `script-src 'self'`

  const urlImport = hasScript ? `import { fileURLToPath } from 'node:url'\n` : ''

  return `import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
${urlImport}import { show } from 'craft-native'

const template = readFileSync(new URL('../index.html', import.meta.url), 'utf-8')
const css = readFileSync(new URL('./styles.css', import.meta.url), 'utf-8')
  .replace(/<\\/style>/gi, () => '<\\\\/style>')
const styleHash = \`'sha256-\${createHash('sha256').update(css, 'utf8').digest('base64')}'\`
${scriptSection}const csp = \`default-src 'self'; ${cspScriptDirective}; style-src 'self' \${styleHash}; object-src 'none'; base-uri 'none'\`

const html = template
  .replace(
    /(<meta\\b[^>]*http-equiv=["']Content-Security-Policy["'][^>]*content=)(["'])[^"']*\\2/i,
    (_m, prefix: string, quote: string) => \`\${prefix}\${quote}\${csp}\${quote}\`,
  )
  .replace(
    /<link\\b[^>]*href=["']\\.\\/src\\/styles\\.css["'][^>]*>/i,
    () => \`<style>\${css}</style>\`,
  )
${replaceScript}
await show(html, {
  title: ${JSON.stringify(projectName)},
  width: ${windowConfig.width},
  height: ${windowConfig.height},
  devTools: false,
})
`
}

// Default command - create a new project
cli
  .command('[project-name]', 'Create a new Craft desktop app')
  .option('--template <template>', 'Template to use', { default: 'minimal' })
  .option('--skip-install', 'Skip installing dependencies', { default: false })
  .example('create-craft my-app')
  .example('create-craft my-app --template full-featured')
  .example('bun create craft my-app')
  .action(async (projectName?: string, options?: any) => {
    if (!projectName) {
      console.error('Error: Project name is required')
      console.log('\nUsage: create-craft <project-name>')
      console.log('Example: create-craft my-app')
      process.exit(1)
    }

    try {
      validateProjectName(projectName)
    }
    catch (e) {
      console.error(`Error: ${(e as Error).message}`)
      process.exit(2)
    }

    const template = options?.template || 'minimal'
    if (!['minimal', 'full-featured', 'todo-app'].includes(template)) {
      console.error(`Error: Unknown template "${template}"`)
      console.error('Available templates: minimal, full-featured, todo-app')
      process.exit(1)
    }
    const skipInstall = options?.skipInstall || false

    console.log(`\n✨ Creating a new Craft app: ${projectName}`)
    console.log(`📦 Template: ${template}\n`)

    const projectPath = resolve(process.cwd(), projectName)

    // Check if directory already exists
    if (existsSync(projectPath)) {
      console.error(`Error: Directory "${projectName}" already exists`)
      process.exit(1)
    }

    // Create project directory
    mkdirSync(projectPath, { recursive: true })

    // Generate project based on template
    if (template === 'minimal') {
      createMinimalTemplate(projectPath, projectName)
    }
    else if (template === 'full-featured') {
      createFullFeaturedTemplate(projectPath, projectName)
    }
    else if (template === 'todo-app') {
      createTodoAppTemplate(projectPath, projectName)
    }

    // Install dependencies unless skipped
    if (!skipInstall) {
      console.log('\n📦 Installing dependencies...\n')
      await installDependencies(projectPath)
    }

    // Success message
    console.log('\n✅ Project created successfully!\n')
    console.log('Next steps:')
    console.log(`  cd ${projectName}`)
    if (skipInstall) {
      console.log('  bun install')
    }
    console.log('  bun run dev\n')
  })

// List available templates
cli
  .command('list', 'List available templates')
  .action(() => {
    console.log('\n📋 Available templates:\n')
    console.log('  minimal        - Simplest possible Craft app')
    console.log('  full-featured  - Modern styled app with examples')
    console.log('  todo-app       - Interactive todo list application\n')
  })

cli.version(craftVersion)
cli.help()
cli.parse()

// Template generators

function createMinimalTemplate(projectPath: string, projectName: string): void {
  console.log('📝 Generating minimal template...')

  writeCommonProjectFiles(projectPath, projectName, { width: 600, height: 400 })
  mkdirSync(join(projectPath, 'src'))

  const indexHtml = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <meta http-equiv="Content-Security-Policy" content="${STRICT_CSP}">
  <title>${projectName}</title>
  <link rel="stylesheet" href="./src/styles.css">
</head>
<body>
  <h1>⚡ Hello from ${projectName}!</h1>
</body>
</html>
`

  const stylesCss = `body {
  margin: 0;
  height: 100vh;
  display: flex;
  justify-content: center;
  align-items: center;
  background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
  color: white;
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
}

h1 {
  font-size: 3rem;
  text-shadow: 2px 2px 4px rgba(0, 0, 0, 0.3);
}
`

  writeFileSync(join(projectPath, 'index.html'), indexHtml)
  writeFileSync(join(projectPath, 'src/styles.css'), stylesCss)
  writeFileSync(join(projectPath, 'src/index.ts'), buildLauncherSource(projectName, { width: 600, height: 400 }, false))

  const readme = `# ${projectName}

A minimal Craft desktop application.

## Getting Started

\`\`\`bash
bun install
bun run doctor
bun run dev
\`\`\`

\`bun run doctor\` verifies that the native \`craft\` binary is available on your PATH. Install it with \`pantry install craft\` if the command is missing.

## Build

\`\`\`bash
bun run build
bun run build:app
\`\`\`

## Learn More

- [Craft Documentation](https://github.com/home-lang/craft)
- [TypeScript SDK](https://github.com/home-lang/craft/tree/main/packages/typescript)
`

  writeFileSync(join(projectPath, 'README.md'), readme)
}

function createFullFeaturedTemplate(projectPath: string, projectName: string): void {
  console.log('📝 Generating full-featured template...')

  writeCommonProjectFiles(projectPath, projectName, { width: 800, height: 600 })
  mkdirSync(join(projectPath, 'src'))

  const indexHtml = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <meta http-equiv="Content-Security-Policy" content="${STRICT_CSP}">
  <title>${projectName}</title>
  <link rel="stylesheet" href="./src/styles.css">
</head>
<body>
  <div class="container">
    <h1>⚡ ${projectName}</h1>
    <p>Welcome to your new Craft desktop application!</p>

    <div class="features">
      <div class="feature">
        <h3>🚀 Fast</h3>
        <p>Built with Zig for maximum performance</p>
      </div>
      <div class="feature">
        <h3>💡 Simple</h3>
        <p>TypeScript-first API, no Zig required</p>
      </div>
      <div class="feature">
        <h3>🎨 Modern</h3>
        <p>Use any web framework you love</p>
      </div>
    </div>
  </div>
</body>
</html>
`

  const stylesCss = `* {
  margin: 0;
  padding: 0;
  box-sizing: border-box;
}

body {
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
  background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
  min-height: 100vh;
  display: flex;
  justify-content: center;
  align-items: center;
  padding: 20px;
}

.container {
  background: white;
  border-radius: 16px;
  padding: 40px;
  max-width: 600px;
  box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
}

h1 {
  color: #667eea;
  font-size: 2.5rem;
  margin-bottom: 20px;
}

p {
  color: #666;
  line-height: 1.6;
  margin-bottom: 30px;
}

.features {
  display: grid;
  gap: 15px;
}

.feature {
  padding: 15px;
  background: #f8f9fa;
  border-radius: 8px;
  border-left: 4px solid #667eea;
}

.feature h3 {
  color: #333;
  margin-bottom: 5px;
}

.feature p {
  margin: 0;
  font-size: 0.9rem;
}
`

  writeFileSync(join(projectPath, 'index.html'), indexHtml)
  writeFileSync(join(projectPath, 'src/styles.css'), stylesCss)
  writeFileSync(join(projectPath, 'src/index.ts'), buildLauncherSource(projectName, { width: 800, height: 600 }, false))

  const readme = `# ${projectName}

A full-featured Craft desktop application.

## Getting Started

\`\`\`bash
bun install
bun run doctor
bun run dev
\`\`\`

\`bun run doctor\` verifies that the native \`craft\` binary is available on your PATH. Install it with \`pantry install craft\` if the command is missing.

## Build

\`\`\`bash
bun run build
bun run build:app
\`\`\`

## Features

- ⚡ Fast startup and runtime performance
- 💡 TypeScript-first development
- 🎨 Modern HTML/CSS/JavaScript support
- 🔥 Hot reload in development mode

## Learn More

- [Craft Documentation](https://github.com/home-lang/craft)
- [TypeScript SDK](https://github.com/home-lang/craft/tree/main/packages/typescript)
`

  writeFileSync(join(projectPath, 'README.md'), readme)
}

function createTodoAppTemplate(projectPath: string, projectName: string): void {
  console.log('📝 Generating todo app template...')

  writeCommonProjectFiles(projectPath, projectName, { width: 600, height: 700 }, true)
  mkdirSync(join(projectPath, 'src'))

  const indexHtml = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <meta http-equiv="Content-Security-Policy" content="${STRICT_CSP}">
  <title>${projectName}</title>
  <link rel="stylesheet" href="./src/styles.css">
</head>
<body>
  <div class="container">
    <h1>📝 Todo List</h1>

    <div class="input-group">
      <input type="text" id="todoInput" placeholder="What needs to be done?" />
      <button type="button" id="addTodoBtn">Add</button>
    </div>

    <ul id="todoList" class="todo-list"></ul>
    <div id="emptyState" class="empty-state">No todos yet. Add one above!</div>
  </div>

  <script type="module" src="./src/main.ts"></script>
</body>
</html>
`

  const stylesCss = `* {
  margin: 0;
  padding: 0;
  box-sizing: border-box;
}

body {
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
  background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
  min-height: 100vh;
  display: flex;
  justify-content: center;
  align-items: center;
  padding: 20px;
}

.container {
  background: white;
  border-radius: 16px;
  padding: 30px;
  width: 100%;
  max-width: 500px;
  box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
}

h1 {
  color: #667eea;
  margin-bottom: 20px;
  font-size: 2rem;
}

.input-group {
  display: flex;
  gap: 10px;
  margin-bottom: 20px;
}

input[type="text"] {
  flex: 1;
  padding: 12px;
  border: 2px solid #e0e0e0;
  border-radius: 8px;
  font-size: 1rem;
}

button {
  padding: 12px 24px;
  background: #667eea;
  color: white;
  border: none;
  border-radius: 8px;
  cursor: pointer;
  font-size: 1rem;
  font-weight: 600;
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
  padding: 15px;
  background: #f8f9fa;
  border-radius: 8px;
  margin-bottom: 10px;
  gap: 10px;
}

.todo-item.completed {
  opacity: 0.6;
}

.todo-item.completed span {
  text-decoration: line-through;
}

input[type="checkbox"] {
  width: 20px;
  height: 20px;
  cursor: pointer;
}

.todo-text {
  flex: 1;
  color: #333;
}

.delete-btn {
  padding: 6px 12px;
  background: #ff6b6b;
  font-size: 0.9rem;
}

.delete-btn:hover {
  background: #ee5a52;
}

.empty-state {
  text-align: center;
  padding: 40px;
  color: #999;
}

.hidden {
  display: none;
}
`

  const mainTs = `interface TodoItem {
  text: string
  completed: boolean
}

const todos: TodoItem[] = []
const todoInput = document.getElementById('todoInput') as HTMLInputElement
const addTodoBtn = document.getElementById('addTodoBtn') as HTMLButtonElement
const todoList = document.getElementById('todoList') as HTMLUListElement
const emptyState = document.getElementById('emptyState') as HTMLDivElement

function render(): void {
  if (todos.length === 0) {
    todoList.replaceChildren()
    emptyState.classList.remove('hidden')
    return
  }

  emptyState.classList.add('hidden')
  const fragment = document.createDocumentFragment()

  todos.forEach((todo, index) => {
    const item = document.createElement('li')
    item.className = todo.completed ? 'todo-item completed' : 'todo-item'

    const checkbox = document.createElement('input')
    checkbox.type = 'checkbox'
    checkbox.checked = todo.completed
    checkbox.addEventListener('change', () => toggleTodo(index))

    const text = document.createElement('span')
    text.className = 'todo-text'
    text.textContent = todo.text

    const deleteBtn = document.createElement('button')
    deleteBtn.type = 'button'
    deleteBtn.className = 'delete-btn'
    deleteBtn.textContent = 'Delete'
    deleteBtn.addEventListener('click', () => deleteTodo(index))

    item.append(checkbox, text, deleteBtn)
    fragment.append(item)
  })

  todoList.replaceChildren(fragment)
}

function addTodo(): void {
  const text = todoInput.value.trim()
  if (text) {
    todos.push({ text, completed: false })
    todoInput.value = ''
    render()
  }
}

function toggleTodo(index: number): void {
  todos[index]!.completed = !todos[index]!.completed
  render()
}

function deleteTodo(index: number): void {
  todos.splice(index, 1)
  render()
}

addTodoBtn.addEventListener('click', addTodo)
todoInput.addEventListener('keydown', (event: KeyboardEvent) => {
  if (event.key === 'Enter') {
    addTodo()
  }
})

render()
`

  writeFileSync(join(projectPath, 'index.html'), indexHtml)
  writeFileSync(join(projectPath, 'src/styles.css'), stylesCss)
  writeFileSync(join(projectPath, 'src/main.ts'), mainTs)
  writeFileSync(join(projectPath, 'src/index.ts'), buildLauncherSource(projectName, { width: 600, height: 700 }, true))

  const readme = `# ${projectName}

An interactive todo list application built with Craft.

## Getting Started

\`\`\`bash
bun install
bun run doctor
bun run dev
\`\`\`

\`bun run doctor\` verifies that the native \`craft\` binary is available on your PATH. Install it with \`pantry install craft\` if the command is missing.

## Build

\`\`\`bash
bun run build
bun run build:app
\`\`\`

## Features

- ✅ Add, complete, and delete todos
- 💾 Clean, modern UI
- ⚡ Fast and lightweight

## Learn More

- [Craft Documentation](https://github.com/home-lang/craft)
- [TypeScript SDK](https://github.com/home-lang/craft/tree/main/packages/typescript)
`

  writeFileSync(join(projectPath, 'README.md'), readme)
}

function installDependencies(projectPath: string): Promise<void> {
  return new Promise((resolve, reject) => {
    const proc = spawn('bun', ['install'], {
      cwd: projectPath,
      stdio: 'inherit',
    })

    proc.on('exit', (code, signal) => {
      if (code === 0) {
        resolve()
      }
      else {
        reject(new Error(`Installation failed (${signal ? `signal ${signal}` : `code ${code}`})`))
      }
    })

    proc.on('error', (error) => {
      reject(error)
    })
  })
}
