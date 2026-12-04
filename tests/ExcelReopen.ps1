# Run in a signed-in Windows PowerShell with Excel already open. The second
# case simulates a lost relay; both cases open and close only private QA books.
param(
    [string]$WindowSource = (Join-Path $PSScriptRoot '..\windows\WindowView.cs'),
    [string]$EditSource = (Join-Path $PSScriptRoot '..\windows\EditSync.ps1'),
    [string]$Template = (Join-Path $PSScriptRoot '..\resources\blank.xlsx')
)
$ErrorActionPreference = 'Stop'
Add-Type -Path $WindowSource -ReferencedAssemblies System.Drawing,System.Windows.Forms,System.Web.Extensions,System.Core
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
public static class ExcelReopenWindow {
    delegate bool Iterator(IntPtr window,IntPtr unused);
    [DllImport("user32")] static extern bool EnumChildWindows(IntPtr root,Iterator callback,IntPtr unused);
    [DllImport("user32",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr window,StringBuilder name,int size);
    [DllImport("oleacc")] static extern int AccessibleObjectFromWindow(IntPtr window,uint id,ref Guid iid,[MarshalAs(UnmanagedType.Interface)] out object value);
    static object Property(object item,string name) { return item.GetType().InvokeMember(name,BindingFlags.GetProperty,null,item,null); }
    public static void CloseWorkbook(IntPtr root,string target) {
        bool closed=false;
        EnumChildWindows(root,delegate(IntPtr pane,IntPtr unused) {
            var name=new StringBuilder(128); GetClassName(pane,name,name.Capacity);
            if(name.ToString()!="EXCEL7") return true;
            var iid=new Guid("00020400-0000-0000-C000-000000000046");
            object window=null,sheet=null,book=null;
            try {
                if(AccessibleObjectFromWindow(pane,0xfffffff0,ref iid,out window)!=0 || window==null) return true;
                sheet=Property(window,"ActiveSheet"); book=Property(sheet,"Parent");
                if(!String.Equals((string)Property(book,"FullName"),target,StringComparison.OrdinalIgnoreCase)) return true;
                if(!Path.GetFileName(target).StartsWith("ParallexQA-relay-",StringComparison.Ordinal)) return true;
                book.GetType().InvokeMember("Close",BindingFlags.InvokeMethod,null,book,new object[]{false,Type.Missing,Type.Missing});
                closed=true;
                return false;
            } finally {
                foreach(object item in new[]{book,sheet,window}) if(item!=null && Marshal.IsComObject(item)) Marshal.ReleaseComObject(item);
            }
        },IntPtr.Zero);
        if(!closed) throw new InvalidOperationException("Could not identify the disposable workbook by its exact file path.");
    }
}
'@
$assembly = [Parallex.WindowService].Assembly
$sessionType = $assembly.GetType('Parallex.Session')
$native = $assembly.GetType('Parallex.Native')
function ExcelCaptions {
    foreach ($handle in $native.GetMethod('Visible').Invoke($null,$null)) {
        if ($native.GetMethod('Class').Invoke($null,@($handle)) -eq 'XLMAIN') {
            $native.GetMethod('Title').Invoke($null,@($handle))
        }
    }
}
function Test-ExcelModal {
    foreach ($handle in $native.GetMethod('Visible').Invoke($null,$null)) {
        if ($native.GetMethod('Class').Invoke($null,@($handle)) -ne 'XLMAIN') { continue }
        $popup = $native.GetMethod('GetLastActivePopup').Invoke($null,@($handle))
        if (!$native.GetMethod('IsWindowEnabled').Invoke($null,@($handle)) -and $popup -ne $handle -and
            $native.GetMethod('IsWindowVisible').Invoke($null,@($popup))) { return $true }
    }
    return $false
}
$tokens = $null; $issues = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($EditSource,[ref]$tokens,[ref]$issues)
if ($issues.Count) { throw ($issues | Out-String) }
$definition = $ast.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Open-ExcelWorkbook'},$true)
. ([scriptblock]::Create($definition.Extent.Text))
foreach ($simulateLost in $false,$true) {
    $peers = @(Get-Process EXCEL -ErrorAction Stop | Where-Object { $_.SessionId -eq (Get-Process -Id $PID).SessionId })
    if (!$peers.Count) { throw 'This test requires an existing Excel instance.' }
    if (Test-ExcelModal) { throw 'Test precondition: an existing Excel modal is open. Its owner must finish or dismiss it before testing idle relay recovery.' }
    $originalCaptions = @(ExcelCaptions)
    $id = [guid]::NewGuid().ToString('D')
    $name = "ParallexQA-relay-$id.xlsx"
    $view = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) $id)).FullName
    $work = [IO.Directory]::CreateDirectory((Join-Path $env:LOCALAPPDATA "Parallex\Edits\$id")).FullName
    $target = Join-Path $work $name
    $receipt = Join-Path $work ("view-$id.excel-open")
    $done = $false
    try {
        [IO.File]::Copy($Template,$target)
        $request = @{family='excel';title=$name;session=$id;editSession=$id} | ConvertTo-Json -Compress
        [IO.File]::WriteAllText((Join-Path $view 'request.json'),$request)
        $session = [Activator]::CreateInstance($sessionType,@($view))
        if ($simulateLost) {
            $relay = Start-Process -FilePath $env:ComSpec -ArgumentList '/c exit 0' -WindowStyle Hidden -PassThru -Wait
            $data = @{name=$name;relay=$relay.Id;existing=@($peers | ForEach-Object {$_.Id})}
            [IO.File]::WriteAllText($receipt,($data | ConvertTo-Json -Compress))
            $relay.Dispose()
        } else { Open-ExcelWorkbook $target $id }
        $until = [DateTime]::UtcNow.AddSeconds(65)
        $field = $sessionType.GetField('boundWindow',[Reflection.BindingFlags]'NonPublic,Instance')
        $stepArgs = New-Object object[] 1
        do {
            $stepArgs[0] = $native.GetMethod('Visible').Invoke($null,$null)
            $sessionType.GetMethod('Step').Invoke($session,$stepArgs)
            $w = $field.GetValue($session)
            if ($w -ne [IntPtr]::Zero) { break }
            if (Test-ExcelModal) { throw 'Test interrupted by an Excel modal. Workbook recovery is intentionally suppressed while Excel has a dialog open.' }
            Start-Sleep -Milliseconds 180
        } while ([DateTime]::UtcNow -lt $until)
        if ($w -eq [IntPtr]::Zero) { throw "Test workbook did not open ($work)." }
        $title = $native.GetMethod('Title').Invoke($null,@($w))
        if (!$title.StartsWith([IO.Path]::GetFileNameWithoutExtension($name)) -or
            $native.GetMethod('Class').Invoke($null,@($w)) -ne 'XLMAIN') { throw 'Unexpected workbook HWND.' }
        $retried = [IO.File]::Exists($receipt+'.retried')
        if ($simulateLost -and !$retried) { throw 'Lost relay did not take the recovery path.' }
        "Simulated missing relay: $simulateLost. Dedicated fallback: $retried. Verified $title"
        [ExcelReopenWindow]::CloseWorkbook($w,$target)
        $until = [DateTime]::UtcNow.AddSeconds(12)
        do {
            Start-Sleep -Milliseconds 180
            $still = $native.GetMethod('IsWindow').Invoke($null,@($w)) -and $native.GetMethod('Title').Invoke($null,@($w)).StartsWith([IO.Path]::GetFileNameWithoutExtension($name))
        } while ($still -and [DateTime]::UtcNow -lt $until)
        if ($still) { throw "QA workbook still open at $work." }
        $remaining = @(ExcelCaptions)
        foreach ($caption in $originalCaptions) {
            if ($remaining -notcontains $caption) { throw 'An existing Excel window disappeared during the test.' }
        }
        $done = $true
    } finally {
        if ($session) { $sessionType.GetMethod('Close').Invoke($session,$null) }
        if ($done) { [IO.Directory]::Delete($work,$true) }
        [IO.Directory]::Delete($view,$true)
    }
}
