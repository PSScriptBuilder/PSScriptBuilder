using namespace System

Describe 'New-PSScriptBuilderCollector' {

    BeforeAll {
        $Global:PSScriptBuilderProjectRoot = $TestDrive

        Function New-TestFile {
            param([string] $FileName, [string] $Content, [string] $SubDir = '')
            $dir = if ($SubDir) { Join-Path $TestDrive $SubDir } else { $TestDrive }
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $path = Join-Path $dir $FileName
            Set-Content -Path $path -Value $Content -Encoding UTF8
            return $path
        }
    }

    AfterAll {
        $Global:PSScriptBuilderProjectRoot = $null
    }

    Context 'Parameter - Type' {

        It 'Should create a PSScriptBuilderUsingCollector when Type is Using' {
            $collector = New-PSScriptBuilderCollector -Type Using

            $collector.GetType().Name | Should -Be 'PSScriptBuilderUsingCollector'
        }

        It 'Should create a PSScriptBuilderEnumCollector when Type is Enum' {
            $collector = New-PSScriptBuilderCollector -Type Enum

            $collector.GetType().Name | Should -Be 'PSScriptBuilderEnumCollector'
        }

        It 'Should create a PSScriptBuilderClassCollector when Type is Class' {
            $collector = New-PSScriptBuilderCollector -Type Class

            $collector.GetType().Name | Should -Be 'PSScriptBuilderClassCollector'
        }

        It 'Should create a PSScriptBuilderFunctionCollector when Type is Function' {
            $collector = New-PSScriptBuilderCollector -Type Function

            $collector.GetType().Name | Should -Be 'PSScriptBuilderFunctionCollector'
        }

        It 'Should create a PSScriptBuilderFileCollector when Type is File' {
            $collector = New-PSScriptBuilderCollector -Type File

            $collector.GetType().Name | Should -Be 'PSScriptBuilderFileCollector'
        }
    }

    Context 'Parameter - CollectionKey' {

        It 'Should use the default key when CollectionKey is not specified' {
            $collector = New-PSScriptBuilderCollector -Type Class

            $collector.CollectionKey | Should -Be 'CLASS_DEFINITIONS'
        }

        It 'Should use the provided key when CollectionKey is specified' {
            $collector = New-PSScriptBuilderCollector -Type Class -CollectionKey 'DOMAIN_CLASSES'

            $collector.CollectionKey | Should -Be 'DOMAIN_CLASSES'
        }
    }

    Context 'Parameter - IncludePath / ExcludePath / IncludeFile / ExcludeFile' {

        It 'Should store IncludePaths as full paths below the project root' {
            $collector = New-PSScriptBuilderCollector -Type Class -IncludePath 'src\Classes' -WarningAction SilentlyContinue

            $collector.IncludePaths | Should -BeExactly ([System.IO.Path]::Combine($TestDrive, 'src', 'Classes'))
        }

        It 'Should store ExcludePaths as full paths below the project root' {
            $collector = New-PSScriptBuilderCollector -Type Class -ExcludePath 'src\Classes\Legacy'

            $collector.ExcludePaths | Should -BeExactly ([System.IO.Path]::Combine($TestDrive, 'src', 'Classes', 'Legacy'))
        }

        It 'Should store a relative IncludeFile as a full path below the project root' {
            $collector = New-PSScriptBuilderCollector -Type Class -IncludeFile 'src\Missing.ps1' -WarningAction SilentlyContinue

            $collector.IncludeFiles | Should -BeExactly ([System.IO.Path]::Combine($TestDrive, 'src', 'Missing.ps1'))
        }

        It 'Should resolve parent segments and separators of both kinds when storing a path' {
            $collector = New-PSScriptBuilderCollector -Type Class -IncludePath 'src/Classes/../Public' -WarningAction SilentlyContinue

            $collector.IncludePaths | Should -BeExactly ([System.IO.Path]::Combine($TestDrive, 'src', 'Public'))
        }

        It 'Should store a full path unchanged' {
            $path = Join-Path $TestDrive 'elsewhere'

            $collector = New-PSScriptBuilderCollector -Type Class -IncludePath $path -ExcludePath $path -WarningAction SilentlyContinue

            $collector.IncludePaths | Should -BeExactly $path
            $collector.ExcludePaths | Should -BeExactly $path
        }

        It 'Should store every path when several are given' {
            $collector = New-PSScriptBuilderCollector -Type Class -IncludePath 'one', 'two' -ExcludePath 'three', 'four' `
                -IncludeFile 'five.ps1', 'six.ps1' -WarningAction SilentlyContinue

            ($collector.IncludePaths -join '|') | Should -BeExactly ((Join-Path $TestDrive 'one'), (Join-Path $TestDrive 'two') -join '|')
            ($collector.ExcludePaths -join '|') | Should -BeExactly ((Join-Path $TestDrive 'three'), (Join-Path $TestDrive 'four') -join '|')
            ($collector.IncludeFiles -join '|') | Should -BeExactly ((Join-Path $TestDrive 'five.ps1'), (Join-Path $TestDrive 'six.ps1') -join '|')
        }

        It 'Should warn with the given spelling about an include path that does not exist' {
            $warnings = $null
            $null = New-PSScriptBuilderCollector -Type Class -IncludePath 'missing-directory' -WarningVariable warnings -WarningAction SilentlyContinue

            $warnings.Count  | Should -Be 1
            "$($warnings[0])" | Should -BeExactly 'IncludePath does not exist: missing-directory'
        }

        It 'Should warn with the given spelling about an include file that does not exist' {
            $warnings = $null
            $null = New-PSScriptBuilderCollector -Type Class -IncludeFile 'missing-file.ps1' -WarningVariable warnings -WarningAction SilentlyContinue

            $warnings.Count  | Should -Be 1
            "$($warnings[0])" | Should -BeExactly 'IncludeFile does not exist: missing-file.ps1'
        }

        It 'Should not warn about a pattern that matches nothing' {
            $pattern  = Join-Path $TestDrive 'no-such-file-*.ps1'
            $warnings = $null
            $null = New-PSScriptBuilderCollector -Type Class -IncludeFile $pattern -WarningVariable warnings -WarningAction SilentlyContinue

            $warnings.Count | Should -Be 0
        }

        It 'Should name only the full path when a path given to the cmdlet is missing at collection' {
            $collector = New-PSScriptBuilderCollector -Type Class -IncludePath 'missing-at-collection' -WarningAction SilentlyContinue

            $thrown = $null
            try {
                $collector.Collect()
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -isnot [System.IO.IOException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown         | Should -BeOfType ([System.IO.IOException])
            $thrown.Message | Should -BeExactly ('Path not found: {0}' -f (Join-Path $TestDrive 'missing-at-collection'))
        }

        It 'Should name the given spelling as well when a relative value was assigned to the property' {
            $collector = New-PSScriptBuilderCollector -Type Class
            $collector.IncludePaths = @('assigned-by-hand')

            $thrown = $null
            try {
                $collector.Collect()
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -isnot [System.IO.IOException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown         | Should -BeOfType ([System.IO.IOException])
            $thrown.Message | Should -BeExactly ('Path not found: {0} (original: assigned-by-hand)' -f (Join-Path $TestDrive 'assigned-by-hand'))
        }

        It 'Should name only the full path when a file given to the cmdlet is missing at collection' {
            $collector = New-PSScriptBuilderCollector -Type Class -IncludeFile 'missing-file-at-collection.ps1' -WarningAction SilentlyContinue

            $thrown = $null
            try {
                $collector.Collect()
            }
            catch {
                $thrown = $_.Exception
                while ($thrown -isnot [System.IO.FileNotFoundException] -and $null -ne $thrown.InnerException) {
                    $thrown = $thrown.InnerException
                }
            }

            $thrown         | Should -BeOfType ([System.IO.FileNotFoundException])
            $thrown.Message | Should -BeExactly ('File not found: {0}' -f (Join-Path $TestDrive 'missing-file-at-collection.ps1'))
        }

        It 'Should set IncludeFiles on the collector' {
            $file = New-TestFile 'MyClass.ps1' 'class MyClass { }'

            $collector = New-PSScriptBuilderCollector -Type Class -IncludeFile $file

            $collector.IncludeFiles | Should -Contain $file
        }

        It 'Should set ExcludeFiles on the collector' {
            $collector = New-PSScriptBuilderCollector -Type Class -ExcludeFile '*.Tests.ps1'

            $collector.ExcludeFiles | Should -Contain '*.Tests.ps1'
        }
    }

    Context 'Parameter - NoRecurse' {

        It 'Should set Recurse to $true by default' {
            $collector = New-PSScriptBuilderCollector -Type Class

            $collector.Recurse | Should -BeTrue
        }

        It 'Should set Recurse to $false when -NoRecurse is specified' {
            $collector = New-PSScriptBuilderCollector -Type Class -NoRecurse

            $collector.Recurse | Should -BeFalse
        }

        It 'Should collect files in subdirectories when -NoRecurse is not specified' {
            $root = Join-Path $TestDrive 'recurse-on'
            New-Item -ItemType Directory -Path (Join-Path $root 'sub') -Force | Out-Null
            New-TestFile 'Root.ps1' 'class RootClass { }' -SubDir 'recurse-on'      | Out-Null
            New-TestFile 'Sub.ps1'  'class SubClass { }'  -SubDir 'recurse-on\sub'  | Out-Null

            $collector = New-PSScriptBuilderCollector -Type Class -IncludePath $root
            $collector.Collect()

            $collector.ClassData.ContainsKey('RootClass') | Should -BeTrue
            $collector.ClassData.ContainsKey('SubClass')  | Should -BeTrue
        }

        It 'Should not collect files in subdirectories when -NoRecurse is specified' {
            $root = Join-Path $TestDrive 'recurse-off'
            New-Item -ItemType Directory -Path (Join-Path $root 'sub') -Force | Out-Null
            New-TestFile 'Root.ps1' 'class RootClass { }' -SubDir 'recurse-off'     | Out-Null
            New-TestFile 'Sub.ps1'  'class SubClass { }'  -SubDir 'recurse-off\sub' | Out-Null

            $collector = New-PSScriptBuilderCollector -Type Class -IncludePath $root -NoRecurse
            $collector.Collect()

            $collector.ClassData.ContainsKey('RootClass') | Should -BeTrue
            $collector.ClassData.ContainsKey('SubClass')  | Should -BeFalse
        }
    }
}
