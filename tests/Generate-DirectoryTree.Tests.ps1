#Requires -Version 7.0
<#
.SYNOPSIS
    Pester tests for the Windows Visual Directory Tree Generator (PowerShell 7+).
#>

BeforeAll {
    $script:RepoRoot = Resolve-Path (Join-Path $PSScriptRoot '..')
    $script:ToolPath = Join-Path $script:RepoRoot 'src/Generate-DirectoryTree.ps1'
    $script:ShellPath = (Get-Process -Id $PID).Path

    $env:WVDTG_DOTSOURCE = '1'
    . $script:ToolPath
    Remove-Item Env:WVDTG_DOTSOURCE -ErrorAction SilentlyContinue

    $script:FixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ("wvdtg-tests-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:FixtureRoot | Out-Null

    # Fixture layout:
    # root/
    #   readme.txt
    #   src/app.ps1
    #   node_modules/pkg/index.js
    #   .git/config
    New-Item -ItemType Directory -Path (Join-Path $script:FixtureRoot 'src') | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $script:FixtureRoot 'node_modules/pkg') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $script:FixtureRoot '.git') | Out-Null
    Set-Content -Path (Join-Path $script:FixtureRoot 'readme.txt') -Value 'hello' -Encoding UTF8
    Set-Content -Path (Join-Path $script:FixtureRoot 'src/app.ps1') -Value 'Write-Host hi' -Encoding UTF8
    Set-Content -Path (Join-Path $script:FixtureRoot 'node_modules/pkg/index.js') -Value 'module.exports=1' -Encoding UTF8
    Set-Content -Path (Join-Path $script:FixtureRoot '.git/config') -Value '[core]' -Encoding UTF8
}

