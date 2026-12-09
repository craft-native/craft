// Names XCTest background-assertion timeouts on iOS UI test legs (#598) from
// retained xcodebuild logs. Diagnosis only: it always exits 0, so a leg passes
// or fails on its own tests.
//
//   bun scripts/mobile-e2e/xctest-infra.ts <log1> [log2 ...]
import { appendFileSync, existsSync, readFileSync } from 'node:fs'
import { xctestBackgroundAssertionReport } from './protocol'

const paths = process.argv.slice(2).filter(Boolean)
const existing = paths.filter(path => existsSync(path))

if (!existing.length) {
  console.log(`No XCTest log found at ${paths.length ? paths.join(', ') : '(none given)'}; background-assertion timeouts can't be named for this leg (#598)`)
}
else {
  let found = 0
  for (const path of existing) {
    const report = xctestBackgroundAssertionReport(readFileSync(path, 'utf8'), path)
    if (!report) continue
    found += 1
    console.log(`::warning title=XCTest background assertion timeout (#598)::${report}`)
    if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `- ${report}\n`)
  }
  if (found === 0) {
    console.log(`No XCTest background-assertion timeouts in ${existing.join(', ')} (#598)`)
  }
}
