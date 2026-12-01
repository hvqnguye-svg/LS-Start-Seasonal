function Get-LSStartSeasonalInfo {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ManifestPath,

        [datetime]$CurrentDate = (Get-Date)
    )

    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        throw "Seasonal manifest finnes ikke: $ManifestPath"
    }

    try {
        $Raw = Get-Content `
            -LiteralPath $ManifestPath `
            -Raw `
            -ErrorAction Stop

        $Manifest = $Raw |
            ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        throw (
            "Kunne ikke lese seasonal manifest '{0}': {1}" -f
            $ManifestPath,
            $_.Exception.Message
        )
    }

    $RequiredProperties = @(
        'Id',
        'Version',
        'Active',
        'StartDate',
        'EndDate',
        'DisplayName',
        'ButtonText',
        'ButtonIcon',
        'EntryModule',
        'EntryPoint',
        'Modal'
    )

    foreach ($PropertyName in $RequiredProperties) {
        if ($null -eq $Manifest.PSObject.Properties[$PropertyName]) {
            throw "Seasonal manifest mangler feltet '$PropertyName'."
        }
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.Id)) {
        throw 'Seasonal manifest har tom Id.'
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.Version)) {
        throw 'Seasonal manifest har tom Version.'
    }

    try {
        $ParsedVersion = [version]$Manifest.Version
    }
    catch {
        throw "Seasonal manifest har ugyldig Version: '$($Manifest.Version)'."
    }

    try {
        $StartDate = [datetime]::ParseExact(
            [string]$Manifest.StartDate,
            'yyyy-MM-dd',
            [System.Globalization.CultureInfo]::InvariantCulture
        )
    }
    catch {
        throw (
            "Seasonal manifest har ugyldig StartDate: '{0}'. " +
            'Forventet yyyy-MM-dd.' -f
            $Manifest.StartDate
        )
    }

    try {
        $EndDate = [datetime]::ParseExact(
            [string]$Manifest.EndDate,
            'yyyy-MM-dd',
            [System.Globalization.CultureInfo]::InvariantCulture
        )
    }
    catch {
        throw (
            "Seasonal manifest har ugyldig EndDate: '{0}'. " +
            'Forventet yyyy-MM-dd.' -f
            $Manifest.EndDate
        )
    }

    if ($EndDate -lt $StartDate) {
        throw 'Seasonal EndDate kan ikke være før StartDate.'
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.DisplayName)) {
        throw 'Seasonal manifest har tom DisplayName.'
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.ButtonText)) {
        throw 'Seasonal manifest har tom ButtonText.'
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.ButtonIcon)) {
        throw 'Seasonal manifest har tom ButtonIcon.'
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.EntryModule)) {
        throw 'Seasonal manifest har tom EntryModule.'
    }

    if ([System.IO.Path]::IsPathRooted([string]$Manifest.EntryModule)) {
        throw 'Seasonal EntryModule må være en relativ sti.'
    }

    if ([string]$Manifest.EntryModule -match '(^|[\\/])\.\.([\\/]|$)') {
        throw "Seasonal EntryModule kan ikke inneholde '..'."
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.EntryPoint)) {
        throw 'Seasonal manifest har tom EntryPoint.'
    }

    if ($Manifest.Active -isnot [bool]) {
        throw 'Seasonal Active må være true eller false.'
    }

    if ($Manifest.Modal -isnot [bool]) {
        throw 'Seasonal Modal må være true eller false.'
    }

    $ResolvedManifestPath = (
        Resolve-Path `
            -LiteralPath $ManifestPath `
            -ErrorAction Stop
    ).Path

    $PackageRoot = Split-Path `
        -Parent $ResolvedManifestPath

    $EntryModulePath = Join-Path `
        $PackageRoot `
        ([string]$Manifest.EntryModule)

    $Today = $CurrentDate.Date

    $Status = if (-not [bool]$Manifest.Active) {
        'Disabled'
    }
    elseif ($Today -lt $StartDate.Date) {
        'Pending'
    }
    elseif ($Today -gt $EndDate.Date) {
        'Expired'
    }
    else {
        'Active'
    }

    return [PSCustomObject]@{
        Id              = [string]$Manifest.Id
        Version         = $ParsedVersion
        Enabled         = [bool]$Manifest.Active
        StartDate       = $StartDate.Date
        EndDate         = $EndDate.Date
        Status          = $Status

        DisplayName     = [string]$Manifest.DisplayName
        ButtonText      = [string]$Manifest.ButtonText
        ButtonIcon      = [string]$Manifest.ButtonIcon

        Modal           = [bool]$Manifest.Modal
        EntryModule     = [string]$Manifest.EntryModule
        EntryModulePath = $EntryModulePath
        EntryPoint      = [string]$Manifest.EntryPoint
        PackageRoot     = $PackageRoot
        ManifestPath    = $ResolvedManifestPath
    }
}

