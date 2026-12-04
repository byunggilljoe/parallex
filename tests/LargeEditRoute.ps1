# Run in the signed-in Windows guest with the UTM share connected.
param([string]$ShareRoot = '\\localhost@9843\DavWWWRoot',
      [string]$WorkerScript = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\windows\EditSync.ps1')))
$ErrorActionPreference = 'Stop'
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($WorkerScript, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw ($errors | Out-String) }
foreach ($fn in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]}, $false)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}
$trace = [Collections.Generic.List[string]]::new()
$newRequest = (Get-Command New-EditDavRequest).ScriptBlock
function New-EditDavRequest([Uri]$uri, [string]$method) {
    $trace.Add("$method $($uri.AbsolutePath)")
    & $newRequest $uri $method
}
function Assert-Route([bool]$windows) {
    if (!($trace -like '*Parallex-LargeFiles.txt')) { throw 'Transfer did not read the current preference' }
    $directData = @($trace | Where-Object { $_ -match '^(GET|PUT) ' -and $_ -notlike '*Parallex-LargeFiles.txt' })
    if (($directData.Count -eq 0) -ne $windows) { throw "Unexpected payload route: $trace" }
    $trace.Clear()
}

$id = 'Parallex-RouteTest-' + [guid]::NewGuid().ToString('N')
$work = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) $id)).FullName
$root = Join-Path $ShareRoot $id
$stage = Join-Path $root 'stage'
try {
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    $marker = Join-Path $root 'Parallex-LargeFiles.txt'
    $seed = Join-Path $stage 'report.hwpx'
    $uri = Get-EditDavUri $seed
    $sizeProbe = Join-Path $work 'size.tmp'
    $f = [IO.File]::Create($sizeProbe)
    try { $f.SetLength(50000000) } finally { $f.Dispose() }
    if ((Test-WindowsEditTransfer $uri $sizeProbe $root) -or $trace.Count) { throw 'Boundary size consulted preference' }
    $f = [IO.File]::OpenWrite($sizeProbe)
    try { $f.SetLength(50000001) } finally { $f.Dispose() }
    if ((Test-WindowsEditTransfer $uri $sizeProbe $root) -or !$trace.Count) { throw 'Missing preference did not default to streaming' }
    foreach ($value in @('stream','WINDOWS','windowsX',('windows'+[char]10+'other'),'windows',('windows'+[char]13+[char]10))) {
        [IO.File]::WriteAllText($marker, $value)
        if ((Test-WindowsEditTransfer $uri $sizeProbe $root) -ne ($value -cmatch '\Awindows(?:\r?\n)?\z')) {
            throw "Incorrect preference parsing for '$value'"
        }
    }
    $trace.Clear()
    if ((Test-WindowsEditTransfer $null $sizeProbe $root) -or $trace.Count) { throw 'Non-UTM transfer consulted preference' }

    # Use the >50MB size probe for the decision and transfer only small test documents.
    $chooseRoute = (Get-Command Test-WindowsEditTransfer).ScriptBlock
    function Test-WindowsEditTransfer($uri, $payload, $shareRoot) { & $chooseRoute $uri $sizeProbe $shareRoot }
    [IO.File]::WriteAllText($seed,'original')
    $file = Join-Path $work 'report.hwpx'
    Restore-WorkingFile $seed $file $null $root
    Assert-Route $true
    if ([IO.File]::ReadAllText($file) -cne 'original') { throw 'Windows import failed' }
    $entry = [pscustomobject]@{file=$file; localDir=$work; sharedDir=$stage; lastHash=''; sent=''; observed=''}
    $siblings = @{}
    [IO.File]::WriteAllText($marker,'stream')
    [IO.File]::WriteAllText($file,'revision')
    Publish-Session $entry $siblings $root
    Publish-Session $entry $siblings $root
    Assert-Route $false
    $revision = (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
    if ([IO.File]::ReadAllText((Join-Path $stage 'latest.txt')) -cne $revision) { throw 'Stream save failed' }

    [IO.File]::WriteAllText($marker,'windows')
    [IO.File]::Delete($file)
    Restore-WorkingFile $seed $file $null $root
    Assert-Route $true
    if ([IO.File]::ReadAllText($file) -cne 'revision') { throw 'Windows latest revision restore failed' }
    $sibling = Join-Path $work 'renamed.hwpx'
    [IO.File]::WriteAllText($sibling,'second document')
    Publish-Session $entry $siblings $root
    Publish-Session $entry $siblings $root
    Assert-Route $true
    $manifest = @(Get-ChildItem -LiteralPath $stage -Filter 'save-as-*.json')
    if ($manifest.Count -ne 1) { throw 'Missing Windows Save As revision' }
    $hash = ([IO.File]::ReadAllText($manifest[0].FullName) | ConvertFrom-Json).hash
    $dest = Join-Path $stage ($hash + '.bin')
    if ([IO.File]::ReadAllText($dest) -cne 'second document') { throw 'Wrong Save As content' }
    $failed = $false
    try { Publish-EditPayload $file $dest $hash $root } catch { $failed = $true }
    if (!$failed -or [IO.File]::ReadAllText($dest) -cne 'second document') { throw 'Failed Windows verification damaged the previous version' }
    Publish-EditPayload $sibling $dest $hash $root
    Assert-Route $true
    Write-Output 'PASS: exact limit, live preferences, Windows/stream transfers, Save As, restore and safe retry'
} finally {
    try {
        $collection = Get-EditDavUri $root
        if ($collection) { (New-EditDavRequest ([Uri]($collection.AbsoluteUri + '/')) DELETE).GetResponse().Dispose() }
    } finally { [IO.Directory]::Delete($work,$true) }
}
