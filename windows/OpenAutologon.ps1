# The guest agent prepares the signed tool in Program Files. Only the
# interactive Windows app receives the user's sign-in details.
function Test-ParallexAutologon([string]$Path) {
    if (![IO.File]::Exists($Path)) { return $false }
    $signature = Get-AuthenticodeSignature -LiteralPath $Path
    return $signature.Status -eq 'Valid' -and
        $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -ceq 'Microsoft Corporation' -and
        (Get-Item -LiteralPath $Path).VersionInfo.ProductName -ceq 'Sysinternals Autologon'
}

if (!(Get-CimInstance Win32_ComputerSystem).UserName) { 'sign-in-required'; return }

# An emulated x64 guest agent can report AMD64 on ARM64 Windows.
$cpu = Get-CimInstance Win32_Processor -Property Architecture | Select-Object -First 1
$name = switch ($cpu.Architecture) {
    12 { 'Autologon64a.exe' }
    9  { 'Autologon64.exe' }
    0  { 'Autologon.exe' }
}
if (!$name) { 'unsupported-architecture'; return }
$programs = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$dir = Join-Path $programs 'Parallex\Sysinternals'
$exe = Join-Path $dir $name
if (!(Test-ParallexAutologon $exe)) {
    $stage = Join-Path $dir ([guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    try {
        $zip = Join-Path $stage 'AutoLogon.zip'
        try {
            Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri 'https://download.sysinternals.com/files/AutoLogon.zip' -OutFile $zip -ErrorAction Stop
        } catch { 'download-unavailable'; return }
        $candidate = Join-Path $stage $name
        try {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $archive = [IO.Compression.ZipFile]::OpenRead($zip)
            try { [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry($name), $candidate) }
            finally { $archive.Dispose() }
        } catch { 'verification-failed'; return }
        if (!(Test-ParallexAutologon $candidate)) { 'verification-failed'; return }
        try {
            if ([IO.File]::Exists($exe)) { [IO.File]::Replace($candidate, $exe, [NullString]::Value) }
            else { [IO.File]::Move($candidate, $exe) }
        } catch [IO.IOException] {
            # Another request can finish installing the same tool first.
            if (!(Test-ParallexAutologon $exe)) { throw }
        }
    } finally { [IO.Directory]::Delete($stage, $true) }
}

$encodedPath = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($exe))
$open = @'
$exe = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('AUTOLOGON_PATH'))
try {
    Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -Verb RunAs -ErrorAction Stop
    'opened'
} catch {
    $reason = $_.Exception
    while ($reason) {
        if ($reason -is [ComponentModel.Win32Exception] -and $reason.NativeErrorCode -eq 1223) { 'elevation-cancelled'; return }
        $reason = $reason.InnerException
    }
    'launch-failed'
}
'@
Invoke-ParallexUserTask ($open.Replace('AUTOLOGON_PATH', $encodedPath))
