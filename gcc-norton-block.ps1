<#
.SYNOPSIS
    Blocks the Norton and Google Chrome offers in GIGABYTE Control Center.

.DESCRIPTION
    Command line tool with one job: hide the Norton and Google Chrome offers
    from GIGABYTE Control Center (GCC) Available Updates. There are three
    blocks: Norton via Gigabyte's OEM Gate (the default), Norton via the
    community Fake Version trick, and Google Chrome via the same Fake Version
    trick. Each can be enabled, disabled, and checked on its own, and several
    can be active at the same time.

    Norton - OEM Gate (default):
      Sets HKLM\SOFTWARE\Norton\oem-suite success = 1 (REG_DWORD) in both
      registry views. Gigabyte's own CheckNortonOemSupport() in
      MB_Update_Lib.dll suppresses the Norton offer when this equals 1.
      No phantom "installed app" entry is left behind, and Norton is also
      absent from GCC's up-to-date info list.

    Norton - Fake Version (community method):
      Sets HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Norton 360
      DisplayVersion = "99.9" (string) in both registry views. GCC then treats
      Norton as already installed at a newer version and does not offer it.
      This leaves a small phantom uninstall entry containing only that value,
      and the disable path refuses to touch a Norton 360 key that contains
      other data (a real Norton installation). Useful on older GCC versions
      that may not have the OEM gate check.

    Google Chrome - Fake Version:
      Sets DisplayVersion = "99.9" (string) under Uninstall\Google Chrome in
      both registry views, each write guarded so a real Chrome entry in that
      view is never overwritten. GCC already suppresses its Chrome offer
      whenever Chrome is installed (through Google's gcapi_dll check), so
      this only matters on machines without Chrome, where it stops GCC from
      offering the Chrome stub installer. GCC's up-to-date info list may
      still show a Google Chrome row at version 99.9, like the Norton block.

    Usage:
      gcc-norton-block                         Menu (interactive terminal) or block Norton via OEM Gate (non-interactive)
      gcc-norton-block block                   Block Norton via the OEM Gate (default)
      gcc-norton-block block -Restart          Block, then restart GCC with a fresh check
      gcc-norton-block enable <block>          Enable one block
      gcc-norton-block disable <block>         Disable one block
      gcc-norton-block unblock                 Disable all blocks
      gcc-norton-block status [block]          Show block state (no admin needed)
      gcc-norton-block restart                 Block Norton via OEM Gate, then restart GCC
      gcc-norton-block help                    Show full help

      <block> names the product and the technique:
        norton-oem    Norton via the OEM Gate (the default block)
        norton-fake   Norton via the Fake Version trick
        chrome-fake   Google Chrome via the Fake Version trick

      Shorter spellings still work: norton/oem for norton-oem, fake for
      norton-fake, chrome/google for chrome-fake.

    Run without downloading anything (opens the menu in a terminal):
      irm https://raw.githubusercontent.com/SuppliedOrange/gcc-norton-block/main/gcc-norton-block.ps1 | iex

    Run a named command the same way, without a file:
      & ([scriptblock]::Create((irm https://raw.githubusercontent.com/SuppliedOrange/gcc-norton-block/main/gcc-norton-block.ps1))) enable norton-fake

    If GCC is already running when a method is applied, it may keep showing
    the Norton row from the update list it fetched at startup, plus its saved
    copy in GCCUpdate.txt. Use -Restart (the "restart" command, or menu
    option 7) in that case: GCC is stopped, GCCUpdate.txt is moved aside to
    a timestamped .bak file, and GCC starts again and runs a fresh check.

    Neither method blocks gigabyte.com, edits the downloaded driver catalogs,
    or deletes the cached Norton installer. Legitimate driver and BIOS updates
    through GCC are unaffected. Exit codes: 0 ok, 1 gate inactive or failure,
    2 unknown command. Exit codes apply to non-interactive runs; in an
    interactive terminal the script returns instead of closing your session.

.PARAMETER Action
    Command: block/enable, unblock/disable, status/verify, restart, menu,
    or help. With no action, an interactive terminal gets the menu and a
    non-interactive run defaults to "block".

.PARAMETER SecondAction
    Optional block name after the command: norton-oem, norton-fake, chrome-fake,
    or both. Also accepts --restart. For example: gcc-norton-block enable norton-fake

.PARAMETER Method
    Which block to enable, disable, or check: OemGate (Norton OEM Gate, default
    for enable), FakeVersion (Norton Fake Version), GoogleChrome (Chrome Fake
    Version), or Both (default for disable, unblock, and status).

.PARAMETER Restart
    With enable/block: stop GCC if running, move GCCUpdate.txt aside, and
    start GCC again so it fetches a fresh update list without Norton.

.PARAMETER Undo
    Compatibility switch: same as "unblock".

.PARAMETER VerifyOnly
    Compatibility switch: same as "status".

.PARAMETER ClearCacheAndRestartGigabyteControlCenter
    Long form of -Restart, kept for compatibility with earlier versions.

.PARAMETER GigabyteControlCenterPath
    Folder containing GCC.exe. Auto-detected from the default install folder
    and the uninstall registry entries when not supplied.

.PARAMETER TranscriptPath
    Internal parameter used by the self-elevation relaunch: the elevated copy
    records its output to this log file and the original window plays it back,
    so one-shot commands never leave you hunting for a second window.

.PARAMETER ParentProcessId
    Internal parameter passed to the elevated menu session: the process ID of
    the window that launched it. A watchdog closes the menu window if that
    parent process dies first, so no orphan admin window is left behind.

.EXAMPLE
    .\gcc-norton-block.ps1

    Interactive menu in a terminal, otherwise blocks the Norton offer.

.EXAMPLE
    .\gcc-norton-block.ps1 enable norton-fake

    Blocks Norton with the Fake Version trick. The OEM Gate is left untouched,
    so both Norton techniques can be active at the same time.

.EXAMPLE
    .\gcc-norton-block.ps1 disable norton-oem

    Removes only the OEM Gate, leaving any other block untouched.

.EXAMPLE
    .\gcc-norton-block.ps1 status

    Shows all methods, both registry views, and whether the saved GCC
    update list still mentions Norton. No administrator rights needed.

.NOTES
    Requires Windows. Changing a method needs administrator rights; the script
    asks through UAC itself. Run with Windows PowerShell 5.1 or PowerShell 7+.
    Execution policy: the irm | iex loadstring form runs regardless of the
    execution policy. Launching from a file may need -ExecutionPolicy Bypass
    for that invocation, or a per-user RemoteSigned policy plus Unblock-File
    on a downloaded copy.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Position = 0)]
    [string]$Action,

    [Parameter(Position = 1)]
    [string]$SecondAction,

    [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome', 'Both')]
    [string]$Method = 'OemGate',

    [switch]$Restart,
    [switch]$Undo,
    [switch]$VerifyOnly,
    [switch]$ClearCacheAndRestartGigabyteControlCenter,
    [string]$GigabyteControlCenterPath,

    [string]$TranscriptPath,

    [int]$ParentProcessId = 0
)

$script:OemSuiteRegistryPath = 'SOFTWARE\Norton\oem-suite'
$script:OemSuiteValueName = 'success'
$script:FakeVersionRegistryPath = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Norton 360'
$script:FakeVersionValueName = 'DisplayVersion'
$script:FakeVersionValue = '99.9'
$script:GoogleChromeRegistryPath = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Google Chrome'
$script:GoogleChromeValueName = 'DisplayVersion'
$script:GoogleChromeValue = '99.9'
$script:RegistryViews = @(
    [Microsoft.Win32.RegistryView]::Registry64,
    [Microsoft.Win32.RegistryView]::Registry32
)
$script:MethodDisplayNames = @{
    OemGate      = 'Norton (OEM Gate)'
    FakeVersion  = 'Norton (Fake Version)'
    GoogleChrome = 'Google Chrome (Fake Version)'
}

# Canonical download URL, used when this script runs without a file (irm | iex)
# and re-launches itself elevated. Override for testing or mirrors.
$script:RawScriptUrl = if (-not [string]::IsNullOrWhiteSpace($env:GCC_NORTON_BLOCK_RAW_URL)) {
    $env:GCC_NORTON_BLOCK_RAW_URL
}
else {
    'https://raw.githubusercontent.com/SuppliedOrange/gcc-norton-block/main/gcc-norton-block.ps1'
}
$script:TranscriptStarted = $false

if (-not [string]::IsNullOrWhiteSpace($TranscriptPath)) {

    $previousWhatIfPreference = $WhatIfPreference
    $WhatIfPreference = $false

    try {

        Start-Transcript -LiteralPath $TranscriptPath -Force | Out-Null
        $script:TranscriptStarted = $true
    }
    catch {

        $script:TranscriptStarted = $false
    }

    $WhatIfPreference = $previousWhatIfPreference
}

<#
.SYNOPSIS
    Tests whether the current token is an elevated administrator token.
.PARAMETER None
    This function takes no parameters.
.RETURNS
    $true when running elevated, otherwise $false.
.EXAMPLE
    Test-IsAdministrator
#>
function Test-IsAdministrator {

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()

    $principal = New-Object Security.Principal.WindowsPrincipal($identity)

    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

<#
.SYNOPSIS
    Tests whether this script is running without a file (irm | iex style).
.PARAMETER None
    This function takes no parameters.
.RETURNS
    $true when $PSCommandPath is empty, otherwise $false.
.EXAMPLE
    Test-RunningWithoutFile
#>
function Test-RunningWithoutFile {

    return [string]::IsNullOrWhiteSpace($PSCommandPath)
}

<#
.SYNOPSIS
    Quotes a value as a PowerShell single-quoted literal string.
.PARAMETER Value
    Raw value to quote.
.RETURNS
    The value wrapped in single quotes, with embedded single quotes doubled.
.EXAMPLE
    ConvertTo-SingleQuotedLiteral -Value "C:\Program Files\GCC.exe"
#>
function ConvertTo-SingleQuotedLiteral {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Value
    )

    return "'" + $Value.Replace("'", "''") + "'"
}

<#
.SYNOPSIS
    Normalizes a command word: trims dashes and whitespace, lowercases it.
.PARAMETER Word
    Raw command word, for example "--restart" or "Verify".
.RETURNS
    Normalized command word, or an empty string when nothing was supplied.
.EXAMPLE
    ConvertTo-NormalizedAction -Word '--Restart'
#>
function ConvertTo-NormalizedAction {
    param(
        [string]$Word
    )

    if ([string]::IsNullOrWhiteSpace($Word)) {
        return ''
    }

    return $Word.Trim().TrimStart('-').ToLowerInvariant()
}

<#
.SYNOPSIS
    Prints short usage for an unknown command.
.PARAMETER UnknownAction
    The unrecognized command word the user typed.
.RETURNS
    Nothing.
.EXAMPLE
    Show-Usage -UnknownAction 'bogus'
#>
function Show-Usage {
    param(
        [string]$UnknownAction
    )

    if (-not [string]::IsNullOrEmpty($UnknownAction)) {
        Write-Host "Unknown command: $UnknownAction" -ForegroundColor Red
        Write-Host ''
    }

    Write-Host 'Usage:'
    Write-Host '  gcc-norton-block                          Menu, or block Norton (OEM Gate) when non-interactive'
    Write-Host '  gcc-norton-block block [-Restart]         Block Norton via the OEM Gate'
    Write-Host '  gcc-norton-block enable <block>           Enable one block'
    Write-Host '  gcc-norton-block disable <block>          Disable one block'
    Write-Host '  gcc-norton-block unblock                  Disable all blocks'
    Write-Host '  gcc-norton-block status [block]           Show block state (no admin needed)'
    Write-Host '  gcc-norton-block restart                  Block Norton (OEM Gate), then restart GCC'
    Write-Host '  gcc-norton-block help                     Show full help'
    Write-Host ''
    Write-Host 'Blocks: norton-oem, norton-fake, chrome-fake'
    Write-Host 'Shorter aliases: norton/oem (OEM Gate), fake (Norton Fake Version), chrome (Chrome Fake Version)'
    Write-Host ''
    Write-Host 'Run "Get-Help .\gcc-norton-block.ps1 -Full" for details and examples.'
}

<#
.SYNOPSIS
    Waits for an elevated process to exit by polling HasExited.
    Start-Process -Wait can hang when the elevated copy leaves a long-lived
    grandchild behind (our restart step starts GCC.exe and keeps running it),
    even after the elevated copy itself has exited. Polling the process exit
    code directly avoids waiting on the grandchild.
.PARAMETER Process
    Process object returned by Start-Process -PassThru.
.PARAMETER TimeoutMinutes
    Maximum minutes to wait before throwing. Default 10.
.RETURNS
    Nothing. Throws on timeout.
.EXAMPLE
    Wait-ForElevatedProcess -Process $elevatedProcess
#>
function Wait-ForElevatedProcess {
    param(
        [Parameter(Mandatory = $true)]
        [System.Diagnostics.Process]$Process,

        [int]$TimeoutMinutes = 10
    )

    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)

    while ((Get-Date) -lt $deadline) {

        $hasExited = $false

        try {
            $hasExited = $Process.HasExited
        }
        catch {
            $hasExited = $true
        }

        if ($hasExited) {
            return
        }

        Start-Sleep -Milliseconds 200
    }

    throw "Timed out waiting for the elevated copy (Id $($Process.Id)) to finish."
}

<#
.SYNOPSIS
    Plays back an elevated copy's transcript log in this window.
.PARAMETER LogPath
    Transcript file written by the elevated copy.
.RETURNS
    Nothing.
.EXAMPLE
    Show-TranscriptLog -LogPath 'C:\Users\black\AppData\Local\Temp\gcc-norton-block-1234.log'
#>
function Show-TranscriptLog {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LogPath
    )

    if (-not (Test-Path -LiteralPath $LogPath)) {
        return
    }

    $transcriptHeaderPattern = '^\*+$|^Windows PowerShell transcript|^Start time:|^End time:|^Username:|^RunAs User:|^Configuration Name:|^Machine:|^Host Application:|^Process ID:|^PSVersion:|^PSEdition:|^PSCompatibleVersions:|^BuildVersion:|^ClrVersion:|^WSManStackVersion:|^PSRemotingProtocolVersion:|^SerializationVersion:'

    foreach ($logLine in (Get-Content -LiteralPath $LogPath)) {

        if ($logLine -match $transcriptHeaderPattern) {
            continue
        }

        Write-Host $logLine
    }
}

