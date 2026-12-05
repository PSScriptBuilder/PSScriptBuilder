using namespace System
using namespace System.IO
using namespace System.Text

#region Class PSScriptBuilderConfigLoader
<#
.SYNOPSIS
    Loader for PSScriptBuilder configuration files.
.DESCRIPTION
    The PSScriptBuilderConfigLoader class provides static methods to load configuration data from JSON files 
    and convert them into appropriate configuration objects used by the PSScriptBuilder.
#>
class PSScriptBuilderConfigLoader {
    #region Methods
    <#
    .SYNOPSIS
        Loads configuration from a JSON file.
    .DESCRIPTION
        The LoadFromFile method reads a JSON configuration file from the specified path and converts it into 
        a PowerShell object. It handles file not found and JSON parsing errors. The path must be
        absolute: the caller roots it at the project root it works on (RFC 0029).
        Throws InvalidDataException if the file is empty or does not contain a JSON object. Empty
        includes a file that holds only whitespace or a byte order mark; a file containing only
        the JSON literal null is reported as not containing a JSON object.
    .PARAMETER path
        The absolute path to the configuration file to load as a string.
    .OUTPUTS
        Returns a PSCustomObject representing the configuration data.
    #>
    static [PSCustomObject] LoadFromFile([string] $path) {
        if (-not [Path]::IsPathRooted($path)) {
            $format  = "The path '{0}' must be absolute."
            $message = $format -f $path
            throw [ArgumentException]::new($message, 'path')
        }

        if (-not (Test-Path -Path $path -PathType Leaf)) {
            $message = "Configuration file '$path' does not exist"
            throw [FileNotFoundException]::new($message)
        }

        Write-Verbose "Loading configuration from $path"

        $jsonContent  = $null
        $configObject = $null

        try {
            # Use FileIOHelper to read configuration with UTF8 BOM encoding
            # FileIOHelper ensures consistent encoding with error detection across the project
            $jsonContent = [PSScriptBuilderFileIOHelper]::ReadAllTextUTF8WithBOM($path)

            $configObject = $jsonContent | ConvertFrom-Json
        }
        catch [ArgumentException] {
            $message = "Failed to load configuration file '$path' due to invalid JSON: $($_.Exception.Message)"
            throw [ArgumentException]::new($message, $_.Exception)
        }
        catch {
            $inner = $_.Exception.InnerException

            if ($inner -is [DecoderFallbackException]) {
                $message = "Failed to load configuration file '$path' due to invalid UTF-8 encoding: $($inner.Message)"
                throw [IOException]::new($message, $inner)
            }

            $message = "Failed to load configuration file '$path': $($_.Exception.Message)"
            throw [Exception]::new($message, $_.Exception)
        }

        if ([string]::IsNullOrWhiteSpace($jsonContent)) {
            $format  = "Configuration file '{0}' is empty."
            $message = $format -f $path
            throw [InvalidDataException]::new($message)
        }

        # The full type name is required: [PSCustomObject] is an accelerator for PSObject and
        # matches any value, e.g. a plain number; it also rejects a text containing only null
        if ($configObject -isnot [System.Management.Automation.PSCustomObject]) {
            $format  = "Configuration file '{0}' does not contain a JSON object."
            $message = $format -f $path
            throw [InvalidDataException]::new($message)
        }

        return $configObject
    }

    <#
    .SYNOPSIS
        Loads configuration from a JSON string.
    .DESCRIPTION
        The LoadFromJsonString method converts a JSON string into a PowerShell object. It handles JSON parsing 
        errors.
    .PARAMETER jsonString
        The JSON string containing the configuration data.
    .OUTPUTS
        Returns a PSCustomObject representing the configuration data.
    .NOTES
        This method is useful for loading configuration data that is not stored in a file and can also be used 
        for testing or dynamic configuration scenarios.
    #>
    static [PSCustomObject] LoadFromJsonString([string] $jsonString) {
        try {
            $configObject = $jsonString | ConvertFrom-Json
            return $configObject
        }
        catch [ArgumentException] {
            $message = "Failed to load configuration from json string: $($_.Exception.Message)"
            throw [ArgumentException]::new($message, $_.Exception)
        }
    }

    <#
    .SYNOPSIS
        Loads release options from configuration data.
    .DESCRIPTION
        The LoadReleaseOptions method extracts the release options from the provided configuration object and 
        returns an instance of the PSScriptBuilderReleaseOptions class initialized with those settings.
    .PARAMETER config
        A PSCustomObject containing the configuration data.
    .PARAMETER projectRoot
        The path of the project root that the configured paths are rooted at.
    .OUTPUTS
        Returns an instance of the PSScriptBuilderReleaseOptions class.
    #>
    static [PSScriptBuilderReleaseOptions] LoadReleaseOptions([PSCustomObject] $config, [string] $projectRoot) {
        if (-not $config.Release) {
            $message = "Release configuration section is missing in the configuration data"
            throw [InvalidOperationException]::new($message)
        }

        return [PSScriptBuilderReleaseOptions]::new($config.Release, $projectRoot)
    }

    <#
    .SYNOPSIS
        Loads build options from configuration data.
    .DESCRIPTION
        The LoadBuildOptions method extracts the build options from the provided configuration object and 
        returns an instance of the PSScriptBuilderBuildOptions class initialized with those settings.
    .PARAMETER config
        A PSCustomObject containing the configuration data.
    .PARAMETER projectRoot
        The path of the project root that the configured paths are rooted at.
    .OUTPUTS
        Returns an instance of the PSScriptBuilderBuildOptions class.
    #>
    static [PSScriptBuilderBuildOptions] LoadBuildOptions([PSCustomObject] $config, [string] $projectRoot) {
        if (-not $config.Build) {
            $message = "Build configuration section is missing in the configuration data"
            throw [InvalidOperationException]::new($message)
        }

        return [PSScriptBuilderBuildOptions]::new($config.Build, $projectRoot)
    }
    #endregion Methods
}
#endregion Class PSScriptBuilderConfigLoader
