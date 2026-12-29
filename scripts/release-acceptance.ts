/**
 * Reuse Main's own acceptance of a release commit instead of running it again.
 *
 * `release:patch` pushes the release commit to main together with its tag.
 * Main then runs CI and Mobile E2E on that commit, and the tag's Releaser used
 * to call both workflows again on the very same SHA: every release ran the
 * whole macOS-heavy suite twice at once, the two copies queueing for the same
 * runners. A release took two hours and more of wall clock before it could
 * publish.
 *
 * So the release waits for Main's push run of the workflow on its exact SHA
 * and reuses its verdict. The guarantee does not change: the same workflow
 * file, at the same commit, ran to completion. It answers:
 *
 * - `reused=true` once that run succeeded;
 * - a failure as soon as any of its jobs fails, naming them, rather than
 *   after the slowest leg finishes;
 * - a re-run of the jobs that never started, when they are all that is wrong:
 *   GitHub cancels a job no runner has taken after about 15 minutes and fails
 *   the run. That says nothing about the commit, yet it held v0.0.601 and
 *   v0.0.605 back, both for want of a macOS runner;
 * - `reused=false` when there is no run to reuse - Main never ran the
 *   workflow on this commit (a path filter, a tag pushed on its own) or a
 *   newer commit superseded the pending run - and the release then runs the
 *   suite itself, as it always did.
 */
import { appendFileSync } from 'node:fs'
import process from 'node:process'

export interface Run {
  id: number
  status: string
  conclusion: string | null
  event: string
  head_branch: string | null
  head_sha: string
  run_attempt?: number
}

export interface RunJob {
  name: string
  status: string
  conclusion: string | null
  /** 0 or null until a runner takes the job. */
  runner_id?: number | null
  steps?: unknown[]
}

export type Decision =
  | { kind: 'wait', reason: string }
  | { kind: 'reused', run: number }
  | { kind: 'run', reason: string }
  | { kind: 'rerun', run: number, attempt: number, jobs: string[] }
  | { kind: 'failed', run: number, jobs: string[] }

/**
 * Re-runs one gate may ask for. Each can take 15 minutes to come back without
 * a runner, so ten leave the first run half of the job's 300 minutes.
 */
export const MAX_RERUNS = 10

const FAILED = new Set(['failure', 'timed_out', 'startup_failure'])

/** Cancelled before a runner took it. A job stopped while running (its own timeout, a person) has steps. */
function neverStarted(job: RunJob): boolean {
  return job.conclusion === 'cancelled' && !job.runner_id && job.steps?.length === 0
}

/**
 * What to do about one workflow on `sha`, given its push runs on main and the
 * latest attempt's jobs of the newest one. `appeared` is false until runs for
 * the commit have had time to be created.
 */
export function decide(sha: string, runs: Run[], jobs: RunJob[], appeared: boolean): Decision {
  const own = runs
    .filter(run => run.head_sha === sha && run.event === 'push' && run.head_branch === 'main')
    .sort((a, b) => b.id - a.id)
  const run = own[0]
  if (!run) return appeared ? { kind: 'run', reason: 'Main has no push run of this workflow on the release commit' } : { kind: 'wait', reason: 'waiting for Main\'s push run to be created' }
  const failed = jobs.filter(job => job.conclusion !== null && FAILED.has(job.conclusion)).map(job => job.name)
  if (failed.length) return { kind: 'failed', run: run.id, jobs: failed }
  if (run.status !== 'completed') return { kind: 'wait', reason: `Main's run ${run.id} is ${run.status}` }
  if (run.conclusion === 'success') return { kind: 'reused', run: run.id }
  if (run.conclusion !== null && FAILED.has(run.conclusion)) {
    const cancelled = jobs.filter(job => job.conclusion === 'cancelled')
    const stopped = cancelled.filter(job => !neverStarted(job))
    if (cancelled.length && !stopped.length) return { kind: 'rerun', run: run.id, attempt: run.run_attempt ?? 1, jobs: cancelled.map(job => job.name) }
    return { kind: 'failed', run: run.id, jobs: stopped.map(job => job.name) }
  }
  // Cancelled, skipped or neutral: nothing finished to reuse.
  return { kind: 'run', reason: `Main's run ${run.id} ended ${run.conclusion ?? 'without a conclusion'}` }
}

/** What `accept` needs from GitHub and the clock. */
export interface Actions {
  /** Recent push runs of the workflow on main. */
  runs: () => Promise<Run[]>
  /** The jobs of a run's latest attempt. */
  jobs: (run: Run) => Promise<RunJob[]>
  run: (id: number) => Promise<Run>
  rerunFailed: (id: number) => Promise<void>
  sleep: (ms: number) => Promise<void>
  log: (line: string) => void
}

/**
 * Wait until there is a verdict on `sha`, re-running jobs that never started.
 * A returned `rerun` means those re-runs are used up.
 */
