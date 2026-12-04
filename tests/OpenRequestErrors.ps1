# Isolated worker/reader test. Document dispatch is replaced by a counter.
param(
    [string]$EditSource = (Join-Path $PSScriptRoot '..\windows\EditSync.ps1'),
    [string]$WindowSource = (Join-Path $PSScriptRoot '..\windows\WindowView.cs')
)
$ErrorActionPreference = 'Stop'
$tokens = $null; $issues = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($EditSource,[ref]$tokens,[ref]$issues)
if ($issues.Count) { throw ($issues | Out-String) }
foreach ($f in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]},$false)) {
    . ([scriptblock]::Create($f.Extent.Text))
}
Add-Type -Path $WindowSource -ReferencedAssemblies System.Drawing,System.Windows.Forms,System.Web.Extensions,System.Core
$type = [Parallex.WindowService].Assembly.GetType('Parallex.OpenRequestIssue')
$flags = [Reflection.BindingFlags]'NonPublic,Instance'
$refresh = $type.GetMethod('Refresh', $flags)
$temp = Join-Path ([IO.Path]::GetTempPath()) ('ParallexOpenIssue-' + [guid]::NewGuid())
$local = Join-Path $temp 'local'
$work = Join-Path $local 'Edits'
$root = (Join-Path $temp 'share') + '\'
$queue = Join-Path $root 'Parallex Edit Inbox'
$entries = @{}
$edit = [guid]::NewGuid().ToString('D')
$view = [guid]::NewGuid().ToString('D')
$peer = [guid]::NewGuid().ToString('D')
$viewDir = Join-Path $root ('Parallex View\' + $view)
$job = [IO.FileInfo](Join-Path $queue ($view + '.json'))
$issue = Join-Path $local ('OpenErrors\' + $view + '.txt')
$failed = Join-Path $queue ($view + '.failed')
$constructor = $type.GetConstructor($flags,$null,[type[]]@([string]),$null)
$reader = $constructor.Invoke([object[]]@([string]$issue))
$now = [DateTime]::UtcNow
$counts = @{dispatches=0; attempts=0}
$mode = 'limit'
function Restore-WorkingFile($stage,$file,$baseline) {
    $counts.attempts++
    $code = if ([IO.File]::Exists($issue)) { [IO.File]::ReadAllText($issue) }
    if ($mode -eq 'limit' -and $code -ne 'copying') { throw 'First transfer failed to announce progress.' }
    if ($mode -eq 'ok' -and $code -ne 'size') { throw 'Retry overwrote its useful error with generic progress.' }
    if ($mode -eq 'limit') { throw [IO.IOException]::new('private document detail', -2147024673) } # 0x800700DF
    [IO.File]::WriteAllText($file, 'test')
    if ($mode -eq 'close-in-transfer') { [IO.File]::WriteAllText((Join-Path $viewDir 'document-closed'), '') }
}
function Invoke-Item($LiteralPath) { $counts.dispatches++ }
function Write-Job([string]$relative) {
    [IO.File]::WriteAllText($job.FullName,(@{path=$relative;editSession=$edit} | ConvertTo-Json -Compress))
}
try {
    foreach ($dir in @($local,$queue,$viewDir)) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
    $relative = 'Parallex Documents/open-test/sample.hwp'
    Write-Job $relative
    Set-OpenRequestIssue $peer 'denied'
    Invoke-EditOpenRequest $job $root $queue $entries
    if (![IO.File]::Exists($job.FullName) -or [IO.File]::Exists($failed) -or [IO.File]::ReadAllText($issue) -ne 'size') {
        throw 'Transfer error was not reported and retained for retry.'
    }
    if (!$refresh.Invoke($reader,@($now)) -or $reader.Message -notmatch '[\uAC00-\uD7AF]' -or $reader.Message -match 'private document detail') {
        throw 'Expected a safe localized launch error.'
    }
    $mode = 'ok'
    Invoke-EditOpenRequest $job $root $queue $entries
    if ($counts.dispatches -ne 1 -or [IO.File]::Exists($job.FullName) -or [IO.File]::Exists($issue) -or
        !$refresh.Invoke($reader,@($now.AddSeconds(2))) -or $reader.Message) { throw "Recovery failed: launches=$($counts.dispatches), pending=$([IO.File]::Exists($job.FullName)), issue=$([IO.File]::Exists($issue)), detail=$([IO.File]::ReadAllText((Join-Path $local 'edit-error.txt')))" }

    Write-Job '../outside.hwp'
    Invoke-EditOpenRequest $job $root $queue $entries
    if (![IO.File]::Exists($failed) -or [IO.File]::Exists($job.FullName) -or [IO.File]::ReadAllText($issue) -ne 'invalid') {
        throw 'Invalid open was not available for a Finder retry.'
    }
    [IO.File]::Delete($failed) # Finder consumes this marker when posting its retry.
    Write-Job $relative
    $mode = 'close-in-transfer'
    Invoke-EditOpenRequest $job $root $queue $entries
    if ($counts.dispatches -ne 1 -or [IO.File]::Exists($job.FullName) -or [IO.File]::Exists($issue)) {
        throw 'A document was launched after the viewer closed during transfer.'
    }
    [IO.File]::Delete((Join-Path $viewDir 'document-closed'))
    [IO.File]::WriteAllText((Join-Path $viewDir 'closed'),'')
    Write-Job $relative
    $previousAttempts = $counts.attempts
    Invoke-EditOpenRequest $job $root $queue $entries
    if ($counts.attempts -ne $previousAttempts -or $counts.dispatches -ne 1 -or [IO.File]::Exists($job.FullName) -or
        [IO.File]::ReadAllText((Join-Path $local ('OpenErrors\' + $peer + '.txt'))) -ne 'denied') {
        throw 'Closed job was retried or a different request was affected.'
    }
    'PASS: transient recovery, safe launch errors, permanent retry, and cancellation before/during transfer.'
} finally { if ([IO.Directory]::Exists($temp)) { [IO.Directory]::Delete($temp,$true) } }
