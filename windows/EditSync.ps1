param([switch]$Install, [string]$ShareRoot, [switch]$NoStart)
$ErrorActionPreference = 'Stop'
$local = Join-Path $env:LOCALAPPDATA 'Parallex'
$work = Join-Path $local 'Edits'
[IO.Directory]::CreateDirectory($work) | Out-Null
$config = Join-Path $local 'edit-share.txt'
if ($Install) {
    if (!$ShareRoot) { $ShareRoot = $PSScriptRoot }
    [IO.File]::WriteAllText($config, $ShareRoot)
    $worker = Join-Path $local 'EditSync.ps1'
    Copy-Item -LiteralPath $PSCommandPath -Destination $worker -Force
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'Parallex Edit Sync.lnk'))
    $link.TargetPath = Join-Path $PSHOME 'powershell.exe'
    $link.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $worker + '"'
    $link.Save()
    if (!$NoStart) { $shell.Run(('"' + $link.TargetPath + '" ' + $link.Arguments), 0, $false) | Out-Null }
    return
}

function Get-EditDavUri([string]$path) {
    $full = [IO.Path]::GetFullPath($path)
    if ($full -match '^[A-Za-z]:\\') {
        $drive = Get-PSDrive -Name $full.Substring(0,1) -PSProvider FileSystem -ErrorAction SilentlyContinue
        if (!$drive.DisplayRoot) { return }
        $full = $drive.DisplayRoot.TrimEnd('\') + $full.Substring(2)
    }
    $prefix = '\\localhost@9843\DavWWWRoot\'
    if (!$full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return }
    $parts = $full.Substring($prefix.Length).Split('\')
    if (!$parts.Count -or $parts -contains '' -or $parts -contains '.' -or $parts -contains '..') { return }
    $escaped = foreach ($part in $parts) { [Uri]::EscapeDataString($part) }
    return [Uri]('http://localhost:9843/' + ($escaped -join '/'))
}

function New-EditDavRequest([Uri]$uri, [string]$method) {
    $request = [Net.HttpWebRequest]::Create($uri)
    $request.Method = $method
    $request.Proxy = $null
    $request.AllowAutoRedirect = $false
    # The SPICE WebDAV endpoint does not consume a deferred PUT body
    # reliably with Expect: 100-continue on a persistent connection.
    $request.KeepAlive = $false
    if ($method -eq 'PUT') { $request.ServicePoint.Expect100Continue = $false }
    return $request
}

function Read-EditDavFile([Uri]$uri, [IO.Stream]$outputStream) {
    $request = New-EditDavRequest $uri GET
    $response = $request.GetResponse()
    try {
        if ([int]$response.StatusCode -ne 200) { throw 'Expected a complete WebDAV file' }
        $stream = $response.GetResponseStream()
        if ($outputStream) {
            $stream.CopyTo($outputStream)
            if ($response.ContentLength -ge 0 -and $outputStream.Length -ne $response.ContentLength) { throw 'Incomplete transfer' }
        } else {
            $sha = [Security.Cryptography.SHA256]::Create()
            try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
            finally { $sha.Dispose() }
        }
    } finally { $response.Dispose() }
}

function Test-WindowsEditTransfer([Uri]$uri, [string]$payload, [string]$shareRoot) {
    if (!$uri -or !$shareRoot) { return $false }
    $request = $null
    try {
        if ([IO.FileInfo]::new($payload).Length -le 50000000) { return $false }
        $marker = Get-EditDavUri ([IO.Path]::Combine($shareRoot, 'Parallex-LargeFiles.txt'))
        if (!$marker -or !([Uri]::new($marker, '.')).IsBaseOf($uri)) { return $false }
        # Read the Mac's latest choice independently of the Windows redirector cache.
        $request = New-EditDavRequest $marker GET
        $request.CachePolicy = [Net.Cache.RequestCachePolicy]::new([Net.Cache.RequestCacheLevel]::NoCacheNoStore)
        $response = $request.GetResponse()
        try {
            if ([int]$response.StatusCode -ne 200) { return $false }
            $reader = [IO.BinaryReader]::new($response.GetResponseStream())
            try { $value = [Text.Encoding]::ASCII.GetString($reader.ReadBytes(10)) }
            finally { $reader.Dispose() }
            return $value -cmatch '\Awindows(?:\r?\n)?\z'
        } finally { $response.Dispose() }
    } catch { return $false }
    finally { if ($request) { $request.Abort() } }
}

function Publish-EditPayload($source, $dest, $hash, $shareRoot) {
    $uri = Get-EditDavUri $dest
    if (!$uri) {
        [IO.File]::Copy($source, $dest, $true)
        if ((Get-FileHash -LiteralPath $dest).Hash -ne $hash) { throw 'Incomplete transfer' }
        return
    }
    $pendingName = 'upload-' + [guid]::NewGuid().ToString('N') + '.tmp'
    $pending = [Uri]::new($uri, $pendingName)
    $moved = $false
    try {
        if (Test-WindowsEditTransfer $uri $source $shareRoot) {
            $pendingPath = [IO.Path]::Combine([IO.Path]::GetDirectoryName($dest), $pendingName)
            [IO.File]::Copy($source, $pendingPath, $false)
            $remoteHash = (Get-FileHash -LiteralPath $pendingPath -ErrorAction Stop).Hash
        } else {
            $put = New-EditDavRequest $pending PUT
            $put.AllowWriteStreamBuffering = $false
            $inputFile = [IO.File]::OpenRead($source)
            try {
                $put.ContentLength = $inputFile.Length
                $outputFile = $put.GetRequestStream()
                try { $inputFile.CopyTo($outputFile) } finally { $outputFile.Dispose() }
                $response = $put.GetResponse()
                try { if ([int]$response.StatusCode -notin 200,201,204) { throw 'WebDAV upload failed' } }
                finally { $response.Dispose() }
            } finally { $inputFile.Dispose(); $put.Abort() }
            $remoteHash = Read-EditDavFile $pending $null
        }
        if ($remoteHash -ne $hash) { throw 'Incomplete transfer' }
        $move = New-EditDavRequest $pending MOVE
        $move.Headers['Destination'] = $uri.AbsoluteUri
        $move.Headers['Overwrite'] = 'T'
        $response = $move.GetResponse()
        try {
            if ([int]$response.StatusCode -notin 201,204) { throw 'WebDAV move failed' }
            $moved = $true
        } finally { $response.Dispose() }
    } finally {
        if (!$moved) {
            try { (New-EditDavRequest $pending DELETE).GetResponse().Dispose() } catch { }
        }
    }
}

function Publish-Edit($entry, [bool]$saveAs = $false, $shareRoot) {
    $info = Get-Item -LiteralPath $entry.file
    $stamp = "$($info.LastWriteTimeUtc.Ticks)-$($info.Length)"
    if ($stamp -eq $entry.sent) { return }
    if ($stamp -ne $entry.observed) { $entry.observed = $stamp; return }
    $temp = Join-Path $entry.localDir 'upload.tmp'
    [IO.File]::Copy($entry.file, $temp, $true)
    $after = Get-Item -LiteralPath $entry.file
    if ($stamp -ne "$($after.LastWriteTimeUtc.Ticks)-$($after.Length)") { return }
    $hash = (Get-FileHash -LiteralPath $temp).Hash.ToLowerInvariant()
    $name = [IO.Path]::GetFileName($entry.file)
    if ($saveAs) {
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $nameKey = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($name))).Replace('-', '').ToLowerInvariant()
        } finally { $sha.Dispose() }
        $marker = Join-Path $entry.sharedDir ("save-as-$nameKey.json")
        if ([IO.File]::Exists($marker)) {
            try { $entry.lastHash = ([IO.File]::ReadAllText($marker) | ConvertFrom-Json).hash } catch { $entry.lastHash = '' }
        }
    } else {
        $marker = Join-Path $entry.sharedDir 'latest.txt'
        if ([IO.File]::Exists($marker)) { $entry.lastHash = [IO.File]::ReadAllText($marker) }
    }
    if ($hash -ne $entry.lastHash) {
        $dest = Join-Path $entry.sharedDir ($hash + '.bin')
        Publish-EditPayload $temp $dest $hash $shareRoot
        if ($saveAs) {
            [IO.File]::WriteAllText($marker, (@{name=$name; hash=$hash} | ConvertTo-Json -Compress))
        } else {
            [IO.File]::WriteAllText($marker, $hash)
        }
        $entry.lastHash = $hash
    }
    $entry.sent = $stamp
    [IO.File]::Delete($temp)
}

