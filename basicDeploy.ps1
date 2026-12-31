#Requires -RunAsAdministrator
<#
STEM/Trades Laptop Deployment Script
- Sets hostname of laptop to match inventory tags
- Creates the SEQAdmin administrator account and the shared SeqUser student account (standard user)
- Installs necessary components for use by scouts

# Future features
- Activates OpenSSH feature and sets service to automatic
- Installs Tailscale and connects to the STEM/Trades Tailnet [To be configured with a yubikey?]
- Once Tailscale is installed, configures SSH & WinRM to allow remote management
- Copy SSH key from deployment drive to proper location for Windows
- Setup from there will be managed by an Ansible playbook for the inventory.
#>

# Creates a local account, or resets its password if it already exists
function Set-DeployUser
{
    param($Name, $Password, $FullName, $Description)
    if (Get-LocalUser -Name $Name -ErrorAction SilentlyContinue)
    {
        Set-LocalUser -Name $Name -Password $Password -FullName $FullName -Description $Description -ErrorAction Stop
        Write-Host "Account '$Name' already exists. Password updated."
    } else {
        New-LocalUser -Name $Name -Password $Password -FullName $FullName -Description $Description -ErrorAction Stop | Out-Null
        Write-Host "Account '$Name' created."
    }
}

# Adds an account to a group. Already being a member is fine, anything else stops the script.
function Add-DeployGroup
{
    param($Group, $Name)
    try { Add-LocalGroupMember -Group $Group -Member $Name -ErrorAction Stop }
    catch { if ($_.FullyQualifiedErrorId -notlike "MemberExists*") { throw } }
}

# Removes an account from a group. Not being a member is fine, anything else stops the script.
function Remove-DeployGroup
{
    param($Group, $Name)
    try { Remove-LocalGroupMember -Group $Group -Member $Name -ErrorAction Stop }
    catch { if ($_.FullyQualifiedErrorId -notlike "MemberNotFound*") { throw } }
}

# Hostname Update
Write-Host "The hostname of this computer is: $env:computername"
$renameInput = Read-Host -Prompt "Do you need to update this hostname? [True/False]"
try 
{
    $renameInput = [System.Convert]::ToBoolean($renameInput)
}
catch 
{
    Write-Host "Invalid Input."
    $renameInput = Read-Host -Prompt "Do you need to update this hostname? [True/False]"
    $renameInput = [System.Convert]::ToBoolean($renameInput)
}
if ($renameInput -eq $true)
{
    Write-Host "Renaming Host"
    $hostNewName = Read-Host -Prompt "New Hostname"
    Rename-Computer -NewName $hostNewName
} else {
    Write-Host "No changes made."
}

$adminInput = Read-Host -Prompt "Do you need to update admin/student accounts? [True/False]"

try 
{
    $adminInput = [System.Convert]::ToBoolean($adminInput)
}
catch 
{
    Write-Host "Invalid Input."
    $adminInput = Read-Host -Prompt "Do you need to update admin/student accounts? [True/False]"
    $adminInput = [System.Convert]::ToBoolean($adminInput)
}
if ($adminInput -eq $true)
{
    # Prompt for admin password
    $adminPassword = Read-Host "Enter password for Admin account" -AsSecureString

    # Set up Admin account
    $adminUsername = "SEQAdmin"
    Set-DeployUser -Name $adminUsername -Password $adminPassword -FullName "Administrator Account" -Description "Custom Admin account"
    Set-LocalUser -Name $adminUsername -PasswordNeverExpires $true -ErrorAction Stop
    Add-DeployGroup -Group "Administrators" -Name $adminUsername

    # Prompt for student password
    $studentPassword = Read-Host "Enter password for the shared student account" -AsSecureString

    # Set up shared student account as a standard user.
    # Not in Guests: Windows deletes guest profiles at logoff, which would wipe student files.
    $studentUsername = "SeqUser"
    Set-DeployUser -Name $studentUsername -Password $studentPassword -FullName "Student Account" -Description "Shared student account"
    # Shared password: never expires, and students can't change it
    Set-LocalUser -Name $studentUsername -PasswordNeverExpires $true -UserMayChangePassword $false -ErrorAction Stop
    Add-DeployGroup -Group "Users" -Name $studentUsername
    Remove-DeployGroup -Group "Administrators" -Name $studentUsername
    Remove-DeployGroup -Group "Guests" -Name $studentUsername
} else {
    Write-Host "No changes made."
}
# From here on nothing should need input. Problems are collected and listed at the end.
$problems = @()

# Allow TLS 1.2 for the downloads below
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072

# Remove distracting built-in apps. The list of apps to keep is in cleanupApps.ps1.
try
{
    & (Join-Path $PSScriptRoot "cleanupApps.ps1")
    if ($LASTEXITCODE -ne 0) { $problems += "App cleanup (code $LASTEXITCODE)" }
}
catch
{
    $problems += "App cleanup ($_)"
}

# Install Chocolatey with its official install script (https://chocolatey.org/install)
$chocoExe = "$env:ProgramData\chocolatey\bin\choco.exe"
if (Test-Path $chocoExe)
{
    Write-Host "Chocolatey is already installed."
} else {
    try
    {
        Set-ExecutionPolicy Bypass -Scope Process -Force
        Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
    }
    catch
    {
        Write-Host "Chocolatey install error: $_"
    }
    if (Test-Path $chocoExe) { Write-Host "Chocolatey installed." } else { Write-Host "Chocolatey was NOT installed. Continuing with the rest of the setup." }
}

if (-not (Test-Path $chocoExe)) { $problems += "Chocolatey" }

# Install apps without prompts
foreach ($appId in "Python.Python.3.11", "Microsoft.VisualStudioCode")
{
    if (-not (Get-Command winget -ErrorAction SilentlyContinue))
    {
        $problems += "$appId (winget is not available)"
        continue
    }
    winget install -e --id $appId --source winget --scope machine --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    # The two negative codes mean it is already installed / already up to date
    if ($LASTEXITCODE -notin 0, -1978335135, -1978335189) { $problems += "$appId (winget code $LASTEXITCODE)" }
}

# Install Kerbal Space Program silently. The installer must be in the same folder as this script.
$kspSetup = Get-ChildItem -Path $PSScriptRoot -Filter "setup_kerbal_space_program_*.exe" | Select-Object -First 1
if ($kspSetup)
{
    Write-Host "Installing Kerbal Space Program. This can take a while..."
    try
    {
        $kspProcess = Start-Process -FilePath $kspSetup.FullName -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-" -Wait -PassThru -ErrorAction Stop
        if ($kspProcess.ExitCode -ne 0) { $problems += "Kerbal Space Program (code $($kspProcess.ExitCode))" }
    }
    catch
    {
        $problems += "Kerbal Space Program ($_)"
    }
} else {
    $problems += "Kerbal Space Program (installer not found in $PSScriptRoot)"
}

if ($problems.Count -gt 0)
{
    Write-Host "Setup finished, but these need attention:"
    $problems | ForEach-Object { Write-Host " - $_" }
} else {
    Write-Host "Setup finished with no problems."
}
Write-Host "If you changed the hostname, restart the laptop to apply it."
