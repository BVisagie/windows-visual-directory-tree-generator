# Usage Guide

## Requirements

- **OS:** Windows  
- **Runtime:** PowerShell **7+** (`pwsh.exe`)  
- Windows PowerShell 5.1 (`powershell.exe`) is **not** supported  

Install PowerShell 7+:

- Download: [https://aka.ms/powershell](https://aka.ms/powershell)  
- Windows guide: [Installing PowerShell on Windows](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)

Confirm the install:

```powershell
pwsh -NoProfile -Command '$PSVersionTable.PSVersion'
```

---

## Quick start (wizard)

1. Keep `Generate-DirectoryTree.bat` and the `src\` folder together.  
2. Double-click `Generate-DirectoryTree.bat` (or run it from `cmd.exe`).  
3. The launcher runs a **minimal preflight** (finds `pwsh`, checks major version ≥ 7). If that fails, it stops with download links and does **not** load the main script.  
4. Walk through the **7-step setup wizard**:
   1. Directory to scan  
   2. Output destinations (multi-select: Console / Text / Markdown / JSON / HTML)  
   3. Output location (skipped when console-only)  
   4. Folders to exclude  
   5. Maximum depth  
   6. Scan options (sizes, hidden items, listing mode)  
   7. Review & confirm  
5. Optionally open generated file report(s) when prompted (not asked for console-only).  
6. When finished (or if you cancel at review), choose **R)** Restart wizard or **X)** Exit.

### Wizard destination codes

| Input | Destination |
| --- | --- |
| `0` | Console (print only; no files when used alone) |
| `1` | Text (`.txt`) — default if you press Enter |
| `2` | Markdown (`.md`) |
| `3` | JSON (`.json`) |
| `4` | HTML (`.html`) |

Examples: `0` (console only), `1,2` (Text + Markdown), `1,4` (Text + HTML).  
If you select file formats, the wizard can also ask whether to print to the console as well.

---

## Scripted / automation usage

Call the PowerShell core with `pwsh` when you want non-interactive runs:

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

Console only (no files written):

```powershell
pwsh -File .\src\Generate-DirectoryTree.ps1 `
  -NonInteractive `
  -Path 'C:\Projects\MyApp' `
  -Format Console
```

### Parameters

| Parameter | Description |
| --- | --- |
| `-Path` | Root directory to scan (required outside the wizard) |
| `-OutputPath` | File path, folder, or base name; one file per selected *file* format |
| `-Format` | One or more of `Console`, `Text`, `Markdown`, `Json`, `Html` (comma-separated or repeated). `Console` alone writes nothing to disk. Default: `Text`. |
| `-Exclude` | Exact folder names to skip (comma-separated or array) |
| `-MaxDepth` | `0` = unlimited; otherwise stop after N levels below the root |
| `-ShowSizes` | Include human-readable sizes and total bytes |
| `-IncludeHidden` | Include hidden/system items |
| `-DirsOnly` | Emit directories only |
| `-FilesOnly` | Emit files (directory nodes remain as containers) |
| `-NonInteractive` | Skip the wizard |
| `-OpenWhenDone` | Open written file report(s) after a successful run |
| `-Force` | Allow overwriting existing output files without prompting (required in non-interactive mode when targets already exist) |

### Overwrite behavior

- **Wizard:** if a planned output file already exists, you are warned during setup and asked to confirm overwrite before writing. Declining leaves existing files unchanged (new files can still be written; console output still works).  
- **Non-interactive:** existing targets cause an error unless you pass `-Force`.

```powershell
pwsh -File .\src\Generate-DirectoryTree.ps1 `
  -NonInteractive `
  -Path 'C:\Projects\MyApp' `
  -Format Text `
  -OutputPath '.\tree.txt' `
  -Force
```

---

## Output destinations

| Destination | Result |
| --- | --- |
| **Console** | Prints the tree to the terminal; no files when used alone |
| **Text** | Classic tree with summary header (`.txt`) |
| **Markdown** | Summary table + fenced tree (`.md`, GitHub-friendly) |
| **JSON** | Structured tree + summary (`.json`) |
| **HTML** | Styled single-file report (`.html`) |

You can combine destinations (for example `Text,Html` or `Console,Markdown`).

When multiple file formats are selected, `-OutputPath` is treated as a folder or base name and each format gets the correct extension (for example `tree.txt` and `tree.md`).

---

## Tips

- Exclude heavy folders (`node_modules`, `.git`, `dist`, `bin`, `obj`) for faster scans.  
- Use `-MaxDepth 2` or `3` for a high-level map.  
- Paths and names with spaces or Unicode are supported.  
- All scan/report logic lives in `src\Generate-DirectoryTree.ps1`; the `.bat` is only the preflight + launcher.  

---

## Troubleshooting

| Problem | Fix |
| --- | --- |
| `pwsh` not found | Install PowerShell 7+ from [aka.ms/powershell](https://aka.ms/powershell), restart the terminal, retry |
| Version older than 7 | Upgrade from the same download link |
| Main script never starts | Read the launcher preflight message; it intentionally blocks until `pwsh` 7+ is available |
| Execution policy errors when calling the `.ps1` directly | Prefer the `.bat`, or run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| Access denied while scanning | Unreadable folders are skipped when possible; the summary shows how many were inaccessible. Restart the wizard, exclude the locked folder, reduce Max depth, or retry as Administrator |