# Enumerate the original and Save As documents together. A working directory
# removed after an old session has no remaining guest files to export.
function Get-EditFiles($entry) {
    try { $files = [IO.DirectoryInfo]::new($entry.localDir).GetFiles() }
    catch [IO.DirectoryNotFoundException] { return }
    foreach ($file in $files) {
        if ($file.FullName -eq $entry.file -or (
            $file.Extension -in '.hwp','.hwpx','.doc','.docx','.xls','.xlsx','.ppt','.pptx' -and
            !$file.Name.StartsWith('~') -and !$file.Name.StartsWith('.') -and
            !($file.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)))) {
            $file
        }
    }
}

function Publish-Session($entry, $siblings, $shareRoot, $drained) {
    foreach ($file in (Get-EditFiles $entry)) {
        $saveAs = $file.FullName -ne $entry.file
        $state = $entry
        if ($saveAs) {
            if (!$siblings.ContainsKey($file.FullName)) {
                $siblings[$file.FullName] = [pscustomobject]@{file=$file.FullName; localDir=$entry.localDir; sharedDir=$entry.sharedDir; lastHash=''; sent=''; observed=''}
            }
            $state = $siblings[$file.FullName]
        }
        try {
            if ($null -ne $drained -and $state.sent -ne "$($file.LastWriteTimeUtc.Ticks)-$($file.Length)") { $drained.Value = $false }
            Publish-Edit $state $saveAs $shareRoot
        } catch {
            if ($null -ne $drained) { $drained.Value = $false }
            [IO.File]::WriteAllText((Join-Path $local 'edit-error.txt'), $_.Exception.Message)
        }
    }
}