<#
.SYNOPSIS
    Relaunches this script elevated for one command and replays its output here.
.PARAMETER Action
    Normalized command to run in the elevated copy.
.PARAMETER Method
    Method to pass to the elevated copy.
.PARAMETER RestartGigabyteControlCenter
    Passes -Restart to the elevated copy when set.
.PARAMETER GigabyteControlCenterPath
    Passes -GigabyteControlCenterPath to the elevated copy when supplied.
.RETURNS
    Nothing. Throws when the elevated copy exits non-zero, after replaying
    whatever output it produced.
.EXAMPLE
    Invoke-ElevatedCommand -Action 'enable' -Method 'FakeVersion'
#>
function Invoke-ElevatedCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Action,

        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome', 'Both')]
        [string]$Method = 'OemGate',

        [switch]$RestartGigabyteControlCenter,

        [string]$GigabyteControlCenterPath
    )

    $logFileName = 'gcc-norton-block-{0}-{1}.log' -f $PID, [guid]::NewGuid().ToString('N').Substring(0, 8)
    $logFilePath = Join-Path ([System.IO.Path]::GetTempPath()) $logFileName

    if (Test-RunningWithoutFile) {

        $innerCommand = (
            '$downloadedScript = [Text.Encoding]::UTF8.GetString((New-Object Net.WebClient).DownloadData(' + (ConvertTo-SingleQuotedLiteral -Value $script:RawScriptUrl) + ')).TrimStart([char]0xFEFF); ' +
            '; & ([scriptblock]::Create([string]$downloadedScript)) ' + (ConvertTo-SingleQuotedLiteral -Value $Action) +
            ' -Method ' + (ConvertTo-SingleQuotedLiteral -Value $Method) +
            ' -TranscriptPath ' + (ConvertTo-SingleQuotedLiteral -Value $logFilePath)
        )

        if ($RestartGigabyteControlCenter) {
            $innerCommand += ' -Restart'
        }

        if (-not [string]::IsNullOrWhiteSpace($GigabyteControlCenterPath)) {
            $innerCommand += ' -GigabyteControlCenterPath ' + (ConvertTo-SingleQuotedLiteral -Value $GigabyteControlCenterPath)
        }

        if ($WhatIfPreference) {
            $innerCommand += ' -WhatIf'
        }

        $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($innerCommand))

        $argumentList = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-EncodedCommand', $encodedCommand
        )
    }
    else {

        $argumentList = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-File', "`"$PSCommandPath`""
        )

        if (-not [string]::IsNullOrEmpty($Action)) {
            $argumentList += "`"$Action`""
            $argumentList += '-Method'
            $argumentList += "`"$Method`""
        }

        $argumentList += '-TranscriptPath'
        $argumentList += "`"$logFilePath`""

        if ($RestartGigabyteControlCenter) {
            $argumentList += '-Restart'
        }

        if (-not [string]::IsNullOrWhiteSpace($GigabyteControlCenterPath)) {
            $argumentList += '-GigabyteControlCenterPath'
            $argumentList += "`"$GigabyteControlCenterPath`""
        }

        if ($WhatIfPreference) {
            $argumentList += '-WhatIf'
        }
    }

    Write-Host 'Administrator rights are required for this change. Confirm the UAC prompt...' -ForegroundColor Yellow

    $elevatedProcess = Start-Process -FilePath 'powershell.exe' -ArgumentList $argumentList -Verb RunAs -PassThru
    Wait-ForElevatedProcess -Process $elevatedProcess

    try {

        Show-TranscriptLog -LogPath $logFilePath
    }
    finally {

        if (Test-Path -LiteralPath $logFilePath) {
            [System.IO.File]::Delete($logFilePath)
        }
    }

    $elevatedExitCode = $null

    try {
        $elevatedExitCode = $elevatedProcess.ExitCode
    }
    catch {
        $elevatedExitCode = $null
    }

    if ($null -ne $elevatedExitCode -and $elevatedExitCode -ne 0) {
        throw "The elevated copy exited with code $elevatedExitCode."
    }
}

