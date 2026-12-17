// Names the synthesized touches the simulator dropped during an iOS UI test
// leg (#450), from backboardd's TouchEvents logs. Diagnosis only: it always
// exits 0, so a leg passes or fails on its own tests.
//
//   bun scripts/mobile-e2e/dropped-taps.ts <log1> [log2 ...]
import { appendFileSync, existsSync, readFileSync } from 'node:fs'
import { droppedSimulatorTaps, droppedTapReport } from './protocol'

const paths = process.argv.slice(2).filter(Boolean)
const existing = paths.filter(path => existsSync(path))

if (!existing.length) {
  console.log(`No backboardd touch log at ${paths.length ? paths.join(', ') : '(none given)'}; dropped touches can't be named for this leg (#450)`)
}
else {
  const seen = new Set<string>()
  let found = 0
  for (const path of existing) {
    const content = readFileSync(path, 'utf8')
    const novel = droppedSimulatorTaps(content).filter(entry => !seen.has(entry))
    if (!novel.length) continue
    novel.forEach(entry => seen.add(entry))
    const report = existing.length === 1
      ? droppedTapReport(content, path)
      : `the simulator dropped ${novel.length === 1 ? 'a synthesized touch' : `${novel.length} synthesized touches`} before the app saw ${novel.length === 1 ? 'it' : 'them'} (${novel.join(', ')}): backboardd registered the digitizer twice and discarded the release, so the app never received ${novel.length === 1 ? 'that tap or drag' : 'those taps or drags'} (#450); see ${path}`
    if (!report) continue
    found += 1
    console.log(`::warning title=Simulator dropped a synthesized touch (#450)::${report}`)
    if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `- ${report}\n`)
  }
  if (found === 0) {
    console.log(`backboardd delivered every synthesized touch in ${existing.join(', ')} (#450)`)
  }
}
