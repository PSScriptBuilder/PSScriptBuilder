using namespace System
using namespace System.IO

Describe 'PSScriptBuilderConfigLoader' {

    BeforeAll {
        $script:ValidJsonString = @'
{
    "release": {
        "dataFile":       "build/Release/releasedata.json",
        "bumpConfigFile": "build/Release/bumpconfig.json"
    },
    "build": {
        "outputPath":              "build/Output",
        "backupPath":              "build/Backup",
        "templatePath":            "build/Templates",
        "orderedComponentsKey":    "ORDERED_COMPONENTS",
        "backupEnabled":           false,
        "syntaxValidationEnabled": false
    }
}
'@
    }

    Context 'LoadFromJsonString' {

        It 'Should return a PSCustomObject for valid JSON' {
            $result = [PSScriptBuilderConfigLoader]::LoadFromJsonString($script:ValidJsonString)

            $result | Should -BeOfType [PSCustomObject]
        }

        It 'Should deserialise the release section' {
            $result = [PSScriptBuilderConfigLoader]::LoadFromJsonString($script:ValidJsonString)

            $result.release | Should -Not -BeNullOrEmpty
        }

        It 'Should deserialise the build section' {
            $result = [PSScriptBuilderConfigLoader]::LoadFromJsonString($script:ValidJsonString)

            $result.build | Should -Not -BeNullOrEmpty
        }

        It 'Should throw ArgumentException for invalid JSON' {
            { [PSScriptBuilderConfigLoader]::LoadFromJsonString('not valid json {{{') } |
                Should -Throw -ExceptionType ([ArgumentException])
        }
    }

    Context 'LoadFromFile' {

        It 'Should load a valid JSON config file and return a PSCustomObject' {
            $path = Join-Path $TestDrive 'config.json'
            $script:ValidJsonString | Set-Content -Path $path -Encoding UTF8

            $result = [PSScriptBuilderConfigLoader]::LoadFromFile($path)

            $result | Should -BeOfType [PSCustomObject]
        }

        It 'Should throw FileNotFoundException for a non-existent file' {
            $path = Join-Path $TestDrive 'nonexistent.json'

            { [PSScriptBuilderConfigLoader]::LoadFromFile($path) } |
                Should -Throw -ExceptionType ([FileNotFoundException])
        }

        It 'Should throw FileNotFoundException with the complete message for a directory' {
            $path = Join-Path $TestDrive 'directory.json'
            New-Item -ItemType Directory -Path $path | Out-Null

            $thrown = $null
            try {
                [PSScriptBuilderConfigLoader]::LoadFromFile($path)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([FileNotFoundException])
            $thrown.Message | Should -BeExactly ("Configuration file '{0}' does not exist" -f $path)
        }

        It 'Should throw InvalidDataException with the complete message for an empty file' {
            $path = Join-Path $TestDrive 'empty.json'
            [File]::WriteAllText($path, '')

            $thrown = $null
            try {
                [PSScriptBuilderConfigLoader]::LoadFromFile($path)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([InvalidDataException])
            $thrown.Message | Should -BeExactly ("Configuration file '{0}' is empty." -f $path)
        }

        It 'Should report a file that holds only <Name> as empty' -ForEach @(
            @{ Name = 'white space';       Content = "  `n`t " }
            @{ Name = 'a byte order mark'; Content = [string] [char] 0xFEFF }
        ) {
            $path = Join-Path $TestDrive ('blank-' + [Guid]::NewGuid().ToString('N') + '.json')
            [File]::WriteAllText($path, $Content)

            $thrown = $null
            try {
                [PSScriptBuilderConfigLoader]::LoadFromFile($path)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([InvalidDataException])
            $thrown.Message | Should -MatchExactly 'is empty\.$'
        }

        It 'Should throw InvalidDataException with the complete message for a JSON array' {
            $path = Join-Path $TestDrive 'array.json'
            [File]::WriteAllText($path, '[1,2]')

            $thrown = $null
            try {
                [PSScriptBuilderConfigLoader]::LoadFromFile($path)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([InvalidDataException])
            $thrown.Message | Should -BeExactly ("Configuration file '{0}' does not contain a JSON object." -f $path)
        }

        It 'Should report a file that holds <Name> as not containing a JSON object' -ForEach @(
            @{ Name = 'a text';         Content = '"text"' }
            @{ Name = 'a number';       Content = '5' }
            @{ Name = 'true';           Content = 'true' }
            @{ Name = 'null';           Content = 'null' }
            @{ Name = 'an empty array'; Content = '[]' }
        ) {
            $path = Join-Path $TestDrive ('kind-' + [Guid]::NewGuid().ToString('N') + '.json')
            [File]::WriteAllText($path, $Content)

            $thrown = $null
            try {
                [PSScriptBuilderConfigLoader]::LoadFromFile($path)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([InvalidDataException])
            $thrown.Message | Should -MatchExactly 'does not contain a JSON object\.$'
        }

        It 'Should throw ArgumentException with the complete message for a relative path' {
            $thrown = $null
            try {
                [PSScriptBuilderConfigLoader]::LoadFromFile('config.json')
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([ArgumentException])
            $thrown.ParamName | Should -BeExactly 'path'
            $thrown.Message | Should -MatchExactly "^The path 'config\.json' must be absolute\."
        }
    }

    Context 'LoadReleaseOptions' {

        It 'Should throw InvalidOperationException when release section is missing' {
            $config = [PSCustomObject] @{ build = [PSCustomObject] @{} }

            { [PSScriptBuilderConfigLoader]::LoadReleaseOptions($config, $TestDrive) } |
                Should -Throw -ExceptionType ([InvalidOperationException])
        }

        It 'Should return a PSScriptBuilderReleaseOptions instance for valid config' {
            $config = [PSCustomObject] @{
                Release = [PSCustomObject] @{
                    dataFile       = (Join-Path $TestDrive 'releasedata.json')
                    bumpConfigFile = (Join-Path $TestDrive 'bumpconfig.json')
                }
            }

            $result = [PSScriptBuilderConfigLoader]::LoadReleaseOptions($config, $TestDrive)

            $result.GetType().Name | Should -Be 'PSScriptBuilderReleaseOptions'
        }

        It 'Should root a relative path at the given project root' {
            $givenRoot = Join-Path $TestDrive 'given-root'
            $config    = [PSCustomObject] @{
                Release = [PSCustomObject] @{ dataFile = 'data.json'; bumpConfigFile = 'bump.json' }
            }

            $result = [PSScriptBuilderConfigLoader]::LoadReleaseOptions($config, $givenRoot)

            $result.DataFile | Should -BeExactly (Join-Path $givenRoot 'data.json')
        }
    }

    Context 'LoadBuildOptions' {

        It 'Should throw InvalidOperationException when build section is missing' {
            $config = [PSCustomObject] @{ release = [PSCustomObject] @{} }

            { [PSScriptBuilderConfigLoader]::LoadBuildOptions($config, $TestDrive) } |
                Should -Throw -ExceptionType ([InvalidOperationException])
        }

        It 'Should return a PSScriptBuilderBuildOptions instance for valid config' {
            $outPath = Join-Path $TestDrive 'Output'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $config = [PSCustomObject] @{
                Build = [PSCustomObject] @{
                    outputPath              = $outPath
                    backupPath              = (Join-Path $TestDrive 'Backup')
                    templatePath            = (Join-Path $TestDrive 'Templates')
                    orderedComponentsKey    = 'ORDERED_COMPONENTS'
                    backupEnabled           = $false
                    syntaxValidationEnabled = $false
                }
            }

            $result = [PSScriptBuilderConfigLoader]::LoadBuildOptions($config, $TestDrive)

            $result.GetType().Name | Should -Be 'PSScriptBuilderBuildOptions'
        }

        It 'Should root a relative path at the given project root' {
            $givenRoot = Join-Path $TestDrive 'given-root'
            $config    = [PSCustomObject] @{
                Build = [PSCustomObject] @{ outputPath = 'out'; templatePath = 'templates' }
            }

            $result = [PSScriptBuilderConfigLoader]::LoadBuildOptions($config, $givenRoot)

            $result.OutputPath | Should -BeExactly (Join-Path $givenRoot 'out')
        }
    }
}