<#
.SYNOPSIS
    Opens the whole interactive menu in one administrator window.
.PARAMETER GigabyteControlCenterPath
    Passes -GigabyteControlCenterPath to the elevated menu when supplied.
.RETURNS
    Nothing. The administrator menu window runs until the user exits it.
.EXAMPLE
    Invoke-ElevatedMenuSession
#>
function Invoke-ElevatedMenuSession {
    param(
        [string]$GigabyteControlCenterPath
    )

    if (Test-RunningWithoutFile) {

        $innerCommand = (
            '$downloadedScript = [Text.Encoding]::UTF8.GetString((New-Object Net.WebClient).DownloadData(' + (ConvertTo-SingleQuotedLiteral -Value $script:RawScriptUrl) + ')).TrimStart([char]0xFEFF); ' +
            '; & ([scriptblock]::Create([string]$downloadedScript)) menu'
        )

        $innerCommand += ' -ParentProcessId ' + $PID

        if (-not [string]::IsNullOrWhiteSpace($GigabyteControlCenterPath)) {
            $innerCommand += ' -GigabyteControlCenterPath ' + (ConvertTo-SingleQuotedLiteral -Value $GigabyteControlCenterPath)
        }

        $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($innerCommand))

        $argumentList = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-EncodedCommand', $encodedCommand
        )
    }
    else {

        $argumentList = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-File', "`"$PSCommandPath`"",
            '"menu"'
        )

        $argumentList += '-ParentProcessId'
        $argumentList += "$PID"

        if (-not [string]::IsNullOrWhiteSpace($GigabyteControlCenterPath)) {
            $argumentList += '-GigabyteControlCenterPath'
            $argumentList += "`"$GigabyteControlCenterPath`""
        }
    }

    Write-Host 'Opening the menu in an administrator window. One UAC prompt, then use'
    Write-Host 'that window. This terminal waits here until you close the menu with [0] Exit.'
    Write-Host 'Administrator rights are required. Confirm the UAC prompt...' -ForegroundColor Yellow

    $elevatedMenuProcess = Start-Process -FilePath 'powershell.exe' -ArgumentList $argumentList -Verb RunAs -PassThru
    Wait-ForElevatedProcess -Process $elevatedMenuProcess

    Write-Host 'Administrator menu closed.'
}

<#
.SYNOPSIS
    Starts a hidden watchdog that closes this process if the parent dies.
    The watchdog is a detached, hidden powershell process that polls both
    processes every 500 ms: if the parent (the terminal window that launched
    the elevated menu) disappears first, it stops this menu process so no
    orphan administrator window is left behind. If this menu process exits
    first, the watchdog exits itself. It needs no cleanup from the menu.
.PARAMETER ParentProcessId
    Process ID of the window that launched the elevated menu.
.RETURNS
    Nothing. Best effort only: failures are swallowed so the menu still runs.
.EXAMPLE
    Start-ParentWatchdog -ParentProcessId 1234
#>
function Start-ParentWatchdog {
    param(
        [Parameter(Mandatory = $true)]
        [int]$ParentProcessId
    )

    if ($ParentProcessId -le 0 -or $ParentProcessId -eq $PID) {
        return
    }

    try {

        $watchdogScript = (
            '$parentProcessId = ' + $ParentProcessId +
            '; $watchedProcessId = ' + $PID +
            '; while ($true) { Start-Sleep -Milliseconds 500; ' +
            'if ($null -eq (Get-Process -Id $parentProcessId -ErrorAction SilentlyContinue)) { Stop-Process -Id $watchedProcessId -Force -ErrorAction SilentlyContinue; break }; ' +
            'if ($null -eq (Get-Process -Id $watchedProcessId -ErrorAction SilentlyContinue)) { break } }'
        )

        $encodedWatchdogCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($watchdogScript))

        $null = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-EncodedCommand', $encodedWatchdogCommand) -WindowStyle Hidden -PassThru
    }
    catch {

        $null = $true
    }
}

<#
.SYNOPSIS
    Asks, when GCC is running, whether to restart it so the change takes effect.
.PARAMETER None
    This function takes no parameters.
.RETURNS
    $true when GCC is running, the console is interactive, and the user did
    not decline. $false otherwise, including non-interactive runs.
.EXAMPLE
    Confirm-RestartGigabyteControlCenterExplicitly
#>
function Confirm-RestartGigabyteControlCenterExplicitly {

    if ($null -eq (Get-Process -Name 'GCC' -ErrorAction SilentlyContinue)) {
        return $false
    }

    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
        return $false
    }

    Write-Host ''
    Write-Host 'GIGABYTE Control Center is running. It may keep showing the update list'
    Write-Host 'it fetched when it started, so this change may not be visible in it yet.'
    Write-Host 'Restart it now so the change takes effect? [Y/n]'

    $answer = Read-Host 'Restart GIGABYTE Control Center'

    return ($answer -notmatch '^\s*(n|no)\s*$')
}

<#
.SYNOPSIS
    Opens a registry subkey for reading in one view.
.PARAMETER RegistryView
    Registry view to open, Registry64 or Registry32.
.PARAMETER RegistryPath
    Subkey path under HKEY_LOCAL_MACHINE.
.RETURNS
    The opened RegistryKey, or $null when the subkey does not exist.
    Caller is responsible for disposing the returned key.
.EXAMPLE
    $key = Open-RegistrySubKey -RegistryView Registry64 -RegistryPath 'SOFTWARE\Norton\oem-suite'
#>
function Open-RegistrySubKey {
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView,

        [Parameter(Mandatory = $true)]
        [string]$RegistryPath
    )

    $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $RegistryView)

    try {

        return $baseKey.OpenSubKey($RegistryPath, $false)
    }
    finally {

        $baseKey.Dispose()
    }
}

<#
.SYNOPSIS
    Reads the OEM Gate state from one registry view.
.PARAMETER RegistryView
    Registry view to read, Registry64 or Registry32.
.RETURNS
    PSCustomObject with View, Exists, Value, ValueKind, and IsActive.
    IsActive is $true only for an integer value equal to 1, matching the
    vendor cast (int)GetValue("success", "0") == 1.
.EXAMPLE
    Get-OemGateState -RegistryView Registry64
#>
function Get-OemGateState {
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $state = [pscustomobject]@{
        View      = $RegistryView.ToString()
        Exists    = $false
        Value     = $null
        ValueKind = $null
        IsActive  = $false
    }

    $oemSuiteKey = Open-RegistrySubKey -RegistryView $RegistryView -RegistryPath $script:OemSuiteRegistryPath

    if ($null -ne $oemSuiteKey) {

        try {

            $state.Exists = $true

            if ($oemSuiteKey.GetValueNames() -contains $script:OemSuiteValueName) {

                $state.Value = $oemSuiteKey.GetValue($script:OemSuiteValueName)
                $state.ValueKind = $oemSuiteKey.GetValueKind($script:OemSuiteValueName).ToString()
                $state.IsActive = ($state.Value -is [int] -and $state.Value -eq 1)
            }
        }
        finally {

            $oemSuiteKey.Dispose()
        }
    }

    return $state
}

<#
.SYNOPSIS
    Writes success = 1 (REG_DWORD) into the OEM key in one registry view.
.PARAMETER RegistryView
    Registry view to write, Registry64 or Registry32.
.RETURNS
    Nothing.
.EXAMPLE
    Set-OemGateForView -RegistryView Registry64
#>
function Set-OemGateForView {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $targetDescription = "HKLM ($RegistryView)\$script:OemSuiteRegistryPath\$script:OemSuiteValueName = 1 (REG_DWORD)"

    if ($PSCmdlet.ShouldProcess($targetDescription, 'Set OEM Gate')) {

        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $RegistryView)

        try {

            $oemSuiteKey = $baseKey.CreateSubKey($script:OemSuiteRegistryPath, $true)

            try {

                $oemSuiteKey.SetValue($script:OemSuiteValueName, 1, [Microsoft.Win32.RegistryValueKind]::Dword)
            }
            finally {

                $oemSuiteKey.Dispose()
            }
        }
        finally {

            $baseKey.Dispose()
        }

        Write-Host "Set $targetDescription"
    }
}

<#
.SYNOPSIS
    Deletes the OEM key from one registry view.
.PARAMETER RegistryView
    Registry view to write, Registry64 or Registry32.
.RETURNS
    Nothing.
.EXAMPLE
    Remove-OemGateForView -RegistryView Registry32
#>
function Remove-OemGateForView {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $targetDescription = "HKLM ($RegistryView)\$script:OemSuiteRegistryPath"

    if ($PSCmdlet.ShouldProcess($targetDescription, 'Remove OEM Gate')) {

        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $RegistryView)

        try {

            $existingKey = $baseKey.OpenSubKey($script:OemSuiteRegistryPath, $false)

            if ($null -ne $existingKey) {

                $existingKey.Dispose()
                $baseKey.DeleteSubKeyTree($script:OemSuiteRegistryPath, $false)
                Write-Host "Removed $targetDescription"
            }
            else {

                Write-Host "Already absent: $targetDescription"
            }
        }
        finally {

            $baseKey.Dispose()
        }
    }
}

<#
.SYNOPSIS
    Reads the Fake Version state from one registry view.
.PARAMETER RegistryView
    Registry view to read, Registry64 or Registry32.
.RETURNS
    PSCustomObject with View, Exists, Value, ValueKind, ValueNames, IsActive.
    IsActive is $true only for the exact string "99.9", which is the value
    this tool writes.
.EXAMPLE
    Get-FakeVersionState -RegistryView Registry32
#>
function Get-FakeVersionState {
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $state = [pscustomobject]@{
        View       = $RegistryView.ToString()
        Exists     = $false
        Value      = $null
        ValueKind  = $null
        ValueNames = @()
        IsActive   = $false
    }

    $fakeVersionKey = Open-RegistrySubKey -RegistryView $RegistryView -RegistryPath $script:FakeVersionRegistryPath

    if ($null -ne $fakeVersionKey) {

        try {

            $state.Exists = $true
            $state.ValueNames = @($fakeVersionKey.GetValueNames())

            if ($state.ValueNames -contains $script:FakeVersionValueName) {

                $state.Value = $fakeVersionKey.GetValue($script:FakeVersionValueName)
                $state.ValueKind = $fakeVersionKey.GetValueKind($script:FakeVersionValueName).ToString()
                $state.IsActive = ($state.Value -is [string] -and $state.Value -eq $script:FakeVersionValue)
            }
        }
        finally {

            $fakeVersionKey.Dispose()
        }
    }

    return $state
}

<#
.SYNOPSIS
    Writes DisplayVersion = "99.9" into the fake Norton 360 key in one view.
.PARAMETER RegistryView
    Registry view to write, Registry64 or Registry32.
.RETURNS
    $true when the value was written, $false when skipped to protect a real
    Norton installation entry (a key that already has a DisplayName).
.EXAMPLE
    Set-FakeVersionForView -RegistryView Registry64
#>
function Set-FakeVersionForView {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $targetDescription = "HKLM ($RegistryView)\$script:FakeVersionRegistryPath\$script:FakeVersionValueName = `"$script:FakeVersionValue`" (REG_SZ)"

    $existingState = Get-FakeVersionState -RegistryView $RegistryView

    if ($existingState.Exists -and $existingState.ValueNames -contains 'DisplayName') {

        Write-Warning "Skipped ($RegistryView): the Norton 360 uninstall key already has a DisplayName, so it looks like a real Norton installation. Left untouched."
        return $false
    }

    if ($PSCmdlet.ShouldProcess($targetDescription, 'Set Fake Version')) {

        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $RegistryView)

        try {

            $fakeVersionKey = $baseKey.CreateSubKey($script:FakeVersionRegistryPath, $true)

            try {

                $fakeVersionKey.SetValue($script:FakeVersionValueName, $script:FakeVersionValue, [Microsoft.Win32.RegistryValueKind]::String)
            }
            finally {

                $fakeVersionKey.Dispose()
            }
        }
        finally {

            $baseKey.Dispose()
        }

        Write-Host "Set $targetDescription"
        return $true
    }

    return $false
}

