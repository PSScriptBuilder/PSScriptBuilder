using namespace System
using namespace System.IO

Describe 'PSScriptBuilderBumpConfigFileManager' {

    BeforeAll {
        Function New-ValidBumpConfig {
            return [PSCustomObject] @{
                bumpFiles = @(
                    [PSCustomObject] @{
                        path   = 'some\file.ps1'
                        tokens = @('VERSION')
                    }
                )
            }
        }

        Function New-Manager {
            param([string] $Path)
            return [PSScriptBuilderBumpConfigFileManager]::new($Path)
        }

        Function Write-BumpConfigFile {
            param([string] $Path, [PSCustomObject] $Data)
            $json = $Data | ConvertTo-Json -Depth 10
            [System.IO.File]::WriteAllText($Path, $json, [System.Text.Encoding]::UTF8)
        }
    }

    Context 'Constructor' {

        It 'Should set BumpConfigFilePath from the provided path' {
            $path    = Join-Path $TestDrive 'bump.json'
            $manager = New-Manager -Path $path

            $manager.BumpConfigFilePath | Should -Be $path
        }
    }

    Context 'Load - no-arg (delegates to stored path)' {

        It 'Should load and return a PSCustomObject when the file exists' {
            $path = Join-Path $TestDrive 'bump-load-noarg.json'
            Write-BumpConfigFile -Path $path -Data (New-ValidBumpConfig)

            $manager = New-Manager -Path $path
            $result  = $manager.Load()

            $result              | Should -Not -BeNullOrEmpty
            $result.bumpFiles    | Should -Not -BeNullOrEmpty
        }

        It 'Should throw FileNotFoundException when the file does not exist' {
            $path    = Join-Path $TestDrive 'missing-bump.json'
            $manager = New-Manager -Path $path

            { $manager.Load() } | Should -Throw
        }
    }

    Context 'Load - explicit path' {

        It 'Should load and return a PSCustomObject for a valid JSON file' {
            $path = Join-Path $TestDrive 'bump-explicit.json'
            Write-BumpConfigFile -Path $path -Data (New-ValidBumpConfig)

            $manager = New-Manager -Path $path
            $result  = $manager.Load($path)

            $result           | Should -Not -BeNullOrEmpty
            $result.bumpFiles | Should -Not -BeNullOrEmpty
        }

        It 'Should throw when the file does not exist' {
            $missing = Join-Path $TestDrive 'does-not-exist.json'
            $manager = New-Manager -Path $missing

            { $manager.Load($missing) } | Should -Throw
        }

        It 'Should throw when the file contains invalid JSON' {
            $path = Join-Path $TestDrive 'invalid-bump.json'
            [System.IO.File]::WriteAllText($path, 'not valid json {{', [System.Text.Encoding]::UTF8)

            $manager = New-Manager -Path $path

            { $manager.Load($path) } | Should -Throw
        }
    }
}