function Test-LSStartSeasonalPackage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$PackageRoot,

        [datetime]$CurrentDate = (Get-Date)
    )

    $Result = [ordered]@{
        Valid              = $false
        Id                 = $null
        Version            = $null
        Status             = $null
        ManifestValid      = $false
        EntryModuleExists  = $false
        EntryModuleParser  = $false
        ChallengeCount     = 0
        ChallengeErrors    = 0
        Errors             = @()
    }

    if (-not (Test-Path -LiteralPath $PackageRoot -PathType Container)) {
        $Result.Errors += "PackageRoot finnes ikke: $PackageRoot"
        return [PSCustomObject]$Result
    }

    $ManifestPath = Join-Path $PackageRoot 'seasonal.json'

    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        $Result.Errors += "seasonal.json finnes ikke: $ManifestPath"
        return [PSCustomObject]$Result
    }

    try {
        $Info = Get-LSStartSeasonalInfo `
            -ManifestPath $ManifestPath `
            -CurrentDate $CurrentDate

        $Result.ManifestValid = $true
        $Result.Id = $Info.Id
        $Result.Version = $Info.Version
        $Result.Status = $Info.Status
    }
    catch {
        $Result.Errors += "Manifestfeil: $($_.Exception.Message)"
        return [PSCustomObject]$Result
    }

    if (-not (Test-Path -LiteralPath $Info.EntryModulePath -PathType Leaf)) {
        $Result.Errors += "EntryModule finnes ikke: $($Info.EntryModulePath)"
        return [PSCustomObject]$Result
    }

    $Result.EntryModuleExists = $true

    $Tokens = $null
    $ParseErrors = $null

    [void][System.Management.Automation.Language.Parser]::ParseFile(
        $Info.EntryModulePath,
        [ref]$Tokens,
        [ref]$ParseErrors
    )

    if ($ParseErrors.Count -gt 0) {
        foreach ($ParseError in $ParseErrors) {
            $Result.Errors += (
                "EntryModule parserfeil linje {0}, kolonne {1}: {2}" -f
                $ParseError.Extent.StartLineNumber,
                $ParseError.Extent.StartColumnNumber,
                $ParseError.Message
            )
        }

        return [PSCustomObject]$Result
    }

    $Result.EntryModuleParser = $true

    $ChallengesRoot = Join-Path `
        $PackageRoot `
        'Modules\Christmas Modules\Challenges'

    if (Test-Path -LiteralPath $ChallengesRoot -PathType Container) {

        $ChallengeFiles = @(
            Get-ChildItem `
                -LiteralPath $ChallengesRoot `
                -Filter 'Christmas.Day*.psm1' `
                -File `
                -ErrorAction Stop |
            Sort-Object Name
        )

        $Result.ChallengeCount = $ChallengeFiles.Count

        foreach ($ChallengeFile in $ChallengeFiles) {

            $ChallengeTokens = $null
            $ChallengeParseErrors = $null

            [void][System.Management.Automation.Language.Parser]::ParseFile(
                $ChallengeFile.FullName,
                [ref]$ChallengeTokens,
                [ref]$ChallengeParseErrors
            )

            if ($ChallengeParseErrors.Count -gt 0) {

                $Result.ChallengeErrors += $ChallengeParseErrors.Count

                foreach ($ParseError in $ChallengeParseErrors) {
                    $Result.Errors += (
                        "{0} parserfeil linje {1}, kolonne {2}: {3}" -f
                        $ChallengeFile.Name,
                        $ParseError.Extent.StartLineNumber,
                        $ParseError.Extent.StartColumnNumber,
                        $ParseError.Message
                    )
                }
            }
        }
    }

    if ($Result.ChallengeErrors -gt 0) {
        return [PSCustomObject]$Result
    }

    $Result.Valid = $true

    return [PSCustomObject]$Result
}


