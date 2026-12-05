using namespace System
using namespace System.IO

Describe 'PSScriptBuilderBuildOptions' {

    BeforeAll {
        Function New-BuildConfig {
            param(
                [string] $OutputPath,
                [string] $BackupPath              = '',
                [string] $TemplatePath            = '',
                [string] $OrderedComponentsKey    = 'ORDERED_COMPONENTS',
                [bool]   $BackupEnabled           = $false,
                [bool]   $SyntaxValidationEnabled = $true,
                [bool]   $WriteSourceMap          = $false
            )
            return [PSCustomObject] @{
                outputPath              = $OutputPath
                backupPath              = $BackupPath
                templatePath            = $TemplatePath
                orderedComponentsKey    = $OrderedComponentsKey
                backupEnabled           = $BackupEnabled
                syntaxValidationEnabled = $SyntaxValidationEnabled
                writeSourceMap          = $WriteSourceMap
            }
        }
    }

    Context 'Constructor - property mapping' {

        It 'Should set OutputPath from config' {
            $outPath = Join-Path $TestDrive 'OutputMapping'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath), $TestDrive)

            $options.OutputPath | Should -Be $outPath
        }

        It 'Should set OrderedComponentsKey from config' {
            $outPath = Join-Path $TestDrive 'OutputKey'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath -OrderedComponentsKey 'MY_KEY'), $TestDrive)

            $options.OrderedComponentsKey | Should -Be 'MY_KEY'
        }

        It 'Default OrderedComponentsKey should be ORDERED_COMPONENTS when not overridden' {
            $outPath = Join-Path $TestDrive 'OutputDefault'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath), $TestDrive)

            $options.OrderedComponentsKey | Should -Be 'ORDERED_COMPONENTS'
        }

        It 'Default BackupEnabled should be false' {
            $outPath = Join-Path $TestDrive 'OutputCB'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath), $TestDrive)

            $options.BackupEnabled | Should -BeFalse
        }

        It 'Default SyntaxValidationEnabled should be true' {
            $outPath = Join-Path $TestDrive 'OutputSVE'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath), $TestDrive)

            $options.SyntaxValidationEnabled | Should -BeTrue
        }

        It 'Should set SyntaxValidationEnabled to false when configured' {
            $outPath = Join-Path $TestDrive 'OutputSVEFalse'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath -SyntaxValidationEnabled $false), $TestDrive)

            $options.SyntaxValidationEnabled | Should -BeFalse
        }

        It 'Should preserve default OrderedComponentsKey when absent from config' {
            $outPath = Join-Path $TestDrive 'OutputAbsentKey'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $config = [PSCustomObject] @{ outputPath = $outPath; templatePath = $outPath }
            $options = [PSScriptBuilderBuildOptions]::new($config, $TestDrive)

            $options.OrderedComponentsKey | Should -Be 'ORDERED_COMPONENTS'
        }

        It 'Should preserve default SyntaxValidationEnabled when absent from config' {
            $outPath = Join-Path $TestDrive 'OutputAbsentSVE'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $config = [PSCustomObject] @{ outputPath = $outPath; templatePath = $outPath }
            $options = [PSScriptBuilderBuildOptions]::new($config, $TestDrive)

            $options.SyntaxValidationEnabled | Should -BeTrue
        }

        It 'Default WriteSourceMap should be false' {
            $outPath = Join-Path $TestDrive 'OutputWSM'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath), $TestDrive)

            $options.WriteSourceMap | Should -BeFalse
        }

        It 'Should set WriteSourceMap to true when configured' {
            $outPath = Join-Path $TestDrive 'OutputWSMTrue'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath -WriteSourceMap $true), $TestDrive)

            $options.WriteSourceMap | Should -BeTrue
        }
    }

    Context 'ValidateOptions - paths rooted at the given project root' {

        BeforeAll {
            $script:GivenRoot = Join-Path $TestDrive 'given-root'
            $script:Separator = [Path]::DirectorySeparatorChar
        }

        It 'Should root <Property> at the given project root' -ForEach @(
            @{ Property = 'OutputPath';   Leaf = 'Output' }
            @{ Property = 'BackupPath';   Leaf = 'Backup' }
            @{ Property = 'TemplatePath'; Leaf = 'Templates' }
        ) {
            $config = New-BuildConfig -OutputPath 'build\Output' -BackupPath 'build\Backup' -TemplatePath 'build\Templates'

            $options = [PSScriptBuilderBuildOptions]::new($config, $script:GivenRoot)

            $options.$Property | Should -BeExactly ($script:GivenRoot + $script:Separator + 'build' + $script:Separator + $Leaf)
        }

        It 'Should use the given project root, not the one set for the session' {
            $Global:PSScriptBuilderProjectRoot = Join-Path $TestDrive 'session-root'
            try {
                $options = [PSScriptBuilderBuildOptions]::new((New-BuildConfig -OutputPath 'out'), $script:GivenRoot)
            }
            finally {
                $Global:PSScriptBuilderProjectRoot = $null
            }

            $options.OutputPath | Should -BeExactly (Join-Path $script:GivenRoot 'out')
        }
    }

    Context 'ValidateOptions - path errors' {

        It 'Should throw InvalidOperationException when BackupEnabled is true but BackupPath is empty' {
            $outPath = Join-Path $TestDrive 'OutputBackup'
            New-Item -Path $outPath -ItemType Directory -Force | Out-Null

            { [PSScriptBuilderBuildOptions]::new((New-BuildConfig $outPath -BackupEnabled $true -BackupPath ''), $TestDrive) } |
                Should -Throw -ExceptionType ([InvalidOperationException])
        }
    }
}
