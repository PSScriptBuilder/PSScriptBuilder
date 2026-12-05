Describe 'PSScriptBuilderProjectNameValidator' {

    Context 'Validate' {

        It 'Should accept <Case>' -ForEach @(
            @{ Case = 'letters';                             Name = 'MyProject' }
            @{ Case = 'a space';                             Name = 'My Project' }
            @{ Case = 'a dot';                               Name = 'My.Project' }
            @{ Case = 'a single letter';                     Name = 'a' }
            @{ Case = 'letters outside ASCII';               Name = ('Pr' + [char] 0xFC + 'fger' + [char] 0xE4 + 't') }
            @{ Case = 'a letter with a combining mark';      Name = ('Pru' + [char] 0x0308 + 'f') }
            @{ Case = 'letters written right to left';       Name = ([string] [char] 0x5E9 + [char] 0x5DC + [char] 0x5D5 + [char] 0x5DD) }
            @{ Case = 'a letter outside the basic plane';    Name = ('a' + [char]::ConvertFromUtf32(0x20000) + 'b') }
            @{ Case = 'every ASCII punctuation character that works'; Name = 'a!#%&()+,-.;=@^_{}~b' }
            @{ Case = 'a number sign at the end';            Name = 'C#' }
            @{ Case = 'plus signs at the end';               Name = 'C++' }
            @{ Case = 'parentheses';                         Name = 'App (old)' }
            @{ Case = 'an ampersand';                        Name = 'R&D Tools' }
            @{ Case = 'a currency sign outside ASCII';       Name = ('5' + [char] 0x20AC) }
            @{ Case = 'a dash outside ASCII';                Name = ('a' + [char] 0x2013 + 'b') }
            @{ Case = 'an emoji';                            Name = ('a' + [char]::ConvertFromUtf32(0x1F600)) }
            @{ Case = 'a no-break space';                    Name = ('a' + [char] 0xA0 + 'b') }
            @{ Case = 'a zero width non-joiner';             Name = ('a' + [char] 0x200C + 'b') }
            @{ Case = 'a guillemet, which is no quotation mark for PowerShell'; Name = ([char] 0xAB + 'a' + [char] 0xBB) }
            @{ Case = 'a space at the start';                Name = ' name' }
            @{ Case = 'a hyphen at the start';               Name = '-name' }
            @{ Case = 'a dot at the start';                  Name = '.config' }
            @{ Case = 'the greatest length';                 Name = ('a' * 64) }
            @{ Case = '32 characters outside the basic plane, which count as 64'; Name = ([char]::ConvertFromUtf32(0x20000) * 32) }
            @{ Case = 'a name that starts like a device name'; Name = 'Console' }
            @{ Case = 'a device name after a dot';           Name = 'My.CON' }
            @{ Case = 'a device name followed by a hyphen';  Name = 'CON-1' }
            @{ Case = 'COM10, which is no device name';      Name = 'COM10' }
        ) {
            $validator = [PSScriptBuilderProjectNameValidator]::new($Name)

            { $validator.Validate() } | Should -Not -Throw
        }

        It 'Should refuse the character U+<Code>' -ForEach @(
            @{ Code = '0022' }, @{ Code = '0024' }, @{ Code = '0027' }, @{ Code = '002A' }, @{ Code = '002F' }
            @{ Code = '003A' }, @{ Code = '003C' }, @{ Code = '003E' }, @{ Code = '003F' }, @{ Code = '005B' }
            @{ Code = '005C' }, @{ Code = '005D' }, @{ Code = '0060' }, @{ Code = '007C' }
            @{ Code = '2018' }, @{ Code = '2019' }, @{ Code = '201A' }, @{ Code = '201B' }
            @{ Code = '201C' }, @{ Code = '201D' }, @{ Code = '201E' }
        ) {
            $character = [char] [Convert]::ToInt32($Code, 16)
            $message   = $null
            try {
                [PSScriptBuilderProjectNameValidator]::new(('a' + $character + 'b')).Validate()
            }
            catch {
                $message = $_.Exception.Message
            }

            $expected = "The project name 'a{0}b' is not valid: it contains '{0}' (U+{1})." -f $character, $Code
            $message | Should -MatchExactly ('^' + [regex]::Escape($expected))
        }

        It 'Should refuse <Case>' -ForEach @(
            @{ Case = 'the parent directory';        Name = '..';        Fragment = "is not valid: it ends with '.'." }
            @{ Case = 'the current directory';       Name = '.';         Fragment = "is not valid: it ends with '.'." }
            @{ Case = 'a way two levels up';         Name = '..\..\y';   Fragment = "is not valid: it contains '\' (U+005C)." }
            @{ Case = 'a rooted path';               Name = 'C:\x';      Fragment = "it contains ':' (U+003A), '\' (U+005C)." }
            @{ Case = 'several refused characters, each named once'; Name = 'a$b$c*d'; Fragment = "it contains '`$' (U+0024), '*' (U+002A)." }
            @{ Case = 'a tab, named by its code point'; Name = "a`tb";   Fragment = 'it contains U+0009.' }
            @{ Case = 'a line break';                Name = "a`nb";      Fragment = 'it contains U+000A.' }
            @{ Case = 'a control character above ASCII'; Name = ('a' + [char] 0x85 + 'b'); Fragment = 'it contains U+0085.' }
            @{ Case = 'a line separator';            Name = ('a' + [char] 0x2028 + 'b'); Fragment = 'it contains U+2028.' }
            @{ Case = 'half of a surrogate pair';    Name = ('a' + [char] 0xD840 + 'b'); Fragment = 'it contains U+D840.' }
            @{ Case = 'a space at the end';          Name = 'name ';     Fragment = 'is not valid: it ends with a space.' }
            @{ Case = 'a dot at the end';            Name = 'name.';     Fragment = "is not valid: it ends with '.'." }
            @{ Case = 'spaces only';                 Name = '   ';       Fragment = 'is not valid: it ends with a space.' }
            @{ Case = 'one character too many';      Name = ('a' * 65);  Fragment = 'is not valid: it has 65 characters.' }
            @{ Case = '33 characters outside the basic plane'; Name = ([char]::ConvertFromUtf32(0x20000) * 33); Fragment = 'is not valid: it has 66 characters.' }
            @{ Case = 'a device name';               Name = 'CON';       Fragment = "'CON' is a device name reserved by Windows" }
            @{ Case = 'a device name in lower case'; Name = 'nul';       Fragment = "'nul' is a device name reserved by Windows" }
            @{ Case = 'a device name with an extension'; Name = 'Aux.Tools'; Fragment = "'Aux' is a device name reserved by Windows" }
            @{ Case = 'a numbered device name';      Name = 'com1';      Fragment = "'com1' is a device name reserved by Windows" }
            @{ Case = 'the device name COM0';        Name = 'COM0';      Fragment = "'COM0' is a device name reserved by Windows" }
            @{ Case = 'the device name LPT0';        Name = 'lpt0';      Fragment = "'lpt0' is a device name reserved by Windows" }
            @{ Case = 'a device name with a superscript digit'; Name = ('LPT' + [char] 0xB2); Fragment = 'is a device name reserved by Windows' }
            @{ Case = 'an empty name';               Name = '';          Fragment = 'is not valid: it is empty.' }
        ) {
            $message = $null
            try {
                [PSScriptBuilderProjectNameValidator]::new($Name).Validate()
            }
            catch {
                $message = $_.Exception.Message
            }

            $message | Should -BeLikeExactly ('The project name *' + [WildcardPattern]::Escape($Fragment) + '*')
        }

        It 'Should throw an ArgumentException that names the parameter' {
            $exception = $null
            try {
                [PSScriptBuilderProjectNameValidator]::new('a/b').Validate()
            }
            catch {
                $exception = $_.Exception
            }

            $exception           | Should -BeOfType ([System.ArgumentException])
            $exception.ParamName | Should -BeExactly 'name'
        }

        It 'Should state the name, every violation and the rule in one message' {
            $message = $null
            try {
                [PSScriptBuilderProjectNameValidator]::new('a$b:c. ').Validate()
            }
            catch {
                $message = $_.Exception.Message
            }

            $expected = "The project name 'a`$b:c. ' is not valid: it contains '`$' (U+0024), ':' (U+003A); " +
                        'it ends with a space. A project name must not contain control characters, any of ' +
                        'the characters " $ ' + "'" + ' * / : < > ? [ \ ] ` | or typographic quotation marks, ' +
                        "must not end with a space or '.', has at most 64 characters and is not a device " +
                        'name reserved by Windows, such as CON or NUL.'
            # .NET appends the parameter name, differently on Windows PowerShell 5.1 and PowerShell 7
            $message | Should -MatchExactly ('^' + [regex]::Escape($expected))
        }

        It 'Should judge the letter i the same under the Turkish culture' {
            $saved = [System.Threading.Thread]::CurrentThread.CurrentCulture
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::new('tr-TR')
            try {
                $accepted = { [PSScriptBuilderProjectNameValidator]::new('Imagination i').Validate() }
                $refused  = { [PSScriptBuilderProjectNameValidator]::new('lpt1').Validate() }

                $accepted | Should -Not -Throw
                $refused  | Should -Throw -ExceptionType ([System.ArgumentException])
            }
            finally {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $saved
            }
        }
        It 'Should refuse a name that is null' {
            $validator = [PSScriptBuilderProjectNameValidator]::new($null)

            { $validator.Validate() } | Should -Throw -ExpectedMessage '*is not valid: it is empty.*'
        }
    }
}
