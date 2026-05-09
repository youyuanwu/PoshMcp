# Repeat the C# call sequence but with ConnectionEndpoint as an ARRAY (matching what
# the MCP client sends), not a plain string.
$ErrorActionPreference = 'Stop'

$script  = (Resolve-Path '.\external\PoshMcp\PoshMcp.Server\PowerShell\OutOfProcess\oop-host.ps1').Path
$ps5     = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $ps5
$psi.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$script`""
$psi.RedirectStandardInput  = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError  = $true
$psi.UseShellExecute        = $false
$psi.CreateNoWindow         = $true

$proc = [System.Diagnostics.Process]::Start($psi)

$out = New-Object System.Text.StringBuilder
$err = New-Object System.Text.StringBuilder
$null = Register-ObjectEvent $proc -EventName OutputDataReceived -Action { if ($EventArgs.Data) { [void]$Event.MessageData.AppendLine("[OUT len=$($EventArgs.Data.Length)] $($EventArgs.Data.Substring(0, [Math]::Min(200, $EventArgs.Data.Length)))") } } -MessageData $out
$null = Register-ObjectEvent $proc -EventName ErrorDataReceived  -Action { if ($EventArgs.Data) { [void]$Event.MessageData.AppendLine("[ERR] $($EventArgs.Data)") } } -MessageData $err
$proc.BeginOutputReadLine()
$proc.BeginErrorReadLine()

function Send($id, $method, $params) {
    $req = @{ id = $id; method = $method; params = $params } | ConvertTo-Json -Compress -Depth 8
    Write-Host ">>> $method ($id) -- payload size: $($req.Length)"
    $proc.StandardInput.WriteLine($req)
    $proc.StandardInput.Flush()
}

Send 'p1' 'ping' @{}
Start-Sleep -Seconds 2

Send 'd1' 'discover' @{ modules = @('ServiceFabric'); commandNames = @(); includePatterns = @('Connect-ServiceFabricCluster'); excludePatterns = @() }
Start-Sleep -Seconds 8

# CRUCIAL DIFFERENCE: ConnectionEndpoint as an array (the MCP marshalled shape).
Send 'i1' 'invoke' @{ command = 'Connect-ServiceFabricCluster'; parameters = @{ ConnectionEndpoint = @('localhost:19000') } }
Start-Sleep -Seconds 12

Send 's1' 'shutdown' @{}
Start-Sleep -Seconds 1

if (-not $proc.HasExited) { $proc.Kill() }
Write-Host '----- STDOUT -----'
Write-Host $out.ToString()
Write-Host '----- STDERR -----'
Write-Host $err.ToString()
