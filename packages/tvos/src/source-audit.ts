import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

/** APIs that do NOT exist in Apple's tvOS SDK and must never appear in tvOS Swift templates. */
export const FORBIDDEN_TVOS_PATTERNS: ReadonlyArray<{ name: string; pattern: RegExp }> = [
  { name: 'WebKit import', pattern: /\bimport\s+WebKit\b/ },
  { name: 'WKWebView', pattern: /\bWKWebView\b/ },
  { name: 'UIStatusBar', pattern: /\bpreferredStatusBarStyle\b|\bprefersStatusBarHidden\b/ },
  { name: 'UIRefreshControl', pattern: /\bUIRefreshControl\b/ },
  { name: 'UIImpactFeedbackGenerator', pattern: /\bUIImpactFeedbackGenerator\b|\bUINotificationFeedbackGenerator\b|\bUISelectionFeedbackGenerator\b/ },
  { name: 'UISwitch', pattern: /\bUISwitch\b/ },
  { name: 'UISlider', pattern: /\bUISlider\b/ },
  { name: 'UIDatePicker', pattern: /\bUIDatePicker\b/ },
  { name: 'UIDevice.orientation', pattern: /\bUIDevice\.current\.orientation\b/ },
]

export interface TvosAuditViolation {
  file: string
  rule: string
}

export function auditTvosTemplates(templatesDir: string): TvosAuditViolation[] {
  const violations: TvosAuditViolation[] = []
  for (const entry of readdirSync(templatesDir)) {
    if (!entry.endsWith('.swift')) continue
    const content = readFileSync(join(templatesDir, entry), 'utf8')
    for (const rule of FORBIDDEN_TVOS_PATTERNS) {
      if (rule.pattern.test(content))
        violations.push({ file: entry, rule: rule.name })
    }
  }
  return violations
}
