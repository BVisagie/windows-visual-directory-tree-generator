# Windows Visual Directory Tree Generator

A Windows-only tool that builds a clean visual map of a folder tree — with a guided setup wizard, proper `├──` / `└──` connectors, exclusions, depth limits, sizes, and Text / Markdown / JSON / HTML exports.

**Requirements:** Windows · **PowerShell 7+** (`pwsh`) · no other install

---

## Setup (before you click Run)

1. **Get the files** — clone or download this repo and keep the layout intact:

   ```text
   Generate-DirectoryTree.bat          ← double-click this
   src\Generate-DirectoryTree.ps1      ← PowerShell 7+ engine (required)
   ```

2. **Install PowerShell 7+** (required) — Windows PowerShell 5.1 is **not** supported.

   - Download: [https://aka.ms/powershell](https://aka.ms/powershell)  
   - Windows guide: [Installing PowerShell on Windows](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)

   After installing, open a **new** terminal and confirm:

   ```powershell
   pwsh -NoProfile -Command '$PSVersionTable.PSVersion'
   ```

3. **Execution policy (only if needed)** — the `.bat` launcher starts `pwsh` with a *process-scoped* bypass, so you usually do **not** need to change system policy. If you call the `.ps1` directly and your policy blocks it:

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
   ```

4. **Run** — double-click `Generate-DirectoryTree.bat`.

   The launcher runs a **minimal preflight** first (finds `pwsh`, checks major version ≥ 7) and only then loads the main script. If PowerShell 7+ is missing or too old, it stops with download links — it will not fall back to Windows PowerShell 5.1.

That's the entire setup.

---

## What you get

| Capability | Detail |
| --- | --- |
| Guided wizard | 7 clear steps with defaults, validation, and a final review |
| Accurate tree art | Uses both `├──` and `└──` with matching `│` guides |
| Exclusions | Exact folder-name match (case-insensitive); spaces allowed in the list |
| Depth control | Unlimited or capped (`MaxDepth`) |
| Sizes & dates | Optional human-readable sizes; timestamps in JSON/HTML metadata |
| Destinations | Multi-select Text · Markdown · JSON · HTML · **Console** (no files) |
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
```

---

## Scripted example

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

See [docs/USAGE.md](docs/USAGE.md) for the full parameter reference.

---

## Project layout

```text
Generate-DirectoryTree.bat       Thin double-click launcher
src/Generate-DirectoryTree.ps1   Core engine + wizard
tests/                           Pester tests
docs/USAGE.md                    Detailed usage
.github/workflows/ci.yml         Windows CI (analyze + test)
```

---

## CI/CD

Yes — this repo includes a focused Windows GitHub Actions workflow that runs on every push/PR to `main`:

1. **Syntax parse** of the PowerShell core  
2. **PSScriptAnalyzer** (errors fail the build)  
3. **Pester** unit/integration tests on `windows-latest`  
4. **Launcher smoke check** (`.bat` → `.ps1` wiring)

That is intentional and enough for this scope: no multi-OS matrix, no packaging pipeline — just quality gates that match a Windows PowerShell 7+ tool.

---

## Legacy note

The older single-file `Windows Visual Directory Tree Generator.bat` Batch implementation has been replaced by the PowerShell core above. The new `.bat` file is only a launcher.

---

## License

MIT — see [LICENSE](LICENSE).

## Author

Bernard Visagie