function Get-EditDrainRequests($root) {
    $dir = [IO.Path]::Combine($root, 'Parallex Power')
    try { $files = [IO.Directory]::GetFiles($dir, 'drain-*') }
    catch [IO.DirectoryNotFoundException] { return }
    $ready = @{}
    foreach ($path in $files) {
        if ([IO.Path]::GetExtension($path) -eq '.ready') { $ready[[IO.Path]::GetFileNameWithoutExtension($path)] = $true }
    }
    foreach ($path in $files) {
        $name = [IO.Path]::GetFileNameWithoutExtension($path)
        if ([IO.Path]::GetExtension($path) -ne '.request' -or $ready.ContainsKey($name)) { continue }
        if ($name -cmatch '^drain-([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$') { $Matches[1] }
    }
}

function Confirm-EditDrain($root, $work, $tickets, $entries, $siblings) {
    # A long upload in another session may have overlapped a late Save As. Only
    # pending tickets need this last, local metadata pass. No payload is rehashed.
    foreach ($meta in (Get-ChildItem -Path "$work\*\session.json" -File -ErrorAction Stop)) {
        if (!$entries.ContainsKey($meta.Directory.Name)) { return }
    }
    foreach ($entry in $entries.Values) {
        foreach ($file in (Get-EditFiles $entry)) {
            $state = if ($file.FullName -eq $entry.file) { $entry } else { $siblings[$file.FullName] }
            if (!$state -or $state.sent -ne "$($file.LastWriteTimeUtc.Ticks)-$($file.Length)") { return }
        }
    }
    # Directory listings also reveal fresh names when WebClient has cached a
    # negative lookup. A cancelled or newly replaced ticket cannot match.
    $dir = [IO.Path]::Combine($root, 'Parallex Power')
    foreach ($id in (Get-EditDrainRequests $root)) {
        if ($tickets -cnotcontains $id) { continue }
        $ready = Join-Path $dir ("drain-" + $id + '.ready')
        $temp = Join-Path $dir ([guid]::NewGuid().ToString('N') + '.tmp')
        try {
            [IO.File]::WriteAllText($temp, $id, [Text.UTF8Encoding]::new($false))
            [IO.File]::Move($temp, $ready)
        } finally { [IO.File]::Delete($temp) }
    }
}

function Get-OpenTarget($dir, $name) {
    if ($name -isnot [string] -or !$name -or $name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
        $name -match '^[.~]|^(CON|NUL|PRN|AUX|COM[1-9]|LPT[1-9])\.' -or
        [IO.Path]::GetExtension($name) -notin '.hwp','.hwpx','.doc','.docx','.xls','.xlsx','.ppt','.pptx') {
        throw [IO.InvalidDataException]::new('Invalid working document name')
    }
    $path = Join-Path $dir $name
    if (![IO.File]::Exists($path) -or ([IO.File]::GetAttributes($path) -band
        ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System))) {
        throw [IO.InvalidDataException]::new('The requested Windows working document is unavailable')
    }
    return $path
}

