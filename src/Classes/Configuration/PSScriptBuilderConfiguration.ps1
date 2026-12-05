using namespace System.Collections.Specialized
using namespace System.IO

#region Class PSScriptBuilderConfiguration
<#
.SYNOPSIS
    Configuration for the PSScriptBuilder.
.DESCRIPTION
    The PSScriptBuilderConfiguration class provides properties to configure the behavior of the PSScriptBuilder.
    A configuration belongs to one project: FromProjectRoot() loads it from the configuration file in a
    project root, and nothing is kept between two calls (RFC 0029).
#>
class PSScriptBuilderConfiguration {
    #region Properties
    <#
    .SYNOPSIS
        Project root the configuration was loaded from.
    .DESCRIPTION
        The ProjectRoot property holds the path of the project root this configuration belongs to.
        The configured paths are rooted at it.
    #>
    [string] $ProjectRoot

    <#
    .SYNOPSIS
        Path of the configuration file.
    .DESCRIPTION
        The ConfigFilePath property holds the absolute path of the configuration file this
        configuration was read from.
    #>
    [string] $ConfigFilePath

    <#
    .SYNOPSIS
        Configuration file name for the PSScriptBuilder.
    .DESCRIPTION
        The ConfigFileName property holds the file name of the configuration file used by the PSScriptBuilder. 
    #>
    [string] $ConfigFileName

    <#
    .SYNOPSIS
        Release options for the PSScriptBuilder.
    .DESCRIPTION
        The Release property is an instance of the PSScriptBuilderReleaseOptions class, which contains various 
        settings related to release management, such as version numbers and release metadata.
    #>
    [PSScriptBuilderReleaseOptions] $Release

    <#
    .SYNOPSIS
        Build options for the PSScriptBuilder.
    .DESCRIPTION
        The Build property is an instance of the PSScriptBuilderBuildOptions class, which contains various 
        settings related to the build process, such as output paths, backup settings, and syntax validation.
    #>
    [PSScriptBuilderBuildOptions] $Build
    #endregion Properties

    #region Constructors
    <#
    .SYNOPSIS
        Initializes a new instance of the PSScriptBuilderConfiguration class from parsed configuration data.
    .DESCRIPTION
        The constructor validates the parsed configuration data and populates the instance. It reads
        neither a file nor the project root of the session: the root is given, and the configured
        paths are rooted at it (RFC 0029). Use FromProjectRoot() to load the configuration of a project.
    .PARAMETER config
        A PSCustomObject containing the parsed configuration data.
    .PARAMETER projectRoot
        The path of the project root the configuration belongs to.
    .PARAMETER configFileName
        The name of the configuration file the data was read from.
    #>
    PSScriptBuilderConfiguration([PSCustomObject] $config, [string] $projectRoot, [string] $configFileName) {
        if ([string]::IsNullOrWhiteSpace($configFileName)) {
            $message = "Parameter 'configFileName' cannot be null or empty."
            throw [ArgumentException]::new($message, 'configFileName')
        }

        # Throws for a null or empty project root
        $filePath = [PSScriptBuilderFileSystemHelper]::GetRootedPath($configFileName, $projectRoot)

        # Validate the configuration structure before processing
        $validator = [PSScriptBuilderConfigValidator]::new()
        $validator.Validate($config)

        $this.ProjectRoot    = $projectRoot
        $this.ConfigFilePath = $filePath
        $this.ConfigFileName = $configFileName

        # Load options from validated configuration
        $this.Release = [PSScriptBuilderConfigLoader]::LoadReleaseOptions($config, $projectRoot)
        $this.Build   = [PSScriptBuilderConfigLoader]::LoadBuildOptions($config, $projectRoot)
    }
    #endregion Constructors

    #region Methods
    #region Static Methods
    <#
    .SYNOPSIS
        Loads the configuration of a project.
    .DESCRIPTION
        The FromProjectRoot() static method reads the configuration file in the given project root
        and returns a new configuration that belongs to that root. Nothing is cached: every call
        reads the file again (RFC 0029).
    .PARAMETER projectRoot
        The path of the project root that contains the configuration file.
    .OUTPUTS
        Returns a new instance of PSScriptBuilderConfiguration.
    #>
    static [PSScriptBuilderConfiguration] FromProjectRoot([string] $projectRoot) {
        # A local variable must not carry the name of a property of the class
        $fileName      = [PSScriptBuilderWellKnownFileNames]::Configuration
        $filePath      = [PSScriptBuilderFileSystemHelper]::GetRootedPath($fileName, $projectRoot)
        $config        = [PSScriptBuilderConfigLoader]::LoadFromFile($filePath)
        $configuration = [PSScriptBuilderConfiguration]::new($config, $projectRoot, $fileName)

        return $configuration
    }

