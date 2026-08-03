# Usage Guide

## Quick start (wizard)

1. Keep `Generate-DirectoryTree.bat` and the `src\` folder together.
2. Double-click `Generate-DirectoryTree.bat` (or run it from `cmd.exe`).
3. Walk through the **7-step setup wizard**:
   1. Directory to scan  
   2. Output format (Text / Markdown / JSON / HTML)  
   3. Output file path  
   4. Folders to exclude  
   5. Maximum depth  
   6. Scan options (sizes, hidden items, listing mode)  
   7. Review & confirm  
4. Open the generated report when prompted (optional).

No install step is required beyond having Windows PowerShell 5.1+ (included on modern Windows) or PowerShell 7+.

## Scripted / CI usage

Call the PowerShell core directly when you want non-interactive runs:

```powershell
pwsh -File .\src\Generate-DirectoryTree.ps1 `
  -NonInteractive `
  -Path 'C:\Projects\MyApp' `
  -Format Markdown `
  -OutputPath '.\tree.md' `
  -Exclude node_modules,.git,bin,obj `
  -MaxDepth 4 `
  -ShowSizes
```

### Parameters

| Parameter | Description |
| --- | --- |
| `-Path` | Root directory to scan (required when not using the wizard) |
| `-OutputPath` | Report path; extension is normalized to the selected format |
| `-Format` | `Text`, `Markdown`, `Json`, or `Html` |
| `-Exclude` | Exact folder names to skip (comma-separated or array) |
| `-MaxDepth` | `0` = unlimited; otherwise stop after N levels below the root |
| `-ShowSizes` | Include human-readable sizes and total bytes |
| `-IncludeHidden` | Include hidden/system items |
| `-DirsOnly` | Emit directories only |
| `-FilesOnly` | Emit files (directory nodes remain as containers) |
| `-NonInteractive` | Skip the wizard |
| `-OpenWhenDone` | Open the report after a successful run |

## Output formats

- **Text** — classic tree with summary header  
- **Markdown** — summary table + fenced tree (GitHub-friendly)  
- **JSON** — structured tree + summary for tooling  
- **HTML** — styled single-file report for sharing in a browser  

## Tips

- Prefer excluding heavy folders (`node_modules`, `.git`, `dist`, `bin`, `obj`) for faster scans.
- Use `-MaxDepth 2` or `3` when you only need a high-level map.
- Paths and folder names with spaces or Unicode are supported by the PowerShell core.
- The thin `.bat` launcher only starts PowerShell; all logic lives in `src\Generate-DirectoryTree.ps1`.
