using namespace System.Management.Automation.Language

Describe 'Source rules of RFC 0029 - no project state outlives a call' {

    <#
    These tests read the source files of the module, not the built module. They keep what
    RFC 0029 removed from coming back. The source is parsed, so that a help text or a comment
    that names one of the members does not count.
    #>

    BeforeAll {
        $script:SourceRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\src')).Path

        Function Get-SourceAst {
            param([string] $Path)
            if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
                $message = "Source file '{0}' not found." -f $Path
                throw [System.IO.FileNotFoundException]::new($message, $Path)
            }

            $errors = $null
            $ast    = [Parser]::ParseFile($Path, [ref] $null, [ref] $errors)

            # A file read on its own does not know the classes of the other files; every other
            # error means that the rules would be checked on a part of the file only
            $realErrors = @($errors | Where-Object { $_.ErrorId -ne 'TypeNotFound' })
            if ($realErrors.Count -gt 0) {
                $message = "'{0}' cannot be parsed: {1}" -f $Path, $realErrors[0].Message
                throw [System.Management.Automation.ParseException]::new($message)
            }

            return $ast
        }

        # A rule that finds nothing because there is nothing to read would pass for the wrong
        # reason: a directory without source files is an error
        Function Get-SourceFile {
            param([string] $Directory)
            $files = @(Get-ChildItem -Path $Directory -Recurse -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
            if ($files.Count -eq 0) {
                $message = "No source files found below '{0}'." -f $Directory
                throw [System.IO.DirectoryNotFoundException]::new($message)
            }
            return $files
        }

        # Returns 'file:line' for every use of a member with the given name below a directory
        Function Find-MemberUse {
            param([string] $Directory, [string] $MemberName)
            $places = foreach ($file in Get-SourceFile -Directory $Directory) {
                $ast  = Get-SourceAst -Path $file.FullName
                $uses = $ast.FindAll({
                    param($node)
                    $node -is [MemberExpressionAst] -and
                    $node.Member -is [StringConstantExpressionAst] -and
                    $node.Member.Value -eq $MemberName
                }, $true)
                foreach ($use in $uses) {
                    '{0}:{1}' -f $file.Name, $use.Extent.StartLineNumber
                }
            }
            return @($places)
        }

        # Tells whether a node of the syntax tree writes a variable of the global scope: an
        # assignment in any spelling (plain, compound, typed, one of several targets), ++ and --,
        # and Set-Variable or New-Variable that name it. A write through the session state object
        # or with a name put together at run time is not found.
        Function Test-GlobalVariableWrite {
            param([Ast] $Node, [string] $VariableName)
            $variablePath = 'Global:' + $VariableName
            $isVariable   = {
                param($candidate)
                $candidate -is [VariableExpressionAst] -and $candidate.VariablePath.UserPath -eq $variablePath
            }

            if ($Node -is [AssignmentStatementAst]) {
                $targets = @($Node.Left.FindAll($isVariable, $true))
                return ($targets.Count -gt 0)
            }

            if ($Node -is [UnaryExpressionAst]) {
                $steps = [TokenKind]::PlusPlus, [TokenKind]::MinusMinus, [TokenKind]::PostfixPlusPlus, [TokenKind]::PostfixMinusMinus
                return ($Node.TokenKind -in $steps -and (& $isVariable $Node.Child))
            }

            if ($Node -is [CommandAst] -and $Node.GetCommandName() -in 'Set-Variable', 'New-Variable') {
                $names = @($Node.FindAll({
                    param($candidate)
                    $candidate -is [StringConstantExpressionAst] -and $candidate.Value -in $VariableName, $variablePath
                }, $true))
                return ($names.Count -gt 0)
            }

            return $false
        }

        # Returns 'file:line' for every call of a command with the given name below a directory
        Function Find-CommandUse {
            param([string] $Directory, [string] $CommandName)
            $places = foreach ($file in Get-SourceFile -Directory $Directory) {
                $ast  = Get-SourceAst -Path $file.FullName
                $uses = $ast.FindAll({
                    param($node)
                    $node -is [CommandAst] -and $node.GetCommandName() -eq $CommandName
                }, $true)
                foreach ($use in $uses) {
                    '{0}:{1}' -f $file.Name, $use.Extent.StartLineNumber
                }
            }
            return @($places)
        }

        # Returns 'file:line' for every use of a variable of the global scope below a directory
        Function Find-GlobalVariableUse {
            param([string] $Directory, [string] $VariableName)
            $variablePath = 'Global:' + $VariableName
            $places = foreach ($file in Get-SourceFile -Directory $Directory) {
                $ast  = Get-SourceAst -Path $file.FullName
                $uses = $ast.FindAll({
                    param($node)
                    $node -is [VariableExpressionAst] -and $node.VariablePath.UserPath -eq $variablePath
                }, $true)
                foreach ($use in $uses) {
                    '{0}:{1}' -f $file.Name, $use.Extent.StartLineNumber
                }
            }
            return @($places)
        }

        # Returns the names of the files below a directory that write a variable of the global scope
        Function Find-GlobalVariableWriteFile {
            param([string] $Directory, [string] $VariableName)
            $files = foreach ($file in Get-SourceFile -Directory $Directory) {
                $ast    = Get-SourceAst -Path $file.FullName
                $writes = $ast.FindAll({
                    param($node)
                    Test-GlobalVariableWrite -Node $node -VariableName $VariableName
                }, $true)
                if (@($writes).Count -gt 0) {
                    $file.Name
                }
            }
            return @($files)
        }

        # Returns the names of the static properties a class declares in a file
        Function Find-StaticProperty {
            param([string] $Path, [string] $ClassName)
            $ast   = Get-SourceAst -Path $Path
            $class = $ast.Find({
                param($node)
                $node -is [TypeDefinitionAst] -and $node.Name -eq $ClassName
            }, $true)
            if ($null -eq $class) {
                $message = "Class '{0}' not found in '{1}'." -f $ClassName, $Path
                throw [System.InvalidOperationException]::new($message)
            }

            $names = foreach ($member in $class.Members) {
                if ($member -is [PropertyMemberAst] -and $member.IsStatic) {
                    $member.Name
                }
            }
            return @($names)
        }
    }

    Context 'The rules' {

        # The three ways to the project root of the session: the method that looks it up, the
        # command behind that method, and the variable itself
        It 'Should not read the project root of the session below <Directory>' -ForEach @(
            @{ Directory = 'Classes\Configuration' }
            @{ Directory = 'Classes\ReleaseManagement' }
        ) {
            $path   = Join-Path $script:SourceRoot $Directory
            $places = @(Find-MemberUse -Directory $path -MemberName 'GetProjectRootedPath') +
                      @(Find-CommandUse -Directory $path -CommandName 'Get-PSScriptBuilderProjectRoot') +
                      @(Find-GlobalVariableUse -Directory $path -VariableName 'PSScriptBuilderProjectRoot')

            ($places -join ', ') | Should -BeExactly ''
        }

        It 'Should write $Global:PSScriptBuilderProjectRoot only in Set-PSScriptBuilderProjectRoot' {
            $files = @(Find-GlobalVariableWriteFile -Directory $script:SourceRoot -VariableName 'PSScriptBuilderProjectRoot')

            ($files -join ', ') | Should -BeExactly 'Set-PSScriptBuilderProjectRoot.ps1'
        }

        It 'Should declare no static property in PSScriptBuilderConfiguration' {
            $path  = [System.IO.Path]::Combine($script:SourceRoot, 'Classes', 'Configuration', 'PSScriptBuilderConfiguration.ps1')
            $names = @(Find-StaticProperty -Path $path -ClassName 'PSScriptBuilderConfiguration')

            ($names -join ', ') | Should -BeExactly ''
        }
    }

    Context 'The checks find what they look for' {

        BeforeAll {
            $script:SampleRoot = Join-Path $TestDrive 'source-rules-sample'
            New-Item -Path $script:SampleRoot -ItemType Directory -Force | Out-Null

            $sample = @'
<#
.SYNOPSIS
    Names GetProjectRootedPath and $Global:PSScriptBuilderProjectRoot = 1 only in its help.
#>
class SampleConfiguration {
    static [string] $Current
    [string] $Name

    [string] Resolve([string] $path) {
        # GetProjectRootedPath in a comment does not count
        $result = [PSScriptBuilderFileSystemHelper]::GetProjectRootedPath($path)
        return $result
    }
}

function Set-Sample {
    $Global:PSScriptBuilderProjectRoot = Get-Sample -Name 'Get-Other'
}
'@
            Set-Content -Path (Join-Path $script:SampleRoot 'Sample.ps1') -Value $sample -Encoding UTF8
            Set-Content -Path (Join-Path $script:SampleRoot 'Clean.ps1') -Value "# GetProjectRootedPath`n`$value = `$Global:PSScriptBuilderProjectRoot" -Encoding UTF8
        }

        It 'Should find the one real use of a member and neither the help nor the comment' {
            $places = @(Find-MemberUse -Directory $script:SampleRoot -MemberName 'GetProjectRootedPath')

            ($places -join ', ') | Should -BeExactly 'Sample.ps1:11'
        }

        It 'Should find the call of a command and the use of the variable with their lines' {
            $calls = @(Find-CommandUse -Directory $script:SampleRoot -CommandName 'Get-Sample')
            $uses  = @(Find-GlobalVariableUse -Directory $script:SampleRoot -VariableName 'PSScriptBuilderProjectRoot')

            ($calls -join ', ') | Should -BeExactly 'Sample.ps1:17'
            ($uses -join ', ')  | Should -BeExactly 'Clean.ps1:2, Sample.ps1:17'
        }

        It 'Should find the file that writes the variable and not the one that only reads it' {
            $files = @(Find-GlobalVariableWriteFile -Directory $script:SampleRoot -VariableName 'PSScriptBuilderProjectRoot')

            ($files -join ', ') | Should -BeExactly 'Sample.ps1'
        }

        It 'Should <Verdict> <Name>' -ForEach @(
            @{ Verdict = 'find';     Expected = 1; Name = 'a plain assignment';              Code = '$Global:PSScriptBuilderProjectRoot = 1' }
            @{ Verdict = 'find';     Expected = 1; Name = 'another letter case in braces';   Code = '${global:psscriptbuilderprojectroot} = 1' }
            @{ Verdict = 'find';     Expected = 1; Name = 'a compound assignment';           Code = '$Global:PSScriptBuilderProjectRoot += 1' }
            @{ Verdict = 'find';     Expected = 1; Name = 'a typed assignment';              Code = '[string] $Global:PSScriptBuilderProjectRoot = 1' }
            @{ Verdict = 'find';     Expected = 1; Name = 'one of several targets';          Code = '$a, $Global:PSScriptBuilderProjectRoot = 1, 2' }
            @{ Verdict = 'find';     Expected = 1; Name = 'an increment';                    Code = '$Global:PSScriptBuilderProjectRoot++' }
            @{ Verdict = 'find';     Expected = 1; Name = 'a decrement in front';            Code = '--$Global:PSScriptBuilderProjectRoot' }
            @{ Verdict = 'find';     Expected = 1; Name = 'Set-Variable';                    Code = 'Set-Variable -Name PSScriptBuilderProjectRoot -Scope Global -Value 1' }
            @{ Verdict = 'find';     Expected = 1; Name = 'Set-Variable with a colon';       Code = 'Set-Variable -Name:"Global:PSScriptBuilderProjectRoot" -Value 1' }
            @{ Verdict = 'find';     Expected = 1; Name = 'New-Variable';                    Code = 'New-Variable PSScriptBuilderProjectRoot -Scope Global -Value 1' }
            @{ Verdict = 'not find'; Expected = 0; Name = 'a read';                          Code = '$a = $Global:PSScriptBuilderProjectRoot' }
            @{ Verdict = 'not find'; Expected = 0; Name = 'a comparison';                    Code = '$a = $Global:PSScriptBuilderProjectRoot -eq 1' }
            @{ Verdict = 'not find'; Expected = 0; Name = 'a negation';                      Code = '$a = -not $Global:PSScriptBuilderProjectRoot' }
            @{ Verdict = 'not find'; Expected = 0; Name = 'a local variable of that name';   Code = '$PSScriptBuilderProjectRoot = 1' }
            @{ Verdict = 'not find'; Expected = 0; Name = 'another global variable';         Code = '$Global:PSScriptBuilderProjectRootX = 1' }
            @{ Verdict = 'not find'; Expected = 0; Name = 'Get-Variable';                    Code = 'Get-Variable -Name PSScriptBuilderProjectRoot -Scope Global' }
            @{ Verdict = 'not find'; Expected = 0; Name = 'a comment';                       Code = '# $Global:PSScriptBuilderProjectRoot = 1' }
        ) {
            $directory = Join-Path $TestDrive ('source-rules-write-' + [Guid]::NewGuid().ToString('N'))
            New-Item -Path $directory -ItemType Directory -Force | Out-Null
            Set-Content -Path (Join-Path $directory 'Case.ps1') -Value $Code -Encoding UTF8

            $files = @(Find-GlobalVariableWriteFile -Directory $directory -VariableName 'PSScriptBuilderProjectRoot')

            $files.Count | Should -Be $Expected
        }

        It 'Should fail for a file that cannot be parsed' {
            $directory = Join-Path $TestDrive 'source-rules-broken'
            New-Item -Path $directory -ItemType Directory -Force | Out-Null
            Set-Content -Path (Join-Path $directory 'Broken.ps1') -Value 'function Broken {' -Encoding UTF8

            { Find-MemberUse -Directory $directory -MemberName 'GetProjectRootedPath' } |
                Should -Throw -ExceptionType ([System.Management.Automation.ParseException])
        }

        It 'Should fail for a directory without source files instead of finding nothing' {
            $empty = Join-Path $TestDrive 'source-rules-empty'
            New-Item -Path $empty -ItemType Directory -Force | Out-Null

            { Find-MemberUse -Directory $empty -MemberName 'GetProjectRootedPath' } |
                Should -Throw -ExceptionType ([System.IO.DirectoryNotFoundException])
            { Find-GlobalVariableWriteFile -Directory (Join-Path $empty 'missing') -VariableName 'PSScriptBuilderProjectRoot' } |
                Should -Throw -ExceptionType ([System.IO.DirectoryNotFoundException])
        }

        It 'Should fail for a source file that does not exist' {
            { Find-StaticProperty -Path (Join-Path $script:SampleRoot 'Missing.ps1') -ClassName 'SampleConfiguration' } |
                Should -Throw -ExceptionType ([System.IO.FileNotFoundException])
        }
        It 'Should fail for a class that the file does not hold' {
            { Find-StaticProperty -Path (Join-Path $script:SampleRoot 'Sample.ps1') -ClassName 'NoSuchClass' } |
                Should -Throw -ExceptionType ([System.InvalidOperationException])
        }

        It 'Should find the static property and not the instance property' {
            $names = @(Find-StaticProperty -Path (Join-Path $script:SampleRoot 'Sample.ps1') -ClassName 'SampleConfiguration')

            ($names -join ', ') | Should -BeExactly 'Current'
        }
    }
}