<#
.SYNOPSIS
    Removes the fake Norton 360 key from one registry view, when it is ours.
.PARAMETER RegistryView
    Registry view to write, Registry64 or Registry32.
.RETURNS
    $true when the key was deleted, $false when absent or left untouched
    because it contains data beyond our single DisplayVersion = "99.9" value.
.EXAMPLE
    Remove-FakeVersionForView -RegistryView Registry32
#>
function Remove-FakeVersionForView {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $targetDescription = "HKLM ($RegistryView)\$script:FakeVersionRegistryPath"
    $existingState = Get-FakeVersionState -RegistryView $RegistryView

    if (-not $existingState.Exists) {

        Write-Host "Already absent: $targetDescription"
        return $false
    }

    $isOnlyOurValue = (
        $existingState.ValueNames.Count -eq 1 -and
        $existingState.ValueNames -contains $script:FakeVersionValueName -and
        $existingState.Value -eq $script:FakeVersionValue
    )

    if (-not $isOnlyOurValue) {

        Write-Warning "Left untouched ($RegistryView): the Norton 360 key contains other data, so it is not only the fake entry this tool created."
        return $false
    }

    if ($PSCmdlet.ShouldProcess($targetDescription, 'Remove Fake Version')) {

        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $RegistryView)

        try {

            $baseKey.DeleteSubKeyTree($script:FakeVersionRegistryPath, $false)
            Write-Host "Removed $targetDescription"
            return $true
        }
        finally {

            $baseKey.Dispose()
        }
    }

    return $false
}

<#
.SYNOPSIS
    Reads the Google Chrome block state in one registry view.
.PARAMETER RegistryView
    Registry view to read, Registry64 or Registry32.
.RETURNS
    PSCustomObject with View, Exists, Value, ValueKind, ValueNames, IsActive.
    IsActive is $true only when DisplayVersion is the string "99.9" and the
    key has no DisplayName value, which distinguishes our fake entry from a
    real Chrome installation entry in that view.
.EXAMPLE
    Get-GoogleChromeState
