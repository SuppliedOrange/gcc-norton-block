# gcc-norton-block | Block Norton in GIGABYTE Control Center

Tested on B850M motherboard, latest BIOS as of December 14, 2026

Note that the PS1 script was AI-Generated but is verified by me.

GIGABYTE Control Center (GCC) shows "Norton Internet Security (NIS)" at the top of
**Available Updates**, presented like a driver update (837 MB, version 25.9 at time
of writing). It is not a driver. It is a paid antivirus trial pushed through the
same update catalog as your drivers and BIOS.

Also blocks "Google Chrome" when served as a driver update.

`gcc-norton-block` is one self-contained PowerShell script with an interactive
menu and direct commands. Pick a block, enable or disable it, check
its state. It does not block gigabyte.com, edit driver catalogs, or touch other
updates. It only modifies your registry values, which is specified below.

## Quick Start

Simply run this in your powershell terminal. This needs internet access to work.

```powershell
irm https://raw.githubusercontent.com/SuppliedOrange/gcc-norton-block/main/gcc-norton-block.ps1 | iex
```

## Run from the downloaded script

Install `gcc-norton-block.ps1` and run it. Grant admin access through UAC.

## What to run

You may enable/disable blocks. 

+ Norton via **OEM Gate** fully removes GCC from recommending Norton updates to you at all.
+ Norton via **Fake Version** sets Norton version to 99.9 so it'll assume it's always up to date.
+ Google Chrome via **Fake Version** does the same trick for Chrome (5733), which GCC only offers when Chrome is not already installed.

You may see this menu, type the appropriate number to activate that menu command.

```text
============================================================
  GCC Norton Block
  Hide Norton and Chrome offers in GIGABYTE Control Center
============================================================

  Norton (OEM Gate)............. ACTIVE
  Norton (Fake Version)......... inactive
  Google Chrome (Fake Version).. inactive

  [1] Block Norton with OEM Gate (default)
  [2] Block Norton with Fake Version
  [3] Unblock Norton
  [4] Block Google Chrome with Fake Version
  [5] Unblock Google Chrome
  [6] Restart GIGABYTE Control Center (fresh check)
  [7] Details
  [0] Exit
```

#### Did you hit an error saying `Running scripts is disabled on this system`? you can do one of these:

1) Allow remote scripts for your user:

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned
```

(Then switch it back to Restricted from RemoteSigned after you're done if you want ps1 runner security)

2) Only for this terminal you spawned in:

```powershell
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
```

See this stackoverflow post for more information: https://stackoverflow.com/questions/4037939/powershell-says-execution-of-scripts-is-disabled-on-this-system

## One-line commands

```text
gcc-norton-block                        Menu, or block Norton (OEM Gate) when non-interactive
gcc-norton-block block [-Restart]       Block Norton via the OEM Gate
gcc-norton-block enable <block>         Enable norton-oem, norton-fake, or chrome-fake
gcc-norton-block disable <block>        Disable norton-oem, norton-fake, or chrome-fake
gcc-norton-block unblock                Disable all blocks
gcc-norton-block status [block]         Show block state, no admin needed (alias: verify)
gcc-norton-block restart                Block Norton (OEM Gate), then restart GCC
gcc-norton-block help                   Full help
```

`<block>` names the product and the technique: `norton-oem` (Norton OEM Gate, the default),
`norton-fake` (Norton Fake Version), or `chrome-fake` (Google Chrome Fake Version).
Shorter spellings still work (`norton`, `oem`, `fake`, `chrome`). The blocks are
independent, so several can be active at the same time. Examples:

```powershell
gcc-norton-block enable norton-fake           # Norton via Fake Version
gcc-norton-block enable norton-fake -Restart  # same, plus restart GCC fresh
gcc-norton-block enable chrome-fake           # Google Chrome via Fake Version
gcc-norton-block disable norton-oem           # turn off the Norton OEM Gate
gcc-norton-block status norton-fake           # is Fake Version active?
gcc-norton-block unblock                      # turn everything off again
```

Exit codes for scripts and automation: `0` ok, `1` requested block not active or
a failure, `2` unknown command.

You can run this through remote execution as well like so:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/SuppliedOrange/gcc-norton-block/main/gcc-norton-block.ps1))) enable norton-fake
```

## How each block works

### Norton: OEM Gate (default)

Sets `HKLM\SOFTWARE\Norton\oem-suite` value `success` to integer `1`
(`REG_DWORD`) in both the 64-bit and 32-bit registry views.