AfterAll {
    if ($script:FixtureRoot -and (Test-Path -LiteralPath $script:FixtureRoot)) {
        Remove-Item -LiteralPath $script:FixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe 'Get-NormalizedExcludeList' {
    It 'splits comma-separated names and trims spaces' {
        $result = Get-NormalizedExcludeList -Names @(' node_modules , .git ', 'bin')
        $result | Should -Be @('node_modules', '.git', 'bin')
    }

    It 'returns empty for blank input' {
        [string[]]$result = Get-NormalizedExcludeList -Names @('', '  ')
        $result.Count | Should -Be 0
    }

    It 'preserves an empty string[] under StrictMode Count checks' {
        Set-StrictMode -Version Latest
        [string[]]$exclude = Get-NormalizedExcludeList -Names @('')
        { $null = $exclude.Count } | Should -Not -Throw
        $exclude.Count | Should -Be 0
        $exclude -is [string[]] | Should -BeTrue

        # Mirrors the wizard review line that previously crashed on console-only + no excludes.
        $config = [ordered]@{ Exclude = $exclude; Formats = @('Console') }
        $excludeList = @($config.Exclude)
        $label = if ($excludeList.Count -gt 0) { $excludeList -join ', ' } else { '(none)' }
        $label | Should -Be '(none)'
    }
}

Describe 'Format-ByteSize' {
    It 'formats bytes and kibibytes' {
        Format-ByteSize -Bytes 512 | Should -Be '512 B'
        Format-ByteSize -Bytes 2048 | Should -Be '2.0 KB'
    }
}

Describe 'Get-DirectoryTree' {
    It 'counts files and folders' {
        $result = Get-DirectoryTree -RootPath $script:FixtureRoot -ExcludeNames @() -DepthLimit 0 `
            -IncludeHiddenItems $true -ListFiles $true -CollectSizes $true

        $result.Stats.FileCount | Should -BeGreaterOrEqual 4
        $result.Stats.FolderCount | Should -BeGreaterOrEqual 4
        $result.Stats.TotalBytes | Should -BeGreaterThan 0
    }

    It 'excludes folders by exact name' {
        $result = Get-DirectoryTree -RootPath $script:FixtureRoot -ExcludeNames @('node_modules', '.git') `
            -DepthLimit 0 -IncludeHiddenItems $true -ListFiles $true -CollectSizes $false

        $names = @($result.Tree.Children | ForEach-Object { $_.Name })
        $names | Should -Contain 'src'
        $names | Should -Not -Contain 'node_modules'
        $names | Should -Not -Contain '.git'
        $result.Stats.SkippedFolders | Should -Be 2
    }

    It 'respects MaxDepth' {
        $result = Get-DirectoryTree -RootPath $script:FixtureRoot -ExcludeNames @() -DepthLimit 1 `
            -IncludeHiddenItems $true -ListFiles $true -CollectSizes $false

        $src = $result.Tree.Children | Where-Object { $_.Name -eq 'src' }
        $src | Should -Not -BeNullOrEmpty
        $src.Children.Count | Should -Be 0
    }

    It 'supports directories-only listing' {
        $result = Get-DirectoryTree -RootPath $script:FixtureRoot -ExcludeNames @('node_modules', '.git') `
            -DepthLimit 0 -IncludeHiddenItems $true -ListFiles $false -CollectSizes $false

        function Get-AllKinds {
            param($Node)
            $acc = [System.Collections.Generic.List[string]]::new()
            $acc.Add([string]$Node.Kind)
            foreach ($child in @($Node.Children)) {
                foreach ($k in (Get-AllKinds -Node $child)) { $acc.Add($k) }
            }
            return $acc
        }
        $kinds = Get-AllKinds -Node $result.Tree
        $kinds | Should -Not -Contain 'File'
    }

    It 'survives inaccessible child folders without crashing' {
        $deniedRoot = Join-Path $script:FixtureRoot 'denied-root'
        $locked = Join-Path $deniedRoot 'locked'
        $open = Join-Path $deniedRoot 'open'
        New-Item -ItemType Directory -Path $locked -Force | Out-Null
        New-Item -ItemType Directory -Path $open -Force | Out-Null
        Set-Content -Path (Join-Path $open 'ok.txt') -Value 'ok' -Encoding UTF8

        try {
            if ($IsWindows) {
                # Best-effort lock simulation; if ACL change is unsupported, skip gracefully.
                icacls $locked /deny "${env:USERNAME}:(OI)(CI)F" 2>$null | Out-Null
            }
            else {
                chmod 000 $locked
            }

            Set-StrictMode -Version Latest
            $result = Get-DirectoryTree -RootPath $deniedRoot -ExcludeNames @() -DepthLimit 0 `
                -IncludeHiddenItems $true -ListFiles $true -CollectSizes $false

            $names = @($result.Tree.Children | ForEach-Object { $_.Name })
            $names | Should -Contain 'open'
            $result.Stats.InaccessibleFolders | Should -BeGreaterOrEqual 1
            $result.Stats.FileCount | Should -BeGreaterOrEqual 1
        }
        finally {
            if ($IsWindows) {
                icacls $locked /remove:d "${env:USERNAME}" 2>$null | Out-Null
            }
            else {
                chmod 755 $locked 2>$null
            }
        }
    }
}

Describe 'Tree rendering' {
    BeforeAll {
        $script:Built = Get-DirectoryTree -RootPath $script:FixtureRoot -ExcludeNames @('node_modules') `
            -DepthLimit 0 -IncludeHiddenItems $true -ListFiles $true -CollectSizes $true
    }

    It 'uses last-sibling and mid-sibling tree connectors' {
        $lines = ConvertTo-AsciiTreeLines -Tree $script:Built.Tree -WithSizes $false
        $last = [regex]::Escape($script:TreeLast.TrimEnd())
        $mid = [regex]::Escape($script:TreeBranch.TrimEnd())
        ($lines | Where-Object { $_ -match $last }) | Should -Not -BeNullOrEmpty
        ($lines | Where-Object { $_ -match $mid }) | Should -Not -BeNullOrEmpty
    }

    It 'writes Text, Markdown, Json, and Html reports' {
        $outDir = Join-Path $script:FixtureRoot 'out'
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null

        foreach ($fmt in @('Text', 'Markdown', 'Json', 'Html')) {
            $dest = Join-Path $outDir ("report" + (Get-FormatExtension -FormatName $fmt))
            Write-TreeReport -Tree $script:Built.Tree -Stats $script:Built.Stats -FormatName $fmt `
                -Destination $dest -WithSizes $true -ExcludeNames @('node_modules') -DepthLimit 0
            Test-Path -LiteralPath $dest | Should -BeTrue
            (Get-Item -LiteralPath $dest).Length | Should -BeGreaterThan 20
        }

        $json = Get-Content -LiteralPath (Join-Path $outDir 'report.json') -Raw | ConvertFrom-Json
        $json.summary.folderCount | Should -BeGreaterThan 0
        $json.tree.name | Should -Not -BeNullOrEmpty
    }
}

Describe 'Format selection helpers' {
    It 'treats empty selection as Console only' {
        Get-NormalizedFormatList -Formats @() | Should -Be @('Console')
        Get-NormalizedFormatList -Formats @('', '  ') | Should -Be @('Console')
    }

    It 'accepts multi-format lists and splits commas' {
        $result = Get-NormalizedFormatList -Formats @('Text,Markdown', 'Html')
        $result | Should -Be @('Text', 'Markdown', 'Html')
        (Get-FileFormatList -Formats $result) | Should -Be @('Text', 'Markdown', 'Html')
    }

    It 'resolves one output path per file format' {
        $dir = Join-Path $script:FixtureRoot 'multi-out'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $map = Resolve-OutputPathMap -FileFormats @('Text', 'Json') -OutputPath $dir
        $map.Keys | Should -Contain 'Text'
        $map.Keys | Should -Contain 'Json'
        $map['Text'] | Should -Match '\.txt$'
        $map['Json'] | Should -Match '\.json$'
    }
}

Describe 'CLI non-interactive entry' {
    It 'generates a markdown report via -File invocation' {
        $out = Join-Path $script:FixtureRoot 'cli-tree.md'
        $psiArgs = @(
            '-NoProfile'
            '-ExecutionPolicy', 'Bypass'
            '-File', $script:ToolPath
            '-NonInteractive'
            '-Path', $script:FixtureRoot
            '-OutputPath', $out
            '-Format', 'Markdown'
            # Single exclude token: commas inside Start-Process ArgumentList are unreliable.
            '-Exclude', 'node_modules'
            '-MaxDepth', '2'
            '-ShowSizes'
        )
        $proc = Start-Process -FilePath $script:ShellPath -ArgumentList $psiArgs -Wait -PassThru -NoNewWindow
        $proc.ExitCode | Should -Be 0
        Test-Path -LiteralPath $out | Should -BeTrue
        $raw = Get-Content -LiteralPath $out -Raw
        $raw | Should -Match 'Windows Visual Directory Tree Generator'
        $raw | Should -Match 'Excluded \| node_modules'
        # Excluded folders must not appear as tree entries.
        $branchPattern = [regex]::Escape($script:TreeBranch.TrimEnd()) + '|' + [regex]::Escape($script:TreeLast.TrimEnd())
        $raw | Should -Not -Match ("(?m)^.*(?:{0}) node_modules\b" -f $branchPattern)
    }

    It 'writes multiple formats from one run' {
        $base = Join-Path $script:FixtureRoot 'multi-report'
        $psiArgs = @(
            '-NoProfile'
            '-ExecutionPolicy', 'Bypass'
            '-File', $script:ToolPath
            '-NonInteractive'
            '-Path', $script:FixtureRoot
            '-OutputPath', $base
            '-Format', 'Text,Markdown'
            '-Exclude', 'node_modules'
            '-MaxDepth', '1'
        )
        $proc = Start-Process -FilePath $script:ShellPath -ArgumentList $psiArgs -Wait -PassThru -NoNewWindow
        $proc.ExitCode | Should -Be 0
        Test-Path -LiteralPath ($base + '.txt') | Should -BeTrue
        Test-Path -LiteralPath ($base + '.md') | Should -BeTrue
    }

    It 'supports console-only output with no files written' {
        $markerDir = Join-Path $script:FixtureRoot 'console-run'
        New-Item -ItemType Directory -Path $markerDir -Force | Out-Null
        Push-Location $markerDir
        try {
            $psiArgs = @(
                '-NoProfile'
                '-ExecutionPolicy', 'Bypass'
                '-File', $script:ToolPath
                '-NonInteractive'
                '-Path', $script:FixtureRoot
                '-Format', 'Console'
                '-MaxDepth', '1'
            )
            $proc = Start-Process -FilePath $script:ShellPath -ArgumentList $psiArgs -Wait -PassThru -NoNewWindow
            $proc.ExitCode | Should -Be 0
            (Get-ChildItem -LiteralPath $markerDir -File -ErrorAction SilentlyContinue | Measure-Object).Count | Should -Be 0
        }
        finally {
            Pop-Location
        }
    }

    It 'refuses to overwrite existing files without -Force' {
        $out = Join-Path $script:FixtureRoot 'no-overwrite.txt'
        Set-Content -LiteralPath $out -Value 'keep-me' -Encoding utf8
        $psiArgs = @(
            '-NoProfile'
            '-ExecutionPolicy', 'Bypass'
            '-File', $script:ToolPath
            '-NonInteractive'
            '-Path', $script:FixtureRoot
            '-OutputPath', $out
            '-Format', 'Text'
            '-MaxDepth', '1'
        )
        $proc = Start-Process -FilePath $script:ShellPath -ArgumentList $psiArgs -Wait -PassThru -NoNewWindow
        $proc.ExitCode | Should -Not -Be 0
        (Get-Content -LiteralPath $out -Raw).Trim() | Should -Be 'keep-me'
    }

    It 'overwrites existing files when -Force is supplied' {
        $out = Join-Path $script:FixtureRoot 'force-overwrite.txt'
        Set-Content -LiteralPath $out -Value 'old-content' -Encoding utf8
        $psiArgs = @(
            '-NoProfile'
            '-ExecutionPolicy', 'Bypass'
            '-File', $script:ToolPath
            '-NonInteractive'
            '-Path', $script:FixtureRoot
            '-OutputPath', $out
            '-Format', 'Text'
            '-MaxDepth', '1'
            '-Force'
        )
        $proc = Start-Process -FilePath $script:ShellPath -ArgumentList $psiArgs -Wait -PassThru -NoNewWindow
        $proc.ExitCode | Should -Be 0
        $raw = Get-Content -LiteralPath $out -Raw
        $raw | Should -Match 'Windows Visual Directory Tree Generator'
        $raw | Should -Not -Match 'old-content'
    }
}

Describe 'Select-PathsForWrite helpers' {
    It 'reports existing output files' {
        $dir = Join-Path $script:FixtureRoot 'exists-check'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $existingFile = Join-Path $dir 'visual_directory_structure.txt'
        Set-Content -LiteralPath $existingFile -Value 'x' -Encoding utf8
        $map = Resolve-OutputPathMap -FileFormats @('Text', 'Json') -OutputPath $dir
        [string[]]$found = Get-ExistingOutputFiles -OutputPaths $map
        $found | Should -Contain $existingFile
        $found.Count | Should -Be 1
    }

    It 'throws in non-interactive mode when targets exist without -Force' {
        $dir = Join-Path $script:FixtureRoot 'select-write'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $map = Resolve-OutputPathMap -FileFormats @('Text', 'Markdown') -OutputPath $dir
        Set-Content -LiteralPath $map['Text'] -Value 'existing' -Encoding utf8

        { Select-PathsForWrite -OutputPaths $map -InteractiveConfirm $false -ForceOverwrite $false } | Should -Throw

        $forced = Select-PathsForWrite -OutputPaths $map -InteractiveConfirm $false -ForceOverwrite $true
        @($forced.Keys) | Should -Contain 'Text'
        @($forced.Keys) | Should -Contain 'Markdown'
    }
}
