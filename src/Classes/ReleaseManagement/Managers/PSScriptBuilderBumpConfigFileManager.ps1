using namespace System
using namespace System.Collections.Generic
using namespace System.IO
using namespace System.Text

#region Class PSScriptBuilderBumpConfigFileManager
<#
.SYNOPSIS
    Manages bump configuration for PSScriptBuilder.
.DESCRIPTION
    The PSScriptBuilderBumpConfigFileManager class is responsible for loading bump configuration files
    in JSON format. It utilizes the file path provided to handle file I/O operations.
#>
class PSScriptBuilderBumpConfigFileManager {
    #region Properties
    <#
    .SYNOPSIS
        Path to the bump configuration file.
    .DESCRIPTION
        The BumpConfigFilePath property holds the file path where bump configuration is loaded from and saved to.
    #>
    [string] $BumpConfigFilePath
    #endregion Properties

    #region Constructors
    <#
    .SYNOPSIS
        Initializes a new instance of the PSScriptBuilderBumpConfigFileManager class.
    .DESCRIPTION
        The constructor takes a file path to configure the manager.
    .PARAMETER path
        The file path to the bump configuration file as a string.
    #>
    PSScriptBuilderBumpConfigFileManager([string] $path) {
        $this.BumpConfigFilePath = $path
    }
    #endregion Constructors

    #region Methods
    <#
    .SYNOPSIS
        Loads bump configuration from the configured file path.
    .DESCRIPTION
        The Load method reads the bump configuration in JSON format from the configured file path.
        This is the primary method for loading bump configuration using the configured settings.
        If any errors occur during loading, an exception is thrown with the details of the error.
    .OUTPUTS
        Returns a PSCustomObject containing the loaded bump configuration.
    #>
    [PSCustomObject] Load() {
        return $this.Load($this.BumpConfigFilePath)
    }

    <#
    .SYNOPSIS
        Loads bump configuration from a specified file path.
    .DESCRIPTION
        The Load method reads the bump configuration in JSON format from the specified file path.
        If any errors occur during loading, an exception is thrown with the details of the error.
    .PARAMETER path
        The file path to load the bump configuration from as a string.
    .OUTPUTS
        Returns a PSCustomObject containing the loaded bump configuration.
    #>
    [PSCustomObject] Load([string] $path) {
        Write-Verbose "Loading bump configuration from $path"

        # Guard clause: fail fast with a clear message if file does not exist
        if (-not (Test-Path $path -PathType Leaf)) {
            $message = "Failed to load bump configuration '$path' because it does not exist"
            throw [FileNotFoundException]::new($message, $path)
        }

        try {
            $jsonContent = [PSScriptBuilderFileIOHelper]::ReadAllTextUTF8WithBOM($path)
            return $jsonContent | ConvertFrom-Json
        }
        catch [ArgumentException] {
            $message = "Failed to load bump configuration '$path' due to invalid JSON: $($_.Exception.Message)"
            throw [ArgumentException]::new($message, $_.Exception)
        }
        catch {
            $inner = $_.Exception.InnerException

            if ($inner -is [DecoderFallbackException]) {
                $message = "Failed to load bump configuration '$path' due to invalid UTF-8 encoding: $($inner.Message)"
                throw [IOException]::new($message, $inner)
            }

            $message = "Failed to load bump configuration '$path': $($_.Exception.Message)"
            throw [Exception]::new($message, $_.Exception)
        }
    }
    #endregion Methods
}
#endregion Class PSScriptBuilderBumpConfigFileManager
