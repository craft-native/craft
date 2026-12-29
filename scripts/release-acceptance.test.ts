import { describe, expect, test } from 'bun:test'
import { accept, type Actions, decide, MAX_RERUNS, type Run, type RunJob } from './release-acceptance'

const sha = 'a'.repeat(40)
const run = (overrides: Partial<Run> = {}): Run => ({ id: 10, status: 'completed', conclusion: 'success', event: 'push', head_branch: 'main', head_sha: sha, ...overrides })
const job = (name: string, conclusion: string | null, status = conclusion === null ? 'in_progress' : 'completed'): RunJob => ({ name, status, conclusion, runner_id: 7, steps: [{}] })
/** A job GitHub gave up on before any runner took it, as its API reports one. */
const unstarted = (name: string): RunJob => ({ name, status: 'completed', conclusion: 'cancelled', runner_id: 0, steps: [] })

describe('reusing Main\'s acceptance of a release commit', () => {
  test('reuses a successful push run on the exact commit', () => {
    expect(decide(sha, [run()], [job('lint', 'success')], true)).toEqual({ kind: 'reused', run: 10 })
  })

  test('waits while the run is queued or in progress', () => {
    expect(decide(sha, [run({ status: 'in_progress', conclusion: null })], [job('lint', 'success'), job('ios', null)], true).kind).toBe('wait')
    expect(decide(sha, [run({ status: 'queued', conclusion: null })], [], true).kind).toBe('wait')
  })

  test('fails as soon as any job fails, before the slowest leg finishes', () => {
    expect(decide(sha, [run({ status: 'in_progress', conclusion: null })], [job('windows-multi-window', 'failure'), job('ios', null)], false))
      .toEqual({ kind: 'failed', run: 10, jobs: ['windows-multi-window'] })
    expect(decide(sha, [run({ conclusion: 'failure' })], [], true)).toEqual({ kind: 'failed', run: 10, jobs: [] })
    expect(decide(sha, [run({ status: 'in_progress', conclusion: null })], [job('ios', 'timed_out')], true).kind).toBe('failed')
  })

  test('runs the suite itself when there is nothing finished to reuse', () => {
    // A newer commit replaced the release commit's pending run.
    expect(decide(sha, [run({ conclusion: 'cancelled' })], [job('lint', 'cancelled')], true).kind).toBe('run')
    // Main never ran this workflow on the commit (a path filter, a lone tag).
    expect(decide(sha, [], [], true).kind).toBe('run')
  })

  test('waits for the run to be created before deciding there is none', () => {
    expect(decide(sha, [], [], false).kind).toBe('wait')
  })

  test('only Main\'s push runs of the exact commit count', () => {
    for (const other of [run({ head_sha: 'b'.repeat(40) }), run({ event: 'pull_request' }), run({ head_branch: 'feature' }), run({ event: 'workflow_dispatch' })])
      expect(decide(sha, [other], [], true).kind).toBe('run')
  })

  test('the newest of several runs on the commit decides', () => {
    expect(decide(sha, [run({ id: 9, conclusion: 'failure' }), run({ id: 11 })], [], true)).toEqual({ kind: 'reused', run: 11 })
  })

  test('re-runs a finished run whose only trouble is jobs no runner ever took', () => {
    const starved = [job('lint', 'success'), unstarted('Vulkan SDK ABI (macos-latest)'), job('needs-vulkan', 'skipped')]
    expect(decide(sha, [run({ conclusion: 'failure', run_attempt: 3 })], starved, true))
      .toEqual({ kind: 'rerun', run: 10, attempt: 3, jobs: ['Vulkan SDK ABI (macos-latest)'] })
    // GitHub re-runs only a completed run.
    expect(decide(sha, [run({ status: 'in_progress', conclusion: null })], starved, true).kind).toBe('wait')
  })

  test('never re-runs a job that failed or was stopped while running', () => {
    expect(decide(sha, [run({ conclusion: 'failure' })], [unstarted('ios'), job('lint', 'failure')], true))
      .toEqual({ kind: 'failed', run: 10, jobs: ['lint'] })
    // A job past its timeout-minutes is also `cancelled`, but it ran.
    expect(decide(sha, [run({ conclusion: 'failure' })], [unstarted('ios'), job('wedged', 'cancelled')], true))
      .toEqual({ kind: 'failed', run: 10, jobs: ['wedged'] })
    // Someone cancelled the whole run: that is not a missing runner.
    expect(decide(sha, [run({ conclusion: 'cancelled' })], [unstarted('ios')], true).kind).toBe('run')
  })
})

