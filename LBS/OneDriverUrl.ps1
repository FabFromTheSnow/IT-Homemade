############################################################
# ACTION1 - ONEDRIVE / SHAREPOINT SYNC URL INVENTORY
#
# Runs as SYSTEM or Administrator
# Targets users currently running OneDrive.exe
# Supports multiple users and Business accounts
#
# Read-only - No files modified - No restart
############################################################

$hostname = $env:COMPUTERNAME

$results = @()

# Identify users currently running OneDrive
$processes = Get-CimInstance Win32_Process `
    -Filter "Name = 'OneDrive.exe'"

$users = @(
    foreach ($process in $processes) {

        $owner = Invoke-CimMethod `
            -InputObject $process `
            -MethodName GetOwner

        $ownerSid = Invoke-CimMethod `
            -InputObject $process `
            -MethodName GetOwnerSid

        if ($ownerSid.ReturnValue -eq 0) {

            [PSCustomObject]@{
                User      = "$($owner.Domain)\$($owner.User)"
                SID       = $ownerSid.Sid
                SessionId = $process.SessionId
            }
        }
    }
)

$users = $users | Sort-Object SID -Unique

foreach ($user in $users) {

    $root = "Registry::HKEY_USERS\$($user.SID)"

    $syncRoot = "$root\Software\SyncEngines\Providers\OneDrive"

    $accountRoot = "$root\Software\Microsoft\OneDrive\Accounts"

    # Retrieve OneDrive Business accounts
    $accounts = @(
        Get-ChildItem -LiteralPath $accountRoot `
            -ErrorAction SilentlyContinue |
        Where-Object {
            $_.PSChildName -match '^Business\d+$'
        } |
        ForEach-Object {

            $account = Get-ItemProperty `
                -LiteralPath $_.PSPath

            [PSCustomObject]@{
                Account     = $_.PSChildName
                Email       = $account.UserEmail
                TenantId    = $account.TenantId
                UserFolder  = $account.UserFolder
                RegistryKey = $_.PSPath
            }
        }
    )

    # Retrieve registered synchronization roots
    $providers = @(
        Get-ChildItem -LiteralPath $syncRoot `
            -Recurse -ErrorAction SilentlyContinue
    )

    foreach ($provider in $providers) {

        $data = Get-ItemProperty `
            -LiteralPath $provider.PSPath `
            -ErrorAction SilentlyContinue

        if (-not $data.MountPoint) {
            continue
        }

        $scopeId = $provider.PSChildName

        # Match synchronization scope to Business account
        $matchedAccounts = @(
            foreach ($account in $accounts) {

                $cachePath = Join-Path `
                    $account.RegistryKey `
                    "ScopeIdToMountPointPathCache"

                $cache = Get-Item `
                    -LiteralPath $cachePath `
                    -ErrorAction SilentlyContinue

                if ($cache) {

                    $cachedMount = $cache.GetValue($scopeId)

                    if (
                        $cachedMount -and
                        $cachedMount -eq $data.MountPoint
                    ) {
                        $account
                        continue
                    }

                    foreach ($valueName in $cache.GetValueNames()) {

                        if (
                            $cache.GetValue($valueName) -eq
                            $data.MountPoint
                        ) {
                            $account
                            break
                        }
                    }
                }
            }
        )

        $remoteURL = if ($data.LibraryScopeUrl) {
            $data.LibraryScopeUrl
        }
        elseif ($data.UrlNamespace) {
            $data.UrlNamespace
        }
        else {
            $null
        }

        $decodedURL = if ($remoteURL) {
            try {
                [Uri]::UnescapeDataString($remoteURL)
            }
            catch {
                $remoteURL
            }
        }

        $results += [PSCustomObject]@{
            Hostname        = $hostname
            User            = $user.User
            Email           = ($matchedAccounts.Email -join "; ")
            Account         = ($matchedAccounts.Account -join "; ")
            OneDriveRunning = $true
            SiteURL         = $data.WebUrl
            LibraryURL      = $data.UrlNamespace
            ScopeURL        = $data.LibraryScopeUrl
            RemoteURL       = $remoteURL
            DecodedURL      = $decodedURL
            LocalPath       = $data.MountPoint
            LibraryType     = $data.LibraryType
            ScopeID         = $scopeId
            RegistryKey     = $provider.Name
        }
    }
}

# Display full results without truncating URLs
Write-Host "`n=== ONEDRIVE / SHAREPOINT SYNC INVENTORY ===" `
    -ForegroundColor Cyan

if ($results.Count -eq 0) {
    Write-Host "No registered synchronization roots found."
}
else {
    $results |
        Sort-Object User, LocalPath |
        Format-List
}

Write-Host "`n=== SUMMARY ===" -ForegroundColor Cyan

Write-Host "Hostname            : $hostname"
Write-Host "OneDrive users      : $(@($users).Count)"
Write-Host "Synchronization roots: $($results.Count)"