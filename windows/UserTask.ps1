function Invoke-ParallexUserTask([string]$ScriptText) {
    $user = (Get-CimInstance Win32_ComputerSystem).UserName
    if (!$user) { throw 'Sign in to Windows before continuing.' }
    $sid = ([Security.Principal.NTAccount]$user).Translate([Security.Principal.SecurityIdentifier]).Value
    $profilePath = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
    if (!$profilePath) { throw 'Windows user profile is unavailable.' }
    $id = 'Parallex-' + [guid]::NewGuid().ToString('N')
    $resultPath = Join-Path $profilePath ("AppData\Local\Parallex\TaskResults\" + $id + '.json')
    $suffix = @'
} catch { $failure=$_.Exception.Message }
$message = if ($failure) { $failure } else { $output | Out-String }
$data = @{ ok=(!$failure); message=([string]$message) } | ConvertTo-Json -Compress
[IO.File]::WriteAllText(($result+'.tmp'), $data)
[IO.File]::Move(($result+'.tmp'), $result)
'@
    $encodedPath = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($resultPath))
    $body = '$ErrorActionPreference="Stop"; $failure=$null; $result=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("' + $encodedPath + '")); [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($result)) | Out-Null; try { $output=& {' + [Environment]::NewLine + $ScriptText + [Environment]::NewLine + '}' + $suffix
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($body))
    $action = New-ScheduledTaskAction -Execute (Join-Path $PSHOME 'powershell.exe') -Argument ("-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand " + $encoded)
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $id -Action $action -Principal $principal | Out-Null
    try {
        Start-ScheduledTask -TaskName $id
        for ($i=0; $i -lt 480 -and !(Test-Path -LiteralPath $resultPath); $i++) { Start-Sleep -Milliseconds 250 }
        if (!(Test-Path -LiteralPath $resultPath)) { throw 'No reply from the signed-in Windows user.' }
        $result = [IO.File]::ReadAllText($resultPath) | ConvertFrom-Json
        if (!$result.ok) { throw $result.message }
        ([string]$result.message).Trim()
    } finally {
        Unregister-ScheduledTask -TaskName $id -Confirm:$false
        if (Test-Path -LiteralPath $resultPath) { Remove-Item -LiteralPath $resultPath }
    }
}
