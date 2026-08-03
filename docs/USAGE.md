# Usage Guide

## Quick start (wizard)

1. Keep `Generate-DirectoryTree.bat` and the `src\` folder together.
2. Double-click `Generate-DirectoryTree.bat` (or run it from `cmd.exe`).
3. Walk through the **7-step setup wizard**:
   1. Directory to scan  
   2. Output destinations (multi-select: Console / Text / Markdown / JSON / HTML)  
   3. Output location (skipped when console-only)  
   4. Folders to exclude  
   5. Maximum depth  
   6. Scan options (sizes, hidden items, listing mode)  
   7. Review & confirm  
4. Open generated file report(s) when prompted (optional; not asked for console-only).

**Requires PowerShell 7+ (`pwsh`).** Windows PowerShell 5.1 is not supported.

Install from [https://aka.ms/powershell](https://aka.ms/powershell) (Windows guide: [Installing PowerShell on Windows](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)).

Double-clicking `Generate-DirectoryTree.bat` runs a minimal version check before loading the main script. If `pwsh` is missing or older than 7.0, the launcher stops and shows those download links.

## Scripted / CI usage

Call the PowerShell core directly when you want non-interactive runs:

```powershell
pwsh -File .\src\Generate-DirectoryTree.ps1 `
  -NonInteractive `
  -Path 'C:\Projects\MyApp' `
  -Format Markdown,Json `
  -OutputPath '.\tree' `
  -Exclude node_modules,.git,bin,obj `
  -MaxDepth 4 `
  -ShowSizes
```

Console only (no files):

```powershell
pwsh -File .\src\Generate-DirectoryTree.ps1 -NonInteractive -Path 'C:\Projects\MyApp' -Format Console
```

### Parameters

| Parameter | Description |
| --- | --- |
| `-Path` | Root directory to scan (required when not using the wizard) |
| `-OutputPath` | File path, folder, or base name; one file per selected file format |
| `-Format` | One or more of `Console`, `Text`, `Markdown`, `Json`, `Html` (comma-separated or array). `Console` alone writes nothing to disk. |
| `-Exclude` | Exact folder names to skip (comma-separated or array) |
| `-MaxDepth` | `0` = unlimited; otherwise stop after N levels below the root |
| `-ShowSizes` | Include human-readable sizes and total bytes |
| `-IncludeHidden` | Include hidden/system items |
| `-DirsOnly` | Emit directories only |
| `-FilesOnly` | Emit files (directory nodes remain as containers) |
| `-NonInteractive` | Skip the wizard |
| `-OpenWhenDone` | Open written file report(s) after a successful run |

## Output destinations

- **Console** — print the tree to the terminal; no files written when used alone  
- **Text** — classic tree with summary header  
- **Markdown** — summary table + fenced tree (GitHub-friendly)  
- **JSON** — structured tree + summary for tooling  
- **HTML** — styled single-file report for sharing in a browser  

You can combine destinations (for example `Text,Html` or `Console,Markdown`). In the wizard, choose `0` for console-only, or combine numbers like `1,2,4`.

## Tips

- Prefer excluding heavy folders (`node_modules`, `.git`, `dist`, `bin`, `obj`) for faster scans.
- Use `-MaxDepth 2` or `3` when you only need a high-level map.
- Paths and folder names with spaces or Unicode are supported by the PowerShell core.
- The thin `.bat` launcher only starts PowerShell; all logic lives in `src\Generate-DirectoryTree.ps1`.