#>
function Get-GoogleChromeState {
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $state = [pscustomobject]@{
        View       = $RegistryView.ToString()
        Exists     = $false
        Value      = $null
        ValueKind  = $null
        ValueNames = @()
        IsActive   = $false
    }

    $googleChromeKey = Open-RegistrySubKey -RegistryView $RegistryView -RegistryPath $script:GoogleChromeRegistryPath

    if ($null -ne $googleChromeKey) {

        try {

            $state.Exists = $true
            $state.ValueNames = @($googleChromeKey.GetValueNames())

            if ($state.ValueNames -contains $script:GoogleChromeValueName) {

                $state.Value = $googleChromeKey.GetValue($script:GoogleChromeValueName)
                $state.ValueKind = $googleChromeKey.GetValueKind($script:GoogleChromeValueName).ToString()
                $state.IsActive = (
                    $state.Value -is [string] -and
                    $state.Value -eq $script:GoogleChromeValue -and
                    $state.ValueNames -notcontains 'DisplayName'
                )
            }
        }
        finally {

            $googleChromeKey.Dispose()
        }
    }

    return $state
}

<#
.SYNOPSIS
    Writes the fake Google Chrome DisplayVersion in one registry view.
    Empirically, GCC's managed layer reads the WOW (Registry32) view for
    DriverID 5733 in the shipped build, even though its catalog entry
    declares Registry64, so this tool writes both views, each guarded the
    same way: the write only happens when that view's key is absent, or
    already contains nothing but our own DisplayVersion value. Any
    pre-existing real entry in a view is left untouched. When Chrome is
    installed, GCC already suppresses the offer itself through gcapi_dll,
    so this entry is inert there.
.PARAMETER RegistryView
    Registry view to write, Registry64 or Registry32.
.RETURNS
    $true when the value was written, $false when skipped to protect an
    existing entry in that view.
.EXAMPLE
    Set-GoogleChromeForView -RegistryView Registry64
