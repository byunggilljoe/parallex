@echo off
setlocal DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$path = 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters';" ^
  "$name = 'FileSizeLimitInBytes'; $minimum = 1000000000;" ^
  "function Read-Limit { $key = Get-Item -LiteralPath $path; $raw = $key.GetValue($name, $null);" ^
  "  if ($null -eq $raw) { return };" ^
  "  if ($key.GetValueKind($name) -ne [Microsoft.Win32.RegistryValueKind]::DWord) { throw 'Existing FileSizeLimitInBytes has an unexpected type. Ask your Windows administrator to check it.' };" ^
  "  return ([long]$raw -band 4294967295L) };" ^
  "try {" ^
  "  $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent());" ^
  "  if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {" ^
  "    [Console]::Error.WriteLine('Copy this file to your Windows desktop, right-click it, and choose Run as administrator.'); exit 5 };" ^
  "  if (!(Get-Service -Name WebClient -ErrorAction SilentlyContinue)) {" ^
  "    [Console]::Error.WriteLine('The Windows WebClient service is missing. Ask your Windows administrator to enable the WebDAV client.'); exit 2 };" ^
  "  if (!(Test-Path -LiteralPath $path)) { New-Item -Path $path -Force | Out-Null };" ^
  "  $current = Read-Limit;" ^
  "  if ($null -ne $current -and $current -ge $minimum) {" ^
  "    Write-Host ('Verified: FileSizeLimitInBytes is already {0:N0} bytes (REG_DWORD).' -f $current)" ^
  "  } else {" ^
  "    New-ItemProperty -LiteralPath $path -Name $name -PropertyType DWord -Value $minimum -Force | Out-Null;" ^
  "    $verified = Read-Limit;" ^
  "    if ($null -eq $verified -or $verified -lt $minimum) { throw 'The registry read-back did not confirm the requested limit.' };" ^
  "    Write-Host ('Verified: FileSizeLimitInBytes is now {0:N0} bytes (REG_DWORD).' -f $verified)" ^
  "  };" ^
  "  Write-Host 'To apply a changed limit, save your work and restart Windows when convenient.'; exit 0" ^
  "} catch { [Console]::Error.WriteLine(('WebDAV limit setup failed: ' + $_.Exception.Message)); exit 1 }"
set "ParallexExitCode=%errorlevel%"
echo.
pause
exit /b %ParallexExitCode%
