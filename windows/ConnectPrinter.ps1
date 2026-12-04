function Get-ParallexPrinter([string]$queueName) {
    Get-Printer | Where-Object { $_.Name -eq $queueName } | Select-Object -First 1
}

function Get-IppEndpoint($queue) {
    $endpoint = $null
    if ([Uri]::TryCreate($queue.PortName, [UriKind]::Absolute, [ref]$endpoint) -and $endpoint.Scheme -in 'ipp','ipps') { return $endpoint }
    # Windows 11 exposes IPP queues through a WSD port. Its parent device
    # holds System.Devices.Aep.DeviceAddress, including the full printer path.
    $parent = (Get-PnpDeviceProperty -InstanceId ('SWD\PRINTENUM\' + $queue.PortName) -KeyName 'DEVPKEY_Device_Parent' -ErrorAction SilentlyContinue).Data
    if (!$parent -or !$parent.StartsWith('SWD\IPP\', [StringComparison]::OrdinalIgnoreCase)) { return }
    $address = (Get-PnpDeviceProperty -InstanceId $parent -KeyName '{A35996AB-11CF-4935-8B61-A6761081ECDF} 12' -ErrorAction SilentlyContinue).Data
    if ([Uri]::TryCreate([string]$address, [UriKind]::Absolute, [ref]$endpoint) -and $endpoint.Scheme -in 'ipp','ipps') { return $endpoint }
}

function Get-IppKey([Uri]$address) {
    $builder = [UriBuilder]::new($address)
    if ($builder.Port -lt 0) { $builder.Port = 631 }
    $builder.Uri.AbsoluteUri
}

$name = [string]$printer.name
$uri = [Uri]$printer.uri
if (!$name -or $uri.Scheme -notin 'ipp','ipps' -or !$uri.Host -or $uri.UserInfo) { throw 'Invalid IPP printer address.' }
$existing = Get-ParallexPrinter $name
$wasMissing = !$existing
if (!$existing) {
    if ($printer.default) { throw 'Connect the Mac default printer in Parallex first.' }
    try { Add-Printer -Name $name -IppURL $uri.AbsoluteUri -ErrorAction Stop }
    catch { if (!(Get-ParallexPrinter $name)) { throw } } # A concurrent add may have completed.
    $existing = Get-ParallexPrinter $name
    if (!$existing) { throw 'The IPP printer could not be connected.' }
}
$endpoint = Get-IppEndpoint $existing
if ($wasMissing) {
    # PnP endpoint properties may arrive just after the queue becomes visible.
    for ($i=0; !$endpoint -and $i -lt 12; $i++) {
        Start-Sleep -Milliseconds 250
        $endpoint = Get-IppEndpoint $existing
    }
}
if (!$endpoint -or (Get-IppKey $endpoint) -cne (Get-IppKey $uri)) {
    throw 'The Windows queue has a different or unverifiable IPP address. Check the full printer path.'
}
if ($printer.default) {
    $literal = "'" + $name.Replace("'","''") + "'"
    $sync = @'
$requested = QUEUE_LITERAL
(New-Object -ComObject WScript.Network).SetDefaultPrinter($requested)
for ($i=0; $i -lt 12; $i++) {
    $current = Get-CimInstance Win32_Printer -Filter 'Default=TRUE' | Select-Object -First 1
    if ($current.Name -eq $requested) { return }
    Start-Sleep -Milliseconds 250
}
throw 'Windows did not confirm its default printer.'
'@
    Invoke-ParallexUserTask ($sync.Replace('QUEUE_LITERAL',$literal))
}
$name