function Restore-WorkingFile($stage, $file, $baseline, $shareRoot) {
    if ([IO.File]::Exists($file)) { return }
    $shared = [IO.Path]::GetDirectoryName($stage)
    $latest = Join-Path $shared 'latest.txt'
    $expected = $baseline
    if ([IO.File]::Exists($latest)) {
        $expected = [IO.File]::ReadAllText($latest)
        if ($expected -notmatch '^[0-9a-f]{64}$') { throw 'Waiting for a complete saved revision' }
    }
    $seed = $stage
    if ($expected) {
        if ($expected -notmatch '^[0-9a-f]{64}$') { throw [IO.InvalidDataException]::new('Invalid document revision') }
        $payload = Join-Path $shared ($expected + '.bin')
        if ([IO.File]::Exists($payload)) { $seed = $payload }
    }
    $temp = Join-Path ([IO.Path]::GetDirectoryName($file)) 'seed.tmp'
    try {
        $uri = Get-EditDavUri $seed
        if ($uri -and !(Test-WindowsEditTransfer $uri $seed $shareRoot)) {
            $outputFile = [IO.File]::Create($temp)
            try { Read-EditDavFile $uri $outputFile } finally { $outputFile.Dispose() }
        } else { [IO.File]::Copy($seed, $temp, $true) }
        if ($expected -and (Get-FileHash -LiteralPath $temp).Hash -ne $expected) { throw 'Waiting for the current document revision' }
        [IO.File]::Move($temp, $file)
    } finally { [IO.File]::Delete($temp) }
}

function Open-ExcelWorkbook($target, $viewId) {
    $sessionId = [Diagnostics.Process]::GetCurrentProcess().SessionId
    $existing = @(Get-Process -Name EXCEL -ErrorAction SilentlyContinue | Where-Object {
        $_.SessionId -eq $sessionId
    } | ForEach-Object { $_.Id })
    $process = Start-Process -FilePath 'excel.exe' -ArgumentList ('"' + $target + '"') -PassThru
    try {
        if (!$existing.Count -or !$process) { return }
        # A warm Excel invocation may exit after handing off its command. The
        # viewer can confirm the actual workbook HWND before deciding to retry.
        $receipt = Join-Path ([IO.Path]::GetDirectoryName($target)) ("view-$viewId.excel-open")
        $temp = $receipt + '.tmp'
        $data = @{name=[IO.Path]::GetFileName($target); relay=$process.Id; existing=$existing}
        [IO.File]::WriteAllText($temp, ($data | ConvertTo-Json -Compress))
        if (![IO.File]::Exists($receipt)) { [IO.File]::Move($temp, $receipt) }
        else { [IO.File]::Delete($temp) }
    } catch {
        # The normal launch was already sent. Do not replay it on the next inbox scan.
    } finally { if ($process) { $process.Dispose() } }
}

function Test-OpenRequestClosed($view) {
    if (![IO.Directory]::Exists($view)) { return $false }
    # The WebDAV redirector can cache negative lookups for individual filenames.
    foreach ($marker in [IO.Directory]::GetFiles($view, '*closed')) {
        if ([IO.Path]::GetFileName($marker) -in 'closed','document-closed') { return $true }
    }
    return $false
}

function Set-OpenRequestIssue([string]$requestId, [string]$code, [switch]$OnlyIfMissing) {
    # EditSync and WindowView run under the same Windows account. Keep transient
    # error polling on the local disk, scoped to this view rather than its document.
    $folder = Join-Path $local 'OpenErrors'
    $path = Join-Path $folder ($requestId + '.txt')
    try {
        if (!$code) {
            if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
            return
        }
        [IO.Directory]::CreateDirectory($folder) | Out-Null
        if ([IO.File]::Exists($path) -and ($OnlyIfMissing -or [IO.File]::ReadAllText($path) -eq $code)) { return }
        [IO.File]::WriteAllText($path, $code)
    } catch { } # A diagnostic must never replay an already submitted launch.
}

