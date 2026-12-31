#Requires -RunAsAdministrator
<#
Removes distracting built-in Windows apps for all users, without prompts.
Called by basicDeploy.ps1, but can also be run by itself.

Downloads Win11Debloat (https://github.com/Raphire/Win11Debloat) and removes its default list of apps,
except the ones in $keepApps. App IDs are in Config\Apps.json of that project.

Exit codes: 0 = done, 2 = some apps could not be removed, anything else = could not run
#>
$keepApps = @("Microsoft.WindowsAlarms") # Clock

$debloatCommit = "629793c0ce840f21b7dbe7b649e604ab04b85fcb" # Release 2026.12.28-r2. Pinned so every laptop gets the same version.
$debloatDir = Join-Path $env:TEMP "Win11Debloat-setup"

[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072 # Allow TLS 1.2 for the download

try
{
    Write-Host "Removing unnecessary apps. This can take a while..."
    if (Test-Path $debloatDir) { Remove-Item $debloatDir -Recurse -Force -ErrorAction Stop }
    New-Item -ItemType Directory -Path $debloatDir -ErrorAction Stop | Out-Null
    (New-Object System.Net.WebClient).DownloadFile("https://github.com/Raphire/Win11Debloat/archive/$debloatCommit.zip", "$debloatDir\debloat.zip")
    Expand-Archive "$debloatDir\debloat.zip" $debloatDir -ErrorAction Stop
    $debloatRoot = "$debloatDir\Win11Debloat-$debloatCommit"

    $defaultApps = (Get-Content "$debloatRoot\Config\Apps.json" -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json).Apps | Where-Object { $_.SelectedByDefault }
    $removeApps = $defaultApps | ForEach-Object { @($_.AppId)[0] } | Where-Object { $_ -notin $keepApps }
    if (-not $removeApps) { throw "the list of apps to remove is empty" }

    powershell -NoProfile -ExecutionPolicy Bypass -File "$debloatRoot\Win11Debloat.ps1" -Silent -RemoveApps -Apps ($removeApps -join ",")
    exit $LASTEXITCODE
}
catch
{
    Write-Host "App cleanup error: $_"
    exit 1
}
