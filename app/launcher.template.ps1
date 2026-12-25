$ErrorActionPreference = 'Stop'
$scriptPath = $MyInvocation.MyCommand.Path

$sources = @(
##SOURCES##
)

try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $provider = New-Object Microsoft.CSharp.CSharpCodeProvider
    $cp = New-Object System.CodeDom.Compiler.CompilerParameters
    $cp.GenerateInMemory = $true
    $cp.GenerateExecutable = $false
    $cp.CompilerOptions = '/optimize+'
    foreach ($r in 'System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll','System.Xml.dll','System.Management.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll') {
        [void]$cp.ReferencedAssemblies.Add($r)
    }
    $result = $provider.CompileAssemblyFromSource($cp, [string[]]$sources)
    if ($result.Errors.HasErrors) {
        $msg = ($result.Errors | Where-Object { -not $_.IsWarning } | Select-Object -First 5 | ForEach-Object { $_.ToString() }) -join "`n"
        throw "Twinphone could not start:`n$msg"
    }
    $program = $result.CompiledAssembly.GetType('Twinphone.Program')
    $code = $program.GetMethod('RunFromScript').Invoke($null, @($scriptPath, [string[]]$args))
    exit $code
}
catch {
    $err = $_.Exception
    while ($err.InnerException) { $err = $err.InnerException }
    try {
        $logDir = Join-Path (Split-Path -Parent (Split-Path -Parent $scriptPath)) 'logs'
        New-Item -ItemType Directory -Force $logDir | Out-Null
        Add-Content -Path (Join-Path $logDir 'Twinphone.log') -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff') + ' ERROR launcher: ' + $err.ToString())
    } catch { }
    [System.Windows.Forms.MessageBox]::Show($err.Message, 'Twinphone', 'OK', 'Error') | Out-Null
    exit 1
}
