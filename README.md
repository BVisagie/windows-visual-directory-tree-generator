# Windows Visual Directory Tree Generator

A Windows-only tool that builds a clean visual map of a folder tree — with a guided setup wizard, proper `├──` / `└──` connectors, exclusions, depth limits, sizes, and Text / Markdown / JSON / HTML / Console outputs.

**Requirements:** Windows · **PowerShell 7+** (`pwsh`)

---

## Setup (before you click Run)

1. **Get the files** — clone or download this repo and keep the layout intact:

   ```text
   Generate-DirectoryTree.bat          ← double-click this
   src\Generate-DirectoryTree.ps1      ← PowerShell 7+ engine (required)
   ```

2. **Install PowerShell 7+** (required) — Windows PowerShell 5.1 (`powershell.exe`) is **not** supported.

   | | |
   | --- | --- |
   | Download | [https://aka.ms/powershell](https://aka.ms/powershell) |
   | Windows guide | [Installing PowerShell on Windows](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) |

   After installing, open a **new** terminal and confirm:

   ```powershell
   pwsh -NoProfile -Command '$PSVersionTable.PSVersion'
   ```

   You should see a major version of **7** or higher.

3. **Execution policy (only if needed)** — the `.bat` launcher starts `pwsh` with a *process-scoped* bypass, so you usually do **not** need to change system policy. If you call the `.ps1` directly and your policy blocks it:

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
   ```

4. **Run** — double-click `Generate-DirectoryTree.bat`.

   The launcher runs a **minimal preflight** first (finds `pwsh`, checks major version ≥ 7) and only then loads the main script. If PowerShell 7+ is missing or too old, it stops with the download links above — it never falls back to Windows PowerShell 5.1.

That's the entire setup.

---

## Screenshots

### 1. Guided setup wizard

Configure the path, destinations, excludes, depth, and scan options, then review before generating.

<img src="docs/images/step-1-options.png" alt="Guided setup wizard showing all seven configuration steps and the final review" width="720" />

### 2. Console tree output

Progress updates while scanning, then a sized directory tree written to the console.

<img src="docs/images/step-2-scanning.png" alt="Console scan progress and visual directory tree with file and folder sizes" width="720" />

### 3. Finished — restart or exit

After the summary, choose **R)** to run the wizard again or **X)** to exit.

<img src="docs/images/step-3-finished.png" alt="Done summary with Restart wizard or Exit choices" width="720" />

---

## What you get

| Capability | Detail |
| --- | --- |
| Guided wizard | 7 steps with defaults, validation, and a final review |
| Accurate tree art | Uses both `├──` and `└──` with matching `│` guides |
| Exclusions | Exact folder-name match (case-insensitive); spaces allowed in the list |
| Depth control | Unlimited or capped (`MaxDepth`) |
| Sizes & dates | Optional human-readable sizes; timestamps in JSON/HTML metadata |
| Destinations | Multi-select Text · Markdown · JSON · HTML · **Console** (no files) |
| Overwrite safety | Existing output files are never overwritten without confirmation (`-Force` for automation) |
| Restart loop | After a run, choose **Restart wizard** or **Exit** |
| Hidden items | Optional include of hidden/system files and folders |
| Scriptable | Full parameter surface for automation (`-NonInteractive`) |

---

## Wizard flow

```text
[1/7] Directory to scan
[2/7] Output destinations    multi-select: 0=Console, 1=Text*, 2=Markdown, 3=JSON, 4=HTML
[3/7] Output location        skipped for console-only; otherwise file/folder/base path
[4/7] Folders to exclude     e.g. node_modules, .git, bin
[5/7] Maximum depth          0* = unlimited
[6/7] Scan options           sizes, hidden, listing mode
[7/7] Review & confirm       summary → generate → optional open
Afterward:               R = restart wizard · X = exit
```

---

## Scripted examples

```powershell
# Multiple files in one run
pwsh -File .\src\Generate-DirectoryTree.ps1 `
  -NonInteractive `
  -Path 'C:\Users\You\Documents\Project' `
  -Format Markdown,Html `
  -Exclude node_modules,.git `
  -MaxDepth 5 `
  -ShowSizes `
  -OpenWhenDone

# Console only (no files written)
pwsh -File .\src\Generate-DirectoryTree.ps1 `
  -NonInteractive `
  -Path 'C:\Users\You\Documents\Project' `
  -Format Console `
  -MaxDepth 3
```

Full parameter reference: [docs/USAGE.md](docs/USAGE.md).

---

## Project layout

```text
Generate-DirectoryTree.bat       Double-click launcher + PowerShell 7 preflight
src/Generate-DirectoryTree.ps1   Core engine + wizard (requires pwsh 7+)
tests/                           Pester tests
docs/USAGE.md                    Detailed usage and parameters
docs/images/                     README screenshots
.github/workflows/ci.yml         Windows CI (analyze + test + launcher gate)
LICENSE                          MIT
```

---

## CI/CD

A focused Windows GitHub Actions workflow runs on every push/PR to `main`:

1. Syntax parse of the PowerShell core  
2. PSScriptAnalyzer (errors fail the build)  
3. Pester tests on `windows-latest` (pwsh)  
4. Launcher smoke check (`.bat` preflight markers + `#Requires -Version 7`)

No multi-OS matrix or packaging pipeline — quality gates matched to a Windows PowerShell 7+ tool.

---

## Troubleshooting

| Problem | What to do |
| --- | --- |
| Launcher says PowerShell 7+ is required / `pwsh` not found | Install from [aka.ms/powershell](https://aka.ms/powershell), then open a **new** terminal and retry |
| Launcher says version is too old | Upgrade PowerShell 7 from the same download link |
| Script blocked by execution policy | Use the `.bat` launcher, or run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| Double-click closes immediately after an error | Read the message in the window; press a key after reviewing it |
| Access denied / cannot read a folder during scan | The scan continues when possible and reports inaccessible folders. Restart the wizard, exclude that folder, lower Max depth, or run as Administrator |

---

## License

MIT — see [LICENSE](LICENSE).

## Author

Bernard Visagie
