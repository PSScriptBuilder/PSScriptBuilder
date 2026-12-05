#region Cmdlet Test-PSScriptBuilderReleaseData
function Test-PSScriptBuilderReleaseData {
    <#
    .SYNOPSIS
        Tests the release data file for validity.
    .DESCRIPTION
        The Test-PSScriptBuilderReleaseData cmdlet validates the release data file from disk
        against the configured data structure. Returns $true if the file is valid, $false otherwise.
        
        Validation errors are reported via Write-Error. This is useful when external tools have 
        modified the release data file and you want to verify its integrity before proceeding 
        with release operations.
    .OUTPUTS
        System.Boolean
    .EXAMPLE
        if (Test-PSScriptBuilderReleaseData) {
            Write-Host "Release data is valid, proceeding with update..."
            Update-PSScriptBuilderReleaseData -Patch
        } else {
            Write-Host "Release data has errors, fix them first"
        }
        
        Validates release data and conditionally updates it.
    .NOTES
        - Reads the configuration of the project at every call
        - Requires release data file to exist
        - Validation errors are displayed via Write-Error
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    try {
        # Determine the project and read its configuration, at every call (RFC 0029)
        $projectRoot = Get-PSScriptBuilderProjectRoot
        Write-Verbose "Using project root: $projectRoot"

        $configuration = [PSScriptBuilderConfiguration]::FromProjectRoot($projectRoot)
        $orchestrator  = [PSScriptBuilderReleaseManagementOrchestrator]::new($configuration)

        # Load release data
        $releaseData = $orchestrator.LoadReleaseData()

        # Initialize release data managers
        $orchestrator.InitializeReleaseDataManagers($releaseData)

        # Validate release data
        $result = $orchestrator.ValidateReleaseData($releaseData)

        # Output validation errors if validation failed
        if (-not $result) {
            $orchestrator.GetReleaseDataValidationErrors() | ForEach-Object {
                Write-Error $_
            }
        }

        return $result
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
}
#endregion Cmdlet Test-PSScriptBuilderReleaseData
