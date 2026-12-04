# Run with Windows PowerShell. All working documents and receipts are temporary.
param([string]$WorkerScript = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\windows\EditSync.ps1')))
$ErrorActionPreference = 'Stop'
$issues = $null
$tokens = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($WorkerScript, [ref]$tokens, [ref]$issues)
if ($issues.Count) { throw ($issues | Out-String) }
foreach ($definition in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]}, $false)) {
    . ([scriptblock]::Create($definition.Extent.Text))
}

function Request-Drain {
    $id = [guid]::NewGuid().ToString('D')
    [IO.File]::WriteAllText((Join-Path $control "drain-$id.request"), '')
    return $id
}
function Assert-Ready($id, $expected) {
    $ack = Join-Path $control "drain-$id.ready"
    if ([IO.File]::Exists($ack) -ne $expected) { throw "Unexpected drain state for $id (expected $expected)" }
    if ($expected -and [IO.File]::ReadAllText($ack) -cne $id) { throw 'Ready marker did not match its ticket' }
}
function Invoke-Scan {
    $tickets = @(Get-EditDrainRequests $root)
    $clean = $true
    $drained = if ($tickets.Count) { [ref]$clean } else { $null }
    foreach ($entry in $entries.Values) { Publish-Session $entry $siblings $root $drained }
    if ($tickets.Count -and $clean) { Confirm-EditDrain $root $work $tickets $entries $siblings }
}

$local = Join-Path ([IO.Path]::GetTempPath()) ('ParallexDrainTest-' + [guid]::NewGuid().ToString('N'))
$work = [IO.Directory]::CreateDirectory((Join-Path $local 'work')).FullName
$root = [IO.Directory]::CreateDirectory((Join-Path $local 'share')).FullName
$destination = [IO.Directory]::CreateDirectory((Join-Path $root 'stage')).FullName
$control = [IO.Directory]::CreateDirectory((Join-Path $root 'Parallex Power')).FullName
try {
    $id = [guid]::NewGuid().ToString('D')
    $dir = [IO.Directory]::CreateDirectory((Join-Path $work $id)).FullName
    $file = Join-Path $dir 'original.hwpx'
    [IO.File]::WriteAllText($file, 'first revision')
    $entry = [pscustomobject]@{file=$file;localDir=$dir;sharedDir=$destination;lastHash='';sent='';observed=''}
    [IO.File]::WriteAllText((Join-Path $dir 'session.json'), ($entry | ConvertTo-Json -Compress))
    $entries = @{}; $entries[$id] = $entry
    $siblings = @{}

    $ticket = Request-Drain
    Invoke-Scan; Assert-Ready $ticket $false       # first observation
    Invoke-Scan; Assert-Ready $ticket $false       # payload and marker published this pass
    $alias = Join-Path $dir 'another.hwpx'
    [IO.File]::WriteAllText($alias,'late Save As')
    Confirm-EditDrain $root $work @($ticket) $entries $siblings
    Assert-Ready $ticket $false                   # sibling created between scan and acknowledgement
    Invoke-Scan; Assert-Ready $ticket $false
    Invoke-Scan; Assert-Ready $ticket $false
    Invoke-Scan; Assert-Ready $ticket $true
    if (@(Get-EditDrainRequests $root).Count) { throw 'Repeated a completed ticket' }
    if (@(Get-ChildItem -LiteralPath $destination -Filter 'save-as-*.json').Count -ne 1) { throw 'Missing Save As manifest' }

    $cancelled = Request-Drain
    [IO.File]::Delete((Join-Path $control "drain-$cancelled.request"))
    $later = Request-Drain
    Confirm-EditDrain $root $work @($cancelled) $entries $siblings
    Assert-Ready $cancelled $false; Assert-Ready $later $false

    $source = [IO.File]::OpenWrite($file)
    try { $source.SetLength(50000001) } finally { $source.Dispose() }
    Confirm-EditDrain $root $work @($later) $entries $siblings
    Assert-Ready $later $false                    # large file changed after the first scan
    Invoke-Scan; Assert-Ready $later $false
    $entry.sharedDir = Join-Path $root 'unreachable-stage'
    Invoke-Scan; Assert-Ready $later $false       # upload failed; no receipt
    $entry.sharedDir = $destination
    Invoke-Scan; Assert-Ready $later $false
    Invoke-Scan; Assert-Ready $later $true
    $hash = [IO.File]::ReadAllText((Join-Path $destination 'latest.txt'))
    if ((Get-FileHash -LiteralPath (Join-Path $destination "$hash.bin")).Hash -ne $hash) { throw 'Missing large revision' }

    $missing = Request-Drain
    [IO.Directory]::Delete($dir,$true)            # removed historical working copy
    $unread = [IO.Directory]::CreateDirectory((Join-Path $work ([guid]::NewGuid().ToString('D')))).FullName
    [IO.File]::WriteAllText((Join-Path $unread 'session.json'), '{')
    Invoke-Scan; Assert-Ready $missing $false     # a working session failed to load
    [IO.Directory]::Delete($unread,$true)
    Invoke-Scan; Assert-Ready $missing $true
    'PASS original, Save As, late edits, big revisions, failed uploads, unique/cancelled tickets, missing historical work.'
} finally { [IO.Directory]::Delete($local,$true) }
