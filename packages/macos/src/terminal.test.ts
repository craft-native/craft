import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const macTemplates = join(import.meta.dir, '../templates')
const iosTemplates = join(import.meta.dir, '../../ios/templates')

describe('native Terminal control and Bonjour browser', () => {
  const macTerminal = readFileSync(join(macTemplates, 'CraftMacTerminal.swift'), 'utf8')
  const macRenderer = readFileSync(join(macTemplates, 'CraftMacRenderer.swift'), 'utf8')
  const macApp = readFileSync(join(macTemplates, 'CraftMacApplication.swift'), 'utf8')
  const iosScreen = readFileSync(join(iosTemplates, 'CraftNativeScreen.swift'), 'utf8')

  it('registers CraftMacTerminalView without WebKit or JavaScriptCore', () => {
    expect(macRenderer).toContain('case "Terminal": control = CraftMacTerminalView(box: self)')
    expect(macRenderer).toContain('(control as? CraftMacTerminalView)?.teardown()')
    expect(macRenderer).toContain('if let terminal = control as? CraftMacTerminalView { terminal.configure(props) }')
    expect(macTerminal).not.toContain('WebKit')
    expect(macTerminal).not.toContain('JavaScriptCore')
    expect(macTerminal).toContain('NSTextInputClient')
    expect(macTerminal).toContain('registerForDraggedTypes([.fileURL])')
    expect(macTerminal).toContain('final class CraftMacBonjourBrowser')
  })

  it('wires Bonjour browseBonjour and stopBonjour in CraftMacApplication', () => {
    expect(macApp).toContain('case "browseBonjour":')
    expect(macApp).toContain('case "stopBonjour":')
    expect(macApp).toContain('craftBonjourHosts')
  })

  it('registers CraftNativeTerminalView in iOS native screen renderer', () => {
    expect(iosScreen).toContain('case "Terminal":')
    expect(iosScreen).toContain('return CraftNativeTerminalView()')
    expect(iosScreen).toContain('final class CraftNativeTerminalView: UIView, UIKeyInput')
  })
})