    <#
    .SYNOPSIS
        Creates a default configuration file in the specified project root.
    .DESCRIPTION
        The CreateDefault() static method writes a new psscriptbuilder.config.json file with default
        values to the specified project root directory. If the file already exists, an
        InvalidOperationException is thrown unless force is set to $true.
    .PARAMETER projectRoot
        The path to the project root directory where the configuration file will be created.
    .PARAMETER force
        If set to $true, overwrites an existing configuration file.
    .OUTPUTS
        Returns the absolute path to the created configuration file.
    #>
    static [string] CreateDefault([string] $projectRoot, [bool] $force) {
        $configPath = [Path]::Combine($projectRoot, [PSScriptBuilderWellKnownFileNames]::Configuration)

        if ([File]::Exists($configPath) -and -not $force) {
            $message = "Configuration file already exists: '{0}'. Use -Force to overwrite." -f $configPath
            throw [InvalidOperationException]::new($message)
        }

        if (-not (Test-Path -Path $projectRoot -PathType Container)) {
            [PSScriptBuilderFileSystemHelper]::EnsureDirectoryExists($projectRoot)
            Write-Verbose "Created project root directory: $projectRoot"
        }

        $defaultConfig = [ordered] @{
            release = [ordered] @{
                dataFile       = ".\build\Release\$([PSScriptBuilderWellKnownFileNames]::ReleaseData)"
                bumpConfigFile = ".\build\Release\$([PSScriptBuilderWellKnownFileNames]::BumpConfig)"
            }
            build = [ordered] @{
                outputPath              = ".\build\Output"
                templatePath            = ".\build\Templates"
                backupPath              = ".\build\Output\Backup"
                orderedComponentsKey    = "ORDERED_COMPONENTS"
                backupEnabled           = $false
                syntaxValidationEnabled = $true
                writeSourceMap          = $false
            }
        }

        $defaultContent = $defaultConfig | ConvertTo-Json -Depth 3

        [PSScriptBuilderFileIOHelper]::WriteAllTextUTF8WithBOM($configPath, $defaultContent)
        return $configPath
    }

    #endregion Static Methods

    #region Data Formatting
    <#
    .SYNOPSIS
        Returns a flattened representation of the configuration as an OrderedDictionary.
    .DESCRIPTION
        The GetConfigurationFlattened method converts the hierarchical configuration structure into a 
        single-level OrderedDictionary. 
        It holds every value of the configuration: first the project root and the path and name of
        the configuration file, under the names of their properties, then the release and the build
        options, prefixed with 'Release' and 'Build'.
        This is useful for tabular display or when a flat structure is needed.
    .OUTPUTS
        Returns a System.Collections.Specialized.OrderedDictionary with flattened configuration properties.
    #>
    [OrderedDictionary] GetConfigurationFlattened() {
        $flattened = [ordered] @{
            ProjectRoot                  = $this.ProjectRoot
            ConfigFilePath               = $this.ConfigFilePath
            ConfigFileName               = $this.ConfigFileName
            ReleaseDataFile              = $this.Release.DataFile
            ReleaseBumpConfigFile        = $this.Release.BumpConfigFile
            BuildOutputPath              = $this.Build.OutputPath
            BuildTemplatePath            = $this.Build.TemplatePath
            BuildBackupPath              = $this.Build.BackupPath
            BuildOrderedComponentsKey    = $this.Build.OrderedComponentsKey
            BuildBackupEnabled           = $this.Build.BackupEnabled
            BuildSyntaxValidationEnabled = $this.Build.SyntaxValidationEnabled
            BuildWriteSourceMap          = $this.Build.WriteSourceMap
        }

        return $flattened
    }
    #endregion Data Formatting
    #endregion Methods
}
#endregion Class PSScriptBuilderConfiguration