describe('waiting for Main and re-running what never started', () => {
  /** Main's run as one attempt after another; a re-run moves to the next, `lag` polls late. */
  function github(attempts: RunJob[][], options: { lag?: number, refuse?: 'taken' | 'forbidden' } = {}): { actions: Actions, reruns: number[], log: string[] } {
    let attempt = 1, lag = 0
    const reruns: number[] = [], log: string[] = []
    const current = (): Run => {
      const jobs = attempts[attempt - 1]!
      return run({ run_attempt: attempt, conclusion: jobs.every(entry => entry.conclusion === 'success') ? 'success' : 'failure' })
    }
    return {
      reruns,
      log,
      actions: {
        runs: async () => {
          if (lag > 0 && --lag === 0) attempt++
          return [current()]
        },
        jobs: async () => attempts[attempt - 1]!,
        run: async () => current(),
        rerunFailed: async (id) => {
          if (options.refuse === 'forbidden') throw new Error('403: Resource not accessible by integration')
          if (options.refuse === 'taken') { options.refuse = undefined; attempt++; throw new Error('403: This workflow is already running') }
          reruns.push(id)
          if (options.lag) lag = options.lag
          else attempt++
        },
        sleep: async () => {},
        log: line => log.push(line),
      },
    }
  }
  const starved = [job('lint', 'success'), unstarted('macos')], passed = [job('lint', 'success'), job('macos', 'success')]

  test('reuses the run once a re-run got its runner', async () => {
    const { actions, reruns, log } = github([starved, starved, passed])
    expect(await accept(sha, actions)).toEqual({ kind: 'reused', run: 10 })
    expect(reruns).toEqual([10, 10])
    expect(log.join('\n')).toContain('macos')
  })

  test('asks once per attempt while GitHub still shows the old one', async () => {
    const { actions, reruns } = github([starved, passed], { lag: 4 })
    expect(await accept(sha, actions)).toEqual({ kind: 'reused', run: 10 })
    expect(reruns).toEqual([10])
  })

  test('stops at a job that really failed after a re-run', async () => {
    const { actions, reruns } = github([starved, [job('lint', 'success'), job('macos', 'failure')]])
    expect(await accept(sha, actions)).toEqual({ kind: 'failed', run: 10, jobs: ['macos'] })
    expect(reruns).toEqual([10])
  })

  test('gives up after a bounded number of re-runs, still naming the jobs', async () => {
    const { actions, reruns } = github(Array.from({ length: MAX_RERUNS + 2 }, () => starved))
    expect((await accept(sha, actions)).kind).toBe('rerun')
    expect(reruns).toHaveLength(MAX_RERUNS)
  })

  test('follows a re-run someone else started, and reports one it may not start', async () => {
    const taken = github([starved, passed], { refuse: 'taken' })
    expect(await accept(sha, taken.actions)).toEqual({ kind: 'reused', run: 10 })
    expect(taken.reruns).toEqual([])
    await expect(accept(sha, github([starved], { refuse: 'forbidden' }).actions)).rejects.toThrow('Resource not accessible')
  })

  test('keeps tracking an observed run even if the workflow list endpoint transiently omits it', async () => {
    let poll = 0
    let fetchedById = 0
    const reruns: number[] = []
    const states: { run: Run, jobs: RunJob[] }[] = [
      { run: run({ id: 10, status: 'queued', conclusion: null, run_attempt: 1 }), jobs: [] },
      { run: run({ id: 10, status: 'completed', conclusion: 'failure', run_attempt: 1 }), jobs: starved },
      // Transiently missing from /runs after rerun-failed-jobs while attempt 2 queues.
      { run: run({ id: 10, status: 'queued', conclusion: null, run_attempt: 2 }), jobs: [] },
      { run: run({ id: 10, status: 'completed', conclusion: 'success', run_attempt: 2 }), jobs: passed },
    ]
    const actions: Actions = {
      runs: async () => {
        const index = Math.min(poll++, states.length - 1)
        // Simulate GitHub dropping the run from the list response on polls 2 and 3.
        if (index >= 2) return []
        return [states[index]!.run]
      },
      jobs: async current => states[(current.run_attempt ?? 1) === 1 ? (poll === 1 ? 0 : 1) : (poll <= 3 ? 2 : 3)]!.jobs,
      run: async (id) => {
        expect(id).toBe(10)
        fetchedById++
        const index = Math.min(poll - 1, states.length - 1)
        return states[index]!.run
      },
      rerunFailed: async (id) => { reruns.push(id) },
      sleep: async () => {},
      log: () => {},
    }
    expect(await accept(sha, actions)).toEqual({ kind: 'reused', run: 10 })
    expect(reruns).toEqual([10])
    expect(fetchedById).toBeGreaterThanOrEqual(2)
  })
})
