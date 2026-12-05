#region Cmdlet New-PSScriptBuilderCollector
function New-PSScriptBuilderCollector {
    <#
    .SYNOPSIS
        Creates a new collector for PowerShell script components.
    .DESCRIPTION
        The New-PSScriptBuilderCollector cmdlet creates a collector instance for extracting specific
        PowerShell components (Using statements, Enums, Classes, Functions, or Files) from source files.

        The collector can be used standalone for exploration and analysis, or added to a ContentCollector
        for build operations. Filter options allow precise control over which files and paths are processed.

        Path validation warnings are issued for non-existent paths, but the collector is still created
        to allow for scenarios where paths may be created later.
    .PARAMETER Type
        The type of collector to create. Valid values:
        - Using: Collects using statements
        - Enum: Collects enumeration definitions
        - Class: Collects class definitions
        - Function: Collects function definitions
        - File: Collects entire file contents
    .PARAMETER CollectionKey
        An optional unique identifier for this collector. If not specified, the collector uses its default key
        (e.g., "CLASS_DEFINITIONS" for Class type, "FUNCTION_DEFINITIONS" for Function type).

        Use custom keys to distinguish multiple collectors of the same type with different configurations.
        Must be unique within a ContentCollector.

        Examples: "CLASSES_DOMAIN", "CLASSES_UTILS", "FUNCTIONS_PUBLIC"
    .PARAMETER IncludePath
        One or more directory paths to scan for components. Paths are relative to the project root
        or can be absolute. All files in these paths will be processed unless excluded.
        A relative value is resolved against the project root when the collector is created, and
        the collector stores the full path.

        Example: "src\Classes", "src\Classes\Domain"
    .PARAMETER IncludeFile
        One or more specific files to include. Supports glob patterns. Takes precedence over ExcludeFile.
        Paths are relative to the project root or can be absolute.
        A relative value is resolved against the project root when the collector is created, and
        the collector stores the full path.

        Example: "*.ps1", "src\Classes\MyClass.ps1"
    .PARAMETER ExcludePath
        One or more directory paths to exclude from processing. Overrides IncludePath if a path matches both.
        A relative value is resolved against the project root when the collector is created, and
        the collector stores the full path.

        Example: "src\Classes\Archive", "src\Classes\Deprecated"
    .PARAMETER ExcludeFile
        One or more file patterns to exclude. Supports glob patterns. Useful for excluding specific files
        like internal implementations or test files.

        Example: "*.Internal.ps1", "*.Tests.ps1"
    .PARAMETER FileExtension
        One or more file extensions to include during scanning. Defaults to @(".ps1").
        Use this to scan additional file types, for example @(".ps1", ".psm1") or @(".txt").

        Example: ".psm1", ".txt"
    .PARAMETER NoRecurse
        When specified, only the top-level directory of each IncludePath is scanned.
        By default, all subdirectories are scanned recursively.
    .OUTPUTS
        PSScriptBuilderCollectorBase
    .EXAMPLE
        New-PSScriptBuilderCollector -Type Class -IncludePath "src\Classes"

        Creates a class collector using the type's default key.
    .EXAMPLE
        New-PSScriptBuilderCollector -Type Class -CollectionKey "CLASSES" -IncludePath "src\Classes"

        Creates a class collector with a custom key that scans all files in src\Classes directory.
    .EXAMPLE
        New-PSScriptBuilderCollector -Type Class -IncludePath "src\Classes" `
            -ExcludeFile "*.Internal.ps1" -IncludeFile "src\Classes\Legacy.Internal.ps1"

        Excludes *.Internal.ps1 files, but explicitly includes Legacy.Internal.ps1 anyway.
    .EXAMPLE
        New-PSScriptBuilderCollector -Type Class -CollectionKey "DOMAIN" `
            -IncludePath "src\Classes" -ExcludePath "src\Classes\Legacy"

        Creates a class collector that includes src\Classes but excludes the Legacy subdirectory.
    .NOTES
        Collectors are designed to be used in two ways:
        1. Standalone: Create, call Collect(), inspect results directly
        2. Build Integration: Create and add to ContentCollector for build operations

        Path validation is performed with warnings but does not prevent collector creation,
        allowing flexibility for dynamic path scenarios.
    #>
    [CmdletBinding()]
    [OutputType([PSScriptBuilderCollectorBase])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("Using", "Enum", "Class", "Function", "File")]
        [string] $Type,

        [Parameter()]
        [string] $CollectionKey,

        [Parameter()]
        [string[]] $IncludePath,

        [Parameter()]
        [string[]] $IncludeFile,

        [Parameter()]
        [string[]] $ExcludePath,

        [Parameter()]
        [string[]] $ExcludeFile,

        [Parameter()]
        [string[]] $FileExtension,

        [Parameter()]
        [switch] $NoRecurse
    )

    try {
        $keyInfo = if ($CollectionKey) { "with key '$CollectionKey'" } else { "with default key" }
        Write-Verbose "Creating $Type collector $keyInfo..."

        # A collector binds its paths when it is created (RFC 0029): -IncludePath, -IncludeFile and
        # -ExcludePath are resolved against the project root of this moment and stored as full
        # paths. A later change of the location or of the project root cannot make the collector
        # read another project. A path that does not exist yet only raises a warning.
        $resolvedIncludePaths = @()
        foreach ($path in $IncludePath) {
            $resolvedPath = [PSScriptBuilderFileSystemHelper]::GetProjectRootedPath($path)

            if (-not (Test-Path -Path $resolvedPath -PathType Container)) {
                Write-Warning "IncludePath does not exist: $path"
            }

            $resolvedIncludePaths += $resolvedPath
        }

        # A value with * or ? is a pattern: it is resolved like a path, and no warning is raised
        # when nothing matches it yet
        $resolvedIncludeFiles = @()
        foreach ($file in $IncludeFile) {
            $resolvedFile = [PSScriptBuilderFileSystemHelper]::GetProjectRootedPath($file)
            $isPattern    = $file -match '[*?]'

            if (-not $isPattern -and -not (Test-Path -Path $resolvedFile -PathType Leaf)) {
                Write-Warning "IncludeFile does not exist: $file"
            }

            $resolvedIncludeFiles += $resolvedFile
        }

        $resolvedExcludePaths = @()
        foreach ($path in $ExcludePath) {
            $resolvedExcludePaths += [PSScriptBuilderFileSystemHelper]::GetProjectRootedPath($path)
        }

        # Map collector types to their corresponding classes
        $collectorTypeMap = @{
            "Using"    = [PSScriptBuilderUsingCollector]
            "Enum"     = [PSScriptBuilderEnumCollector]
            "Class"    = [PSScriptBuilderClassCollector]
            "Function" = [PSScriptBuilderFunctionCollector]
            "File"     = [PSScriptBuilderFileCollector]
        }

        $collectorType = $collectorTypeMap[$Type]

        # Create collector instance with or without custom key
        if ($CollectionKey) {
            $collector = $collectorType::new($CollectionKey)
        }
        else {
            $collector = $collectorType::new()
        }

        # Set filter properties if provided
        if ($IncludePath) {
            $collector.IncludePaths = $resolvedIncludePaths
            Write-Verbose "  IncludePaths: $($resolvedIncludePaths -join ', ')"
        }

        if ($IncludeFile) {
            $collector.IncludeFiles = $resolvedIncludeFiles
            Write-Verbose "  IncludeFiles: $($resolvedIncludeFiles -join ', ')"
        }

        if ($ExcludePath) {
            $collector.ExcludePaths = $resolvedExcludePaths
            Write-Verbose "  ExcludePaths: $($resolvedExcludePaths -join ', ')"
        }

        if ($ExcludeFile) {
            $collector.ExcludeFiles = $ExcludeFile
            Write-Verbose "  ExcludeFiles: $($ExcludeFile -join ', ')"
        }

        if ($FileExtension) {
            $collector.FileExtensions = $FileExtension
            Write-Verbose "  FileExtensions: $($FileExtension -join ', ')"
        }

        if ($NoRecurse) {
            $collector.Recurse = $false
            Write-Verbose "  Recurse: false"
        }

        $format  = "Collector {0} with key '{1}' created successfully"
        $message = $format -f $collector.CollectorType, $collector.CollectionKey
        Write-Verbose $message

        return $collector
    }
    catch {
        $format  = "Failed to create collector. Error: {0}"
        $message = $format -f $_.Exception.Message
        throw [InvalidOperationException]::new($message, $_.Exception)
    }
}
#endregion Cmdlet New-PSScriptBuilderCollector
