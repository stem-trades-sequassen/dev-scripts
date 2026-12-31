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
winget install -e --id Python.Python.3.11 --scope machine
winget install -e --id Microsoft.VisualStudioCode --scope machine
.\"setup_kerbal_space_program_1.12.5.03190_(64bit)_(60913)"


