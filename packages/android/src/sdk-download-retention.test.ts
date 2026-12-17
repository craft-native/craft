import { afterEach, beforeEach, expect, spyOn, test } from 'bun:test'
import { createHash } from 'node:crypto'
import { chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'
import { createAndroidEmulator, describeDownloadedArchives, parseSdkProvisioningDetails, truncatedSdkDownload } from './emulator'

/**
 * A provisioning failure actually writes the receipt, not just can.
 *
 * `describeDownloadedArchives` is covered by `sdk-download-identity.test.ts`,
 * which proves the classification. Nothing proved the wiring: that when
 * `sdkmanager` rejects what it downloaded, the staging directory is described
 * into `android-sdk-downloads.json` before everything is disposed.
 *
 * That gap matters more than usual here. The whole point of #451's retention
 * is to fire on a failure that has not recurred since it was written — the
 * leg has been green for six consecutive runs — so the first time it runs for
 * real will be the one time it has to work. A diagnostic whose only exercise
 * is the incident it was written for is not a diagnostic.
 *
 * `sdkmanager` stands in for the vendor tool. It stages a response under the
 * owned SDK root's `.temp` exactly where the real one does, then fails the
 * way #451 recorded: exit 1, with the ZipException on stderr and nothing said
 * about the bytes it read.
 */
const abi = process.arch === 'arm64' ? 'arm64-v8a' : 'x86_64'

// The #451 retry prints a `::warning`, which GitHub turns into an annotation
// on the run: from these stand-ins it would read as a real truncated download.
// Captured here instead, and asserted where it matters.
let logged: string[] = []
let restoreLog: (() => void) | undefined
beforeEach(() => {
  logged = []
  const spy = spyOn(console, 'log').mockImplementation((...parts: unknown[]) => { logged.push(parts.join(' ')) })
  restoreLog = () => spy.mockRestore()
})
afterEach(() => restoreLog?.())

/** A script at `path` that stages `body` as a download, then fails like the vendor tool. */
function standInSdkManager(path: string, sdk: string, body: string): void {
  writeFileSync(path, `#!/bin/sh
mkdir -p "${sdk}/.temp/PackageOperation01"
printf '%s' '${body}' > "${sdk}/.temp/PackageOperation01/emulator.zip"
echo 'Warning: An error occurred while preparing SDK package Android Emulator' >&2
echo 'java.util.zip.ZipException: Archive is not a ZIP archive' >&2
exit 1
`)
  chmodSync(path, 0o755)
}

test.skipIf(!['darwin', 'linux'].includes(process.platform))('a rejected download is described before anything is disposed', async () => {
  const dir = createTempDir('craft-android-provisioning-')
  try {
    const sdk = join(dir, 'sdk'), artifacts = join(dir, 'artifacts')
    mkdirSync(sdk, { recursive: true })
    const sdkmanager = join(dir, 'sdkmanager'), avdmanager = join(dir, 'avdmanager')
    // The response #451 could not rule out: an error page under a .zip name.
    standInSdkManager(sdkmanager, sdk, '<!DOCTYPE html><html><head><title>502</title></head></html>')
    writeFileSync(avdmanager, '#!/bin/sh\nexit 0\n')
    chmodSync(avdmanager, 0o755)

    await expect(createAndroidEmulator({
      sdkRoot: sdk,
      sdkmanager,
      avdmanager,
      image: `system-images;android-35;google_apis;${abi}`,
      acceleration: 'hardware',
      artifactsDirectory: artifacts,
      temporaryDirectory: join(dir, 'tmp'),
      bootTimeoutMs: 1000,
    })).rejects.toThrow(/sdkmanager failed with exit 1/)

    const receipt = join(artifacts, 'android-sdk-downloads.json')
    expect(existsSync(receipt), 'provisioning failed and said nothing about what it read').toBe(true)
    const described = JSON.parse(readFileSync(receipt, 'utf8')) as { path: string, bytes: number, sha256: string, looksLike: string }[]
    const staged = described.find(entry => entry.path.endsWith('emulator.zip'))
    expect(staged, `the staged response is missing from ${JSON.stringify(described)}`).toBeDefined()
    // The answer the original incident could not get: markup, not a truncated
    // archive and not a corrupt one.
    expect(staged!.looksLike).toBe('markup')
    expect(staged!.bytes).toBeGreaterThan(0)
    expect(staged!.sha256).toMatch(/^[a-f0-9]{64}$/)
  }
  finally { removeTempDir(dir) }
}, 120_000)

test.skipIf(!['darwin', 'linux'].includes(process.platform))('a truncated archive is told apart from an error page', async () => {
  const dir = createTempDir('craft-android-provisioning-zip-')
  try {
    const sdk = join(dir, 'sdk'), artifacts = join(dir, 'artifacts')
    mkdirSync(sdk, { recursive: true })
    const sdkmanager = join(dir, 'sdkmanager'), avdmanager = join(dir, 'avdmanager')
    // A real ZIP's leading bytes with nothing behind them: the other reading
    // of the same ZipException, and the one that would mean a bad transfer
    // rather than a bad response.
    standInSdkManager(sdkmanager, sdk, 'PK\\003\\004truncated')
    writeFileSync(avdmanager, '#!/bin/sh\nexit 0\n')
    chmodSync(avdmanager, 0o755)

    await expect(createAndroidEmulator({
      sdkRoot: sdk,
      sdkmanager,
      avdmanager,
      image: `system-images;android-35;google_apis;${abi}`,
      acceleration: 'hardware',
      artifactsDirectory: artifacts,
      temporaryDirectory: join(dir, 'tmp'),
      bootTimeoutMs: 1000,
    })).rejects.toThrow()

    const described = JSON.parse(readFileSync(join(artifacts, 'android-sdk-downloads.json'), 'utf8')) as { path: string, looksLike: string }[]
    expect(described.find(entry => entry.path.endsWith('emulator.zip'))!.looksLike).toBe('zip')
  }
  finally { removeTempDir(dir) }
}, 120_000)

/** The sdkmanager calls device-commands.jsonl recorded, with their exit codes. */
function sdkmanagerCalls(artifacts: string): { args: string[], code: number }[] {
  return readFileSync(join(artifacts, 'device-commands.jsonl'), 'utf8').trim().split('\n').map(line => JSON.parse(line) as { args: string[], code: number })
    .filter(entry => entry.args[0]!.endsWith('sdkmanager'))
}

test('the lines that mean a download arrived unreadable are recognised, and nothing else (#451)', () => {
  expect(truncatedSdkDownload('Unzipping...\njava.io.IOException: Error reading Zip content from a SeekableByteChannel\n')).toBe('java.io.IOException: Error reading Zip content from a SeekableByteChannel')
  expect(truncatedSdkDownload('java.util.zip.ZipException: Archive is not a ZIP archive')).toBe('java.util.zip.ZipException: Archive is not a ZIP archive')
  for (const other of ['Error: Failed to find package \'emulator\'', 'Warning: Failed to read or create install properties file.', 'java.net.UnknownHostException: dl.google.com', ''])
    expect(truncatedSdkDownload(other)).toBeUndefined()
})

test.skipIf(!['darwin', 'linux'].includes(process.platform))('a download that arrives truncated is retried once, and the first attempt stays on record (#451)', async () => {
  const dir = createTempDir('craft-android-provisioning-retry-')
  try {
    const sdk = join(dir, 'sdk'), artifacts = join(dir, 'artifacts')
    mkdirSync(sdk, { recursive: true })
    const sdkmanager = join(dir, 'sdkmanager'), avdmanager = join(dir, 'avdmanager')
    // The first run stages a short archive and fails as the 11-16 runners did;
    // the second installs an emulator, which then has no acceleration, so
    // setup stops right after the step under test.
    writeFileSync(sdkmanager, `#!/bin/sh
if [ ! -f "${dir}/tried" ]; then
  touch "${dir}/tried"
  mkdir -p "${sdk}/.temp/PackageOperation01"
  printf 'PK\\003\\004short' > "${sdk}/.temp/PackageOperation01/emulator.zip"
  echo 'Unzipping...'
  echo 'java.io.IOException: Error reading Zip content from a SeekableByteChannel' >&2
  exit 1
fi
mkdir -p "${sdk}/emulator"
printf '#!/bin/sh\\nexit 1\\n' > "${sdk}/emulator/emulator"
chmod +x "${sdk}/emulator/emulator"
exit 0
`)
    chmodSync(sdkmanager, 0o755)
    writeFileSync(avdmanager, '#!/bin/sh\nexit 0\n')
    chmodSync(avdmanager, 0o755)

    await expect(createAndroidEmulator({
      sdkRoot: sdk, sdkmanager, avdmanager,
      image: `system-images;android-35;google_apis;${abi}`,
      acceleration: 'hardware', artifactsDirectory: artifacts,
      temporaryDirectory: join(dir, 'tmp'), bootTimeoutMs: 1000,
    })).rejects.toThrow(/hardware acceleration is unavailable/)

    expect(sdkmanagerCalls(artifacts).map(call => [call.args.slice(-2).join(' '), call.code])).toEqual([['platform-tools emulator', 1], ['platform-tools emulator', 0]])
    const retry = JSON.parse(readFileSync(join(artifacts, 'android-sdk-download-retry.json'), 'utf8')) as { packages: string[], reason: string, staged: { path: string, looksLike: string }[] }
    expect(retry.packages).toEqual(['platform-tools', 'emulator'])
    expect(retry.reason).toContain('Error reading Zip content')
    expect(retry.staged.find(entry => entry.path.endsWith('emulator.zip'))?.looksLike).toBe('zip')
    expect(logged.filter(line => line.startsWith('::warning title=Android SDK download arrived truncated (#451)::'))).toHaveLength(1)
  }
  finally { removeTempDir(dir) }
}, 120_000)

test.skipIf(!['darwin', 'linux'].includes(process.platform))('any other sdkmanager failure is not retried (#451)', async () => {
  const dir = createTempDir('craft-android-provisioning-noretry-')
  try {
    const sdk = join(dir, 'sdk'), artifacts = join(dir, 'artifacts')
    mkdirSync(sdk, { recursive: true })
    const sdkmanager = join(dir, 'sdkmanager'), avdmanager = join(dir, 'avdmanager')
    writeFileSync(sdkmanager, "#!/bin/sh\necho \"Error: Failed to find package 'emulator'\" >&2\nexit 1\n")
    chmodSync(sdkmanager, 0o755)
    writeFileSync(avdmanager, '#!/bin/sh\nexit 0\n')
    chmodSync(avdmanager, 0o755)

    await expect(createAndroidEmulator({
      sdkRoot: sdk, sdkmanager, avdmanager,
      image: `system-images;android-35;google_apis;${abi}`,
      acceleration: 'hardware', artifactsDirectory: artifacts,
      temporaryDirectory: join(dir, 'tmp'), bootTimeoutMs: 1000,
    })).rejects.toThrow(/sdkmanager failed with exit 1/)

    expect(sdkmanagerCalls(artifacts)).toHaveLength(1)
    expect(existsSync(join(artifacts, 'android-sdk-download-retry.json'))).toBe(false)
    const provisioning = JSON.parse(readFileSync(join(artifacts, 'android-sdk-provisioning.json'), 'utf8')) as { attempts: { code: number, packages: string[] }[] }
    expect(provisioning.attempts).toHaveLength(1)
    expect(provisioning.attempts[0]!.code).toBe(1)
  }
  finally { removeTempDir(dir) }
}, 120_000)

test('describeDownloadedArchives hashes .downloadIntermediates across multiple 64 KiB chunks (#451)', () => {
  const root = createTempDir('craft-sdk-intermediates-')
  try {
    const intermediates = join(root, '.downloadIntermediates')
    mkdirSync(intermediates, { recursive: true })
    const payload = Buffer.alloc(150_000, 0x41)
    payload[0] = 0x50
    payload[1] = 0x4B
    payload[2] = 0x03
    payload[3] = 0x04
    const archivePath = join(intermediates, 'emulator-linux_x64-16740729.zip')
    writeFileSync(archivePath, payload)

    const [found] = describeDownloadedArchives(root)
    expect(found).toEqual({
      path: join('.downloadIntermediates', 'emulator-linux_x64-16740729.zip'),
      bytes: payload.length,
      sha256: createHash('sha256').update(payload).digest('hex'),
      leadingHex: payload.subarray(0, 8).toString('hex'),
      looksLike: 'zip',
    })
  }
  finally { removeTempDir(root) }
})

test('parseSdkProvisioningDetails extracts package/version, download URL, and CR-delimited error without deprecation links (#451)', () => {
  const sample = [
    'WARNING: The SDK Manager CLI tool (sdkmanager) is deprecated. Use Android CLI instead.',
    'To learn more about the Android CLI and how to use it, see the documentation (https://d.android.com/tools/agents/android-cli)',
    'https://dl.google.com/android/repository/repository2-3.xml : fetch: 200 => OK',
    'Info: Preparing "Install Android Emulator v.37.2.13".',
    'https://dl.google.com/android/repository/emulator-linux_x64-16740729.zip : Direct download',
    '[=====                                   ] 14% Unzipping...\rjava.io.IOException: Error reading Zip content from a SeekableByteChannel',
  ].join('\n')

  expect(parseSdkProvisioningDetails(sample)).toEqual({
    selectedPackages: ['Install Android Emulator v.37.2.13'],
    downloadUrls: ['https://dl.google.com/android/repository/emulator-linux_x64-16740729.zip'],
    repositoryUrls: ['https://dl.google.com/android/repository/repository2-3.xml'],
    reason: 'java.io.IOException: Error reading Zip content from a SeekableByteChannel',
  })
})

test.skipIf(!['darwin', 'linux'].includes(process.platform))('provisioning retains selected package, download URL, and SDKMAN_DEBUG_CACHE even when sdkmanager cleans .temp (#451)', async () => {
  const dir = createTempDir('craft-android-provisioning-cleaned-')
  try {
    const sdk = join(dir, 'sdk'), artifacts = join(dir, 'artifacts')
    mkdirSync(sdk, { recursive: true })
    const sdkmanager = join(dir, 'sdkmanager'), avdmanager = join(dir, 'avdmanager')
    writeFileSync(sdkmanager, `#!/bin/sh
if [ "$SDKMAN_DEBUG_CACHE" != "1" ]; then
  echo 'missing SDKMAN_DEBUG_CACHE=1' >&2
  exit 2
fi
echo 'https://dl.google.com/android/repository/repository2-3.xml : fetch: 200 => OK'
echo 'Info: Preparing "Install Android Emulator v.37.2.13".'
echo 'https://dl.google.com/android/repository/emulator-linux_x64-16740729.zip : Direct download'
printf '[=====] 14%% Unzipping...\\rjava.io.IOException: Error reading Zip content from a SeekableByteChannel\\n' >&2
exit 1
`)
    chmodSync(sdkmanager, 0o755)
    writeFileSync(avdmanager, '#!/bin/sh\nexit 0\n')
    chmodSync(avdmanager, 0o755)

    await expect(createAndroidEmulator({
      sdkRoot: sdk,
      sdkmanager,
      avdmanager,
      image: `system-images;android-35;google_apis;${abi}`,
      acceleration: 'hardware',
      artifactsDirectory: artifacts,
      temporaryDirectory: join(dir, 'tmp'),
      bootTimeoutMs: 1000,
    })).rejects.toThrow(/sdkmanager failed with exit 1/)

    expect(existsSync(join(artifacts, 'android-sdk-downloads.json'))).toBe(false)
    const retry = JSON.parse(readFileSync(join(artifacts, 'android-sdk-download-retry.json'), 'utf8')) as {
      selectedPackages: string[]
      downloadUrls: string[]
      repositoryUrls: string[]
      retries: unknown[]
    }
    expect(retry.selectedPackages).toEqual(['Install Android Emulator v.37.2.13'])
    expect(retry.downloadUrls).toEqual(['https://dl.google.com/android/repository/emulator-linux_x64-16740729.zip'])
    expect(retry.repositoryUrls).toEqual(['https://dl.google.com/android/repository/repository2-3.xml'])
    expect(retry.retries).toHaveLength(1)

    const provisioning = JSON.parse(readFileSync(join(artifacts, 'android-sdk-provisioning.json'), 'utf8')) as {
      attempts: { attempt: number, selectedPackages: string[], downloadUrls: string[], reason?: string }[]
      stagedAtFailure: unknown[]
    }
    expect(provisioning.attempts).toHaveLength(2)
    expect(provisioning.attempts.map(entry => entry.attempt)).toEqual([1, 2])
    expect(provisioning.attempts[0]!.downloadUrls).toEqual(['https://dl.google.com/android/repository/emulator-linux_x64-16740729.zip'])
    expect(provisioning.stagedAtFailure).toEqual([])
    expect(logged.find(line => line.startsWith('::warning title=Android SDK download arrived truncated (#451)::'))).toContain('emulator-linux_x64-16740729.zip')
  }
  finally { removeTempDir(dir) }
}, 120_000)

test.skipIf(!['darwin', 'linux'].includes(process.platform))('retrying both emulator and system-image installs preserves both retry records (#451)', async () => {
  const dir = createTempDir('craft-android-provisioning-multi-retry-')
  try {
    const sdk = join(dir, 'sdk'), artifacts = join(dir, 'artifacts')
    mkdirSync(sdk, { recursive: true })
    const sdkmanager = join(dir, 'sdkmanager'), avdmanager = join(dir, 'avdmanager')
    const image = `system-images;android-35;google_apis;${abi}`
    writeFileSync(sdkmanager, `#!/bin/sh
case "$*" in
  *emulator*)
    if [ ! -f "${dir}/tried-emu" ]; then
      touch "${dir}/tried-emu"
      mkdir -p "${sdk}/.downloadIntermediates"
      printf 'PK\\003\\004short-emu' > "${sdk}/.downloadIntermediates/emulator.zip"
      echo 'Info: Preparing "Install Android Emulator v.37.2.13".'
      echo 'https://dl.google.com/android/repository/emulator-linux_x64-16740729.zip : Direct download'
      echo 'java.io.IOException: Error reading Zip content from a SeekableByteChannel' >&2
      exit 1
    fi
    mkdir -p "${sdk}/emulator" "${sdk}/platform-tools"
    printf '#!/bin/sh\\nexit 0\\n' > "${sdk}/emulator/emulator"
    printf '#!/bin/sh\\nexit 1\\n' > "${sdk}/platform-tools/adb"
    chmod +x "${sdk}/emulator/emulator" "${sdk}/platform-tools/adb"
    exit 0
    ;;
  *system-images*)
    if [ ! -f "${dir}/tried-img" ]; then
      touch "${dir}/tried-img"
      mkdir -p "${sdk}/.downloadIntermediates"
      printf 'PK\\003\\004short-img' > "${sdk}/.downloadIntermediates/sysimg.zip"
      echo 'Info: Preparing "Install Google APIs Intel x86_64 Atom System Image v.9".'
      echo 'https://dl.google.com/android/repository/sys-img/google_apis/x86_64-35_r09.zip : Direct download'
      echo 'java.io.IOException: Error reading Zip content from a SeekableByteChannel' >&2
      exit 1
    fi
    exit 0
    ;;
esac
exit 0
`)
    chmodSync(sdkmanager, 0o755)
    writeFileSync(avdmanager, '#!/bin/sh\nexit 0\n')
    chmodSync(avdmanager, 0o755)

    await expect(createAndroidEmulator({
      sdkRoot: sdk,
      sdkmanager,
      avdmanager,
      image,
      acceleration: 'hardware',
      artifactsDirectory: artifacts,
      temporaryDirectory: join(dir, 'tmp'),
      bootTimeoutMs: 1000,
    })).rejects.toThrow(/adb failed with exit 1/)

    const retry = JSON.parse(readFileSync(join(artifacts, 'android-sdk-download-retry.json'), 'utf8')) as {
      packages: string[]
      retries: { packages: string[], downloadUrls: string[], staged: { path: string }[] }[]
    }
    expect(retry.retries).toHaveLength(2)
    expect(retry.retries[0]!.packages).toEqual(['platform-tools', 'emulator'])
    expect(retry.retries[0]!.downloadUrls).toEqual(['https://dl.google.com/android/repository/emulator-linux_x64-16740729.zip'])
    expect(retry.retries[1]!.packages).toEqual([image])
    expect(retry.retries[1]!.downloadUrls).toEqual(['https://dl.google.com/android/repository/sys-img/google_apis/x86_64-35_r09.zip'])
    expect(retry.retries[1]!.staged.some(entry => entry.path.endsWith('sysimg.zip'))).toBe(true)
  }
  finally { removeTempDir(dir) }
}, 120_000)
