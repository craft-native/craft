# Exercises the page half of the window namespace: evaluate, centre, go
# fullscreen, and replace the document twice without losing the bridge.
#
# Everything here is checkable without touching the mouse or the keyboard, and
# two of the checks are the ones an app breaks on silently:
#
#   - `executeJavaScript` has to return the value the script produced, and has to
#     keep a global alive between two calls. A bridge that rebuilds its context
#     per request passes a single call and fails the second.
#   - `loadHTML` and `loadURL` replace the document. The bridge script is
#     installed for documents created later, not just the first one, so the new
#     document must still find `craft` -- otherwise every navigation kills the
#     page's only connection to the app.
#
# A failure after a navigation is diagnosable rather than silent: each stage
# appends to the result file before navigating, so what is missing names the
# stage that broke.
#
# ASCII only: PowerShell 5.1 reads a BOM-less script as ANSI.
[CmdletBinding()]
param(
    [string] $CraftExe = '',
    [int]    $TimeoutSeconds = 90
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $CraftExe) { $CraftExe = Join-Path $root 'packages\zig\zig-out\bin\craft.exe' }
if (-not (Test-Path $CraftExe)) {
    Write-Host "SKIP: $CraftExe is not built (run: zig build -Doptimize=ReleaseSafe)" -ForegroundColor Yellow
    exit 2
}

