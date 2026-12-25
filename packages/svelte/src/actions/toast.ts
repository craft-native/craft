import { get } from 'svelte/store'
import { showCraftToast } from '../craft-bridge.js'
import { craft } from '../stores/craft.js'

export async function showToast(message: string, duration: 'short' | 'long' = 'short'): Promise<void> {
  const _$craft = get(craft)
  if (!_$craft) return
  await showCraftToast(_$craft, message, duration)
}
