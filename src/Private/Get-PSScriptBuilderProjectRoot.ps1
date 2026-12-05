using namespace System.IO

#region Function Get-PSScriptBuilderProjectRoot
function Get-PSScriptBuilderProjectRoot {
    <#
    .SYNOPSIS
        Gets the PSScriptBuilder project root path.
    .DESCRIPTION
        The Get-PSScriptBuilderProjectRoot function returns the current project root path.

        If Set-PSScriptBuilderProjectRoot was called previously, the set root is returned immediately.

        Otherwise, the function searches by walking up the directory tree from the current PowerShell
        location for a psscriptbuilder.config.json file. The first directory that contains this file
        is the project root. A root found this way is not kept: it applies to the call, and the next
        call searches from its own location (RFC 0029).

        If no psscriptbuilder.config.json is found in the current directory or any parent directory,
        an InvalidOperationException is thrown. If the current location is on another provider's
        drive, such as HKCU:, an ArgumentException is thrown.
    .OUTPUTS
        Returns the project root path as a string.
    .NOTES
        This is an internal helper function, not exported by the module.
        Called by public cmdlets that require the project root path.
        Callers do not need to invoke this function directly - it is called automatically.
    #>
    # A root set with Set-PSScriptBuilderProjectRoot comes before the search
    if (-not [string]::IsNullOrWhiteSpace($Global:PSScriptBuilderProjectRoot)) {
        return $Global:PSScriptBuilderProjectRoot
    }

    # Walk up the directory tree from the current PowerShell location; a location on another provider's
    # drive, such as HKCU:, is rejected instead of being resolved against the process directory (RFC 0028)
    $startPath = [PSScriptBuilderFileSystemHelper]::ResolveFileSystemPath($ExecutionContext.SessionState.Path, '.')
    $current   = [DirectoryInfo]::new($startPath)

    while ($null -ne $current) {
        $configFile = [Path]::Combine($current.FullName, [PSScriptBuilderWellKnownFileNames]::Configuration)

        if ([File]::Exists($configFile)) {
            return $current.FullName
        }

        $current = $current.Parent
    }

    $format  = "No '{0}' found in '{1}' or any parent directory. " +
               "Run from your project directory or call Set-PSScriptBuilderProjectRoot first."
    $message = $format -f [PSScriptBuilderWellKnownFileNames]::Configuration, (Get-Location).Path
    throw [InvalidOperationException]::new($message)
}
#endregion Function Get-PSScriptBuilderProjectRoot
