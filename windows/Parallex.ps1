param([switch]$Install, [string]$ShareRoot, [switch]$NoStart)
$ErrorActionPreference = 'Stop'
$local = Join-Path $env:LOCALAPPDATA 'Parallex'
$rootFile = Join-Path $local 'share.txt'
if ($Install) {
    if (!$ShareRoot) { $ShareRoot = $PSScriptRoot }
    [IO.Directory]::CreateDirectory($local) | Out-Null
    [IO.File]::WriteAllText($rootFile, $ShareRoot)
    $worker = Join-Path $local 'Parallex.ps1'
    Copy-Item -LiteralPath $PSCommandPath -Destination $worker -Force
    $startup = [Environment]::GetFolderPath('Startup')
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path $startup 'Parallex.lnk'))
    $link.TargetPath = Join-Path $PSHOME 'powershell.exe'
    $link.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $worker + '"'
    $link.Save()
    if (!$NoStart) { $shell.Run(('"' + $link.TargetPath + '" ' + $link.Arguments), 0, $false) | Out-Null }
    Write-Host 'Parallex is ready. Keep this shared folder connected.'
    return
}

$mutex = New-Object System.Threading.Mutex($false, 'Local\ParallexDocuments')
try {
    try { $active = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $active = $true }
    if (!$active) { return }
    while ($true) {
        $root = [IO.File]::ReadAllText($rootFile).TrimEnd('\') + '\'
        $queue = [IO.Path]::Combine($root, 'Parallex Inbox')
        foreach ($job in @(Get-ChildItem -LiteralPath $queue -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            try {
                $request = [IO.File]::ReadAllText($job.FullName) | ConvertFrom-Json
                $relative = [string]$request.path
                if (!$relative -or [IO.Path]::IsPathRooted($relative) -or $relative -match '[:\\*?"<>|]' -or ($relative.Split('/') -contains '..')) {
                    throw 'Invalid document path.'
                }
                $path = [IO.Path]::GetFullPath((Join-Path $root $relative))
                if (!$path.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetExtension($path) -notin '.hwp','.hwpx','.doc','.docx','.xls','.xlsx','.ppt','.pptx') {
                    throw 'Unsupported document path.'
                }
                if (![IO.File]::Exists($path)) { throw 'Document was moved or cannot be read.' }
                switch ([IO.Path]::GetExtension($path).ToLowerInvariant()) {
                    { $_ -in '.xls','.xlsx' } { Start-Process -FilePath 'excel.exe' -ArgumentList ('"' + $path + '"'); break }
                    { $_ -in '.ppt','.pptx' } { Start-Process -FilePath 'powerpnt.exe' -ArgumentList ('"' + $path + '"'); break }
                    default { Invoke-Item -LiteralPath $path }
                }
            } catch {
                $message = $_.Exception.Message
                Rename-Item -LiteralPath $job.FullName -NewName ($job.BaseName + '.failed') -ErrorAction SilentlyContinue
                (New-Object -ComObject WScript.Shell).Popup($message, 10, 'Parallex', 48) | Out-Null
                continue
            }
            Remove-Item -LiteralPath $job.FullName
        }
        Start-Sleep -Seconds 2
    }
} finally {
    if ($active) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