$htmlPath = Join-Path $env:TEMP 'craft-page-probe.html'
$thirdPath = Join-Path $env:TEMP 'craft-page-probe-third.html'
$resultPath = Join-Path $env:TEMP 'craft-page-result.txt'
$logErr = Join-Path $env:TEMP 'craft-page-probe.err.txt'
Remove-Item $resultPath, $logErr -Force -ErrorAction SilentlyContinue
$thirdUrl = 'file:///' + $thirdPath.Replace('\', '/')

# The document `loadURL` navigates to. It runs the bridge, so if it reports
# anything at all the bridge survived a real navigation.
$third = @'
<!doctype html>
<meta charset="utf-8">
<title>third</title>
<script>
  (async function () {
    const out = [];
    try {
      out.push('URLBRIDGE=' + ((typeof craft === 'object' && craft && craft.window) ? 'ok' : 'missing'));
      const value = await craft.window._call('executeJavaScript', { code: '2+2' });
      out.push('EXECAFTER=' + JSON.stringify(value));
      const bounds = await craft.window._call('getBounds');
      out.push('BOUNDSAFTER=' + (bounds && bounds.width > 0 ? 'ok' : 'bad'));
      const title = await craft.window._call('getTitle');
      out.push('TITLEAFTER=' + (title === 'html-loaded' ? 'ok' : 'saw:' + title));
    } catch (e) {
      out.push('P3ERR=' + ((e && (e.code || e.name)) || 'unknown'));
    }
    await craft.fs.appendFile('__RESULT__', out.join('\n') + '\n');
    await new Promise(function (r) { setTimeout(r, 600); });
    craft.window.setTitle('ALLDONE');
  })();
</script>
'@
$third = $third.Replace('__RESULT__', $resultPath.Replace('\', '\\'))
Set-Content -Path $thirdPath -Value $third -Encoding ASCII

$html = @'
<!doctype html>
<meta charset="utf-8">
<title>page probe</title>
<script>
  const out = [];
  const RESULT = '__RESULT_PATH__';
  const THIRD = '__THIRD_URL__';
  function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
  // There is no `craft.window.executeJavaScript`: the facade keeps the getters
  // and the evaluator behind `_call`, which is what the TypeScript
  // `Window.executeJavaScript` uses.
  function evaluate(code) { return craft.window._call('executeJavaScript', { code: code }); }
  async function flush() {
    await craft.fs.writeFile(RESULT, out.join('\n') + '\n');
    await wait(400);
  }

  (async function () {
    try {
      // The value the script produced, not just "it ran".
      out.push('EXEC1=' + JSON.stringify(await evaluate('1+1')));

      // A global set by one call, read by the next.
      await evaluate('window.__probe = 41; "set"');
      out.push('EXEC2=' + JSON.stringify(await evaluate('window.__probe + 1')));

      // `null` has to stay null: the facade used to turn every empty payload
      // into {}, which reads as a value that does not exist.
      out.push('EXECNULL=' + JSON.stringify(await evaluate('null')));

      // A script that throws must reject rather than quietly resolve.
      try {
        await evaluate('(function () { throw new Error("boom") })()');
        out.push('EXECTHROW=resolved');
      } catch (e) {
        out.push('EXECTHROW=' + ((e && (e.code || e.name)) || 'rejected') + '|' + ((e && e.message) || ''));
      }

      // Centre against the work area, measured from the outside afterwards.
      const screen = await craft.screen.getPrimary();
      await craft.window.center();
      await wait(600);
      const box = await craft.window._call('getBounds');
      const centreX = box.x + box.width / 2;
      const centreY = box.y + box.height / 2;
      const wantX = screen.workX + screen.workWidth / 2;
      const wantY = screen.workY + screen.workHeight / 2;
      out.push('CENTER=' + ((Math.abs(centreX - wantX) <= 16 && Math.abs(centreY - wantY) <= 16)
        ? 'ok' : centreX + ',' + centreY + ' vs ' + wantX + ',' + wantY));

      // Fullscreen is checked by the window's real size, not by a flag.
      await craft.window.setFullscreen(true);
      await wait(900);
      const full = await craft.window._call('getBounds');
      const covers = Math.abs(full.width - screen.width) <= 4 && Math.abs(full.height - screen.height) <= 4;
      out.push('FSON=' + (covers ? 'ok' : full.width + 'x' + full.height + ' vs ' + screen.width + 'x' + screen.height));

      await craft.window.setFullscreen(false);
      await wait(900);
      const back = await craft.window._call('getBounds');
      out.push('FSOFF=' + (back.width === box.width && back.height === box.height
        ? 'ok' : back.width + 'x' + back.height + ' vs ' + box.width + 'x' + box.height));

      await craft.window.setTitle('long-lived');
      await flush();
    } catch (e) {
      out.push('WERR=' + ((e && (e.code || e.name)) || 'unknown') + ':' + ((e && e.message) || ''));
      await flush();
    }

    // Replace the document. Whatever survives has to be the bridge installing
    // itself into a document it did not see created.
    const resultLiteral = JSON.stringify(RESULT);
    const second = [
      '<!doctype html><meta charset="utf-8"><title>second</title>',
      '<scr' + 'ipt>',
      '(async function () {',
      '  var line = "HTMLBRIDGE=" + ((typeof craft === "object" && craft && craft.window) ? "ok" : "missing");',
      '  try { var value = await craft.window._call("executeJavaScript", { code: "7*6" }); line += "\\nEXECHTML=" + JSON.stringify(value); }',
      '  catch (e) { line += "\\nEXECHTML=ERR:" + ((e && (e.code || e.name)) || "unknown"); }',
      '  await craft.fs.appendFile(' + resultLiteral + ', line + "\\n");',
      '  craft.window.setTitle("html-loaded");',
      '  setTimeout(function () { craft.window.loadURL(' + JSON.stringify(THIRD) + '); }, 900);',
      '})();',
      '</scr' + 'ipt>'
    ].join('\n');
    craft.window.loadHTML(second);
  })();
</script>
'@
$html = $html.Replace('__RESULT_PATH__', $resultPath.Replace('\', '\\'))
$html = $html.Replace('__THIRD_URL__', $thirdUrl)
Set-Content -Path $htmlPath -Value $html -Encoding ASCII

Get-Process craft -ErrorAction SilentlyContinue | Stop-Process -Force | Out-Null
Start-Sleep -Milliseconds 300

$proc = Start-Process -FilePath $CraftExe `
    -ArgumentList @('--html-file', $htmlPath, '-t', 'T0', '-w', '620', '--height', '420') `
    -PassThru -RedirectStandardError $logErr

$title = ''
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 150
    $live = Get-Process -Id $proc.Id -ErrorAction SilentlyContinue
    if (-not $live) { break }
    if ($live.MainWindowTitle) { $title = $live.MainWindowTitle }
    if ($title -like '*ALLDONE*') { break }
}
Start-Sleep -Milliseconds 300
Get-Process craft -ErrorAction SilentlyContinue | Stop-Process -Force

$result = [ordered]@{}
if (Test-Path $resultPath) {
    Write-Host '--- results ---'
    foreach ($line in (Get-Content $resultPath)) {
        Write-Host "  $line"
        $at = $line.IndexOf('=')
        if ($at -gt 0) { $result[$line.Substring(0, $at)] = $line.Substring($at + 1) }
    }
}

function Get-Value([string] $name) {
    if ($result.Contains($name)) { return $result[$name] }
    return ''
}

$failures = @()
if ($title -notlike '*ALLDONE*') { $failures += "the run did not reach the third document (window title '$title')" }
foreach ($key in $result.Keys) {
    if ($key -like '*ERR' -or $result[$key] -like 'ERR:*') { $failures += "$key said '$($result[$key])'" }
}

if ((Get-Value 'EXEC1') -ne '2') { $failures += "executeJavaScript('1+1') answered '$(Get-Value 'EXEC1')'" }
if ((Get-Value 'EXEC2') -ne '42') { $failures += "a value set by one call was not there for the next: '$(Get-Value 'EXEC2')'" }
if ((Get-Value 'EXECNULL') -ne 'null') { $failures += "executeJavaScript('null') answered '$(Get-Value 'EXECNULL')'" }
if ((Get-Value 'EXECTHROW') -eq 'resolved' -or (Get-Value 'EXECTHROW') -eq '') { $failures += "a throwing script did not reject: '$(Get-Value 'EXECTHROW')'" }
# The rejection carries a code, not the script's own message: WebView2 reports
# that through ICoreWebView2ScriptException, which this backend does not read.
# Recorded in the results so the day it starts saying more is visible.
if ((Get-Value 'CENTER') -ne 'ok') { $failures += "center() put the window at '$(Get-Value 'CENTER')'" }
if ((Get-Value 'FSON') -ne 'ok') { $failures += "setFullscreen(true) left the window at '$(Get-Value 'FSON')'" }
if ((Get-Value 'FSOFF') -ne 'ok') { $failures += "setFullscreen(false) left the window at '$(Get-Value 'FSOFF')'" }
if ((Get-Value 'HTMLBRIDGE') -ne 'ok') { $failures += "after loadHTML the document found '$(Get-Value 'HTMLBRIDGE')' instead of the bridge" }
if ((Get-Value 'EXECHTML') -ne '42') { $failures += "executeJavaScript after loadHTML answered '$(Get-Value 'EXECHTML')'" }
if ((Get-Value 'URLBRIDGE') -ne 'ok') { $failures += "after loadURL the document found '$(Get-Value 'URLBRIDGE')' instead of the bridge" }
if ((Get-Value 'EXECAFTER') -ne '4') { $failures += "executeJavaScript after loadURL answered '$(Get-Value 'EXECAFTER')'" }
if ((Get-Value 'BOUNDSAFTER') -ne 'ok') { $failures += "getBounds after loadURL answered '$(Get-Value 'BOUNDSAFTER')'" }
if ((Get-Value 'TITLEAFTER') -ne 'ok') { $failures += "the title set before the navigation was '$(Get-Value 'TITLEAFTER')'" }

Remove-Item $thirdPath -Force -ErrorAction SilentlyContinue

if ($failures.Count -gt 0) {
    Write-Host 'FAIL' -ForegroundColor Red
    foreach ($f in $failures) { Write-Host "  $f" -ForegroundColor Red }
    if (Test-Path $logErr) { Get-Content $logErr | Select-Object -Last 10 | ForEach-Object { "  log: $_" } }
    exit 1
}
Write-Host 'PASS: the page evaluates what it is given, and the bridge is still there after two document swaps' -ForegroundColor Green
exit 0
