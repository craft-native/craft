import { get } from 'svelte/store'
import { triggerCraftHaptic } from '../craft-bridge.js'
import { craft } from '../stores/craft.js'

export interface HapticActionReturn {
  update(nextType?: string): void
  destroy(): void
}

export function haptic(node: HTMLElement, type: string = 'selection'): HapticActionReturn {
  let currentType = type

  const handleClick = async () => {
    const _$craft = get(craft)
    if (!_$craft) return
    try {
      await triggerCraftHaptic(_$craft, currentType)
    }
    catch {
      // Never leave an unhandled rejection from a DOM click listener
    }
  }

  node.addEventListener('click', handleClick)

  return {
    update(nextType: string = 'selection'): void {
      currentType = nextType
    },
    destroy(): void {
      node.removeEventListener('click', handleClick)
    },
  }
}
