# list of users
$users = @(
    "username1",
    "username2"
)

# ask for group name
$groupName = Read-Host "Veuillez entrer le nom du groupe"

# check if domain joined
$domainJoined = (Get-WmiObject Win32_ComputerSystem).PartOfDomain

if ($domainJoined) {
    # domain mode
    foreach ($user in $users) {
        Write-Host "`n--- user : $user ---"

        try {
            if (Get-ADUser -Identity $user -ErrorAction Stop) {
                Write-Host "user '$user' already exists in AD"
                continue
            }
        } catch {
            $password = Read-Host "password for AD user '$user'" -AsSecureString
            New-ADUser -Name $user -SamAccountName $user -AccountPassword $password -Enabled $false -PasswordNeverExpires $true
            Write-Host "user '$user' created in AD and disabled"
        }
    }

    foreach ($user in $users) {
        net localgroup "$groupName" "$env:USERDOMAIN\$user" /add
        Write-Host "user '$user' added to local group '$groupName'"
    }

} else {
    # local mode
    foreach ($user in $users) {
        Write-Host "`n--- user : $user ---"

        try {
            if (Get-LocalUser -Name $user -ErrorAction Stop) {
                Write-Host "local user '$user' already exists"
                continue
            }
        } catch {
            $password = Read-Host "password for local user '$user'" -AsSecureString
            New-LocalUser -Name $user -Password $password -FullName $user -PasswordNeverExpires -AccountNeverExpires
            Write-Host "local user '$user' created"
            Disable-LocalUser -Name $user
            Write-Host "local user '$user' disabled"
        }
    }

    foreach ($user in $users) {
        Add-LocalGroupMember -Group $groupName -Member $user
        Write-Host "user '$user' added to local group '$groupName'"
    }
}