function Invoke-EditOpenRequest($job, $root, $queue, $entries) {
    $requestId = [guid]::Empty
    if (![guid]::TryParseExact($job.BaseName, 'D', [ref]$requestId)) { return }
    $view = [IO.Path]::Combine($root, 'Parallex View', $job.BaseName)
    $phase = 'transfer'
    try {
        if (Test-OpenRequestClosed $view) {
            [IO.File]::Delete($job.FullName)
            Set-OpenRequestIssue $job.BaseName ''
            return
        }
        $req = [IO.File]::ReadAllText($job.FullName) | ConvertFrom-Json
        $id = $job.BaseName
        if ($req.PSObject.Properties['editSession']) {
            $editId = [guid]::Empty
            if (![guid]::TryParseExact([string]$req.editSession, 'D', [ref]$editId)) { throw [IO.InvalidDataException]::new('Invalid edit session') }
            $id = $editId.ToString('D')
        }
        $rel = [string]$req.path
        if ($rel -notmatch '^Parallex Documents/open-[^/]+/[^/]+$' -or $rel -match '[:\\*?"<>|]' -or $rel.Split('/') -contains '..') { throw [IO.InvalidDataException]::new('Invalid document path') }
        $stage = [IO.Path]::GetFullPath((Join-Path $root $rel))
        if (!$stage.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetExtension($stage) -notin '.hwp','.hwpx','.doc','.docx','.xls','.xlsx','.ppt','.pptx') { throw [IO.InvalidDataException]::new('Invalid document path') }
        $dir = Join-Path $work $id
        $file = Join-Path $dir ([IO.Path]::GetFileName($stage))
        if ($entries.ContainsKey($id) -and
            ($entries[$id].file -ne $file -or $entries[$id].sharedDir -ne [IO.Path]::GetDirectoryName($stage))) {
            throw [IO.InvalidDataException]::new('Request does not match the existing edit session')
        }
        $target = $file
        if ($req.PSObject.Properties['workingName']) { $target = Get-OpenTarget $dir $req.workingName }
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        if ($target -eq $file) {
            if (![IO.File]::Exists($file)) { Set-OpenRequestIssue $job.BaseName 'copying' -OnlyIfMissing }
            Restore-WorkingFile $stage $file $req.baseline $root
        }
        if (!$entries.ContainsKey($id)) {
            $lastHash = if ([IO.File]::Exists($file)) { (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant() } else { '' }
            $entry = [pscustomobject]@{file=$file; localDir=$dir; sharedDir=[IO.Path]::GetDirectoryName($stage); lastHash=$lastHash; sent=''; observed=''}
            [IO.File]::WriteAllText((Join-Path $dir 'session.json'), ($entry | ConvertTo-Json -Compress))
            $entries[$id] = $entry
        }
        # A Mac viewer can close while a large working copy is being restored.
        # Check again just before handing the document to Office.
        if (Test-OpenRequestClosed $view) {
            [IO.File]::Delete($job.FullName)
            Set-OpenRequestIssue $job.BaseName ''
            return
        }
        $phase = 'launch'
        switch ([IO.Path]::GetExtension($target).ToLowerInvariant()) {
            { $_ -in '.xls','.xlsx' } { Open-ExcelWorkbook $target ($requestId.ToString('D')); break }
            { $_ -in '.ppt','.pptx' } { Start-Process -FilePath 'powerpnt.exe' -ArgumentList ('"' + $target + '"'); break }
            default { Invoke-Item -LiteralPath $target }
        }
        [IO.File]::Delete($job.FullName)
        Set-OpenRequestIssue $job.BaseName ''
    } catch [IO.InvalidDataException] {
        Set-OpenRequestIssue $job.BaseName 'invalid'
        [IO.File]::WriteAllText((Join-Path $queue ($job.BaseName + '.failed')), 'invalid')
        [IO.File]::Delete($job.FullName)
    } catch {
        $failure = $_.Exception.GetBaseException()
        $code = switch ($failure.HResult -band 0xffff) {
            223 { 'size' }
            5 { 'denied' }
            default { $phase }
        }
        Set-OpenRequestIssue $job.BaseName $code
        [IO.File]::WriteAllText((Join-Path $local 'edit-error.txt'), $failure.Message)
        # Keep the job queued. A subsequent successful attempt clears its status.
    }
}

$mutex = New-Object System.Threading.Mutex($false, 'Local\ParallexEditSync')
try {
    try { $active = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $active = $true }
    if (!$active) { return }
    $entries = @{}
    $siblings = @{}
    foreach ($meta in Get-ChildItem -Path "$work\*\session.json" -File) {
        try { $entries[$meta.Directory.Name] = [IO.File]::ReadAllText($meta.FullName) | ConvertFrom-Json } catch { }
    }
    while ($true) {
        try {
            $root = [IO.File]::ReadAllText($config).TrimEnd('\') + '\'
            $tickets = @()
            # A power-control lookup failure must never interrupt document saves.
            try { $tickets = @(Get-EditDrainRequests $root) } catch { }
            $clean = $true
            $drained = if ($tickets.Count) { [ref]$clean } else { $null }
            $queue = [IO.Path]::Combine($root, 'Parallex Edit Inbox')
            foreach ($job in @(Get-ChildItem -LiteralPath $queue -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
                Invoke-EditOpenRequest $job $root $queue $entries
            }
            foreach ($entry in $entries.Values) {
                try { Publish-Session $entry $siblings $root $drained }
                catch {
                    $clean = $false
                    [IO.File]::WriteAllText((Join-Path $local 'edit-error.txt'), $_.Exception.Message)
                }
            }
            if ($tickets.Count -and $clean) { Confirm-EditDrain $root $work $tickets $entries $siblings }
        } catch { }
        Start-Sleep -Seconds 2
    }
} finally {
    if ($active) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
