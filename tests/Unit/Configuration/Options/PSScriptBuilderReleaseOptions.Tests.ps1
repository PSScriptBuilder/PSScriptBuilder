using namespace System.IO

Describe 'PSScriptBuilderReleaseOptions' {

    BeforeAll {
        Function New-ReleaseConfig {
            param(
                [string] $DataFile,
                [string] $BumpConfigFile
            )
            return [PSCustomObject] @{
                dataFile       = $DataFile
                bumpConfigFile = $BumpConfigFile
            }
        }
    }

    Context 'Constructor' {

        It 'Should set DataFile from config' {
            $dataPath = Join-Path $TestDrive 'releasedata.json'
            $options = [PSScriptBuilderReleaseOptions]::new((New-ReleaseConfig $dataPath (Join-Path $TestDrive 'bump.json')), $TestDrive)

            $options.DataFile | Should -Be $dataPath
        }

        It 'Should set BumpConfigFile from config' {
            $bumpPath = Join-Path $TestDrive 'bump.json'
            $options = [PSScriptBuilderReleaseOptions]::new((New-ReleaseConfig (Join-Path $TestDrive 'data.json') $bumpPath), $TestDrive)

            $options.BumpConfigFile | Should -Be $bumpPath
        }
    }

    Context 'ValidateOptions - paths rooted at the given project root' {

        BeforeAll {
            $script:GivenRoot = Join-Path $TestDrive 'given-root'
            $script:Separator = [Path]::DirectorySeparatorChar
        }

        It 'Should root <Property> at the given project root' -ForEach @(
            @{ Property = 'DataFile';       Leaf = 'releasedata.json' }
            @{ Property = 'BumpConfigFile'; Leaf = 'bumpconfig.json' }
        ) {
            $config = New-ReleaseConfig -DataFile 'build\Release\releasedata.json' -BumpConfigFile 'build\Release\bumpconfig.json'

            $options = [PSScriptBuilderReleaseOptions]::new($config, $script:GivenRoot)

            $expected = $script:GivenRoot + $script:Separator + 'build' + $script:Separator + 'Release' + $script:Separator + $Leaf
            $options.$Property | Should -BeExactly $expected
        }

        It 'Should use the given project root, not the one set for the session' {
            $Global:PSScriptBuilderProjectRoot = Join-Path $TestDrive 'session-root'
            try {
                $options = [PSScriptBuilderReleaseOptions]::new((New-ReleaseConfig -DataFile 'data.json' -BumpConfigFile 'bump.json'), $script:GivenRoot)
            }
            finally {
                $Global:PSScriptBuilderProjectRoot = $null
            }

            $options.DataFile | Should -BeExactly (Join-Path $script:GivenRoot 'data.json')
        }
    }
}