export async function accept(sha: string, actions: Actions): Promise<Exclude<Decision, { kind: 'wait' }>> {
  // A push run is created within seconds of the push; three minutes covers a
  // slow API without making the fallback wait long for a run that never comes.
  const appearBy = Date.now() + 3 * 60_000
  let last = ''
  let reruns = 0
  // The newest attempt already asked to run again. GitHub may go on showing it for a while.
  let asked = 0
  // Remember Main's push run once observed. GitHub's list endpoint can omit a
  // run transiently while a re-run transitions state (or after 30 newer pushes),
  // which previously made Releaser conclude Main never ran and spawn a duplicate
  // copy of the full suite on the same macOS runners.
  let seenId: number | null = null
  while (true) {
    const runs = await actions.runs()
    let own = runs
      .filter(run => run.head_sha === sha && run.event === 'push' && run.head_branch === 'main')
      .sort((a, b) => b.id - a.id)
    if (own[0]) seenId = own[0].id
    else if (seenId !== null) own = [await actions.run(seenId)]
    const newest = own[0]
    const decision = decide(sha, own, newest ? await actions.jobs(newest) : [], Date.now() > appearBy)
    if (decision.kind === 'rerun') {
      if (decision.attempt > asked) {
        if (reruns === MAX_RERUNS) return decision
        try {
          await actions.rerunFailed(decision.run)
          reruns++
          actions.log(`No runner took ${decision.jobs.join(', ')} in attempt ${decision.attempt} of run ${decision.run}; re-running (${reruns} of ${MAX_RERUNS})`)
        }
        catch (error) {
          // Someone else may have re-run it first. Then theirs is the one to wait for.
          const now = await actions.run(decision.run)
          if (now.status === 'completed' && (now.run_attempt ?? 1) === decision.attempt) throw error
          actions.log(`Run ${decision.run} is already running again`)
        }
        asked = decision.attempt
      }
    }
    else if (decision.kind !== 'wait') { return decision }
    else if (decision.reason !== last) {
      actions.log(decision.reason)
      last = decision.reason
    }
    await actions.sleep(60_000)
  }
}

async function request(path: string, method = 'GET'): Promise<Response> {
  const response = await fetch(`https://api.github.com${path}`, {
    method,
    headers: {
      'Accept': 'application/vnd.github+json',
      'Authorization': `Bearer ${process.env.GH_TOKEN}`,
      'X-GitHub-Api-Version': '2022-11-28',
    },
    signal: AbortSignal.timeout(30_000),
  })
  if (!response.ok) throw new Error(`GitHub ${method} ${path} answered ${response.status}: ${await response.text()}`)
  return response
}

async function github<T>(path: string): Promise<T> {
  return await (await request(path)).json() as T
}

async function main(): Promise<void> {
  const workflow = process.argv[2]
  const sha = process.env.RELEASE_SHA
  const repo = process.env.GITHUB_REPOSITORY
  if (!workflow || !sha || !repo || !process.env.GH_TOKEN) throw new Error('Usage: RELEASE_SHA=… GITHUB_REPOSITORY=… GH_TOKEN=… bun scripts/release-acceptance.ts <workflow file>')
  const output = (name: string, value: string): void => {
    if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, `${name}=${value}\n`)
  }
  const decision = await accept(sha, {
    // Do not pass `head_sha` in the query string: GitHub omits `queued` runs
    // from `?head_sha=` until they transition to `in_progress`, causing the
    // release workflow to miss an already-queued Main push run and duplicate
    // the entire native suite. Filtering `head_sha` client-side sees all states.
    runs: async () => (await github<{ workflow_runs: Run[] }>(`/repos/${repo}/actions/workflows/${workflow}/runs?event=push&branch=main&per_page=100`)).workflow_runs,
    jobs: async run => (await github<{ jobs: RunJob[] }>(`/repos/${repo}/actions/runs/${run.id}/attempts/${run.run_attempt ?? 1}/jobs?per_page=100`)).jobs,
    run: id => github<Run>(`/repos/${repo}/actions/runs/${id}`),
    rerunFailed: async (id) => { await request(`/repos/${repo}/actions/runs/${id}/rerun-failed-jobs`, 'POST') },
    sleep: ms => Bun.sleep(ms),
    log: line => console.log(line),
  })
  if (decision.kind === 'reused') {
    console.log(`Reusing Main's successful run ${decision.run} of ${workflow} on ${sha}: https://github.com/${repo}/actions/runs/${decision.run}`)
    output('reused', 'true')
    return
  }
  if (decision.kind === 'run') {
    console.log(`${decision.reason}; the release runs ${workflow} itself.`)
    output('reused', 'false')
    return
  }
  const link = `https://github.com/${repo}/actions/runs/${decision.run}`
  if (decision.kind === 'rerun') throw new Error(`No runner took ${decision.jobs.join(', ')} of ${workflow} on ${sha} in ${MAX_RERUNS} re-runs. Nothing failed: re-run the jobs when GitHub has runners again (${link}), then this job.`)
  throw new Error(`Main's run ${decision.run} of ${workflow} on ${sha} failed${decision.jobs.length ? `: ${decision.jobs.join(', ')}` : ''}. Re-run its failed jobs (${link}), then this job.`)
}

if (import.meta.main) await main()
