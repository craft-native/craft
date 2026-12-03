import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { runKotlinFixture } from './testing'

/**
 * A one-line `TextInput` with `suggestions` shows them in a dropdown anchored
 * to the field (craft#623). The rows and the highlight live in a model apart
 * from any view, run here as shipped: lifted from the template, with org.json.
 */
const activity = readFileSync(join(import.meta.dir, '../templates/MainActivityNative.kt.template'), 'utf8')

/** A top-level declaration of the template, from its line to the closing brace at the start of a line. */
function topLevel(start: string): string {
  const from = activity.indexOf(start)
  if (from < 0) throw new Error(`${start} is no longer in the template`)
  const end = activity.indexOf('\n}\n', from)
  return activity.slice(from, end + 2)
}

test('reads suggestions, keeps the highlight on its row, wraps it, and stays closed until the next edit', async () => {
  const source = `
import org.json.JSONArray
import org.json.JSONObject

${topLevel('internal data class CraftSuggestion(')}

${topLevel('internal class CraftSuggestionState {')}

fun main() {
    val rows = CraftSuggestion.parse(JSONArray("""[
        {"id": "a1", "title": "1 Main Street", "subtitle": "Springfield", "icon": "mappin"},
        {"id": 42, "title": "1 Main Avenue", "subtitle": ""},
        {"title": "no id"}, {"id": "x"}, 7,
        {"id": "a3", "title": "1 Maine Road"}
    ]"""))!!
    check(rows.map { it.id } == listOf("a1", "42", "a3")) { "rows were misread: $rows" }
    check(rows[0].subtitle == "Springfield" && rows[0].icon == "mappin" && rows[1].subtitle == null) { "row fields were misread: $rows" }
    check(CraftSuggestion.parse(null) == null && CraftSuggestion.parse("rows") == null) { "a missing prop read as rows" }

    val state = CraftSuggestionState()
    state.update(rows, loading = false, emptyText = null)
    check(state.wanted(focused = true, hasText = true) && !state.wanted(focused = false, hasText = true)) { "the list ignored focus" }
    // Down from nothing highlights the first row, and wraps through "nothing highlighted".
    check(state.move(1)?.id == "a1" && state.move(1)?.id == "42" && state.move(1)?.id == "a3")
    check(state.move(1) == null && state.highlighted == -1) { "down from the last row did not leave the rows" }
    check(state.move(-1)?.id == "a3" && state.move(-1)?.id == "42") { "up did not wrap to the last row" }
    // New rows keep the highlight on the same row, or drop it when the row went.
    state.update(listOf(rows[2], rows[1]), loading = false, emptyText = null)
    check(state.highlighted == 1) { "the highlight did not follow its row: \${state.highlighted}" }
    state.update(listOf(rows[0]), loading = false, emptyText = null)
    check(state.highlighted == -1) { "the highlight stayed on a row that went" }
    // A pick closes the list until the next edit; Down reopens it.
    state.update(rows, loading = false, emptyText = null)
    check(state.pick(2)?.id == "a3" && state.dismissed && !state.wanted(focused = true, hasText = true)) { "a pick did not close the list" }
    state.update(rows, loading = false, emptyText = null)
    check(!state.wanted(focused = true, hasText = true)) { "the same rows again reopened a picked list" }
    state.edited()
    check(state.wanted(focused = true, hasText = true)) { "an edit did not reopen the list" }
    state.close()
    check(state.reopen() && state.wanted(focused = true, hasText = true)) { "Down did not reopen a dismissed list" }
    check(state.pick(9) == null) { "a pick outside the rows was taken" }
    // Loading shows a status row; the empty text shows only once something is typed.
    state.update(emptyList(), loading = true, emptyText = "No matches")
    check(state.count == 1 && state.statusRow == "Searching…" && state.wanted(focused = true, hasText = false))
    state.update(emptyList(), loading = false, emptyText = "No matches")
    check(state.statusRow == "No matches" && !state.wanted(focused = true, hasText = false) && state.wanted(focused = true, hasText = true))
    state.update(emptyList(), loading = false, emptyText = "")
    check(state.count == 0 && !state.wanted(focused = true, hasText = true)) { "an empty list without empty text showed" }
}
`
  await runKotlinFixture(source, ['org.json:json:20250517'])
}, 300_000)

test('a field gets the dropdown only with suggestions, and the keys and events reach it', () => {
  expect(activity).toContain('if (props.opt("suggestions") is org.json.JSONArray && !multiline) {')
  expect(activity).toContain('suggestions?.close()\n                    suggestions = null\n                    screen.suggestionHandlers.remove(this)')
  // Anchored to the field, without taking the keyboard or focus.
  expect(activity).toContain('popup.anchorView = input')
  expect(activity).toContain('popup.isModal = false')
  expect(activity).toContain('popup.inputMethodMode = android.widget.PopupWindow.INPUT_METHOD_NEEDED')
  // A hardware keyboard's keys go to the list first, and Enter's release does not submit after a pick.
  expect(activity).toContain('if (suggestions?.key(keyCode) == true) { suggestionKeyDown = keyCode; return true }')
  expect(activity).toContain('if (keyCode == suggestionKeyDown) { suggestionKeyDown = -1; return true }')
  expect(activity).toContain('if ((view as? CraftNativeTextField)?.suggestions?.key(KeyEvent.KEYCODE_ENTER) == true) return@setOnEditorActionListener true')
  // Typing and focus reopen it, leaving the field closes it, and it goes with its field.
  expect(activity).toContain('if (screen.suppressedTextChanges.remove(this@apply)) return\n                            suggestions?.edited()')
  expect(activity).toContain('if (focused) (view as? CraftNativeTextField)?.suggestions?.edited()\n                    else (view as? CraftNativeTextField)?.suggestions?.dismiss()')
  expect(activity).toContain('(it as? CraftNativeTextField)?.let { field -> field.suggestions?.close(); field.suggestions = null }')
  for (const event of ['onSuggestionHighlight', 'onSuggestionSelect', 'onSuggestionsDismiss'])
    expect(activity).toContain(`fire("${event}"`)
})
