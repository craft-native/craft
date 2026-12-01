import { get } from 'svelte/store';
import { craft } from '../stores/craft';

export const filesystem = {
  async readFile(path: string, encoding: 'utf8' | 'binary' = 'utf8') {
    const _$craft = get(craft);
    if (!_$craft) throw new Error('Craft not ready');
    const result = await _$craft.invoke('fs.readFile', { path, encoding });
    if (result && typeof result === 'object' && typeof (result as { data?: unknown }).data === 'string') {
      return (result as { data: string }).data;
    }
    return result;
  },

  async writeFile(path: string, data: string | Uint8Array, encoding: 'utf8' | 'binary' = 'utf8') {
    const _$craft = get(craft);
    if (!_$craft) throw new Error('Craft not ready');
    await _$craft.invoke('fs.writeFile', { path, data, encoding });
  },

  async readDir(path: string) {
    const _$craft = get(craft);
    if (!_$craft) throw new Error('Craft not ready');
    const result = await _$craft.invoke('fs.readDir', { path });
    if (result && typeof result === 'object' && Array.isArray((result as { entries?: unknown }).entries)) {
      return (result as { entries: Array<{ name: string; isDirectory: boolean }> }).entries;
    }
    return result;
  },

  async mkdir(path: string, recursive = false) {
    const _$craft = get(craft);
    if (!_$craft) throw new Error('Craft not ready');
    await _$craft.invoke('fs.mkdir', { path, recursive });
  },

  async remove(path: string, recursive = false) {
    const _$craft = get(craft);
    if (!_$craft) throw new Error('Craft not ready');
    if (recursive) {
      await _$craft.invoke('fs.rmdir', { path, recursive: true });
    }
    else {
      await _$craft.invoke('fs.deleteFile', { path });
    }
  },

  async exists(path: string) {
    const _$craft = get(craft);
    if (!_$craft) throw new Error('Craft not ready');
    const result = await _$craft.invoke('fs.exists', { path });
    if (result && typeof result === 'object' && typeof (result as { exists?: unknown }).exists === 'boolean') {
      return (result as { exists: boolean }).exists;
    }
    return Boolean(result);
  },

  async stat(path: string) {
    const _$craft = get(craft);
    if (!_$craft) throw new Error('Craft not ready');
    return await _$craft.invoke('fs.stat', { path });
  },
};