#>
function Set-GoogleChromeForView {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $targetDescription = "HKLM ($RegistryView)\$script:GoogleChromeRegistryPath\$script:GoogleChromeValueName = `"$script:GoogleChromeValue`" (REG_SZ)"
    $existingState = Get-GoogleChromeState -RegistryView $RegistryView

    if ($existingState.Exists) {

        if ($existingState.ValueNames -contains 'DisplayName') {

            Write-Warning "Skipped: the Google Chrome uninstall key already has a DisplayName in the $RegistryView view, so it looks like a real Chrome installation entry. Left untouched."
            return $false
        }

        if ($existingState.ValueNames.Count -gt 1 -or ($existingState.ValueNames.Count -eq 1 -and $existingState.ValueNames[0] -ne $script:GoogleChromeValueName)) {

            Write-Warning "Skipped: the Google Chrome uninstall key in the $RegistryView view already contains other values. Left untouched."
            return $false
        }

        if ($existingState.ValueNames.Count -eq 1 -and $existingState.Value -ne $script:GoogleChromeValue) {

            Write-Warning "Skipped: the Google Chrome uninstall key in the $RegistryView view already has DisplayVersion '$($existingState.Value)'. Left untouched."
            return $false
        }
    }

    if ($PSCmdlet.ShouldProcess($targetDescription, 'Set Google Chrome block')) {

        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $RegistryView)

        try {

            $googleChromeKey = $baseKey.CreateSubKey($script:GoogleChromeRegistryPath, $true)

            try {

                $googleChromeKey.SetValue($script:GoogleChromeValueName, $script:GoogleChromeValue, [Microsoft.Win32.RegistryValueKind]::String)
            }
            finally {

                $googleChromeKey.Dispose()
            }
        }
        finally {

            $baseKey.Dispose()
        }

        Write-Host "Set $targetDescription"
        return $true
    }

    return $false
}

<#
.SYNOPSIS
    Removes the fake Google Chrome key from one registry view, when it is ours.
.PARAMETER RegistryView
    Registry view to write, Registry64 or Registry32.
.RETURNS
    $true when the key was deleted, $false when absent or left untouched
    because it contains data beyond our single DisplayVersion = "99.9" value.
.EXAMPLE
    Remove-GoogleChromeForView -RegistryView Registry32
#>
function Remove-GoogleChromeForView {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [Microsoft.Win32.RegistryView]$RegistryView
    )

    $targetDescription = "HKLM ($RegistryView)\$script:GoogleChromeRegistryPath"
    $existingState = Get-GoogleChromeState -RegistryView $RegistryView

    if (-not $existingState.Exists) {

        Write-Host "Already absent: $targetDescription"
        return $false
    }

    $isOnlyOurValue = (
        $existingState.ValueNames.Count -eq 1 -and
        $existingState.ValueNames -contains $script:GoogleChromeValueName -and
        $existingState.Value -eq $script:GoogleChromeValue
    )

    if (-not $isOnlyOurValue) {

        Write-Warning "Left untouched: the Google Chrome uninstall key in the $RegistryView view contains other data, so it is not only the fake entry this tool created."
        return $false
    }

    if ($PSCmdlet.ShouldProcess($targetDescription, 'Remove Google Chrome block')) {

        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $RegistryView)

        try {

            $baseKey.DeleteSubKeyTree($script:GoogleChromeRegistryPath, $false)
            Write-Host "Removed $targetDescription"
            return $true
        }
        finally {

            $baseKey.Dispose()
        }
    }

    return $false
}

<#
.SYNOPSIS
    Reads the state of one method in both registry views.
.PARAMETER MethodName
    OemGate, FakeVersion, or GoogleChrome.
.RETURNS
    Array of per-view state objects, Registry64 first.
.EXAMPLE
    Get-MethodState -MethodName 'OemGate'
#>
function Get-MethodState {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome')]
        [string]$MethodName
    )

    $states = @()

    foreach ($registryView in $script:RegistryViews) {

        if ($MethodName -eq 'OemGate') {
            $states += Get-OemGateState -RegistryView $registryView
        }
        elseif ($MethodName -eq 'GoogleChrome') {
            $states += Get-GoogleChromeState -RegistryView $registryView
        }
        else {
            $states += Get-FakeVersionState -RegistryView $registryView
        }
    }

    return $states
}

<#
.SYNOPSIS
    Tests whether a method is active. OEM Gate and Fake Version require
    every view active. Google Chrome requires at least one view active,
    because on a machine with Chrome installed the real entry occupies the
    Registry32 view and the fake entry only exists in Registry64, while
    GCC's already-suppressing gcapi check covers the installed case.
.PARAMETER MethodName
    OemGate, FakeVersion, or GoogleChrome.
.RETURNS
    $true when the method meets its active definition, otherwise $false.
.EXAMPLE
    Test-MethodActive -MethodName 'FakeVersion'
#>
function Test-MethodActive {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome')]
        [string]$MethodName
    )

    if ($MethodName -eq 'GoogleChrome') {

        foreach ($methodState in (Get-MethodState -MethodName $MethodName)) {

            if ($methodState.IsActive) {
                return $true
            }
        }

        return $false
    }

    foreach ($methodState in (Get-MethodState -MethodName $MethodName)) {

        if (-not $methodState.IsActive) {
            return $false
        }
    }

    return $true
}

<#
.SYNOPSIS
    Lists the concrete methods covered by a method selection.
.PARAMETER MethodName
    OemGate, FakeVersion, or Both.
.RETURNS
    Array of concrete method names.
.EXAMPLE
    Expand-MethodSelection -MethodName 'Both'
#>
function Expand-MethodSelection {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome', 'Both')]
        [string]$MethodName
    )

    if ($MethodName -eq 'Both') {
        return @('OemGate', 'FakeVersion', 'GoogleChrome')
    }

    return @($MethodName)
}

<#
.SYNOPSIS
    Enables exactly one concrete method in both registry views.
.PARAMETER MethodName
    OemGate, FakeVersion, or GoogleChrome.
.RETURNS
    Nothing.
.EXAMPLE
    Enable-SingleGateMethod -MethodName 'OemGate'
#>
function Enable-SingleGateMethod {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome')]
        [string]$MethodName
    )

    Write-Host ''
    Write-Host "Enabling $($script:MethodDisplayNames[$MethodName])..."

    foreach ($registryView in $script:RegistryViews) {

        if ($MethodName -eq 'OemGate') {
            Set-OemGateForView -RegistryView $registryView
        }
        elseif ($MethodName -eq 'GoogleChrome') {
            $null = Set-GoogleChromeForView -RegistryView $registryView
        }
        else {
            $null = Set-FakeVersionForView -RegistryView $registryView
        }
    }
}

<#
.SYNOPSIS
    Disables exactly one concrete method in both registry views.
.PARAMETER MethodName
    OemGate, FakeVersion, or GoogleChrome.
.RETURNS
    Nothing.
.EXAMPLE
    Disable-SingleGateMethod -MethodName 'FakeVersion'
#>
function Disable-SingleGateMethod {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome')]
        [string]$MethodName
    )

    Write-Host ''
    Write-Host "Disabling $($script:MethodDisplayNames[$MethodName])..."

    foreach ($registryView in $script:RegistryViews) {

        if ($MethodName -eq 'OemGate') {
            Remove-OemGateForView -RegistryView $registryView
        }
        elseif ($MethodName -eq 'GoogleChrome') {
            $null = Remove-GoogleChromeForView -RegistryView $registryView
        }
        else {
            $null = Remove-FakeVersionForView -RegistryView $registryView
        }
    }
}

<#
.SYNOPSIS
    Describes which offers a method selection blocks, for user-facing messages.
.PARAMETER MethodName
    OemGate, FakeVersion, GoogleChrome, or Both.
.RETURNS
    A sentence subject such as "The Norton offer".
.EXAMPLE
    Get-BlockedOfferDescription -MethodName 'GoogleChrome'
#>
function Get-BlockedOfferDescription {

    param(
        [string]$MethodName
    )

    $concreteMethodNames = @(Expand-MethodSelection -MethodName $MethodName)

    $mentionsNorton = $concreteMethodNames -contains 'OemGate' -or $concreteMethodNames -contains 'FakeVersion'
    $mentionsGoogleChrome = $concreteMethodNames -contains 'GoogleChrome'

    if ($mentionsNorton -and $mentionsGoogleChrome) {

        return 'The Norton and Google Chrome offers'
    }

    if ($mentionsGoogleChrome) {

        return 'The Google Chrome offer'
    }

    return 'The Norton offer'
}

<#
.SYNOPSIS
    Enables a method selection in both registry views. Methods are
    independent: enabling one method never touches the other, so several
    methods can be active at the same time if the user enables them.
.PARAMETER MethodName
    OemGate, FakeVersion, GoogleChrome, or Both.
.RETURNS
    Nothing.
.EXAMPLE
    Enable-GateMethod -MethodName 'OemGate'
#>
function Enable-GateMethod {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome', 'Both')]
        [string]$MethodName
    )

    foreach ($concreteMethodName in (Expand-MethodSelection -MethodName $MethodName)) {
        Enable-SingleGateMethod -MethodName $concreteMethodName
    }
}

<#
.SYNOPSIS
    Disables one method selection in both registry views.
.PARAMETER MethodName
    OemGate, FakeVersion, GoogleChrome, or Both. Both disables every method.
.RETURNS
    Nothing.
.EXAMPLE
    Disable-GateMethod -MethodName 'OemGate'
#>
function Disable-GateMethod {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome', 'Both')]
        [string]$MethodName
    )

    foreach ($concreteMethodName in (Expand-MethodSelection -MethodName $MethodName)) {
        Disable-SingleGateMethod -MethodName $concreteMethodName
    }
}

<#
.SYNOPSIS
    Prints per-method, per-view state plus the saved-list Norton check.
.PARAMETER MethodName
    OemGate, FakeVersion, or Both. Both shows every method.
.PARAMETER InstallPath
    Folder containing GCC.exe and GCCUpdate.txt, for the saved-list check.
.RETURNS
    $true when every requested method is active in both views.
.EXAMPLE
    Show-MethodStatus -MethodName 'Both' -InstallPath 'C:\Program Files\GIGABYTE\Control Center'
#>
function Show-MethodStatus {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome', 'Both')]
        [string]$MethodName,

        [Parameter(Mandatory = $true)]
        [string]$InstallPath
    )

    $allMethodsActive = $true

    foreach ($concreteMethodName in (Expand-MethodSelection -MethodName $MethodName)) {

        $displayName = $script:MethodDisplayNames[$concreteMethodName]
        $methodIsActive = ($concreteMethodName -ne 'GoogleChrome')

        Write-Host ''
        Write-Host "$displayName :"

        foreach ($methodState in (Get-MethodState -MethodName $concreteMethodName)) {

            if ($concreteMethodName -eq 'GoogleChrome') {

                if ($methodState.IsActive) {
                    $methodIsActive = $true
                }
            }
            elseif (-not $methodState.IsActive) {
                $methodIsActive = $false
            }

            $displayValue = if ($null -eq $methodState.Value) { '<missing>' } else { $methodState.Value }
            $displayKind = if ($null -eq $methodState.ValueKind) { '<missing>' } else { $methodState.ValueKind }

            Write-Host ("  View {0}: exists={1} value={2} ({3}) active={4}" -f $methodState.View, $methodState.Exists, $displayValue, $displayKind, $methodState.IsActive)
        }

        if ($methodIsActive) {

            if ($concreteMethodName -eq 'GoogleChrome') {
                Write-Host "  => $displayName is ACTIVE (fake entry present)." -ForegroundColor Green
            }
            else {
                Write-Host "  => $displayName is ACTIVE in both views." -ForegroundColor Green
            }
        }
        else {

            $allMethodsActive = $false

            if ($concreteMethodName -eq 'GoogleChrome') {
                Write-Host "  => $displayName is NOT active." -ForegroundColor Yellow
            }
            else {
                Write-Host "  => $displayName is NOT active in both views." -ForegroundColor Yellow
            }
        }
    }

    $cacheFilePath = Join-Path $InstallPath 'GCCUpdate.txt'

    if (Test-Path -LiteralPath $cacheFilePath) {

        $cacheMentionsNorton = Select-String -LiteralPath $cacheFilePath -Pattern 'Norton' -Quiet
        Write-Host ''
        Write-Host "Saved GCCUpdate.txt still mentions Norton: $cacheMentionsNorton"

        if ($cacheMentionsNorton -and $allMethodsActive) {
            Write-Host 'The saved list is stale (from before the block was applied). Run: gcc-norton-block restart' -ForegroundColor Yellow
        }
    }
    else {

        Write-Host ''
        Write-Host 'Saved GCCUpdate.txt not found.'
    }

    return $allMethodsActive
}

<#
.SYNOPSIS
    Finds the folder containing GCC.exe.
.PARAMETER OverridePath
    Folder supplied by the user with -GigabyteControlCenterPath.
.RETURNS
    Full path of the GIGABYTE Control Center folder.
.EXAMPLE
    Find-GigabyteControlCenterPath
#>
function Find-GigabyteControlCenterPath {
    param(
        [string]$OverridePath
    )

    if (-not [string]::IsNullOrWhiteSpace($OverridePath)) {
        return $OverridePath
    }

    $defaultPath = Join-Path ${env:ProgramFiles} 'GIGABYTE\Control Center'

    if (Test-Path -LiteralPath (Join-Path $defaultPath 'GCC.exe')) {
        return $defaultPath
    }

    $uninstallKeyPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    foreach ($uninstallKeyPath in $uninstallKeyPaths) {

        $uninstallEntry = Get-ItemProperty -Path $uninstallKeyPath -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -eq 'GIGABYTE Control Center' } |
            Select-Object -First 1

        if ($null -ne $uninstallEntry -and -not [string]::IsNullOrWhiteSpace($uninstallEntry.InstallLocation)) {

            $candidatePath = $uninstallEntry.InstallLocation.TrimEnd('\')

            if (Test-Path -LiteralPath (Join-Path $candidatePath 'GCC.exe')) {
                return $candidatePath
            }
        }
    }

    return $defaultPath
}

<#
.SYNOPSIS
    Stops GIGABYTE Control Center and moves its saved update list aside.
.PARAMETER InstallPath
    Folder containing GCC.exe and GCCUpdate.txt.
.RETURNS
    Nothing.
.EXAMPLE
    Clear-GigabyteControlCenterUpdateCache -InstallPath 'C:\Program Files\GIGABYTE\Control Center'
#>
function Clear-GigabyteControlCenterUpdateCache {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$InstallPath
    )

    $runningProcesses = @(Get-Process -Name 'GCC' -ErrorAction SilentlyContinue)

    foreach ($runningProcess in $runningProcesses) {

        $stopDescription = "GCC.exe (Id $($runningProcess.Id))"

        if ($PSCmdlet.ShouldProcess($stopDescription, 'Stop GIGABYTE Control Center')) {

            Stop-Process -Id $runningProcess.Id -Force
            Write-Host "Stopped $stopDescription"
        }
    }

    if ($runningProcesses.Count -gt 0) {

        $deadline = (Get-Date).AddSeconds(15)

        while ((Get-Date) -lt $deadline -and $null -ne (Get-Process -Name 'GCC' -ErrorAction SilentlyContinue)) {

            Start-Sleep -Seconds 1
        }
    }

    $cacheFilePath = Join-Path $InstallPath 'GCCUpdate.txt'
    $backupFilePath = Join-Path $InstallPath ("GCCUpdate.txt.bak-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))

    if (Test-Path -LiteralPath $cacheFilePath) {

        if ($PSCmdlet.ShouldProcess($cacheFilePath, "Move saved update list to $backupFilePath")) {

            Move-Item -LiteralPath $cacheFilePath -Destination $backupFilePath
            Write-Host "Moved saved update list to $backupFilePath"
        }
    }
    else {

        Write-Host "No saved update list found at $cacheFilePath"
    }
}

<#
.SYNOPSIS
    Stops GCC, clears its saved list, and starts it again.
.PARAMETER InstallPath
    Folder containing GCC.exe.
.RETURNS
    Nothing.
.EXAMPLE
    Restart-GigabyteControlCenter -InstallPath 'C:\Program Files\GIGABYTE\Control Center'
#>
function Restart-GigabyteControlCenter {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$InstallPath
    )

    Clear-GigabyteControlCenterUpdateCache -InstallPath $InstallPath

    $gccExecutablePath = Join-Path $InstallPath 'GCC.exe'

    if (Test-Path -LiteralPath $gccExecutablePath) {

        if ($PSCmdlet.ShouldProcess($gccExecutablePath, 'Start GIGABYTE Control Center')) {

            Start-Process -FilePath $gccExecutablePath -WorkingDirectory $InstallPath
            Write-Host "Started $gccExecutablePath"
            Write-Host 'GCC will run a fresh update check.'
        }
    }
    else {

        Write-Warning "GCC.exe not found at $gccExecutablePath. Start GIGABYTE Control Center manually."
    }
}

<#
.SYNOPSIS
    Runs one gate change from the interactive menu, elevating when needed.
.PARAMETER MenuAction
    enable, disable, or restart-only.
.PARAMETER MethodName
    OemGate, FakeVersion, or Both.
.PARAMETER InstallPath
    Folder containing GCC.exe.
.RETURNS
    Nothing. Errors are shown and swallowed so the menu can continue.
.EXAMPLE
    Invoke-MenuGateAction -MenuAction 'enable' -MethodName 'OemGate' -InstallPath 'C:\Program Files\GIGABYTE\Control Center'
#>
function Invoke-MenuGateAction {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('enable', 'disable', 'restart-only')]
        [string]$MenuAction,

        [Parameter(Mandatory = $true)]
        [ValidateSet('OemGate', 'FakeVersion', 'GoogleChrome', 'Both')]
        [string]$MethodName,

        [Parameter(Mandatory = $true)]
        [string]$InstallPath
    )

    try {

        $restartGigabyteControlCenter = $false

        if ($MenuAction -eq 'restart-only') {
            $restartGigabyteControlCenter = $true
        }
        elseif ($null -ne (Get-Process -Name 'GCC' -ErrorAction SilentlyContinue)) {
            $restartGigabyteControlCenter = Confirm-RestartGigabyteControlCenterExplicitly
        }

        if (Test-IsAdministrator) {

            if ($MenuAction -eq 'enable') {
                Enable-GateMethod -MethodName $MethodName
            }
            elseif ($MenuAction -eq 'disable') {
                Disable-GateMethod -MethodName $MethodName
            }

            if ($restartGigabyteControlCenter) {
                Restart-GigabyteControlCenter -InstallPath $InstallPath
            }
        }
        else {

            Invoke-ElevatedCommand -Action $MenuAction -Method $MethodName -RestartGigabyteControlCenter:$restartGigabyteControlCenter -GigabyteControlCenterPath $InstallPath
        }
    }
    catch {

        Write-Host "Failed: $($_.Exception.Message)" -ForegroundColor Red
    }
}

<#
.SYNOPSIS
    Shows the MAS-style interactive menu until the user quits.
.PARAMETER InstallPath
    Folder containing GCC.exe and GCCUpdate.txt.
.RETURNS
    Nothing.
.EXAMPLE
    Show-InteractiveMenu -InstallPath 'C:\Program Files\GIGABYTE\Control Center'
#>
function Show-InteractiveMenu {
    param(
        [Parameter(Mandatory = $true)]
        [string]$InstallPath
    )

    while ($true) {

        if (-not [Console]::IsOutputRedirected) {

            try {
                Clear-Host
            }
            catch {
                $null = $true
            }
        }

        $oemGateDisplayState = if (Test-MethodActive -MethodName 'OemGate') { 'ACTIVE' } else { 'inactive' }
        $fakeVersionDisplayState = if (Test-MethodActive -MethodName 'FakeVersion') { 'ACTIVE' } else { 'inactive' }
        $googleChromeDisplayState = if (Test-MethodActive -MethodName 'GoogleChrome') { 'ACTIVE' } else { 'inactive' }

        Write-Host '============================================================'
        Write-Host '  GCC Norton Block'
        Write-Host '  Hide Norton and Chrome offers in GIGABYTE Control Center'
        Write-Host '============================================================'
        Write-Host ''
        Write-Host ("  {0} {1}" -f 'Norton (OEM Gate)'.PadRight(30, '.'), $oemGateDisplayState)
        Write-Host ("  {0} {1}" -f 'Norton (Fake Version)'.PadRight(30, '.'), $fakeVersionDisplayState)
        Write-Host ("  {0} {1}" -f 'Google Chrome (Fake Version)'.PadRight(30, '.'), $googleChromeDisplayState)
        Write-Host ''
        Write-Host '  [1] Block Norton with OEM Gate (default)'
        Write-Host '  [2] Block Norton with Fake Version'
        Write-Host '  [3] Unblock Norton'
        Write-Host '  [4] Block Google Chrome with Fake Version'
        Write-Host '  [5] Unblock Google Chrome'
        Write-Host '  [6] Restart GIGABYTE Control Center (fresh check)'
        Write-Host '  [7] Details'
        Write-Host '  [0] Exit'
        Write-Host ''

        $choice = Read-Host 'Select an option'

        if ([string]::IsNullOrWhiteSpace($choice)) {

            if ([Console]::IsInputRedirected) {
                break
            }

            continue
        }

        $normalizedChoice = $choice.Trim().ToLowerInvariant()

        if ($normalizedChoice -in @('0', 'q', 'quit', 'exit')) {

            break
        }
        elseif ($normalizedChoice -eq '1') {
            Invoke-MenuGateAction -MenuAction 'enable' -MethodName 'OemGate' -InstallPath $InstallPath
        }
        elseif ($normalizedChoice -eq '2') {
            Invoke-MenuGateAction -MenuAction 'enable' -MethodName 'FakeVersion' -InstallPath $InstallPath
        }
        elseif ($normalizedChoice -eq '3') {
            Invoke-MenuGateAction -MenuAction 'disable' -MethodName 'Both' -InstallPath $InstallPath
        }
        elseif ($normalizedChoice -eq '4') {
            Invoke-MenuGateAction -MenuAction 'enable' -MethodName 'GoogleChrome' -InstallPath $InstallPath
        }
        elseif ($normalizedChoice -eq '5') {
            Invoke-MenuGateAction -MenuAction 'disable' -MethodName 'GoogleChrome' -InstallPath $InstallPath
        }
        elseif ($normalizedChoice -eq '6') {
            Invoke-MenuGateAction -MenuAction 'restart-only' -MethodName 'OemGate' -InstallPath $InstallPath
        }
        elseif ($normalizedChoice -eq '7') {

            $null = Show-MethodStatus -MethodName 'Both' -InstallPath $InstallPath
        }
        else {

            Write-Host "Invalid option: $choice" -ForegroundColor Red
            Start-Sleep -Seconds 1
            continue
        }

        if (-not [Console]::IsInputRedirected) {
            Read-Host 'Press Enter to return to the menu'
        }
    }
}

# Normalize the command, the optional method word, and the compatibility switches.
# A method is "specified" when it came from -Method or a method word.

$normalizedAction = ConvertTo-NormalizedAction -Word $Action
$normalizedSecondAction = ConvertTo-NormalizedAction -Word $SecondAction
$restartGigabyteControlCenter = [bool]($Restart -or $ClearCacheAndRestartGigabyteControlCenter)
$methodWasSpecified = $PSBoundParameters.ContainsKey('Method')
$secondActionWasMethod = $false
$methodFromSecondAction = $null

if ($normalizedSecondAction -in @('restart', 'clearcache', 'clear-cache')) {
    $restartGigabyteControlCenter = $true
}
elseif ($normalizedSecondAction -in @('norton-oem', 'nortonoem', 'norton', 'oem', 'oemgate', 'oem-gate', 'gate')) {
    $secondActionWasMethod = $true
    $methodFromSecondAction = 'OemGate'
}
elseif ($normalizedSecondAction -in @('norton-fake', 'nortonfake', 'fake', 'fakeversion', 'fake-version', 'version')) {
    $secondActionWasMethod = $true
    $methodFromSecondAction = 'FakeVersion'
}
elseif ($normalizedSecondAction -in @('chrome-fake', 'chromefake', 'chrome', 'googlechrome', 'google-chrome', 'google')) {
    $secondActionWasMethod = $true
    $methodFromSecondAction = 'GoogleChrome'
}
elseif ($normalizedSecondAction -in @('both', 'all')) {
    $secondActionWasMethod = $true
    $methodFromSecondAction = 'Both'
}

if ($secondActionWasMethod) {
    $Method = $methodFromSecondAction
    $methodWasSpecified = $true
}

if ($Undo) {
    $normalizedAction = 'disable'

    if (-not $methodWasSpecified) {
        $Method = 'Both'
    }
}

if ($VerifyOnly) {
    $normalizedAction = 'status'
}

$wasNoCommandAtAll = (
    [string]::IsNullOrEmpty($normalizedAction) -and
    -not $Undo -and
    -not $VerifyOnly -and
    -not $Restart -and
    -not $ClearCacheAndRestartGigabyteControlCenter -and
    -not $PSBoundParameters.ContainsKey('Method')
)

if ($wasNoCommandAtAll) {

    if (-not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) {
        $normalizedAction = 'menu'
    }
    else {
        $normalizedAction = 'enable'
    }
}
elseif ($normalizedAction -in @('block', 'apply', 'on', 'activate')) {
    $normalizedAction = 'enable'
}
elseif ($normalizedAction -in @('unblock', 'undo', 'remove', 'off', 'deactivate')) {
    $normalizedAction = 'disable'

    if (-not $methodWasSpecified) {
        $Method = 'Both'
    }
}
elseif ($normalizedAction -in @('verify', 'check', 'state')) {
    $normalizedAction = 'status'
}
elseif ($normalizedAction -eq 'restart') {
    $normalizedAction = 'enable'
    $restartGigabyteControlCenter = $true

    if (-not $methodWasSpecified) {
        $Method = 'OemGate'
    }
}
elseif ($normalizedAction -in @('h', '?')) {
    $normalizedAction = 'help'
}

if (-not $methodWasSpecified -and $normalizedAction -eq 'status') {
    $Method = 'Both'
}

if (-not $methodWasSpecified -and $normalizedAction -eq 'disable') {
    $Method = 'Both'
}

$exitCode = 0
$installPath = Find-GigabyteControlCenterPath -OverridePath $GigabyteControlCenterPath

try {

    if ($normalizedAction -eq 'help') {

        if (Test-RunningWithoutFile) {

            Show-Usage
            Write-Host ''
            Write-Host 'Tip: download gcc-norton-block.ps1 and run Get-Help on it for full examples.'
        }
        else {

            Get-Help -Name $PSCommandPath -Full
        }
    }
    elseif ($normalizedAction -eq 'menu') {

        $isInteractiveConsole = -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected

        if ((Test-IsAdministrator) -or -not $isInteractiveConsole) {

            if (Test-IsAdministrator) {
                Start-ParentWatchdog -ParentProcessId $ParentProcessId
            }

            Show-InteractiveMenu -InstallPath $installPath
        }
        else {

            Invoke-ElevatedMenuSession -GigabyteControlCenterPath $installPath
            return
        }
    }
    elseif ($normalizedAction -eq 'status' -and -not $secondActionWasMethod -and -not [string]::IsNullOrEmpty($normalizedSecondAction) -and $normalizedSecondAction -notin @('restart', 'clearcache', 'clear-cache')) {

        Show-Usage -UnknownAction $SecondAction
        $exitCode = 2
    }
    elseif ($normalizedAction -eq 'status') {

        Write-Host 'Block state:'
        $allRequestedMethodsActive = Show-MethodStatus -MethodName $Method -InstallPath $installPath

        if (-not $allRequestedMethodsActive) {
            $exitCode = 1
        }
    }
    elseif ($normalizedAction -notin @('enable', 'disable', 'restart-only')) {

        Show-Usage -UnknownAction $Action
        $exitCode = 2
    }
    elseif ($secondActionWasMethod -eq $false -and -not [string]::IsNullOrEmpty($normalizedSecondAction) -and $normalizedSecondAction -notin @('restart', 'clearcache', 'clear-cache')) {

        Show-Usage -UnknownAction $SecondAction
        $exitCode = 2
    }
    elseif (-not (Test-IsAdministrator)) {

        if ($normalizedAction -in @('enable', 'disable') -and -not $restartGigabyteControlCenter -and -not $WhatIfPreference) {
            $restartGigabyteControlCenter = Confirm-RestartGigabyteControlCenterExplicitly
        }

        Invoke-ElevatedCommand -Action $normalizedAction -Method $Method -RestartGigabyteControlCenter:$restartGigabyteControlCenter -GigabyteControlCenterPath $GigabyteControlCenterPath
        return
    }
    elseif ($normalizedAction -eq 'enable') {

        Enable-GateMethod -MethodName $Method

        Write-Host ''
        Write-Host 'Block state now:'
        $null = Show-MethodStatus -MethodName $Method -InstallPath $installPath

        if ($restartGigabyteControlCenter) {

            Restart-GigabyteControlCenter -InstallPath $installPath
        }
        elseif ($null -ne (Get-Process -Name 'GCC' -ErrorAction SilentlyContinue)) {

            Write-Warning 'GIGABYTE Control Center is already running. It keeps showing the update list it fetched when it started, so the blocked offer may still be visible. Restart it, or run: gcc-norton-block restart'
        }
        else {

            Write-Host "Done. $(Get-BlockedOfferDescription -MethodName $Method) will not appear on the next GIGABYTE Control Center update check."
        }
    }
    elseif ($normalizedAction -eq 'disable') {

        Disable-GateMethod -MethodName $Method

        Write-Host ''
        Write-Host 'Block state now:'
        $null = Show-MethodStatus -MethodName $Method -InstallPath $installPath

        if ($restartGigabyteControlCenter) {

            Restart-GigabyteControlCenter -InstallPath $installPath
        }
    }
    else {

        Restart-GigabyteControlCenter -InstallPath $installPath
    }
}
catch {

    Write-Host "Failed: $($_.Exception.Message)" -ForegroundColor Red
    $exitCode = 1
}
finally {

    if ($script:TranscriptStarted) {

        $previousWhatIfPreference = $WhatIfPreference
        $WhatIfPreference = $false

        try {
            Stop-Transcript | Out-Null
        }
        catch {
            $null = $true
        }

        $WhatIfPreference = $previousWhatIfPreference
        $script:TranscriptStarted = $false
    }

    $shouldSetExitCode = (-not [string]::IsNullOrWhiteSpace($TranscriptPath)) -or [Console]::IsInputRedirected -or [Console]::IsOutputRedirected

    if ($exitCode -ne 0 -and $shouldSetExitCode) {
        exit $exitCode
    }
}

