#!/usr/bin/env bun
import process from 'node:process'
import { build, init } from './index'

const [command, ...rest] = process.argv.slice(2)

if (command === 'init') {
  const name = rest[0] || 'CraftTVApp'
  const bundleId = rest[1] || 'dev.craft.tvapp'
  const output = rest[2] || './tvos'
  const result = await init({
    name,
    bundleId,
    output,
    config: { appName: name, bundleId },
    log: line => console.log(line),
  })
  console.log(`Initialized Craft tvOS project "${result.targetName}" at ${result.output}`)
}
else if (command === 'build') {
  const output = rest[0] || './tvos'
  const mode = rest.includes('--device') ? 'device' : 'simulator'
  const result = await build({
    output,
    compile: rest.includes('--skip-xcodebuild') ? false : mode,
    log: line => console.log(line),
  })
  console.log(`Built Craft tvOS project:`, result)
}
else {
  console.log('Usage: craft-tvos <init|build> [options]')
}