function Get-LSStartRemoteSeasonalInfo {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [uri]$ManifestUrl,

        [datetime]$CurrentDate = (Get-Date),

        [ValidateRange(1, 120)]
        [int]$TimeoutSec = 20
    )

    if (-not $ManifestUrl.IsAbsoluteUri) {
        throw 'ManifestUrl må være en absolutt URL.'
    }

    if ($ManifestUrl.Scheme -ne 'https') {
        throw 'ManifestUrl må bruke HTTPS.'
    }

    try {
        $Response = Invoke-WebRequest `
            -Uri $ManifestUrl.AbsoluteUri `
            -UseBasicParsing `
            -TimeoutSec $TimeoutSec `
            -ErrorAction Stop
    }
    catch {
        throw "Kunne ikke hente seasonal manifest: $($_.Exception.Message)"
    }

    try {
        $Manifest = $Response.Content |
            ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        throw "Remote seasonal manifest har ugyldig JSON: $($_.Exception.Message)"
    }

    $RequiredProperties = @(
        'SchemaVersion',
        'Active',
        'Id',
        'Version',
        'StartDate',
        'EndDate',
        'PackageUrl',
        'SHA256'
    )

    foreach ($PropertyName in $RequiredProperties) {
        if ($null -eq $Manifest.PSObject.Properties[$PropertyName]) {
            throw "Remote manifest mangler '$PropertyName'."
        }
    }

    $SchemaVersion = [int]$Manifest.SchemaVersion

    if ($SchemaVersion -ne 1) {
        throw "SchemaVersion '$SchemaVersion' støttes ikke."
    }

    if ($Manifest.Active -isnot [bool]) {
        throw 'Active må være true eller false.'
    }

    if ([string]::IsNullOrWhiteSpace([string]$Manifest.Id)) {
        throw 'Id kan ikke være tom.'
    }

    try {
        $Version = [version]$Manifest.Version
    }
    catch {
        throw "Ugyldig Version '$($Manifest.Version)'."
    }

    try {
        $StartDate = [datetime]::ParseExact(
            [string]$Manifest.StartDate,
            'yyyy-MM-dd',
            [System.Globalization.CultureInfo]::InvariantCulture
        )

        $EndDate = [datetime]::ParseExact(
            [string]$Manifest.EndDate,
            'yyyy-MM-dd',
            [System.Globalization.CultureInfo]::InvariantCulture
        )
    }
    catch {
        throw 'StartDate og EndDate må ha format yyyy-MM-dd.'
    }

    if ($EndDate -lt $StartDate) {
        throw 'EndDate kan ikke være før StartDate.'
    }

    $PackageUri = $null

    $UriValid = [System.Uri]::TryCreate(
        [string]$Manifest.PackageUrl,
        [System.UriKind]::Absolute,
        [ref]$PackageUri
    )

    if (-not $UriValid) {
        throw "Ugyldig PackageUrl '$($Manifest.PackageUrl)'."
    }

    if ($PackageUri.Scheme -ne 'https') {
        throw 'PackageUrl må bruke HTTPS.'
    }

    $SHA256 = ([string]$Manifest.SHA256).Trim().ToUpperInvariant()

    if ($SHA256 -notmatch '^[A-F0-9]{64}$') {
        throw 'SHA256 må bestå av nøyaktig 64 hex-tegn.'
    }

    $Today = $CurrentDate.Date

    if (-not [bool]$Manifest.Active) {
        $Status = 'Disabled'
    }
    elseif ($Today -lt $StartDate.Date) {
        $Status = 'Pending'
    }
    elseif ($Today -gt $EndDate.Date) {
        $Status = 'Expired'
    }
    else {
        $Status = 'Active'
    }

    [PSCustomObject]@{
        SchemaVersion = $SchemaVersion
        Active        = [bool]$Manifest.Active
        Id            = [string]$Manifest.Id
        Version       = $Version
        StartDate     = $StartDate.Date
        EndDate       = $EndDate.Date
        Status        = $Status
        PackageUrl    = $PackageUri.AbsoluteUri
        SHA256        = $SHA256
        ManifestUrl   = $ManifestUrl.AbsoluteUri
    }
}