`CheckNortonOemSupport()` in `MB_Update_Lib.dll` returns
`GetRegistryOemSuite() == 1`, reading exactly that key. The vendor code includes
Norton in the update list only when the check is false, so an absent key (the
normal case on retail motherboards) is what makes the offer appear. With the gate
set, Norton is skipped entirely: no Available Updates row, and no row in GCC's
up-to-date info list either. No phantom "installed app" is left behind.

The value must be an integer. The vendor code casts it directly to `int`, so a
string `"1"` fails the cast, is caught, and returns 0.

### Norton: Fake Version

Sets `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Norton 360`
value `DisplayVersion` to the string `"99.9"` in both views. `Package.csv` for
Norton (DriverID 378) points at that uninstall key and version, so GCC treats
Norton as already installed at a newer version and does not offer it.

This is the method the community converged on (see Credits). Trade-offs versus the
OEM Gate: it leaves a phantom uninstall entry containing only that one value, and
Norton still appears in GCC's up-to-date info list, shown as version 99.9. This
script's disable path therefore only deletes the key when it contains nothing but
our `DisplayVersion = "99.9"` value, and its enable path refuses to overwrite a
`Norton 360` key that already has a `DisplayName` (a real Norton installation).

Use Fake Version on older GCC builds that may not have the OEM gate check.

### Google Chrome: Fake Version

Sets `DisplayVersion` to the string `"99.9"` under `Uninstall\Google Chrome` in both registry views, with the same guards as the Norton Fake Version block: a view whose existing key has a `DisplayName` or other values is left untouched, and disable only deletes a key containing nothing but our fake value. A real Chrome installation therefore keeps its genuine uninstall entry: the guard skips that view entirely, so nothing about an installed Chrome is modified or deleted.

GCC only offers Chrome (DriverID 5733) when its Google gcapi check passes, which already suppresses the offer whenever Chrome is installed. On machines without Chrome, this fake version makes GCC treat Chrome as already installed at a newer version and stops the Available Updates offer. Like the Norton Fake Version block, a Google Chrome row may still appear in GCC's up-to-date info list, shown as version 99.9.

## Recovery

### Where things are stored

The only persistent changes this tool makes are the three registry blocks:

- Norton (OEM Gate): `HKLM\SOFTWARE\Norton\oem-suite` value `success` = DWORD `1`, in both views (`SOFTWARE\...` and `SOFTWARE\WOW6432Node\...`).
- Norton (Fake Version): `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Norton 360` value `DisplayVersion` = string `"99.9"`, in both views.
- Google Chrome (Fake Version): `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Google Chrome` value `DisplayVersion` = string `"99.9"`, in both views (guarded per view, see above).


### Undo the blocks

