# Run in the signed-in Windows guest with the UTM share connected.
param([string]$ShareRoot = '\\localhost@9843\DavWWWRoot',
      [string]$WorkerScript = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\windows\EditSync.ps1')))
$ErrorActionPreference = 'Stop'
$tokens = $null
$issues = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($WorkerScript, [ref]$tokens, [ref]$issues)
if ($issues.Count) { throw ($issues | Out-String) }
foreach ($fn in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]}, $false)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}
$id = 'Parallex-LargeTransfer-' + [guid]::NewGuid().ToString('N')
$work = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) $id)).FullName
$stage = Join-Path $ShareRoot $id
try {
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    $name = ([string][char]0xD55C).Normalize([Text.NormalizationForm]::FormD) + ' #50%+ test.hwpx'
    $seed = Join-Path $stage $name
    $localSeed = Join-Path $work 'before.hwpx'
    $stream = [IO.File]::Create($localSeed)
    try { $stream.WriteByte(31); $stream.Position = 52428806; $stream.WriteByte(197) } finally { $stream.Dispose() }
    $before = (Get-FileHash -LiteralPath $localSeed).Hash.ToLowerInvariant()
    $uri = Get-EditDavUri $seed
    if (!$uri -or $uri.AbsoluteUri -notlike '*%23*%25*%2B*') { throw 'Mapped WebDAV path was not encoded' }
    if (Get-EditDavUri 'C:\work\unrelated.docx') { throw 'Local file was redirected' }
    if (Get-EditDavUri '\\example.invalid\DavWWWRoot\unrelated.docx') { throw 'Other UNC server was redirected' }
    Publish-EditPayload $localSeed $seed $before
    $working = Join-Path $work $name
    Restore-WorkingFile $seed $working $before
    if ((Get-FileHash -LiteralPath $working).Hash -ne $before) { throw 'Large initial working copy changed' }
    $stream = [IO.File]::Open($working, [IO.FileMode]::Append)
    try { $stream.WriteByte(43) } finally { $stream.Dispose() }
    $after = (Get-FileHash -LiteralPath $working).Hash.ToLowerInvariant()
    $entry = [pscustomobject]@{file=$working; localDir=$work; sharedDir=$stage; lastHash=$before; sent=''; observed=''}
    Publish-Edit $entry
    Publish-Edit $entry
    if ([IO.File]::ReadAllText((Join-Path $stage 'latest.txt')) -ne $after) { throw 'Large revision not committed' }
    [IO.File]::Delete($working)
    Restore-WorkingFile $seed $working $before
    if ((Get-FileHash -LiteralPath $working).Hash -ne $after) { throw 'Large saved revision not restored' }
    $bad = Join-Path $work 'wrong.tmp'
    [IO.File]::WriteAllText($bad,'incomplete')
    $rejected = $false
    try { Publish-EditPayload $bad $seed $before } catch { $rejected = $true }
    if (!$rejected -or (Read-EditDavFile $uri $null) -ne $before) { throw 'Unverified replacement changed the seed' }
    Write-Output "Passed large initial import, publish, restore and failed replacement ($((Get-Item -LiteralPath $working).Length) bytes)"
} finally {
    try {
        # The redirector may cache members renamed via HTTP MOVE. Delete the
        # private collection on the server without walking that cached listing.
        $collection = Get-EditDavUri $stage
        if ($collection) {
            $delete = New-EditDavRequest ([Uri]($collection.AbsoluteUri + '/')) DELETE
            $delete.GetResponse().Dispose()
        } elseif ([IO.Directory]::Exists($stage)) { [IO.Directory]::Delete($stage,$true) }
    } finally { [IO.Directory]::Delete($work,$true) }
}
