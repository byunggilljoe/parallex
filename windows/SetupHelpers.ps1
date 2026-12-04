$installBody = @'
$plan = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('PLAN_PAYLOAD')) | ConvertFrom-Json
$share = '\\localhost@9843\DavWWWRoot'
$tag = [Guid]::Parse($plan.id).ToString('D')
$incoming = Join-Path $share ('Parallex-Setup-' + $tag)
$staging = Join-Path ([IO.Path]::GetTempPath()) ('Parallex-Setup-' + $tag)
$dir = Join-Path $env:LOCALAPPDATA 'Parallex'
$startup = [Environment]::GetFolderPath('Startup')
$session = (Get-Process -Id $PID).SessionId
$names = @('Parallex','EditSync','WindowView')
$files = @('Parallex.ps1','EditSync.ps1','WindowView.ps1','WindowView.cs')
function FindWorker($name) {
    $path = [Regex]::Escape((Join-Path $dir ($name+'.ps1')))
    $pattern = '(?:^|\s)-File\s+(?:"' + $path + '"|' + $path + ')(?:\s|$)'
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe' AND SessionId=$session" |
        Where-Object { $_.CommandLine -match $pattern }
}
function StopWorkers($name) {
    foreach ($item in @(FindWorker $name)) {
        $proc = Get-Process -Id $item.ProcessId -ErrorAction SilentlyContinue
        if ($proc) {
            Stop-Process -InputObject $proc -ErrorAction Stop
            if (!$proc.WaitForExit(5000)) { throw "$name did not exit." }
        }
    }
}
function StartWorker($name) {
    $path = Join-Path $dir ($name+'.ps1')
    $command = '"' + (Join-Path $PSHOME 'powershell.exe') + '" -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $path + '"'
    (New-Object -ComObject WScript.Shell).Run($command, 0, $false) | Out-Null
}
$lock = [Threading.Mutex]::new($false,'Local\ParallexSetup')
$owner = $false
try {
    try { $owner = $lock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owner = $true }
    if (!$owner) { throw 'Another Parallex installation is in progress.' }
    if ([IO.Directory]::Exists($staging)) { throw 'Staging directory already exists.' }
    [IO.Directory]::CreateDirectory($staging) | Out-Null
    $backup=Join-Path $staging 'backup'
    [IO.Directory]::CreateDirectory($backup) | Out-Null
    foreach ($file in $files) {
        $temp = Join-Path $staging $file
        Copy-Item -LiteralPath (Join-Path $incoming $file) -Destination $temp
        if ((Get-FileHash -LiteralPath $temp).Hash -ne $plan.hashes.$file) { throw "Transfer checksum mismatch: $file" }
        if ($file.EndsWith('.ps1')) {
            $tokens=$null; $errors=$null
            [Management.Automation.Language.Parser]::ParseFile($temp,[ref]$tokens,[ref]$errors) | Out-Null
            if ($errors.Count) { throw "$file did not parse: $($errors[0])" }
        }
    }
    Add-Type -Path (Join-Path $staging 'WindowView.cs') -ReferencedAssemblies System.Drawing,System.Windows.Forms,System.Web.Extensions,System.Core
    $paths = @($files + @('share.txt','edit-share.txt','view-share.txt') | ForEach-Object { Join-Path $dir $_ })
    $paths += @('Parallex.lnk','Parallex Edit Sync.lnk','Parallex Window View.lnk') | ForEach-Object { Join-Path $startup $_ }
    foreach ($path in $paths) {
        if ([IO.File]::Exists($path)) { Copy-Item -LiteralPath $path -Destination $backup }
    }
    # Existing edit sessions store absolute guest staging paths (often Z:\).
    # Keep that spelling when its unique staging token proves it is this share.
    $roots = @{}
    $settings = @{Parallex='share.txt'; EditSync='edit-share.txt'; WindowView='view-share.txt'}
    foreach ($name in $names) {
        $roots[$name] = $share
        $setting = Join-Path $dir $settings[$name]
        if ([IO.File]::Exists($setting)) {
            $old = [IO.File]::ReadAllText($setting).Trim()
            if ($old -and [IO.Directory]::Exists((Join-Path $old ('Parallex-Setup-' + $tag)))) { $roots[$name] = $old }
        }
    }
    $active = @($names | Where-Object { FindWorker $_ })
    try {
        foreach ($name in $names) { StopWorkers $name }
        foreach ($name in $names) { & (Join-Path $staging ($name+'.ps1')) -Install -ShareRoot $roots[$name] -NoStart }
        foreach ($file in $files) {
            if ((Get-FileHash -LiteralPath (Join-Path $dir $file)).Hash -ne $plan.hashes.$file) { throw "Installed checksum mismatch: $file" }
        }
        foreach ($name in $names) { StartWorker $name }
        Start-Sleep -Seconds 2
        foreach ($name in $names) {
            if (@(FindWorker $name).Count -ne 1) { throw "$name did not start." }
        }
    } catch {
        $reason = $_.Exception.Message
        foreach ($name in $names) { StopWorkers $name }
        foreach ($path in $paths) {
            $old = Join-Path $backup ([IO.Path]::GetFileName($path))
            if ([IO.File]::Exists($old)) { Copy-Item -LiteralPath $old -Destination $path -Force }
            elseif ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
        }
        foreach ($name in $active) { StartWorker $name }
        throw "Previous helper files restored: $reason"
    }
    'Windows helper installation and checksums verified.'
} finally {
    if ($owner) {
        if ($backup -and [IO.Directory]::Exists($staging)) { [IO.Directory]::Delete($staging,$true) }
        $lock.ReleaseMutex()
    }
    $lock.Dispose()
}
'@
Invoke-ParallexUserTask ($installBody.Replace('PLAN_PAYLOAD',$installPlan))