function Get-LSStartSeasonalDecision {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [uri]$ManifestUrl,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SeasonalRoot,

        [datetime]$CurrentDate = (Get-Date)
    )

    # Viktig: funksjonen skal aldri arve state fra caller-scope.
    $Decision = $null
    $Reason = $null
    $RemoteInfo = $null
    $LocalInfo = $null
    $LocalValidation = $null
    $LocalVersion = $null
    $LocalExists = $false

    $RemoteInfo = Get-LSStartRemoteSeasonalInfo `
        -ManifestUrl $ManifestUrl `
        -CurrentDate $CurrentDate

    $PackageRoot = Join-Path `
        $SeasonalRoot `
        $RemoteInfo.Id

    $LocalManifestPath = Join-Path `
        $PackageRoot `
        'seasonal.json'

    $LocalExists = Test-Path `
        -LiteralPath $LocalManifestPath `
        -PathType Leaf

    if ($RemoteInfo.Status -eq 'Disabled') {
        $Decision = 'Disabled'
        $Reason = 'Remote seasonal package is disabled.'
    }
    elseif ($RemoteInfo.Status -eq 'Pending') {
        $Decision = 'Pending'
        $Reason = 'Seasonal package is not active yet.'
    }
    elseif ($RemoteInfo.Status -eq 'Expired') {
        $Decision = 'Expired'
        $Reason = 'Seasonal package has expired.'
    }
    elseif (-not $LocalExists) {
        $Decision = 'Install'
        $Reason = 'Local seasonal package is not installed.'
    }
    else {
        try {
            $LocalInfo = Get-LSStartSeasonalInfo `
                -ManifestPath $LocalManifestPath `
                -CurrentDate $CurrentDate

            $LocalVersion = $LocalInfo.Version
        }
        catch {
            $Decision = 'Update'
            $Reason = "Local manifest is invalid: $($_.Exception.Message)"
        }

        if ($null -eq $Decision) {
            if ($LocalInfo.Id -ne $RemoteInfo.Id) {
                $Decision = 'Update'
                $Reason = 'Local package ID differs from remote package ID.'
            }
            elseif ($RemoteInfo.Version -gt $LocalVersion) {
                $Decision = 'Update'
                $Reason = 'Remote seasonal version is newer.'
            }
            elseif ($RemoteInfo.Version -lt $LocalVersion) {
                $Decision = 'Current'
                $Reason = 'Local seasonal version is newer than remote.'
            }
            else {
                $LocalValidation = Test-LSStartSeasonalPackage `
                    -PackageRoot $PackageRoot `
                    -CurrentDate $CurrentDate

                if ($LocalValidation.Valid) {
                    $Decision = 'Current'
                    $Reason = 'Local seasonal package is current and valid.'
                }
                else {
                    $Decision = 'Update'
                    $Reason = 'Local seasonal package failed validation.'
                }
            }
        }
    }

    return [PSCustomObject]@{
        Decision          = $Decision
        Reason            = $Reason
        CurrentDate       = $CurrentDate.Date
        RemoteStatus      = $RemoteInfo.Status
        RemoteId          = $RemoteInfo.Id
        RemoteVersion     = $RemoteInfo.Version
        LocalExists       = $LocalExists
        LocalVersion      = $LocalVersion
        LocalPackageValid = if ($null -ne $LocalValidation) {
            [bool]$LocalValidation.Valid
        }
        else {
            $null
        }
        PackageRoot       = $PackageRoot
        PackageUrl        = $RemoteInfo.PackageUrl
        SHA256            = $RemoteInfo.SHA256
    }
}


