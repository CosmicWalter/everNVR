$ErrorActionPreference = 'Stop'
$Distro = 'everNVR'
$Base = 'https://cloud-images.ubuntu.com/wsl/releases/noble/current'
function Invoke-Wsl {
    & wsl.exe @args
    if ($LASTEXITCODE -ne 0) { throw "WSL command failed. Check the WSL status and reopen everNVR setup." }
}
$Arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
$Platform = switch ($Arch) { 'X64' { 'amd64' } 'Arm64' { 'arm64' } default { throw 'Requires Windows 11 x64 or ARM64.' } }
$Payload = Join-Path $PSScriptRoot $Platform
if (!(Test-Path (Join-Path $Payload 'moonfire-nvr'))) { throw 'Installer architecture does not match the computer.' }
$Existing = (& wsl.exe --list --quiet 2>$null | Out-String) -replace "`0", ''
if ($LASTEXITCODE -ne 0 -and $Existing -notmatch '(?im)^\s*everNVR\s*$') {
    $Response = Read-Host 'Install or update WSL2 now? [y/N]'
    if ($Response -match '^[yY]$') { Start-Process wsl.exe -ArgumentList '--install','--no-distribution','--web-download' -Verb RunAs -Wait }
    Write-Host 'Restart Windows if prompted, then open everNVR from the Start menu.'
    exit 0
}
if ($Existing -notmatch '(?im)^\s*everNVR\s*$') {
    $Default = Join-Path $env:LOCALAPPDATA 'everNVR\Disk'
    $Location = Read-Host "Windows folder for the recording disk [$Default]"
    if (!$Location) { $Location = $Default }
    if (![System.IO.Path]::IsPathRooted($Location)) { throw 'Choose an absolute Windows disk path.' }
    New-Item -Force -ItemType Directory -Path $Location | Out-Null
    $Image = "ubuntu-noble-wsl-$Platform-wsl.rootfs.tar.gz"
    $Archive = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString() + '.tar.gz')
    try {
        $Checksums = (Invoke-WebRequest -UseBasicParsing "$Base/SHA256SUMS").Content -split "`n"
        $Entry = $Checksums | Where-Object { $_ -match ('^[a-f0-9]{64}\s+\*?' + [regex]::Escape($Image) + '\s*$') } | Select-Object -First 1
        if (!$Entry) { throw 'Ubuntu image checksum is unavailable.' }
        Invoke-WebRequest -UseBasicParsing "$Base/$Image" -OutFile $Archive
        if ((Get-FileHash -Algorithm SHA256 $Archive).Hash -ne ($Entry -split '\s+')[0]) { throw 'Ubuntu image checksum mismatch.' }
        Invoke-Wsl --import $Distro $Location $Archive --version 2
    } finally {
        Remove-Item $Archive -ErrorAction SilentlyContinue
    }
}
Invoke-Wsl -d $Distro -u root --exec /bin/sh -c 'test -x /usr/bin/sqlite3 || (apt-get update && apt-get install -y --no-install-recommends sqlite3)'
$BuildDir = Invoke-Wsl -d $Distro -u root --exec mkdir -p /opt/evernvr
$Target = '\\wsl.localhost\everNVR\opt\evernvr'
# Replace through temporary files so a running recorder keeps its old binaries.
foreach ($Name in @('evernvr','moonfire-nvr')) {
    Copy-Item (Join-Path $Payload $Name) (Join-Path $Target "$Name.next") -Force
    Invoke-Wsl -d $Distro -u root --exec chmod 755 "/opt/evernvr/$Name.next"
    Invoke-Wsl -d $Distro -u root --exec mv -f "/opt/evernvr/$Name.next" "/opt/evernvr/$Name"
}
$Action = New-ScheduledTaskAction -Execute 'wsl.exe' -Argument '-d everNVR -u root --exec /opt/evernvr/evernvr host -data /var/lib/evernvr -moonfire-bin /opt/evernvr/moonfire-nvr'
$Trigger = New-ScheduledTaskTrigger -AtLogOn -User ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name)
$Settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName 'everNVR' -Action $Action -Trigger $Trigger -Settings $Settings -Force | Out-Null
Start-ScheduledTask -TaskName 'everNVR'
for ($Attempt = 0; $Attempt -lt 25; $Attempt++) {
    Start-Sleep -Seconds 1
    $Code = & wsl.exe -d everNVR -u root --exec /opt/evernvr/evernvr pairing-code -data /var/lib/evernvr 2>$null
    if ($LASTEXITCODE -eq 0) {
        Set-Clipboard -Value ($Code | Out-String).Trim()
        Start-Process 'http://127.0.0.1:8787/#devices'
        Write-Host 'Pairing code copied. Paste it into the local setup page.'
        exit 0
    }
}
throw 'everNVR did not start. Check WSL and the local port 8787.'
