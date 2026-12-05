using namespace System
using namespace System.IO

Describe 'Project Context Integration - one project per command call (RFC 0029)' -Tag 'Integration' {

    BeforeAll {
        # Creates a project with release management. The release data holds the given version, and
        # the bump configuration names one file, 'version-<Name>.txt', that holds a placeholder.
        Function New-TestProject {
            param([string] $Parent, [string] $Name, [string] $Version)
            $root  = Join-Path $Parent $Name
            $parts = $Version.Split('.')
            $null  = [Directory]::CreateDirectory($root)

            $configuration = '{ "release": { "dataFile": "releasedata.json", "bumpConfigFile": "bump.json" }, ' +
                             '"build": { "outputPath": "output", "templatePath": "templates" } }'
            $releaseFormat = '{{ "version": {{ "major": {0}, "minor": {1}, "patch": {2}, "prerelease": null, "buildmetadata": null, "full": "{3}" }}, ' +
                             '"build": {{ "number": 1, "date": "2026-03-19", "time": "12:00:00", "timestamp": "2026-03-19T12:00:00Z", ' +
                             '"year": 2026, "month": 3, "day": 19, "hour": 12, "minute": 0, "second": 0 }}, ' +
                             '"git": {{ "commit": "3d98fc7aa57161661b75ada0d66ff9354326d99f", "commitShort": "3d98fc7", "branch": "main", "tag": null }} }}'
            $releaseData   = $releaseFormat -f $parts[0], $parts[1], $parts[2], $Version
            $bumpFormat    = '{{ "bumpFiles": [ {{ "path": "version-{0}.txt", "tokens": [ "VERSION" ] }} ] }}'
            $bumpConfig    = $bumpFormat -f $Name

            [File]::WriteAllText((Join-Path $root 'psscriptbuilder.config.json'), $configuration)
            [File]::WriteAllText((Join-Path $root 'releasedata.json'), $releaseData)
            [File]::WriteAllText((Join-Path $root 'bump.json'), $bumpConfig)
            [File]::WriteAllText((Join-Path $root "version-$Name.txt"), 'v={{VERSION}}')

            return $root
        }

        Function Get-StoredVersion {
            param([string] $Root)
            $data = [File]::ReadAllText((Join-Path $Root 'releasedata.json')) | ConvertFrom-Json
            return $data.version.full
        }
    }

    BeforeEach {
        # Nothing of the module is reset between the tests: no project state may outlive a call.
        # The set root is the one state that is meant to last, so a test starts without one.
        $Global:PSScriptBuilderProjectRoot = $null
        $script:Parent = Join-Path $TestDrive ([Guid]::NewGuid().ToString('N'))
        $script:A      = New-TestProject -Parent $script:Parent -Name 'A' -Version '1.0.0'
        $script:B      = New-TestProject -Parent $script:Parent -Name 'B' -Version '2.0.0'
        $script:Empty  = Join-Path $script:Parent 'Empty'
        $null = [Directory]::CreateDirectory($script:Empty)
    }

    AfterEach {
        $Global:PSScriptBuilderProjectRoot = $null

        # The projects of a test are removed, so that a later test cannot succeed by working on them
        if ([Directory]::Exists($script:Parent)) {
            [Directory]::Delete($script:Parent, $true)
        }
    }

    Context 'Switched with Set-PSScriptBuilderProjectRoot' {

        It 'Should update the release data of the second project and leave the first as it is' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $null = Get-PSScriptBuilderReleaseData

            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null
            $null = Update-PSScriptBuilderReleaseData -Patch -Confirm:$false

            Get-StoredVersion $script:B | Should -BeExactly '2.0.1'
            Get-StoredVersion $script:A | Should -BeExactly '1.0.0'
        }

        It 'Should bump the files of the second project with the version of the second project' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $null = Get-PSScriptBuilderReleaseData

            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null
            $null = Update-PSScriptBuilderBumpFiles -Confirm:$false

            [File]::ReadAllText((Join-Path $script:B 'version-B.txt')) | Should -BeExactly 'v=2.0.0'
            [File]::ReadAllText((Join-Path $script:A 'version-A.txt')) | Should -BeExactly 'v={{VERSION}}'
        }

        It '<Command> should work on the second project after the first one is gone' -ForEach @(
            @{ Command = 'Get-PSScriptBuilderConfiguration';      Expected = 'B';        Script = { Split-Path (Get-PSScriptBuilderConfiguration).ProjectRoot -Leaf } }
            @{ Command = 'Get-PSScriptBuilderReleaseData';        Expected = '2.0.0';    Script = { (Get-PSScriptBuilderReleaseData).Version.Full } }
            @{ Command = 'Get-PSScriptBuilderReleaseDataTokens';  Expected = '2.0.0';    Script = { (Get-PSScriptBuilderReleaseDataTokens)['VERSION'] } }
            @{ Command = 'Get-PSScriptBuilderBumpConfiguration';  Expected = 'version-B.txt'; Script = { (Get-PSScriptBuilderBumpConfiguration).bumpFiles[0].path } }
            @{ Command = 'Test-PSScriptBuilderReleaseData';       Expected = 'True';     Script = { [string] (Test-PSScriptBuilderReleaseData) } }
            @{ Command = 'Test-PSScriptBuilderBumpConfiguration'; Expected = 'True';     Script = { [string] (Test-PSScriptBuilderBumpConfiguration) } }
            @{ Command = 'New-PSScriptBuilderReleaseData';        Expected = '0.1.0';    Script = { $null = New-PSScriptBuilderReleaseData -Force -Confirm:$false; Get-StoredVersion $script:B } }
            @{ Command = 'Update-PSScriptBuilderReleaseData';     Expected = '2.1.0';    Script = { $null = Update-PSScriptBuilderReleaseData -Minor -Confirm:$false; Get-StoredVersion $script:B } }
            @{ Command = 'Update-PSScriptBuilderBumpFiles';       Expected = 'v=2.0.0';  Script = { $null = Update-PSScriptBuilderBumpFiles -Confirm:$false; [File]::ReadAllText((Join-Path $script:B 'version-B.txt')) } }
        ) {
            # The command itself runs for the first project before, so that anything it kept
            # from that call would show
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $null = & $Script

            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null
            [Directory]::Delete($script:A, $true)

            $result = & $Script

            $result | Should -BeExactly $Expected
        }
    }

    Context 'Configuration changed between two calls' {

        It 'Should apply the changed configuration at the next call' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $before = (Get-PSScriptBuilderReleaseData).Version.Full

            # The configuration of A now names the release data of B
            $configPath = Join-Path $script:A 'psscriptbuilder.config.json'
            $changed    = [File]::ReadAllText($configPath).Replace('"releasedata.json"', '"../B/releasedata.json"')
            [File]::WriteAllText($configPath, $changed)
            $after = (Get-PSScriptBuilderReleaseData).Version.Full

            $before | Should -BeExactly '1.0.0'
            $after  | Should -BeExactly '2.0.0'
        }
    }

    Context 'Outside of a project' {

        It 'Should fail in a directory without a project after the root was cleared, and write nothing' {
            Push-Location $script:A
            try {
                # The first call discovers the project from the location
                $null = Get-PSScriptBuilderReleaseData
                $Global:PSScriptBuilderProjectRoot = $null
                Set-Location $script:Empty

                { Update-PSScriptBuilderBumpFiles -Confirm:$false } |
                    Should -Throw -ExceptionType ([InvalidOperationException])
            }
            finally {
                Pop-Location
            }

            [File]::ReadAllText((Join-Path $script:A 'version-A.txt')) | Should -BeExactly 'v={{VERSION}}'
        }
    }

    Context 'Verbose output' {

        It '<Command> should name the project root in exactly one verbose line' -ForEach @(
            @{ Command = 'Get-PSScriptBuilderConfiguration';      Script = { Get-PSScriptBuilderConfiguration -Verbose 4>&1 } }
            @{ Command = 'Get-PSScriptBuilderReleaseData';        Script = { Get-PSScriptBuilderReleaseData -Verbose 4>&1 } }
            @{ Command = 'Get-PSScriptBuilderReleaseDataTokens';  Script = { Get-PSScriptBuilderReleaseDataTokens -Verbose 4>&1 } }
            @{ Command = 'Get-PSScriptBuilderBumpConfiguration';  Script = { Get-PSScriptBuilderBumpConfiguration -Verbose 4>&1 } }
            @{ Command = 'Test-PSScriptBuilderReleaseData';       Script = { Test-PSScriptBuilderReleaseData -Verbose 4>&1 } }
            @{ Command = 'Test-PSScriptBuilderBumpConfiguration'; Script = { Test-PSScriptBuilderBumpConfiguration -Verbose 4>&1 } }
            @{ Command = 'New-PSScriptBuilderReleaseData';        Script = { New-PSScriptBuilderReleaseData -Force -Confirm:$false -Verbose 4>&1 } }
            @{ Command = 'Update-PSScriptBuilderReleaseData';     Script = { Update-PSScriptBuilderReleaseData -Patch -Confirm:$false -Verbose 4>&1 } }
            @{ Command = 'Update-PSScriptBuilderBumpFiles';       Script = { Update-PSScriptBuilderBumpFiles -Confirm:$false -Verbose 4>&1 } }
        ) {
            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null

            $output = & $Script
            $lines  = @($output |
                Where-Object { $_ -is [System.Management.Automation.VerboseRecord] } |
                ForEach-Object { $_.Message } |
                Where-Object { $_ -clike 'Using project root:*' })

            $lines.Count | Should -Be 1
            $lines[0]    | Should -BeExactly ('Using project root: {0}' -f $script:B)
        }
    }

    Context 'What stays' {

        # Passes on the code before RFC 0029 as well, as long as no other project was used in the
        # session before: a set root has always come before the location
        It 'Should keep a set root for the session when the location changes' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null

            Push-Location $script:B
            try {
                $version = (Get-PSScriptBuilderReleaseData).Version.Full
            }
            finally {
                Pop-Location
            }

            $version | Should -BeExactly '1.0.0'
        }
    }

    Context 'A collector keeps the project it was created in' {

        BeforeAll {
            # Adds a source directory with one function, and a directory to exclude, to a project
            Function Add-TestSource {
                param([string] $Root, [string] $Name)
                $null = [Directory]::CreateDirectory([Path]::Combine($Root, 'src', 'skip'))
                [File]::WriteAllText([Path]::Combine($Root, 'src', 'a.ps1'), "function From$Name { }")
                [File]::WriteAllText([Path]::Combine($Root, 'src', 'skip', 's.ps1'), "function Skipped$Name { }")
            }

            Function Get-CollectedName {
                param($Collector)
                $names = @($Collector | Get-PSScriptBuilderCollectorContent | ForEach-Object { $_.Name } | Sort-Object)
                return ($names -join ',')
            }
        }

        BeforeEach {
            Add-TestSource -Root $script:A -Name 'A'
            Add-TestSource -Root $script:B -Name 'B'
        }

        It 'Should collect the project of its creation after another root was set' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $collector = New-PSScriptBuilderCollector -Type Function -IncludePath 'src'

            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null

            Get-CollectedName $collector | Should -BeExactly 'FromA,SkippedA'
        }

        It 'Should keep an included file and an excluded path of the project of its creation' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $byFile    = New-PSScriptBuilderCollector -Type Function -IncludeFile 'src\a.ps1'
            $byExclude = New-PSScriptBuilderCollector -Type Function -IncludePath 'src' -ExcludePath 'src\skip'

            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null

            Get-CollectedName $byFile    | Should -BeExactly 'FromA'
            Get-CollectedName $byExclude | Should -BeExactly 'FromA'
        }

        It 'Should collect the same project twice when the root changes in between' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $collector = New-PSScriptBuilderCollector -Type Function -IncludePath 'src'
            $first     = Get-CollectedName $collector

            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null
            $second    = Get-CollectedName $collector

            $first  | Should -BeExactly 'FromA,SkippedA'
            $second | Should -BeExactly 'FromA,SkippedA'
        }

        # The three cases of a changed location pass before RFC 0029 as well, because the discovered
        # root was kept for the session. They show that binding the paths makes the kept root
        # unnecessary: they have to pass when the root is no longer kept.
        It 'Should collect the project of its creation after the location changed to <Name>' -ForEach @(
            @{ Name = 'another project';              Target = { $script:B } }
            @{ Name = 'a directory without a project'; Target = { $script:Empty } }
            @{ Name = 'a subdirectory';               Target = { Join-Path $script:A 'src' } }
        ) {
            Push-Location $script:A
            try {
                $collector = New-PSScriptBuilderCollector -Type Function -IncludePath 'src'
                Set-Location (& $Target)

                $collected = Get-CollectedName $collector
            }
            finally {
                Pop-Location
            }

            $collected | Should -BeExactly 'FromA,SkippedA'
        }

        # Passes before RFC 0029 as well: a value assigned to a property is not bound
        It 'Should resolve a relative value assigned to a path property when collecting' {
            Set-PSScriptBuilderProjectRoot -Path $script:A | Out-Null
            $collector = New-PSScriptBuilderCollector -Type Function -IncludePath 'src'
            $collector.IncludePaths = @('src')

            Set-PSScriptBuilderProjectRoot -Path $script:B | Out-Null

            Get-CollectedName $collector | Should -BeExactly 'FromB,SkippedB'
        }
    }

    Context 'Switched with Set-Location after auto-discovery' {

        BeforeAll {
            # Adds what a build needs to a project: one source file and a template
            Function Add-TestBuildFile {
                param([string] $Root, [string] $Name)
                $null = [Directory]::CreateDirectory((Join-Path $Root 'src'))
                [File]::WriteAllText([Path]::Combine($Root, 'src', 'a.ps1'), "function From$Name { }")
                [File]::WriteAllText((Join-Path $Root 'build.template'), '{{FUNCTION_DEFINITIONS}}')
            }
        }

        It 'Should update the release data of the project of the location' {
            Push-Location $script:A
            try {
                $null = Get-PSScriptBuilderReleaseData
                Set-Location $script:B
                $null = Update-PSScriptBuilderReleaseData -Patch -Confirm:$false
            }
            finally {
                Pop-Location
            }

            Get-StoredVersion $script:B | Should -BeExactly '2.0.1'
            Get-StoredVersion $script:A | Should -BeExactly '1.0.0'
        }

        It 'Should build the project of the location with the paths the build is given' {
            Add-TestBuildFile -Root $script:A -Name 'A'
            Add-TestBuildFile -Root $script:B -Name 'B'

            Push-Location $script:A
            try {
                foreach ($root in $script:A, $script:B) {
                    Set-Location $root
                    $contentCollector = New-PSScriptBuilderContentCollector |
                        Add-PSScriptBuilderCollector -Type Function -IncludePath 'src'
                    $null = Invoke-PSScriptBuilderBuild -ContentCollector $contentCollector -TemplatePath 'build.template' -OutputPath 'out.ps1'
                }
            }
            finally {
                Pop-Location
            }

            [File]::ReadAllText((Join-Path $script:A 'out.ps1')) | Should -MatchExactly 'function FromA '
            [File]::ReadAllText((Join-Path $script:B 'out.ps1')) | Should -MatchExactly 'function FromB '
        }

        It 'Should use the nearest configuration in a project inside another project' {
            $nested = New-TestProject -Parent $script:A -Name 'N' -Version '3.0.0'

            Push-Location $script:A
            try {
                $outer = (Get-PSScriptBuilderReleaseData).Version.Full
                Set-Location $nested
                $inner = (Get-PSScriptBuilderReleaseData).Version.Full
            }
            finally {
                Pop-Location
            }

            $outer | Should -BeExactly '1.0.0'
            $inner | Should -BeExactly '3.0.0'
        }

        It 'Should fail with the message that names the remedy after the project was left' {
            $thrown = $null
            Push-Location $script:A
            try {
                $null = Get-PSScriptBuilderReleaseData
                Set-Location $script:Empty
                try {
                    Get-PSScriptBuilderReleaseData
                }
                catch {
                    $thrown = $_.Exception
                }
            }
            finally {
                Pop-Location
            }

            $thrown         | Should -BeOfType ([InvalidOperationException])
            $thrown.Message | Should -BeExactly ("No 'psscriptbuilder.config.json' found in '{0}' or any parent directory. Run from your project directory or call Set-PSScriptBuilderProjectRoot first." -f $script:Empty)
        }

        It 'Should fail from the drive of another provider after a project was discovered' {
            $thrown = $null
            Push-Location $script:A
            try {
                $null = Get-PSScriptBuilderReleaseData
                Set-Location 'Env:'
                try {
                    Get-PSScriptBuilderReleaseData
                }
                catch {
                    $thrown = $_.Exception
                }
            }
            finally {
                Pop-Location
            }

            $thrown         | Should -BeOfType ([ArgumentException])
            $thrown.Message | Should -MatchExactly 'not to a file system path'
        }

        It 'Should leave $Global:PSScriptBuilderProjectRoot empty after a project was discovered' {
            Push-Location $script:A
            try {
                $null = Get-PSScriptBuilderReleaseData
                $null = Get-PSScriptBuilderConfiguration
            }
            finally {
                Pop-Location
            }

            $Global:PSScriptBuilderProjectRoot | Should -BeNullOrEmpty
        }

        It 'New-PSScriptBuilderConfiguration should write into the location, not into the project discovered before' {
            $configA = Join-Path $script:A 'psscriptbuilder.config.json'
            $before  = [File]::ReadAllText($configA)

            Push-Location $script:A
            try {
                $null = Get-PSScriptBuilderConfiguration
                Set-Location $script:Empty
                $null = New-PSScriptBuilderConfiguration -Force
            }
            finally {
                Pop-Location
            }

            [File]::Exists((Join-Path $script:Empty 'psscriptbuilder.config.json')) | Should -BeTrue
            [File]::ReadAllText($configA) | Should -BeExactly $before
        }

        # Passes before RFC 0029 as well, because the discovered root was kept for the session.
        # It has to pass when the root is no longer kept: the watcher holds full paths.
        It 'Should keep building its project when a watcher callback changes the location' {
            Add-TestBuildFile -Root $script:A -Name 'A'
            Add-TestBuildFile -Root $script:B -Name 'B'
            $output = Join-Path $script:A 'watched.ps1'
            $target = $script:B

            Push-Location $script:A
            try {
                $contentCollector = New-PSScriptBuilderContentCollector |
                    Add-PSScriptBuilderCollector -Type Function -IncludePath 'src'
                $request = [PSScriptBuilderWatchBuildRequest]::new(
                    $contentCollector, (Join-Path $script:A 'build.template'), $output, 0, @('.ps1'), '', 'ORDERED_COMPONENTS',
                    $false, $false, $false, { Set-Location $target }.GetNewClosure(), $null)
                $watcher = [PSScriptBuilderProjectWatcher]::new($request)

                # Two build cycles as the watcher runs them; the callback of the first changes the location
                $watcher.RunBuild(@()) 6>$null
                $first = [File]::ReadAllText($output)
                [File]::Delete($output)
                $watcher.RunBuild(@()) 6>$null
                $second = [File]::ReadAllText($output)
                $locationAfter = (Get-Location).ProviderPath
            }
            finally {
                Pop-Location
            }

            $locationAfter | Should -BeExactly $script:B
            $first         | Should -MatchExactly 'function FromA '
            $second        | Should -MatchExactly 'function FromA '
        }
    }
}