function Install-LSStartSeasonalPackage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [uri]$ManifestUrl,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SeasonalRoot,

        [datetime]$CurrentDate = (Get-Date),

        [ValidateRange(1, 600)]
        [int]$TimeoutSec = 180
    )

    $Result = [ordered]@{
        Success          = $false
        Action           = $null
        PackageId        = $null
        Version          = $null
        Downloaded       = $false
        HashVerified     = $false
        StagingValid     = $false
        InstalledValid   = $false
        RollbackUsed     = $false
        PackageRoot      = $null
        Error            = $null
    }

    $DecisionInfo = Get-LSStartSeasonalDecision `
        -ManifestUrl $ManifestUrl `
        -SeasonalRoot $SeasonalRoot `
        -CurrentDate $CurrentDate

    $Result.Action = $DecisionInfo.Decision
    $Result.PackageId = $DecisionInfo.RemoteId
    $Result.Version = $DecisionInfo.RemoteVersion
    $Result.PackageRoot = $DecisionInfo.PackageRoot

    if ($DecisionInfo.Decision -eq 'Current') {
        $Result.Success = $true
        $Result.InstalledValid = $true
        return [PSCustomObject]$Result
    }

    if ($DecisionInfo.Decision -notin @('Install', 'Update')) {
        $Result.Error = "Ingen installasjon for status '$($DecisionInfo.Decision)'."
        return [PSCustomObject]$Result
    }

    if (-not (Test-Path -LiteralPath $SeasonalRoot -PathType Container)) {
        New-Item `
            -ItemType Directory `
            -Path $SeasonalRoot `
            -Force `
            -ErrorAction Stop |
            Out-Null
    }

    $WorkRoot = Join-Path `
        $env:TEMP `
        ('LSStartSeasonal_' + [guid]::NewGuid().ToString('N'))

    $ZipPath = Join-Path $WorkRoot 'package.zip'
    $StagingRoot = Join-Path $WorkRoot 'staging'

    $PackageRoot = $DecisionInfo.PackageRoot
    $BackupRoot = $PackageRoot + '.backup'

    try {
        New-Item `
            -ItemType Directory `
            -Path $WorkRoot `
            -Force `
            -ErrorAction Stop |
            Out-Null

        New-Item `
            -ItemType Directory `
            -Path $StagingRoot `
            -Force `
            -ErrorAction Stop |
            Out-Null

        # Last ned til TEMP.
        Invoke-WebRequest `
            -Uri $DecisionInfo.PackageUrl `
            -OutFile $ZipPath `
            -UseBasicParsing `
            -TimeoutSec $TimeoutSec `
            -ErrorAction Stop

        if (-not (Test-Path -LiteralPath $ZipPath -PathType Leaf)) {
            throw 'Seasonal ZIP ble ikke opprettet.'
        }

        $Result.Downloaded = $true

        # SHA256 må være identisk med remote manifest.
        $ActualHash = (
            Get-FileHash `
                -LiteralPath $ZipPath `
                -Algorithm SHA256 `
                -ErrorAction Stop
        ).Hash.ToUpperInvariant()

        $ExpectedHash = ([string]$DecisionInfo.SHA256).ToUpperInvariant()

        if ($ActualHash -ne $ExpectedHash) {
            throw "SHA256 mismatch. Expected=$ExpectedHash Actual=$ActualHash"
        }

        $Result.HashVerified = $true

        # Pakk ut til staging.
        Expand-Archive `
            -LiteralPath $ZipPath `
            -DestinationPath $StagingRoot `
            -Force `
            -ErrorAction Stop

        # Valider staging før vi rører eksisterende installasjon.
        $StagingValidation = Test-LSStartSeasonalPackage `
            -PackageRoot $StagingRoot `
            -CurrentDate $CurrentDate

        if (-not $StagingValidation.Valid) {
            throw (
                'Staging package failed validation: ' +
                ($StagingValidation.Errors -join ' | ')
            )
        }

        if ([string]$StagingValidation.Id -ne [string]$DecisionInfo.RemoteId) {
            throw (
                "Staging package ID '$($StagingValidation.Id)' " +
                "matcher ikke remote '$($DecisionInfo.RemoteId)'."
            )
        }

        if (
            [version]$StagingValidation.Version -ne
            [version]$DecisionInfo.RemoteVersion
        ) {
            throw (
                "Staging version '$($StagingValidation.Version)' " +
                "matcher ikke remote '$($DecisionInfo.RemoteVersion)'."
            )
        }

        $Result.StagingValid = $true

        # Fjern eventuell gammel backup fra samme test/installasjon.
        if (Test-Path -LiteralPath $BackupRoot) {
            Remove-Item `
                -LiteralPath $BackupRoot `
                -Recurse `
                -Force `
                -ErrorAction Stop
        }

        # Ved Update flyttes eksisterende pakke til backup.
        if (Test-Path -LiteralPath $PackageRoot -PathType Container) {
            Move-Item `
                -LiteralPath $PackageRoot `
                -Destination $BackupRoot `
                -Force `
                -ErrorAction Stop
        }

        try {
            # Flytt validert staging til endelig plassering.
            Move-Item `
                -LiteralPath $StagingRoot `
                -Destination $PackageRoot `
                -Force `
                -ErrorAction Stop

            # Valider også etter installasjonen.
            $InstalledValidation = Test-LSStartSeasonalPackage `
                -PackageRoot $PackageRoot `
                -CurrentDate $CurrentDate

            if (-not $InstalledValidation.Valid) {
                throw (
                    'Installed package failed validation: ' +
                    ($InstalledValidation.Errors -join ' | ')
                )
            }

            if (
                [string]$InstalledValidation.Id -ne
                [string]$DecisionInfo.RemoteId
            ) {
                throw 'Installed package ID matcher ikke remote manifest.'
            }

            if (
                [version]$InstalledValidation.Version -ne
                [version]$DecisionInfo.RemoteVersion
            ) {
                throw 'Installed package version matcher ikke remote manifest.'
            }

            $Result.InstalledValid = $true

            # Installasjonen er bekreftet, backup kan fjernes.
            if (Test-Path -LiteralPath $BackupRoot -PathType Container) {
                Remove-Item `
                    -LiteralPath $BackupRoot `
                    -Recurse `
                    -Force `
                    -ErrorAction Stop
            }

            $Result.Success = $true
        }
        catch {
            # Fjern eventuell defekt ny installasjon.
            if (Test-Path -LiteralPath $PackageRoot -PathType Container) {
                Remove-Item `
                    -LiteralPath $PackageRoot `
                    -Recurse `
                    -Force `
                    -ErrorAction SilentlyContinue
            }

            # Restore tidligere pakke dersom backup finnes.
            if (Test-Path -LiteralPath $BackupRoot -PathType Container) {
                Move-Item `
                    -LiteralPath $BackupRoot `
                    -Destination $PackageRoot `
                    -Force `
                    -ErrorAction Stop

                $Result.RollbackUsed = $true
            }

            throw
        }
    }
    catch {
        $Result.Error = $_.Exception.Message
    }
    finally {
        if (Test-Path -LiteralPath $WorkRoot) {
            Remove-Item `
                -LiteralPath $WorkRoot `
                -Recurse `
                -Force `
                -ErrorAction SilentlyContinue
        }
    }

    return [PSCustomObject]$Result
}


function Remove-LSStartExpiredSeasonalPackage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [uri]$ManifestUrl,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SeasonalRoot,

        [datetime]$CurrentDate = (Get-Date)
    )

    $result = [ordered]@{
        Success             = $false
        Decision            = $null
        PackageId           = $null
        PackageRoot         = $null
        PackageExisted      = $false
        PackageRemoved      = $false
        SeasonalRootExisted = $false
        SeasonalRootEmpty   = $false
        SeasonalRootRemoved = $false
        Error               = $null
    }

    try {
        # ====================================================
        # HENT BESLUTNING
        # ====================================================

        $decisionInfo = Get-LSStartSeasonalDecision `
            -ManifestUrl $ManifestUrl `
            -SeasonalRoot $SeasonalRoot `
            -CurrentDate $CurrentDate

        $result.Decision = $decisionInfo.Decision
        $result.PackageId = $decisionInfo.RemoteId
        $result.PackageRoot = $decisionInfo.PackageRoot

        # Cleanup gjør bare noe dersom seasonal eksplisitt
        # er utløpt.
        if ($decisionInfo.Decision -ne 'Expired') {
            $result.Success = $true
            return [PSCustomObject]$result
        }

        # ====================================================
        # VALIDER REMOTE PACKAGE
        # ====================================================

        if (
            [string]::IsNullOrWhiteSpace(
                [string]$decisionInfo.RemoteId
            )
        ) {
            throw 'Expired seasonal package mangler PackageId.'
        }

        if (
            [string]::IsNullOrWhiteSpace(
                [string]$decisionInfo.PackageRoot
            )
        ) {
            throw 'Expired seasonal package mangler PackageRoot.'
        }

        $seasonalRootExists = Test-Path `
            -LiteralPath $SeasonalRoot `
            -PathType Container

        $result.SeasonalRootExisted = $seasonalRootExists

        if (-not $seasonalRootExists) {
            # Ingenting finnes lokalt.
            $result.Success = $true
            return [PSCustomObject]$result
        }

        # ====================================================
        # NORMALISER PATHS
        # ====================================================

        $resolvedSeasonalRoot = (
            Resolve-Path `
                -LiteralPath $SeasonalRoot `
                -ErrorAction Stop
        ).Path

        $resolvedSeasonalRoot = $resolvedSeasonalRoot.TrimEnd(
            [System.IO.Path]::DirectorySeparatorChar,
            [System.IO.Path]::AltDirectorySeparatorChar
        )

        $expectedPackageRoot = Join-Path `
            $resolvedSeasonalRoot `
            ([string]$decisionInfo.RemoteId)

        $expectedPackageFullPath =
            [System.IO.Path]::GetFullPath(
                $expectedPackageRoot
            )

        $decisionPackageFullPath =
            [System.IO.Path]::GetFullPath(
                [string]$decisionInfo.PackageRoot
            )

        # ====================================================
        # SIKKERHETSKONTROLLER
        # ====================================================

        if (
            -not [string]::Equals(
                $expectedPackageFullPath,
                $decisionPackageFullPath,
                [System.StringComparison]::OrdinalIgnoreCase
            )
        ) {
            throw (
                'Cleanup avvist fordi PackageRoot ikke matcher ' +
                'forventet seasonal package-path.'
            )
        }

        if (
            [string]::Equals(
                $decisionPackageFullPath,
                $resolvedSeasonalRoot,
                [System.StringComparison]::OrdinalIgnoreCase
            )
        ) {
            throw (
                'Cleanup avvist fordi PackageRoot er SeasonalRoot.'
            )
        }

        $seasonalPrefix =
            $resolvedSeasonalRoot +
            [System.IO.Path]::DirectorySeparatorChar

        if (
            -not $decisionPackageFullPath.StartsWith(
                $seasonalPrefix,
                [System.StringComparison]::OrdinalIgnoreCase
            )
        ) {
            throw (
                'Cleanup avvist fordi PackageRoot ligger utenfor ' +
                'SeasonalRoot.'
            )
        }

        # ====================================================
        # SLETT UTLØPT PACKAGE
        # ====================================================

        $packageExists = Test-Path `
            -LiteralPath $decisionPackageFullPath `
            -PathType Container

        $result.PackageExisted = $packageExists

        if ($packageExists) {
            Remove-Item `
                -LiteralPath $decisionPackageFullPath `
                -Recurse `
                -Force `
                -ErrorAction Stop

            if (
                Test-Path `
                    -LiteralPath $decisionPackageFullPath
            ) {
                throw (
                    'Expired seasonal package finnes fortsatt ' +
                    'etter cleanup.'
                )
            }

            $result.PackageRemoved = $true
        }

        # ====================================================
        # SLETT HELE SEASONAL ROOT HVIS DEN ER TOM
        # ====================================================

        if (
            Test-Path `
                -LiteralPath $resolvedSeasonalRoot `
                -PathType Container
        ) {
            $remainingItems = @(
                Get-ChildItem `
                    -LiteralPath $resolvedSeasonalRoot `
                    -Force `
                    -ErrorAction Stop
            )

            $result.SeasonalRootEmpty =
                ($remainingItems.Count -eq 0)

            if ($result.SeasonalRootEmpty) {
                Remove-Item `
                    -LiteralPath $resolvedSeasonalRoot `
                    -Force `
                    -ErrorAction Stop

                if (
                    Test-Path `
                        -LiteralPath $resolvedSeasonalRoot
                ) {
                    throw (
                        'SeasonalRoot finnes fortsatt etter cleanup.'
                    )
                }

                $result.SeasonalRootRemoved = $true
            }
        }
        else {
            $result.SeasonalRootEmpty = $true
            $result.SeasonalRootRemoved = $true
        }

        $result.Success = $true
    }
    catch {
        $result.Error = $_.Exception.Message
    }

    return [PSCustomObject]$result
}

Export-ModuleMember -Function `
    Get-LSStartSeasonalInfo, `
    Test-LSStartSeasonalPackage, `
    Get-LSStartRemoteSeasonalInfo, `
    Get-LSStartSeasonalDecision, `
    Install-LSStartSeasonalPackage, `
    Remove-LSStartExpiredSeasonalPackage

