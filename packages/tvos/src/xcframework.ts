import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { resolveZig } from '../../macos/src/toolchain'

export interface BuildTvosLayoutOptions {
  /** Destination directory where `CraftLayout.xcframework` will be written. */
  outdir: string
  /** Optional explicit Zig compiler path (defaults to Craft's pinned Pantry Zig). */
  zig?: string
  /** Whether to build only the simulator slice (faster for local simulator dev). */
  simulatorOnly?: boolean
  log?: (line: string) => void
}

export const CRAFT_LAYOUT_HEADER = `#ifndef CRAFT_LAYOUT_H
#define CRAFT_LAYOUT_H

#include <stddef.h>
#include <stdint.h>

typedef struct {
  float x;
  float y;
  float width;
  float height;
} CraftLayoutFrame;

typedef struct {
  float width;
  float height;
} CraftLayoutSize;

typedef struct {
  float basis;
  float grow;
  float shrink;
  float min;
  float max;
  float margin_start;
  float margin_end;
} CraftLayoutFlexItem;

typedef struct {
  uint32_t kind;
  float value;
  float min_px;
  float max_px;
} CraftLayoutGridTrack;

typedef struct {
  uint32_t col_start;
  uint32_t col_end;
  uint32_t col_span;
  uint32_t row_start;
  uint32_t row_end;
  uint32_t row_span;
  float intrinsic_width;
  float intrinsic_height;
  float margin_top;
  float margin_right;
  float margin_bottom;
  float margin_left;
  uint32_t justify_self;
  uint32_t align_self;
} CraftLayoutGridCell;

typedef struct {
  float available_width;
  float available_height;
  float padding_top;
  float padding_right;
  float padding_bottom;
  float padding_left;
  float column_gap;
  float row_gap;
  float auto_row_height;
  uint32_t justify_items;
  uint32_t align_items;
  uint32_t dense;
} CraftLayoutGridContainer;

int32_t craft_native_flex_row_justified(
  float available,
  float gap,
  uint32_t justify,
  const CraftLayoutFlexItem *items,
  size_t item_count,
  float *out_widths,
  float *out_positions
);

int32_t craft_native_grid_v2(
  const CraftLayoutGridContainer *container,
  const CraftLayoutGridTrack *col_tracks,
  size_t col_track_count,
  const CraftLayoutGridTrack *row_tracks,
  size_t row_track_count,
  const CraftLayoutGridCell *cells,
  size_t cell_count,
  CraftLayoutFrame *out_frames,
  CraftLayoutSize *out_content_size
);

#endif
`

export const CRAFT_LAYOUT_MODULEMAP = `module CraftLayout {
  header "CraftLayout.h"
  export *
}
`

async function runChecked(args: string[], label: string): Promise<void> {
  const proc = Bun.spawn(args, { stdout: 'pipe', stderr: 'pipe' })
  const [code, _out, err] = await Promise.all([
    proc.exited,
    new Response(proc.stdout).text(),
    new Response(proc.stderr).text(),
  ])
  if (code !== 0)
    throw new Error(`${label} failed (exit ${code}): ${err.trim().slice(-600)}`)
}

/**
 * Cross-compile `packages/zig/src/native_layout.zig` into `CraftLayout.xcframework`
 * supporting Apple TV (`aarch64-tvos`) and Apple TV Simulator (`aarch64-tvos-simulator`).
 * Uses `-j1` to respect bounded workstation memory budgets.
 */
export async function buildTvosLayoutXCFramework(options: BuildTvosLayoutOptions): Promise<string> {
  const outdir = resolve(options.outdir)
  const xcframeworkPath = join(outdir, 'CraftLayout.xcframework')
  const zigSource = resolve(import.meta.dir, '../../zig/src/native_layout.zig')
  if (!existsSync(zigSource))
    throw new Error(`Missing Craft Zig layout source: ${zigSource}`)

  const zig = options.zig ?? await resolveZig({ log: options.log })
  const stamp = createHash('sha256')
    .update(zig)
    .update(options.simulatorOnly ? 'sim-only' : 'sim+device')
    .update(readFileSync(zigSource))
    .digest('hex')
    .slice(0, 16)
  const stampFile = join(xcframeworkPath, '.craft-layout-stamp')
  if (existsSync(xcframeworkPath) && existsSync(stampFile) && readFileSync(stampFile, 'utf8').trim() === stamp)
    return xcframeworkPath

  mkdirSync(outdir, { recursive: true })
  const workDir = join(outdir, '.craft-layout-build')
  const headersDir = join(workDir, 'Headers')
  rmSync(workDir, { recursive: true, force: true })
  rmSync(xcframeworkPath, { recursive: true, force: true })
  mkdirSync(headersDir, { recursive: true })

  writeFileSync(join(headersDir, 'CraftLayout.h'), CRAFT_LAYOUT_HEADER)
  writeFileSync(join(headersDir, 'module.modulemap'), CRAFT_LAYOUT_MODULEMAP)

  const simLib = join(workDir, 'libcraft-layout-tvossim.a')
  options.log?.('Compiling CraftLayout (aarch64-tvos-simulator)...')
  await runChecked([
    zig, 'build-lib', zigSource,
    '-target', 'aarch64-tvos-simulator',
    '-O', 'ReleaseSmall', '-fstrip', '-static', '-lc',
    `-femit-bin=${simLib}`,
  ], 'Zig build-lib aarch64-tvos-simulator')

  const xcArgs = [
    'xcrun', 'xcodebuild', '-create-xcframework',
    '-library', simLib, '-headers', headersDir,
  ]

  if (!options.simulatorOnly) {
    const devLib = join(workDir, 'libcraft-layout-tvos.a')
    options.log?.('Compiling CraftLayout (aarch64-tvos)...')
    await runChecked([
      zig, 'build-lib', zigSource,
      '-target', 'aarch64-tvos',
      '-O', 'ReleaseSmall', '-fstrip', '-static', '-lc',
      `-femit-bin=${devLib}`,
    ], 'Zig build-lib aarch64-tvos')
    xcArgs.push('-library', devLib, '-headers', headersDir)
  }

  xcArgs.push('-output', xcframeworkPath)
  await runChecked(xcArgs, 'xcodebuild -create-xcframework')
  writeFileSync(stampFile, `${stamp}\n`)
  rmSync(workDir, { recursive: true, force: true })
  return xcframeworkPath
}
