using namespace System
using namespace System.Collections.Generic
using namespace System.Globalization

#region Class PSScriptBuilderProjectNameValidator
<#
.SYNOPSIS
    Validates the name of a project that is to be scaffolded.
.DESCRIPTION
    The PSScriptBuilderProjectNameValidator class checks a project name against the rule for
    project names. The name becomes a directory name, part of file names and text in the
    generated scripts and in the bump configuration. The rule refuses only what does not work
    there, on Windows or on a Unix-like system: control characters, the characters
    " $ ' * / : < > ? [ \ ] ` | and the typographic quotation marks, a space or '.' at the end,
    more than 64 characters, and the device names reserved by Windows. It is the same on every
    platform, because a project moves between them.

    Every violation is collected before the name is refused (Notification pattern), so that
    one message names all of them. The class keeps the rule apart from the scaffolding request,
    which only carries data, and from the scaffolder, which creates the files.
#>
class PSScriptBuilderProjectNameValidator {
    #region Properties
    <#
    .SYNOPSIS
        The project name to validate.
    .DESCRIPTION
        The ProjectName property holds the name as it was given, unchanged.
    #>
    hidden [string] $ProjectName

    <#
    .SYNOPSIS
        The greatest length a project name may have.
    .DESCRIPTION
        The MaxLength property holds the limit as String.Length counts it, so that a character
        outside the Basic Multilingual Plane counts as two. A name of this length works with
        every accepted character on every platform; a longer one can make a derived file name
        exceed what a file system allows.
    #>
    hidden [int] $MaxLength = 64
    #endregion Properties

    #region Constructors
    <#
    .SYNOPSIS
        Initializes a new instance of the PSScriptBuilderProjectNameValidator class.
    .DESCRIPTION
        Creates a validator for the given project name. Nothing is checked here; a null or
        empty name is reported by Validate.
    .PARAMETER projectName
        The project name to validate.
    #>
    PSScriptBuilderProjectNameValidator([string] $projectName) {
        $this.ProjectName = $projectName
    }
    #endregion Constructors

    #region Methods
    <#
    .SYNOPSIS
        Throws when the project name is not valid.
    .DESCRIPTION
        The Validate method checks the project name against every part of the rule and throws an
        ArgumentException that names every violation and states the rule. It returns without a
        result for a valid name.
    #>
    [void] Validate() {
        $violations = $this.FindViolations()

        if ($violations.Count -eq 0) {
            return
        }

        $problem = "The project name '{0}' is not valid: {1}." -f $this.ProjectName, ($violations -join '; ')
        $rule    = 'A project name must not contain control characters, any of the characters ' +
                   '" $ '' * / : < > ? [ \ ] ` | or typographic quotation marks, must not end with a ' +
                   "space or '.', has at most $($this.MaxLength) characters and is not a device name " +
                   'reserved by Windows, such as CON or NUL.'
        $message = $problem + ' ' + $rule
        throw [ArgumentException]::new($message, 'name')
    }

    <#
    .SYNOPSIS
        Lists what makes the project name invalid.
    .DESCRIPTION
        The FindViolations method checks the project name against every part of the rule and
        returns one phrase for each part it breaks. The name is read code point by code point,
        so that a character outside the Basic Multilingual Plane is judged as one character;
        half of such a pair on its own is refused. A reserved device name is recognized in any
        letter case and also when an extension follows it.
    .OUTPUTS
        Returns the violations as an array of strings; an empty array for a valid name.
    #>
    hidden [string[]] FindViolations() {
        $violations = [List[string]]::new()
        $text       = $this.ProjectName

        if ([string]::IsNullOrEmpty($text)) {
            $violations.Add('it is empty')
            return $violations.ToArray()
        }

        # Break a quoted string of a generated script, the bump configuration, a path that is
        # read for wildcards, or a file name on Windows; followed by the typographic quotation
        # marks, which PowerShell reads as quotation marks
        $refusedCharacters = '"$''*/:<>?[\]`|' +
                             [char] 0x2018 + [char] 0x2019 + [char] 0x201A + [char] 0x201B +
                             [char] 0x201C + [char] 0x201D + [char] 0x201E
        $unreadable        = [UnicodeCategory]::Control,
                             [UnicodeCategory]::LineSeparator,
                             [UnicodeCategory]::ParagraphSeparator,
                             [UnicodeCategory]::Surrogate
        $described         = [List[string]]::new()

        for ($index = 0; $index -lt $text.Length; $index++) {
            # Both halves of a pair are one character
            if ([char]::IsSurrogatePair($text, $index)) {
                $index++
                continue
            }

            $character    = $text[$index]
            $category     = [char]::GetUnicodeCategory($character)
            $isUnreadable = $unreadable -contains $category
            $isRefused    = $refusedCharacters.IndexOf($character) -ge 0

            if (-not $isUnreadable -and -not $isRefused) {
                continue
            }

            # A character that cannot be read in a message is named by its code point only
            if ($isUnreadable) {
                $description = 'U+{0:X4}' -f [int] $character
            }
            else {
                $description = "'{0}' (U+{1:X4})" -f $character, [int] $character
            }

            if (-not $described.Contains($description)) {
                $described.Add($description)
            }
        }

        if ($described.Count -gt 0) {
            $violations.Add(('it contains {0}' -f ($described -join ', ')))
        }

        if ($text.EndsWith(' ', [StringComparison]::Ordinal)) {
            $violations.Add('it ends with a space')
        }

        if ($text.EndsWith('.', [StringComparison]::Ordinal)) {
            $violations.Add("it ends with '.'")
        }

        if ($text.Length -gt $this.MaxLength) {
            $violations.Add(('it has {0} characters' -f $text.Length))
        }

        # Windows reads a device name also when an extension follows it; COM0 and LPT0 are
        # device names on Windows PowerShell 5.1 only
        $devices = 'CON', 'PRN', 'AUX', 'NUL', "COM$([char] 0xB9)", "COM$([char] 0xB2)", "COM$([char] 0xB3)",
                   "LPT$([char] 0xB9)", "LPT$([char] 0xB2)", "LPT$([char] 0xB3)",
                   'COM0', 'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
                   'LPT0', 'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9'
        $stem    = $text.Split('.')[0].TrimEnd(' ')

        foreach ($device in $devices) {
            if ([string]::Equals($stem, $device, [StringComparison]::OrdinalIgnoreCase)) {
                $violations.Add(("'{0}' is a device name reserved by Windows" -f $stem))
            }
        }

        return $violations.ToArray()
    }
    #endregion Methods
}
#endregion Class PSScriptBuilderProjectNameValidator
