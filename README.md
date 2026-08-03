# Windows Visual Directory Tree Generator

A Windows-only tool that builds a clean visual map of a folder tree — with a guided setup wizard, proper `├──` / `└──` connectors, exclusions, depth limits, sizes, and Text / Markdown / JSON / HTML exports.

**Requirements:** Windows · PowerShell 5.1+ (or PowerShell 7+) · no install beyond that

---

## Setup (before you click Run)

1. **Get the files** — clone or download this repo and keep the layout intact:

   ```text
   Generate-DirectoryTree.bat          ← double-click this
   src\Generate-DirectoryTree.ps1      ← PowerShell engine (required)
   ```

2. **Confirm PowerShell** — Windows 10/11 already includes Windows PowerShell 5.1. The `.bat` launcher prefers PowerShell 7 (`pwsh`) when installed, otherwise falls back to Windows PowerShell. Optional: [PowerShell 7](https://github.com/PowerShell/PowerShell).

3. **Execution policy (only if needed)** — the `.bat` launcher starts PowerShell with a *process-scoped* bypass, so you usually do **not** need to change system policy. If you call the `.ps1` directly and your policy blocks it:

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
   ```

4. **Run** — double-click `Generate-DirectoryTree.bat`.

That's the entire setup. There is no installer, runtime download, or configuration file required for the default experience.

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

That is intentional and enough for this scope: no multi-OS matrix, no packaging pipeline — just quality gates that match a Windows PowerShell tool.

---

## Legacy note

The older single-file `Windows Visual Directory Tree Generator.bat` Batch implementation has been replaced by the PowerShell core above. The new `.bat` file is only a launcher.

---

## License

MIT — see [LICENSE](LICENSE).

## Author

Bernard Visagie
