param([switch]$Install, [string]$ShareRoot, [switch]$NoStart)
$ErrorActionPreference = 'Stop'
$local = Join-Path $env:LOCALAPPDATA 'Parallex'
$config = Join-Path $local 'view-share.txt'
if ($Install) {
    if (!$ShareRoot) { $ShareRoot = $PSScriptRoot }
    [IO.Directory]::CreateDirectory($local) | Out-Null
    [IO.File]::WriteAllText($config, $ShareRoot)
    foreach ($name in 'WindowView.ps1','WindowView.cs') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $local $name) -Force
    }
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'Parallex Window View.lnk'))
    $link.TargetPath = Join-Path $PSHOME 'powershell.exe'
    $link.Arguments = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + (Join-Path $local 'WindowView.ps1') + '"'
    $link.Save()
    if (!$NoStart) { $shell.Run(('"' + $link.TargetPath + '" ' + $link.Arguments), 0, $false) | Out-Null }
    return
}
$mutex = New-Object System.Threading.Mutex($false, 'Local\ParallexWindowView')
try {
    try { $owner = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owner = $true }
    if (!$owner) { return }
    Add-Type -Path (Join-Path $PSScriptRoot 'WindowView.cs') -ReferencedAssemblies System.Drawing,System.Windows.Forms,System.Web.Extensions,System.Core
    [Parallex.WindowService]::Run([IO.File]::ReadAllText($config), $local)
} catch {
    [IO.File]::WriteAllText((Join-Path $local 'window-error.txt'), $_.ToString())
    throw
} finally {
    if ($owner) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
