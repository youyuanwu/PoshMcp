# Manually drive oop-host.ps1 under PS5 with a setup + invoke sequence, watching stderr.
# Using cmd-style pipeline so we can keep stdin open until both responses come back.
$ErrorActionPreference = 'Stop'

$script  = (Resolve-Path '.\external\PoshMcp\PoshMcp.Server\PowerShell\OutOfProcess\oop-host.ps1').Path
$ps5     = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $ps5
$psi.Arguments = "-NoProfile -NonInteractive -File `"$script`""
$psi.RedirectStandardInput  = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError  = $true
$psi.UseShellExecute        = $false
$psi.CreateNoWindow         = $true

$proc = [System.Diagnostics.Process]::Start($psi)

# Async stderr/stdout reader
$out = New-Object System.Text.StringBuilder
$err = New-Object System.Text.StringBuilder
$outAction = { if ($EventArgs.Data) { [void]$Event.MessageData.AppendLine("[STDOUT] $($EventArgs.Data)") } }
$errAction = { if ($EventArgs.Data) { [void]$Event.MessageData.AppendLine("[STDERR] $($EventArgs.Data)") } }
$null = Register-ObjectEvent $proc -EventName OutputDataReceived -Action $outAction -MessageData $out
$null = Register-ObjectEvent $proc -EventName ErrorDataReceived  -Action $errAction -MessageData $err
$proc.BeginOutputReadLine()
$proc.BeginErrorReadLine()

function Send-Request($id, $method, $params) {
    $req = @{ id = $id; method = $method; params = $params } | ConvertTo-Json -Compress -Depth 6
    Write-Host ">>> $req"
    $proc.StandardInput.WriteLine($req)
    $proc.StandardInput.Flush()
}

# 1. Setup — import ServiceFabric in the host's runspace.
Send-Request 'r1' 'setup' @{ modules = @('ServiceFabric') }
Start-Sleep -Seconds 8

# 2. Invoke Connect-ServiceFabricCluster
Send-Request 'r2' 'invoke' @{ command = 'Connect-ServiceFabricCluster'; parameters = @{ ConnectionEndpoint = 'localhost:19000' } }
Start-Sleep -Seconds 10

# 3. Shutdown
Send-Request 'r3' 'shutdown' @{}
Start-Sleep -Seconds 2

if (-not $proc.HasExited) { $proc.Kill() }
Write-Host '----- OUTPUT -----'
Write-Host $out.ToString()
Write-Host '----- ERRORS -----'
Write-Host $err.ToString()