Launch the tool, then disable all blocks. Or run this one line, which disables all blocks without downloading the script first (it asks for UAC):

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/SuppliedOrange/gcc-norton-block/main/gcc-norton-block.ps1))) unblock
```

Norton Fake Version disable only deletes the fake `Norton 360` key when it contains nothing but our `DisplayVersion = "99.9"` value. If it contains anything else, the tool leaves it untouched and warns you, because that key may belong to a real Norton installation. Match that caution if you delete keys by hand with `reg delete`: check with `reg query` first, in both views.

After undoing, restart GCC so it runs a fresh check. Norton can then reappear, which is the expected proof that undo worked.

### Restore `GCCUpdate.txt` from a backup

If the file is simply corrupt or unwanted, deleting it is also safe: GCC tolerates its absence and recreates it on the next check. You only lose remembered checkbox selections in Update Center.

Otherwise,

This tool creates a backup of `GCCUpdate.txt` in `C:\Program Files\GIGABYTE\Control Center\` on every restart change or restart made by this tool. These backups are never pruned, so you will always have them unless you clean up manually. Backups are formatted like `GCCUpdate.txt.bak-yyyyMMdd-HHmmss`.

1. Close GCC from its window (GCC runs elevated, so stopping it from a non-admin shell may be denied; the tool's own restart flow handles this).
2. In the GCC install folder, move or delete the current `GCCUpdate.txt`.
3. Rename the `GCCUpdate.txt.bak-<timestamp>` you want back to `GCCUpdate.txt`.
4. Start GCC.

### Catalog damaged or stale

Delete the contents of `%ProgramData%\Downloads\Drvdata\` (admin prompt), then run a GCC update check. GCC re-downloads any missing catalog files for the current version. The registry value `HKLM\SOFTWARE\Gigabyte\Control Center` / `DrvDataVer` does not need to be changed.

### Remove gcc-norton-block completely

1. Run `gcc-norton-block unblock`, and restart GCC if you want the pre-tool state.
2. Delete the repo or clone folder.
3. Optional: delete `%TEMP%\gcc-norton-block-*.log` orphans, `GCCUpdate.txt.bak-*` backups in the GCC folder, and `<GCC folder>\Lib\Download\378_*.EXE` if you want the space back.

### Interrupted run

Registry writes are small and idempotent, so a killed run cannot half-write a value. Run `gcc-norton-block status` first: whatever it reports is the current truth. Re-running an enable or disable is harmless, and an orphan transcript in `%TEMP%` can be deleted.

### If real Norton gets installed later

Norton Fake Version enable refuses to overwrite a `Norton 360` key that already has a `DisplayName`, and its disable refuses to delete a key holding anything beyond the fake value. Norton OEM Gate uses the separate `oem-suite` key, which a real OEM Norton suite may also write. Before disabling anything on a machine with a real Norton installation, inspect both registry locations above with `reg query` and only remove values you recognize as this tool's (DWORD `1` for `success`, string `"99.9"` for `DisplayVersion`).

## How the offer works

1. GCC downloads a catalog from
   `https://mb.download.gigabyte.com/FileList/Swhttp/DriverUpd/Drvdata/<version>/`
   into `%ProgramData%\Downloads\Drvdata\`. Norton is entry **378** in
   `Package.csv` / `DriverTable.csv` (`AntiVirus/Norton/`, `Setup.exe`, 25.9),
   with marketing copy in `DriverDesp.csv`. Because the catalog re-downloads on
   version bumps, editing those CSVs (an older community method) does not stick.
2. `GBT_MB_Update.dll` (`GetExcptionAppInfo`) routes non-driver packages through a
   special case: `ExDrv_Norton = 378`. It includes Norton when
   `!CheckNortonOemSupport()`, then inserts it at position 0.
3. `GCC.exe` (`Get_Update_info_List`) pins any item named
   `Norton Internet Security(NIS)` to the top again by name.
4. The download URL is built from the catalog row:
   `.../DriverUpd/ANTIVIRUS/NORTON/378_25.9_SETUP.EXE`. It is only downloaded and
   run if you tick it and click Install in Update Center.

## What this does not do

- It does not uninstall Norton. With Fake Version enabled it writes one version
  string under a `Norton 360` uninstall key, guarded as described above.
- It does not delete the already-downloaded installer cache, if present:
  `C:\Program Files\GIGABYTE\Control Center\Lib\Download\378_*.EXE` (about 841 MB).
  Delete it manually if you want the space back.

## Caveat

All three blocks rely on current vendor code paths in `MB_Update_Lib.dll` /
`GBT_MB_Update.dll`. GCC libraries self-update, so after a GCC library update,
rerun `status` and a fresh check. The registry blocks survive catalog
re-downloads because they live in the registry, not in the catalog.

## Credits

The Fake Version block (both Norton and Google Chrome) and the problem itself were documented by the
r/gigabyte community:

- ["How to stop app center and GCC from trying to install Norton" (2022)](https://www.reddit.com/r/gigabyte/comments/zm1wn4/how_to_stop_app_center_and_gcc_from_trying_to/): original thread, catalog-edit and registry approaches.
- ["How to remove Norton from Gigabyte Control Center"](https://www.reddit.com/r/gigabyte/comments/10ccvon/how_to_remove_norton_from_gigabyte_control_center/): removing Norton entries from the shipped catalog CSVs.
- ["How to remove Norton Internet Security(NIS) from Gigabyte Control Center updates"](https://www.reddit.com/r/gigabyte/comments/1kwixz1/how_to_remove_norton_internet_securitynis_from/): the `DisplayVersion = "99.9"` registry method.
- ["How to remove Norton Internet Security(NIS) from Gigabyte Control Center - updated method 09/25"](https://www.reddit.com/r/gigabyte/comments/1nikkis/how_to_remove_norton_internet_securitynis_from/): updated confirmation of the same registry method.
- [`02e_GCC_Norton_Fix.ps1` in FWC-9696/Debloat-Windows](https://github.com/FWC-9696/Debloat-Windows/blob/master/scripts/02e_GCC_Norton_Fix.ps1): prior scripted form of the Fake Version method.

The Norton OEM Gate block was found by decompiling the shipped `MB_Update_Lib.dll` and
`GBT_MB_Update.dll` from GIGABYTE Control Center 26.11.