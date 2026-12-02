import { get } from 'svelte/store'
import { triggerCraftHaptic } from '../craft-bridge.js'
import { craft } from '../stores/craft.js'

export function haptic(node: HTMLElement, type: string = 'selection') {
  let currentType = type

  const handleClick = async () => {
    const _$craft = get(craft)
    if (!_$craft) return
    await triggerCraftHaptic(_$craft, currentType)
  }

  node.addEventListener('click', handleClick)

  return {
    update(nextType: string = 'selection') {
      currentType = nextType
    },
    destroy() {
      node.removeEventListener('click', handleClick)
    },
  }
}
