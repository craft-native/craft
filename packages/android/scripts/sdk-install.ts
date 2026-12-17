// #451: install Android SDK packages with sdkmanager, retrying once when a
// download arrives unreadable (dl.google.com now and then serves an archive
// short, often to several runners at once). Any other failure fails at once.
// A retry is never silent: it prints a ::warning naming #451, writes what the
// first attempt said to the step summary, and retains selected package/URL and
// staged archive identity when CRAFT_ANDROID_SDK_ARTIFACTS is set.
//
// Mobile E2E runs this before reactivecircus/android-emulator-runner, whose
// own sdkmanager calls then find the packages installed and download nothing.
//
// Usage: bun packages/android/scripts/sdk-install.ts <package>...
import { appendFileSync, mkdirSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { describeDownloadedArchives, type DownloadedArchiveIdentity, parseSdkProvisioningDetails, type SdkProvisioningAttempt } from '../src/emulator'

export interface SdkInstallAttempt {
  code: number
  output: string
}

export interface SdkInstallOptions {
  sdkRoot?: string
  artifactsDirectory?: string
}

export type SdkInstallRunner = (packages: string[]) => Promise<SdkInstallAttempt>

/** sdkmanager on PATH, verbose with URL cache debug logging, licenses accepted, bounded at 15 minutes. */
export const sdkmanagerRunner: SdkInstallRunner = async (packages) => {
  const child = Bun.spawn(['sdkmanager', '--verbose', '--install', ...packages, '--channel=0'], {
    env: { ...process.env, SDKMAN_DEBUG_CACHE: process.env.SDKMAN_DEBUG_CACHE ?? '1' },
    stdin: new TextEncoder().encode('y\n'.repeat(100)),
    stdout: 'pipe',
    stderr: 'pipe',
    timeout: 900_000,
  })
  const [stdout, stderr] = await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text()])
  const code = await child.exited
  return { code: code ?? 1, output: `${stdout}\n${stderr}` }
}

function captureStaged(sdkRoot?: string): DownloadedArchiveIdentity[] {
  if (!sdkRoot) return []
  try { return describeDownloadedArchives(sdkRoot) }
  catch { return [] }
}

function writeArtifactJson(artifactsDirectory: string | undefined, filename: string, payload: unknown): void {
  if (!artifactsDirectory) return
  try {
    mkdirSync(artifactsDirectory, { recursive: true })
    writeFileSync(join(artifactsDirectory, filename), `${JSON.stringify(payload, null, 2)}\n`)
  }
  catch { /* Retaining diagnostic JSON must never hide the real install result. */ }
}

/** Installs `packages`, retrying once only after an unreadable download. Returns how many attempts it took. */
export async function installSdkPackages(
  packages: string[],
  runner: SdkInstallRunner = sdkmanagerRunner,
  log: (line: string) => void = console.log,
  options: SdkInstallOptions = {},
): Promise<number> {
  if (!packages.length) throw new Error('Name at least one Android SDK package')
  const sdkRoot = options.sdkRoot ?? process.env.ANDROID_SDK_ROOT ?? process.env.ANDROID_HOME
  const artifactsDirectory = options.artifactsDirectory ?? process.env.CRAFT_ANDROID_SDK_ARTIFACTS
  const attempts: SdkProvisioningAttempt[] = []

  const first = await runner(packages)
  if (first.code === 0) return 1

  const firstDetails = parseSdkProvisioningDetails(first.output)
  const firstStaged = captureStaged(sdkRoot)
  const firstRecord: SdkProvisioningAttempt = { packages, attempt: 1, code: first.code, ...firstDetails, staged: firstStaged }
  attempts.push(firstRecord)
  const reason = firstDetails.reason
  if (!reason) {
    if (firstStaged.length) writeArtifactJson(artifactsDirectory, 'android-sdk-downloads.json', firstStaged)
    writeArtifactJson(artifactsDirectory, 'android-sdk-provisioning.json', { recordedAt: new Date().toISOString(), attempts, stagedAtFailure: firstStaged })
    throw new Error(`sdkmanager failed with exit ${first.code} installing ${packages.join(' ')}:\n${first.output.trim().slice(-4000)}`)
  }

  writeArtifactJson(artifactsDirectory, 'android-sdk-download-retry.json', {
    packages,
    reason,
    selectedPackages: firstDetails.selectedPackages,
    downloadUrls: firstDetails.downloadUrls,
    repositoryUrls: firstDetails.repositoryUrls,
    staged: firstStaged,
    retries: [{ ...firstRecord, reason }],
  })
  const context = [...firstDetails.selectedPackages, ...firstDetails.downloadUrls].join(', ')
  log(`::warning title=Android SDK download arrived truncated (#451)::sdkmanager could not read what it downloaded for ${packages.join(' ')}${context ? ` [${context}]` : ''} (${reason}); retrying once`)
  if (process.env.GITHUB_STEP_SUMMARY) {
    const metadata = [
      firstDetails.selectedPackages.length ? `- Selected: ${firstDetails.selectedPackages.map(pkg => `\`${pkg}\``).join(', ')}` : '',
      firstDetails.downloadUrls.length ? `- Download URL: ${firstDetails.downloadUrls.map(url => `\`${url}\``).join(', ')}` : '',
    ].filter(Boolean).join('\n')
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, `### Android SDK download retried (#451)\n\n\`${packages.join(' ')}\`: ${reason}\n${metadata ? `\n${metadata}\n` : ''}\n<details><summary>First attempt's output</summary>\n\n\`\`\`\n${first.output.trim().slice(-4000)}\n\`\`\`\n</details>\n`)
  }

  const second = await runner(packages)
  if (second.code !== 0) {
    const secondDetails = parseSdkProvisioningDetails(second.output)
    const secondStaged = captureStaged(sdkRoot)
    attempts.push({ packages, attempt: 2, code: second.code, ...secondDetails, staged: secondStaged })
    if (secondStaged.length) writeArtifactJson(artifactsDirectory, 'android-sdk-downloads.json', secondStaged)
    writeArtifactJson(artifactsDirectory, 'android-sdk-provisioning.json', { recordedAt: new Date().toISOString(), attempts, stagedAtFailure: secondStaged })
    throw new Error(`sdkmanager failed again with exit ${second.code} installing ${packages.join(' ')}:\n${second.output.trim().slice(-4000)}`)
  }
  return 2
}

if (import.meta.main) {
  const attempts = await installSdkPackages(process.argv.slice(2))
  console.log(`Installed ${process.argv.slice(2).join(' ')}${attempts > 1 ? ' on the second attempt' : ''}`)
}
