using namespace System
using namespace System.IO

Describe 'PSScriptBuilderConfiguration' {

    BeforeAll {
        $script:ValidJson = @'
{
    "release": {
        "dataFile":       "releasedata.json",
        "bumpConfigFile": "bumpconfig.json"
    },
    "build": {
        "outputPath":             "Output",
        "backupPath":             "Backup",
        "templatePath":           "Templates",
        "orderedComponentsKey":   "ORDERED_COMPONENTS",
        "backupEnabled":          false,
        "syntaxValidationEnabled": true
    }
}
'@
        $script:ConfigPath = Join-Path $TestDrive 'psscriptbuilder.config.json'
        $script:ValidJson | Set-Content -Path $script:ConfigPath -Encoding UTF8

        # Ensure referenced paths exist (BuildOptions validates directory existence)
        New-Item -Path (Join-Path $TestDrive 'Output')    -ItemType Directory -Force | Out-Null
        New-Item -Path (Join-Path $TestDrive 'Backup')    -ItemType Directory -Force | Out-Null
        New-Item -Path (Join-Path $TestDrive 'Templates') -ItemType Directory -Force | Out-Null
    }

    Context 'FromProjectRoot' {

        BeforeAll {
            # A second project. The root of the session points at $TestDrive, which holds a
            # configuration of its own, so that a load from the session would show.
            $Global:PSScriptBuilderProjectRoot = $TestDrive
            $script:OtherRoot = Join-Path $TestDrive 'other-project'
            New-Item -Path $script:OtherRoot -ItemType Directory -Force | Out-Null
            $script:ValidJson | Set-Content -Path (Join-Path $script:OtherRoot 'psscriptbuilder.config.json') -Encoding UTF8
        }

        AfterAll {
            $Global:PSScriptBuilderProjectRoot = $null
        }

        It 'Should return a configuration that holds the given project root' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($script:OtherRoot)

            $config.ProjectRoot | Should -BeExactly $script:OtherRoot
        }

        It 'Should hold the absolute path and the name of the configuration file' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($script:OtherRoot)

            $config.ConfigFilePath | Should -BeExactly (Join-Path $script:OtherRoot 'psscriptbuilder.config.json')
            $config.ConfigFileName | Should -BeExactly 'psscriptbuilder.config.json'
        }

        It 'Should root every configured path at the given root, not at the root of the session' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($script:OtherRoot)

            $config.Release.DataFile       | Should -BeExactly (Join-Path $script:OtherRoot 'releasedata.json')
            $config.Release.BumpConfigFile | Should -BeExactly (Join-Path $script:OtherRoot 'bumpconfig.json')
            $config.Build.OutputPath       | Should -BeExactly (Join-Path $script:OtherRoot 'Output')
            $config.Build.BackupPath       | Should -BeExactly (Join-Path $script:OtherRoot 'Backup')
            $config.Build.TemplatePath     | Should -BeExactly (Join-Path $script:OtherRoot 'Templates')
        }

        It 'Should load without a project root of the session' {
            $Global:PSScriptBuilderProjectRoot = $null
            try {
                $config = [PSScriptBuilderConfiguration]::FromProjectRoot($script:OtherRoot)
            }
            finally {
                $Global:PSScriptBuilderProjectRoot = $TestDrive
            }

            $config.Build.OutputPath | Should -BeExactly (Join-Path $script:OtherRoot 'Output')
        }

        It 'Should read the file again at every call' {
            $root = Join-Path $TestDrive 'changing-project'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $file = Join-Path $root 'psscriptbuilder.config.json'

            $script:ValidJson | Set-Content -Path $file -Encoding UTF8
            $first = [PSScriptBuilderConfiguration]::FromProjectRoot($root)

            $script:ValidJson.Replace('"Output"', '"Changed"') | Set-Content -Path $file -Encoding UTF8
            $second = [PSScriptBuilderConfiguration]::FromProjectRoot($root)

            $first.Build.OutputPath  | Should -BeExactly (Join-Path $root 'Output')
            $second.Build.OutputPath | Should -BeExactly (Join-Path $root 'Changed')
        }

        It 'Should throw FileNotFoundException when the root holds no configuration file' {
            $root = Join-Path $TestDrive 'no-configuration'
            New-Item -Path $root -ItemType Directory -Force | Out-Null

            { [PSScriptBuilderConfiguration]::FromProjectRoot($root) } |
                Should -Throw -ExceptionType ([FileNotFoundException])
        }

        It 'Should throw FileNotFoundException when the root does not exist' {
            $root = Join-Path $TestDrive 'no-such-directory'

            { [PSScriptBuilderConfiguration]::FromProjectRoot($root) } |
                Should -Throw -ExceptionType ([FileNotFoundException])
        }

        It 'Should throw ArgumentException for invalid JSON' {
            $root = Join-Path $TestDrive 'invalid-json'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            '{ "release": ' | Set-Content -Path (Join-Path $root 'psscriptbuilder.config.json') -Encoding UTF8

            { [PSScriptBuilderConfiguration]::FromProjectRoot($root) } |
                Should -Throw -ExceptionType ([ArgumentException])
        }

        It 'Should check the structure of the file: <Name>' -ForEach @(
            @{
                Name     = 'an unknown option'
                Json     = '{ "release": { "dataFile": "a", "bumpConfigFile": "b" }, "build": { "outputPath": "o", "templatePath": "t", "nope": 1 } }'
                Fragment = "'build\.nope'"
            }
            @{
                Name     = 'a missing required option'
                Json     = '{ "release": { "dataFile": "a" }, "build": { "outputPath": "o", "templatePath": "t" } }'
                Fragment = "'release\.bumpConfigFile'"
            }
            @{
                Name     = 'an option of the wrong type'
                Json     = '{ "release": { "dataFile": 5, "bumpConfigFile": "b" }, "build": { "outputPath": "o", "templatePath": "t" } }'
                Fragment = "'release\.dataFile'"
            }
            @{
                Name     = 'a missing section'
                Json     = '{ "release": { "dataFile": "a", "bumpConfigFile": "b" } }'
                Fragment = "'build'"
            }
        ) {
            $root = Join-Path $TestDrive ('structure-' + [Guid]::NewGuid().ToString('N'))
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $Json | Set-Content -Path (Join-Path $root 'psscriptbuilder.config.json') -Encoding UTF8

            $thrown = $null
            try {
                [PSScriptBuilderConfiguration]::FromProjectRoot($root)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([InvalidOperationException])
            $thrown.Message | Should -MatchExactly $Fragment
        }

        It 'Should throw ArgumentException for the project root <Name>' -ForEach @(
            @{ Name = 'null';        Root = $null }
            @{ Name = 'empty';       Root = '' }
            @{ Name = 'white space'; Root = '  ' }
        ) {
            $thrown = $null
            try {
                [PSScriptBuilderConfiguration]::FromProjectRoot($Root)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([ArgumentException])
            $thrown.ParamName | Should -BeExactly 'projectRoot'
        }
    }

    Context 'Constructor with parsed data' {

        BeforeAll {
            $script:ParsedConfig = $script:ValidJson | ConvertFrom-Json
        }

        It 'Should read nothing: a root that does not exist is accepted' {
            $root = Join-Path $TestDrive 'not-on-disk'

            $config = [PSScriptBuilderConfiguration]::new($script:ParsedConfig, $root, 'psscriptbuilder.config.json')

            $config.ProjectRoot      | Should -BeExactly $root
            $config.ConfigFilePath   | Should -BeExactly (Join-Path $root 'psscriptbuilder.config.json')
            $config.Build.OutputPath | Should -BeExactly (Join-Path $root 'Output')
        }

        It 'Should throw ArgumentException with the complete message for the file name <Name>' -ForEach @(
            @{ Name = 'null';        FileName = $null }
            @{ Name = 'empty';       FileName = '' }
            @{ Name = 'white space'; FileName = '  ' }
        ) {
            $thrown = $null
            try {
                [PSScriptBuilderConfiguration]::new($script:ParsedConfig, $TestDrive, $FileName)
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -is [System.Management.Automation.MethodInvocationException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown | Should -BeOfType ([ArgumentException])
            $thrown.ParamName | Should -BeExactly 'configFileName'
            $thrown.Message | Should -MatchExactly "^Parameter 'configFileName' cannot be null or empty\."
        }

        It 'Should throw ArgumentException for an empty project root' {
            { [PSScriptBuilderConfiguration]::new($script:ParsedConfig, '', 'psscriptbuilder.config.json') } |
                Should -Throw -ExceptionType ([ArgumentException])
        }

        It 'Should throw ArgumentNullException for missing configuration data' {
            { [PSScriptBuilderConfiguration]::new($null, $TestDrive, 'psscriptbuilder.config.json') } |
                Should -Throw -ExceptionType ([ArgumentNullException])
        }
    }

    Context 'GetConfigurationFlattened' {

        It 'Should return an OrderedDictionary' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($TestDrive)

            $result = $config.GetConfigurationFlattened()

            $result | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]
        }

        It 'Should contain the BuildOutputPath key' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($TestDrive)

            $result = $config.GetConfigurationFlattened()

            $result.Contains('BuildOutputPath') | Should -BeTrue
        }

        It 'Should contain the ReleaseDataFile key' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($TestDrive)

            $result = $config.GetConfigurationFlattened()

            $result.Contains('ReleaseDataFile') | Should -BeTrue
        }

        It 'Should contain the BuildWriteSourceMap key' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($TestDrive)

            $result = $config.GetConfigurationFlattened()

            $result.Contains('BuildWriteSourceMap') | Should -BeTrue
        }

        It 'Should start with the project root, the path and the name of the configuration file' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($TestDrive)

            $result = $config.GetConfigurationFlattened()

            (@($result.Keys)[0..2] -join ', ') | Should -BeExactly 'ProjectRoot, ConfigFilePath, ConfigFileName'
            $result['ProjectRoot']    | Should -BeExactly $config.ProjectRoot
            $result['ConfigFilePath'] | Should -BeExactly $config.ConfigFilePath
            $result['ConfigFileName'] | Should -BeExactly $config.ConfigFileName
        }

        It 'Should hold the keys in a fixed order' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($TestDrive)

            $result = $config.GetConfigurationFlattened()

            $expected = 'ProjectRoot, ConfigFilePath, ConfigFileName, ReleaseDataFile, ReleaseBumpConfigFile, ' +
                        'BuildOutputPath, BuildTemplatePath, BuildBackupPath, BuildOrderedComponentsKey, ' +
                        'BuildBackupEnabled, BuildSyntaxValidationEnabled, BuildWriteSourceMap'
            (@($result.Keys) -join ', ') | Should -BeExactly $expected
        }

        # A property added to the configuration or to its options has to appear in the flat form
        It 'Should hold one value for every property of the configuration and of its options' {
            $config = [PSScriptBuilderConfiguration]::FromProjectRoot($TestDrive)

            $result = $config.GetConfigurationFlattened()

            $names = @(
                $config.PSObject.Properties | Where-Object { $_.Name -notin 'Release', 'Build' } | ForEach-Object { $_.Name }
                $config.Release.PSObject.Properties | ForEach-Object { 'Release' + $_.Name }
                $config.Build.PSObject.Properties   | ForEach-Object { 'Build' + $_.Name }
            )
            (@($result.Keys | Sort-Object) -join ', ') | Should -BeExactly (@($names | Sort-Object) -join ', ')
        }
    }

    Context 'CreateDefault' {

        It 'Should create the configuration file with default content' {
            $root       = Join-Path $TestDrive 'cd-new'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $configPath = Join-Path $root 'psscriptbuilder.config.json'

            [PSScriptBuilderConfiguration]::CreateDefault($root, $false)

            Test-Path $configPath | Should -BeTrue
        }

        It 'Should write valid JSON to the configuration file' {
            $root       = Join-Path $TestDrive 'cd-json'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $configPath = Join-Path $root 'psscriptbuilder.config.json'

            [PSScriptBuilderConfiguration]::CreateDefault($root, $false)

            $content = Get-Content $configPath -Raw
            { $content | ConvertFrom-Json } | Should -Not -Throw
        }

        It 'Should throw InvalidOperationException when config file already exists and force is false' {
            $root       = Join-Path $TestDrive 'cd-exists'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $configPath = Join-Path $root 'psscriptbuilder.config.json'
            Set-Content -Path $configPath -Value '{}' -Encoding UTF8

            { [PSScriptBuilderConfiguration]::CreateDefault($root, $false) } |
                Should -Throw -ExceptionType ([System.InvalidOperationException])
        }

        It 'Should overwrite the configuration file when force is true' {
            $root       = Join-Path $TestDrive 'cd-force'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $configPath = Join-Path $root 'psscriptbuilder.config.json'
            Set-Content -Path $configPath -Value '{}' -Encoding UTF8

            { [PSScriptBuilderConfiguration]::CreateDefault($root, $true) } | Should -Not -Throw

            $content = Get-Content $configPath -Raw
            ($content | ConvertFrom-Json).build | Should -Not -BeNull
        }

        It 'Should return the absolute path to the created configuration file' {
            $root       = Join-Path $TestDrive 'cd-return'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $expected   = Join-Path $root 'psscriptbuilder.config.json'

            $result = [PSScriptBuilderConfiguration]::CreateDefault($root, $false)

            $result | Should -Be $expected
        }
    }
}
