Describe 'New-PSScriptBuilderConfiguration' {

    BeforeAll {
        $Global:PSScriptBuilderProjectRoot = $null
    }

    AfterEach {
        $Global:PSScriptBuilderProjectRoot = $null
    }

    Context 'ProjectRoot resolution' {

        It 'Should use -Path when provided' {
            $root = Join-Path $TestDrive 'nr-param'
            New-Item -Path $root -ItemType Directory -Force | Out-Null

            New-PSScriptBuilderConfiguration -Path $root

            Test-Path (Join-Path $root 'psscriptbuilder.config.json') | Should -BeTrue
        }

        It 'Should use Global:PSScriptBuilderProjectRoot when -Path is not provided' {
            $root = Join-Path $TestDrive 'nr-global'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            $Global:PSScriptBuilderProjectRoot = $root

            # The location of the test run lies outside of the set root, which raises the warning
            New-PSScriptBuilderConfiguration -WarningAction SilentlyContinue

            Test-Path (Join-Path $root 'psscriptbuilder.config.json') | Should -BeTrue
        }

        It 'Should use current working directory when neither -Path nor global is set' {
            $root = Join-Path $TestDrive 'nr-cwd'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            Push-Location $root

            New-PSScriptBuilderConfiguration

            Pop-Location
            Test-Path (Join-Path $root 'psscriptbuilder.config.json') | Should -BeTrue
        }
    }

    Context 'Force parameter' {

        It 'Should throw when config file already exists and -Force is not specified' {
            $root = Join-Path $TestDrive 'nr-noforce'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            Set-Content -Path (Join-Path $root 'psscriptbuilder.config.json') -Value '{}' -Encoding UTF8

            { New-PSScriptBuilderConfiguration -Path $root } | Should -Throw
        }

        It 'Should not throw when config file already exists and -Force is specified' {
            $root = Join-Path $TestDrive 'nr-force'
            New-Item -Path $root -ItemType Directory -Force | Out-Null
            Set-Content -Path (Join-Path $root 'psscriptbuilder.config.json') -Value '{}' -Encoding UTF8

            { New-PSScriptBuilderConfiguration -Path $root -Force } | Should -Not -Throw
        }
    }

    Context 'WhatIf' {

        It 'Should not create the file when -WhatIf is specified' {
            $root = Join-Path $TestDrive 'nr-whatif'
            New-Item -Path $root -ItemType Directory -Force | Out-Null

            New-PSScriptBuilderConfiguration -Path $root -WhatIf

            Test-Path (Join-Path $root 'psscriptbuilder.config.json') | Should -BeFalse
        }
    }

    Context 'Missing target directory' {

        It 'Should create the target directory when it does not exist' {
            $root = Join-Path $TestDrive 'nr-missing\nested'

            New-PSScriptBuilderConfiguration -Path $root

            Test-Path (Join-Path $root 'psscriptbuilder.config.json') | Should -BeTrue
        }

        It 'Should not create the target directory when -WhatIf is specified' {
            $root = Join-Path $TestDrive 'nr-missing-whatif'

            New-PSScriptBuilderConfiguration -Path $root -WhatIf

            Test-Path $root | Should -BeFalse
        }
    }

    Context 'Relative -Path' {

        # Set-Location does not change the process working directory, against which .NET resolves
        # relative paths - the configuration file used to end up there
        It 'Should resolve a relative -Path against the PowerShell location, not the process directory' {
            $location = Join-Path $TestDrive 'nr-rel-location'
            $process  = Join-Path $TestDrive 'nr-rel-process'
            New-Item -Path $location, $process -ItemType Directory -Force | Out-Null

            $savedDirectory = [System.Environment]::CurrentDirectory
            [System.Environment]::CurrentDirectory = $process
            Push-Location $location
            try {
                New-PSScriptBuilderConfiguration -Path '.\cfg'
            }
            finally {
                Pop-Location
                [System.Environment]::CurrentDirectory = $savedDirectory
            }

            Test-Path (Join-Path $location 'cfg\psscriptbuilder.config.json') | Should -BeTrue
            Test-Path (Join-Path $process 'cfg') | Should -BeFalse
        }
    }

    Context 'Path on another provider''s drive' {

        # The provider path of such a drive is relative, so .NET would resolve it against the process
        # working directory; Env: exists on every platform, unlike HKCU:
        BeforeEach {
            $script:Process = Join-Path $TestDrive ('nr-provider-' + [Guid]::NewGuid().ToString('N'))
            New-Item -Path $script:Process -ItemType Directory -Force | Out-Null
            $script:SavedDirectory = [System.Environment]::CurrentDirectory
            [System.Environment]::CurrentDirectory = $script:Process
        }

        AfterEach {
            [System.Environment]::CurrentDirectory = $script:SavedDirectory
        }

        It 'Should throw for -Path on another provider''s drive and create nothing' {
            { New-PSScriptBuilderConfiguration -Path 'Env:\nr-provider' } |
                Should -Throw -ExpectedMessage '*Environment provider*not to a file system path*'

            @(Get-ChildItem $script:Process -Recurse -Force).Count | Should -Be 0
        }

        It 'Should throw without -Path while the current location is on another provider''s drive' {
            Push-Location 'Env:\'
            try {
                { New-PSScriptBuilderConfiguration } |
                    Should -Throw -ExpectedMessage '*Environment provider*not to a file system path*'
            }
            finally {
                Pop-Location
            }

            @(Get-ChildItem $script:Process -Recurse -Force).Count | Should -Be 0
        }
    }

    Context 'Warning when the set root is used from outside (RFC 0029)' {

        BeforeAll {
            $script:WarnParent = Join-Path $TestDrive 'nr-warning'
            $script:WarnRoot   = Join-Path $script:WarnParent 'Project'
            $script:WarnBelow  = [System.IO.Path]::Combine($script:WarnRoot, 'sub', 'deep')
            $script:WarnOther  = Join-Path $script:WarnParent 'Other'
            $script:WarnBackup = Join-Path $script:WarnParent 'Project_backup'
            foreach ($directory in $script:WarnBelow, $script:WarnOther, $script:WarnBackup) {
                New-Item -Path $directory -ItemType Directory -Force | Out-Null
            }

            # Calls the cmdlet from a location and returns its warnings as text; a caller wraps the
            # result in @(), because a single warning would arrive as a plain string
            Function Invoke-FromLocation {
                param([string] $Location, [hashtable] $Parameters = @{})
                $warnings = $null
                Push-Location $Location
                try {
                    New-PSScriptBuilderConfiguration @Parameters -WarningVariable warnings -WarningAction SilentlyContinue
                }
                finally {
                    Pop-Location
                }
                return @($warnings | ForEach-Object { "$_" })
            }
        }

        BeforeEach {
            Get-ChildItem $script:WarnParent -Recurse -Filter 'psscriptbuilder.config.json' | Remove-Item -Force
        }

        It 'Should write no warning <Name>' -ForEach @(
            @{ Name = 'in the set root';                   SetRoot = $true;  Location = { $script:WarnRoot };  Parameters = @{} }
            @{ Name = 'below the set root';                SetRoot = $true;  Location = { $script:WarnBelow }; Parameters = @{} }
            @{ Name = 'outside the set root with -Path';   SetRoot = $true;  Location = { $script:WarnOther }; Parameters = @{ Path = '.' } }
            @{ Name = 'without a set root';                SetRoot = $false; Location = { $script:WarnOther }; Parameters = @{} }
        ) {
            if ($SetRoot) {
                $Global:PSScriptBuilderProjectRoot = $script:WarnRoot
            }

            $warnings = @(Invoke-FromLocation -Location (& $Location) -Parameters $Parameters)

            $warnings.Count | Should -Be 0
        }

        It 'Should warn with the complete message in an unrelated directory and still write into the set root' {
            $Global:PSScriptBuilderProjectRoot = $script:WarnRoot

            $warnings = @(Invoke-FromLocation -Location $script:WarnOther)

            $expected = "The target is the project root set with Set-PSScriptBuilderProjectRoot, '{0}', not the current location '{1}'. Use -Path to choose the directory." -f $script:WarnRoot, $script:WarnOther
            $warnings.Count | Should -Be 1
            $warnings[0]    | Should -BeExactly $expected
            Test-Path (Join-Path $script:WarnRoot 'psscriptbuilder.config.json')  | Should -BeTrue
            Test-Path (Join-Path $script:WarnOther 'psscriptbuilder.config.json') | Should -BeFalse
        }

        It 'Should warn <Name>' -ForEach @(
            @{ Name = 'in the parent of the set root';                  Location = { $script:WarnParent } }
            @{ Name = 'in a sibling whose name starts with the root''s name'; Location = { $script:WarnBackup } }
            @{ Name = 'on the drive of another provider';               Location = { 'Env:\' } }
        ) {
            $Global:PSScriptBuilderProjectRoot = $script:WarnRoot

            $warnings = @(Invoke-FromLocation -Location (& $Location))

            $warnings.Count | Should -Be 1
            $warnings[0]    | Should -MatchExactly '^The target is the project root set with Set-PSScriptBuilderProjectRoot, '
        }

        # Where the file system distinguishes letter case, the other spelling is another directory;
        # the default volumes of Windows and macOS do not distinguish it
        It 'Should follow the file system for a location that differs from the set root by letter case' {
            $Global:PSScriptBuilderProjectRoot = $script:WarnRoot
            $otherCase       = Join-Path $script:WarnParent 'PROJECT'
            $isCaseSensitive = -not (Test-Path -LiteralPath $otherCase)
            if ($isCaseSensitive) {
                New-Item -Path $otherCase -ItemType Directory -Force | Out-Null
            }

            $warnings = @(Invoke-FromLocation -Location $otherCase)

            if ($isCaseSensitive) {
                $expectedCount = 1
            }
            else {
                $expectedCount = 0
            }
            $warnings.Count | Should -Be $expectedCount
        }

        It 'Should write nothing when the warning stops the call' {
            $Global:PSScriptBuilderProjectRoot = $script:WarnRoot

            Push-Location $script:WarnOther
            try {
                { New-PSScriptBuilderConfiguration -WarningAction Stop 3>$null } | Should -Throw
            }
            finally {
                Pop-Location
            }

            Test-Path (Join-Path $script:WarnRoot 'psscriptbuilder.config.json') | Should -BeFalse
        }

        It 'Should warn and write nothing with -WhatIf' {
            $Global:PSScriptBuilderProjectRoot = $script:WarnRoot

            $warnings = @(Invoke-FromLocation -Location $script:WarnOther -Parameters @{ WhatIf = $true })

            $warnings.Count | Should -Be 1
            Test-Path (Join-Path $script:WarnRoot 'psscriptbuilder.config.json') | Should -BeFalse
        }
    }
}
