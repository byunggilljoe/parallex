# powershell.exe -NoProfile -File tests/Autologon.ps1
# Exercise the real ZIP/cache and user-task command with test data. No network,
# registry, guest sign-in, or elevated process is needed.
$ErrorActionPreference = 'Stop'
$entry = Join-Path (Split-Path $PSScriptRoot) 'windows/OpenAutologon.ps1'
$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$savedPrograms = $env:ProgramW6432
$savedArch = $env:PROCESSOR_ARCHITEW6432
$savedProcessArch = $env:PROCESSOR_ARCHITECTURE
$nativeArch = 12
$user = 'Demo'
$online = $true
$cancel = $false
$signedBy = 'Microsoft Corporation'
$product = 'Sysinternals Autologon'
$counts = @{ Downloads=0; Launches=0 }

function Get-CimInstance($ClassName, $Property) {
    switch ($ClassName) {
        'Win32_ComputerSystem' { @{UserName=$user} }
        'Win32_Processor' { @{Architecture=$nativeArch} }
        default { throw "Unexpected CIM class $ClassName" }
    }
}
function Get-Item($LiteralPath) { @{VersionInfo=@{ProductName=$product}} }
function Get-AuthenticodeSignature($LiteralPath) {
    $signer = [pscustomobject]@{Name=$signedBy}
    $signer | Add-Member ScriptMethod GetNameInfo { $this.Name }
    $status = if ([IO.File]::ReadAllText($LiteralPath) -eq 'test-signed-file') { 'Valid' } else { 'HashMismatch' }
    @{Status=$status; SignerCertificate=$signer}
}
function Invoke-WebRequest($Uri, $OutFile, $TimeoutSec, $ErrorAction, [switch]$UseBasicParsing) {
    if ($Uri -cne 'https://download.sysinternals.com/files/AutoLogon.zip') { throw 'Unexpected URL' }
    $counts.Downloads++
    if (!$online) { throw 'Simulated network failure' }
    [IO.File]::Copy((Join-Path $temp 'official.zip'), $OutFile)
}
function Invoke-ParallexUserTask($ScriptText) { & ([scriptblock]::Create($ScriptText)) }
function Start-Process($FilePath, $WorkingDirectory, $Verb, $ErrorAction, $ArgumentList) {
    if ($FilePath -ne $expected -or $WorkingDirectory -ne [IO.Path]::GetDirectoryName($expected) -or
        $Verb -cne 'RunAs' -or $PSBoundParameters.ContainsKey('ArgumentList') -or
        [IO.File]::ReadAllText($FilePath) -cne 'test-signed-file') { throw 'Invalid GUI launch' }
    if ($cancel) { throw [ComponentModel.Win32Exception]::new(1223) }
    $counts.Launches++
}
function Expect($status) {
    $result = @(& $entry)
    if ($result.Count -ne 1 -or $result[0] -cne $status) { throw "Expected '$status'; received '$result'." }
}
try {
    $env:ProgramW6432 = $temp
    # The x64 QEMU guest agent on Windows 11 ARM has this environment.
    $env:PROCESSOR_ARCHITEW6432 = $null
    $env:PROCESSOR_ARCHITECTURE = 'AMD64'
    $expected = [IO.Path]::GetFullPath((Join-Path $temp 'Parallex/Sysinternals/Autologon64a.exe'))
    $files = Join-Path $temp 'zip-entries'
    [IO.Directory]::CreateDirectory($files) | Out-Null
    foreach ($file in 'Autologon64a.exe', 'Autologon64.exe', 'Autologon.exe') {
        [IO.File]::WriteAllText((Join-Path $files $file), 'test-signed-file')
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($files, (Join-Path $temp 'official.zip'))
    $user = $null; Expect 'sign-in-required'
    if ($counts.Downloads -ne 0) { throw 'Download started without an interactive user.' }
    $user = 'Demo'; $online = $false; Expect 'download-unavailable'
    $online = $true; $signedBy = 'Different Publisher'; Expect 'verification-failed'
    $signedBy = 'Microsoft Corporation'; $product = 'Other tool'; Expect 'verification-failed'
    if ([IO.File]::Exists($expected) -or $counts.Launches) { throw 'Untrusted utility was installed or launched.' }
    $product = 'Sysinternals Autologon'; Expect 'opened'
    $online = $false; $before = $counts.Downloads; Expect 'opened'
    $cancel = $true; Expect 'elevation-cancelled'; $cancel = $false
    if ($counts.Downloads -ne $before) { throw 'Verified cached app required a download.' }
    [IO.File]::WriteAllText($expected, 'damaged'); Expect 'download-unavailable'
    $online = $true; Expect 'opened'
    if ($counts.Launches -ne 3) { throw "Unexpected launch count $($counts.Launches)." }
    $nativeArch = 9
    $expected = Join-Path ([IO.Path]::GetDirectoryName($expected)) 'Autologon64.exe'
    Expect 'opened'
    $nativeArch = 0
    $expected = Join-Path ([IO.Path]::GetDirectoryName($expected)) 'Autologon.exe'
    Expect 'opened'
    $before = $counts.Downloads
    $nativeArch = 5; Expect 'unsupported-architecture'
    $nativeArch = $null; Expect 'unsupported-architecture'
    if ($counts.Downloads -ne $before -or $counts.Launches -ne 5) { throw 'Unsupported CPU triggered an install or launch.' }
    'Verified native ARM64, x64 and x86 tool selection, sign-in, signed downloads, offline cache, cache repair and UAC cancellation.'
} finally {
    $env:ProgramW6432 = $savedPrograms
    $env:PROCESSOR_ARCHITEW6432 = $savedArch
    $env:PROCESSOR_ARCHITECTURE = $savedProcessArch
    if ([IO.Directory]::Exists($temp)) { [IO.Directory]::Delete($temp, $true) }
}
