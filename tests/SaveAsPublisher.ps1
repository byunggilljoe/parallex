# Run with Windows PowerShell from the project tree.
param([string]$WorkerScript = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\windows\EditSync.ps1')))
$ErrorActionPreference = 'Stop'
$issues = $null
$tokens = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($WorkerScript, [ref]$tokens, [ref]$issues)
if ($issues.Count) { throw ($issues | Out-String) }
foreach ($definition in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]}, $false)) {
    . ([scriptblock]::Create($definition.Extent.Text))
}
$local = Join-Path ([IO.Path]::GetTempPath()) ('parallex-saveas-' + [guid]::NewGuid())
$work = [IO.Directory]::CreateDirectory((Join-Path $local 'work')).FullName
$stage = [IO.Directory]::CreateDirectory((Join-Path $local 'stage')).FullName
try {
    $file = Join-Path $work 'original.hwpx'
    [IO.File]::WriteAllText($file, 'original')
    $entry = [pscustomobject]@{file=$file; localDir=$work; sharedDir=$stage; lastHash=(Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant(); sent=''; observed=''}
    $siblings = @{}
    $name = ([string][char]0xD55C) + ([string][char]0xAE00) + ' 2.hwpx'
    $saveAs = Join-Path $work $name
    [IO.File]::WriteAllText($saveAs, 'first save')
    [IO.File]::WriteAllText((Join-Path $work '~$word.docx'), 'lock')
    [IO.File]::WriteAllText((Join-Path $work 'extra.tmp'), 'ignore')
    [IO.File]::WriteAllText((Join-Path $work '.hidden.docx'), 'ignore')
    foreach ($content in @('first save','revised document')) {
        [IO.File]::WriteAllText($saveAs, $content)
        Publish-Session $entry $siblings
        Publish-Session $entry $siblings
        $markers = @(Get-ChildItem -LiteralPath $stage -Filter 'save-as-*.json')
        if ($markers.Count -ne 1) { throw "Expected one sibling marker, got $($markers.Count). $(Get-Content -ErrorAction SilentlyContinue (Join-Path $local 'edit-error.txt'))" }
        $manifest = [IO.File]::ReadAllText($markers[0].FullName) | ConvertFrom-Json
        if ($manifest.name -cne $name -or $manifest.hash -cne (Get-FileHash -LiteralPath $saveAs).Hash.ToLowerInvariant()) { throw 'Bad Save As manifest' }
        $payload = Join-Path $stage ($manifest.hash + '.bin')
        if ([IO.File]::ReadAllText($payload) -cne $content) { throw 'Bad payload' }
    }
    if (Test-Path -LiteralPath (Join-Path $stage 'latest.txt')) { throw 'Save As modified the original' }
    if ((Get-OpenTarget $work $name) -cne $saveAs) { throw 'Selected the wrong working copy for reopen' }
    foreach ($bad in @('absent.hwp','..\outside.docx','C:\outside.docx','~$word.docx','', '..\original.hwpx')) {
        $rejected = $false
        try { Get-OpenTarget $work $bad | Out-Null } catch [IO.InvalidDataException] { $rejected = $true }
        if (!$rejected) { throw "Opened unexpected working copy: $bad" }
    }
    $seed = Join-Path $stage 'original.hwpx'
    [IO.File]::WriteAllText($seed, 'old import')
    Restore-WorkingFile $seed $file $manifest.hash
    if ([IO.File]::ReadAllText($file) -ne 'original') { throw 'Replaced a live local working file' }
    [IO.File]::Delete($file)
    $marker = Join-Path $stage 'latest.txt'
    [IO.File]::WriteAllText($marker, $manifest.hash)
    Restore-WorkingFile $seed $file $null
    if ([IO.File]::ReadAllText($file) -ne 'revised document') { throw 'Restored a stale import' }
    [IO.File]::Delete($file)
    [IO.File]::Delete($marker)
    Restore-WorkingFile $seed $file $manifest.hash
    if ([IO.File]::ReadAllText($file) -ne 'revised document') { throw 'Ignored the Mac recovery baseline' }
    [IO.File]::Delete($file)
    [IO.File]::Delete($payload)
    $rejected = $false
    try { Restore-WorkingFile $seed $file $manifest.hash } catch { $rejected = $true }
    if (!$rejected -or [IO.File]::Exists($file)) { throw 'Used obsolete import after payload was lost' }
    'PASS: Save As, repeated save, Korean working-name reopen, rejected missing/unsafe names, latest work recovery and stale seed refusal.'
} finally {
    [IO.Directory]::Delete($local, $true)
}
