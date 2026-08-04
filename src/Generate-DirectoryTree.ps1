#Requires -Version 7.0
<#
.SYNOPSIS
    Windows Visual Directory Tree Generator - polished interactive tree exporter.

.DESCRIPTION
    Scans a directory tree and writes a visual structure report.
    Interactive mode presents a guided setup wizard; parameters enable scripting.
    Requires PowerShell 7+ (pwsh). Windows PowerShell 5.1 is not supported.

.PARAMETER Path
    Root directory to scan. Absolute or relative.

.PARAMETER OutputPath
    Output file path (extension may be adjusted to match -Format).

.PARAMETER Format
    One or more destinations: Console, Text, Markdown, Json, Html.
    Use Console alone (or omit file formats) to print without writing files.
    Default: Text.

.PARAMETER Exclude
    Folder names to exclude (exact name match, case-insensitive).

.PARAMETER MaxDepth
    Maximum directory depth to recurse. 0 = unlimited. Default: 0.

.PARAMETER ShowSizes
    Include human-readable sizes for files (and folder totals in summary).

.PARAMETER IncludeHidden
    Include hidden files and folders. Default: $false.

.PARAMETER FilesOnly
    List files only (still walks directories for structure). Default: $false.

.PARAMETER DirsOnly
    List directories only. Default: $false.

.PARAMETER NonInteractive
    Skip the wizard; require -Path (and optionally other parameters).

.PARAMETER OpenWhenDone
    Open generated file report(s) after a successful run.

.PARAMETER Force
    Allow overwriting existing output files without prompting.
    Required for non-interactive runs when a target file already exists.

.EXAMPLE
    pwsh -File .\src\Generate-DirectoryTree.ps1
    Starts the guided setup wizard (or double-click Generate-DirectoryTree.bat).

.EXAMPLE
    pwsh -File .\src\Generate-DirectoryTree.ps1 -Path C:\Projects -Format Markdown,Html -MaxDepth 3 -Exclude node_modules,.git

.EXAMPLE
    pwsh -File .\src\Generate-DirectoryTree.ps1 -Path C:\Projects -Format Console -NonInteractive
    Prints the tree to the console without writing any files.

.EXAMPLE
    pwsh -File .\src\Generate-DirectoryTree.ps1 -Path C:\Projects -Format Text -NonInteractive -Force
    Overwrites an existing output file without prompting.

.NOTES
    Requires : PowerShell 7+ (pwsh). Windows PowerShell 5.1 is not supported.
    Author   : Bernard Visagie
    License  : MIT
    Download : https://aka.ms/powershell
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$Path,

    [Parameter()]
    [string]$OutputPath,

    [Parameter()]
    [string[]]$Format = @('Text'),

    [Parameter()]
    [string[]]$Exclude = @(),

    [Parameter()]
    [ValidateRange(0, 256)]
    [int]$MaxDepth = 0,

    [Parameter()]
    [switch]$ShowSizes,

    [Parameter()]
    [switch]$IncludeHidden,

    [Parameter()]
    [switch]$FilesOnly,

    [Parameter()]
    [switch]$DirsOnly,

    [Parameter()]
    [switch]$NonInteractive,

    [Parameter()]
    [switch]$OpenWhenDone,

    [Parameter()]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

#region Constants & helpers

$script:AppName = 'Windows Visual Directory Tree Generator'
$script:AppVersion = '2.1.0'

# Box-drawing glyphs via code points (keeps source ASCII-safe).
$script:TreeBranch = ([string][char]0x251C) + ([string][char]0x2500) + ([string][char]0x2500) + ' '  # mid branch
$script:TreeLast   = ([string][char]0x2514) + ([string][char]0x2500) + ([string][char]0x2500) + ' '  # last branch
$script:TreePipe   = ([string][char]0x2502) + '   '                                                   # vertical guide
$script:TreeBlank  = '    '

function Write-Banner {
    Clear-Host
    $line = ('=' * 58)
    Write-Host ''
    Write-Host $line -ForegroundColor DarkCyan
    Write-Host ("  {0}" -f $script:AppName) -ForegroundColor Cyan
    Write-Host ("  v{0}  |  PowerShell 7+ tree exporter" -f $script:AppVersion) -ForegroundColor DarkGray
    Write-Host $line -ForegroundColor DarkCyan
    Write-Host ''
}

function Write-StepHeader {
    param(
        [int]$Step,
        [int]$Total,
        [string]$Title
    )
    Write-Host ''
    Write-Host ("[{0}/{1}] {2}" -f $Step, $Total, $Title) -ForegroundColor Yellow
    Write-Host ('-' * 40) -ForegroundColor DarkGray
}

function Read-Choice {
    param(
        [string]$Prompt,
        [string[]]$Valid,
        [string]$Default
    )
    $validDisplay = ($Valid | ForEach-Object {
            if ($_ -eq $Default) { "$_*" } else { $_ }
        }) -join '/'
    while ($true) {
        $raw = Read-Host ("{0} [{1}]" -f $Prompt, $validDisplay)
        if ([string]::IsNullOrWhiteSpace($raw)) {
            return $Default
        }
        $match = $Valid | Where-Object { $_.Equals($raw, [StringComparison]::OrdinalIgnoreCase) }
        if ($match) {
            return $match
        }
        Write-Host ("  Please enter one of: {0}" -f ($Valid -join ', ')) -ForegroundColor Red
    }
}

function Read-YesNo {
    param(
        [string]$Prompt,
        [bool]$Default = $false
    )
    $def = if ($Default) { 'Y' } else { 'N' }
    $answer = Read-Choice -Prompt $Prompt -Valid @('Y', 'N') -Default $def
    return $answer -eq 'Y'
}

function Format-ByteSize {
    param([long]$Bytes)
    if ($Bytes -lt 0) { return '' }
    $units = @('B', 'KB', 'MB', 'GB', 'TB')
    $size = [double]$Bytes
    $unit = 0
    while ($size -ge 1024 -and $unit -lt ($units.Length - 1)) {
        $size /= 1024
        $unit++
    }
    if ($unit -eq 0) {
        return ('{0} {1}' -f [int]$size, $units[$unit])
    }
    return ('{0:N1} {1}' -f $size, $units[$unit])
}

function Get-FormatExtension {
    param([string]$FormatName)
    switch ($FormatName) {
        'Text' { '.txt' }
        'Markdown' { '.md' }
        'Json' { '.json' }
        'Html' { '.html' }
        default { '.txt' }
    }
}

function Get-NormalizedFormatList {
    <#
    .SYNOPSIS
        Normalizes format tokens. Empty / blank input means Console only.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([string[]]$Formats)

    $allowed = @('Console', 'Text', 'Markdown', 'Json', 'Html')
    $parsed = [System.Collections.Generic.List[string]]::new()

    foreach ($item in @($Formats)) {
        if ($null -eq $item -or [string]::IsNullOrWhiteSpace([string]$item)) { continue }
        foreach ($part in ([string]$item -split ',')) {
            $token = $part.Trim()
            if (-not $token) { continue }
            $match = $allowed | Where-Object { $_.Equals($token, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
            if (-not $match) {
                throw ("Unsupported format '{0}'. Use: {1}" -f $token, ($allowed -join ', '))
            }
            if (-not $parsed.Contains([string]$match)) {
                $parsed.Add([string]$match)
            }
        }
    }

    if ($parsed.Count -eq 0) {
        $parsed.Add('Console')
    }

    $PSCmdlet.WriteObject([string[]]$parsed.ToArray(), $false)
}

function Get-FileFormatList {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([string[]]$Formats)

    $files = [System.Collections.Generic.List[string]]::new()
    foreach ($fmt in @($Formats)) {
        if ($fmt -and $fmt -ne 'Console') {
            $files.Add([string]$fmt)
        }
    }
    $PSCmdlet.WriteObject([string[]]$files.ToArray(), $false)
}

function Test-HasConsoleFormat {
    param([string[]]$Formats)
    foreach ($fmt in @($Formats)) {
        if ($fmt -eq 'Console') { return $true }
    }
    return $false
}

function Resolve-OutputPathMap {
    <#
    .SYNOPSIS
        Maps each file format to a concrete output path.
    #>
    [CmdletBinding()]
    param(
        [string[]]$FileFormats,
        [string]$OutputPath
    )

    $map = [ordered]@{}
    $formats = [System.Collections.Generic.List[string]]::new()
    foreach ($fmt in @($FileFormats)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$fmt)) {
            $formats.Add([string]$fmt)
        }
    }

    if ($formats.Count -eq 0) {
        $PSCmdlet.WriteObject($map, $false)
        return
    }

    $baseDir = (Get-Location).Path
    $baseName = 'visual_directory_structure'

    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        foreach ($fmt in $formats) {
            $map[$fmt] = Join-Path $baseDir ($baseName + (Get-FormatExtension -FormatName $fmt))
        }
        $PSCmdlet.WriteObject($map, $false)
        return
    }

    $OutputPath = $OutputPath.Trim().Trim('"')

    if (Test-Path -LiteralPath $OutputPath -PathType Container) {
        foreach ($fmt in $formats) {
            $map[$fmt] = Join-Path $OutputPath ($baseName + (Get-FormatExtension -FormatName $fmt))
        }
        $PSCmdlet.WriteObject($map, $false)
        return
    }

    $parent = Split-Path -Parent $OutputPath
    $leaf = Split-Path -Leaf $OutputPath
    $leafBase = [IO.Path]::GetFileNameWithoutExtension($leaf)
    if ([string]::IsNullOrWhiteSpace($leafBase)) {
        $leafBase = $baseName
    }
    if ([string]::IsNullOrWhiteSpace($parent)) {
        $parent = $baseDir
    }

    if ($formats.Count -eq 1) {
        $fmt = $formats[0]
        $ext = Get-FormatExtension -FormatName $fmt
        $candidate = $OutputPath
        if ([IO.Path]::GetExtension($candidate) -ne $ext) {
            $candidate = Join-Path $parent ($leafBase + $ext)
        }
        $map[$fmt] = $candidate
        $PSCmdlet.WriteObject($map, $false)
        return
    }

    foreach ($fmt in $formats) {
        $map[$fmt] = Join-Path $parent ($leafBase + (Get-FormatExtension -FormatName $fmt))
    }
    $PSCmdlet.WriteObject($map, $false)
}

function Get-NormalizedExcludeList {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([string[]]$Names)

    $parsed = [System.Collections.Generic.List[string]]::new()
    foreach ($n in @($Names)) {
        if ([string]::IsNullOrWhiteSpace([string]$n)) { continue }
        foreach ($part in ([string]$n -split ',')) {
            $trimmed = $part.Trim().Trim('"', "'")
            if (-not $trimmed) { continue }
            if (-not $parsed.Contains($trimmed)) {
                $parsed.Add($trimmed)
            }
        }
    }

    # Preserve empty string[] (plain `return @()` becomes $null under assignment).
    $PSCmdlet.WriteObject([string[]]$parsed.ToArray(), $false)
}

function Test-IsExcluded {
    param(
        [string]$Name,
        [string[]]$ExcludeNames
    )
    if (@($ExcludeNames).Count -eq 0) { return $false }
    foreach ($ex in $ExcludeNames) {
        if ($Name.Equals($ex, [StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

#endregion

#region Tree engine

function Get-ChildEntries {
    [CmdletBinding()]
    param(
        [string]$DirectoryPath,
        [bool]$IncludeHiddenItems
    )

    $empty = @{
        Directories = @()
        Files       = @()
        AccessError = $null
    }

    $force = @{}
    if ($IncludeHiddenItems) {
        $force['Force'] = $true
    }

    try {
        $items = @(Get-ChildItem -LiteralPath $DirectoryPath -ErrorAction Stop @force)
    }
    catch {
        $empty.AccessError = $_.Exception.Message
        Write-Warning ("Cannot read '{0}': {1}" -f $DirectoryPath, $_.Exception.Message)
        # Always return the same shape so StrictMode callers can use .Directories / .Files.
        return $empty
    }

    if (-not $IncludeHiddenItems) {
        $items = @($items | Where-Object {
                -not ($_.Attributes -band [IO.FileAttributes]::Hidden) -and
                -not ($_.Attributes -band [IO.FileAttributes]::System)
            })
    }

    $dirs = @($items | Where-Object { $_.PSIsContainer } | Sort-Object Name)
    $files = @($items | Where-Object { -not $_.PSIsContainer } | Sort-Object Name)
    return @{
        Directories = $dirs
        Files       = $files
        AccessError = $null
    }
}

function New-TreeNode {
    param(
        [string]$Name,
        [string]$FullPath,
        [string]$Kind, # Root | Directory | File
        [Nullable[long]]$SizeBytes = $null,
        [Nullable[datetime]]$LastWriteTime = $null,
        [System.Collections.Generic.List[object]]$Children = $null
    )
    if ($null -eq $Children) {
        $Children = [System.Collections.Generic.List[object]]::new()
    }
    [pscustomobject]@{
        Name          = $Name
        FullPath      = $FullPath
        Kind          = $Kind
        SizeBytes     = $SizeBytes
        LastWriteTime = $LastWriteTime
        Children      = $Children
    }
}

function Get-DirectoryTree {
    param(
        [string]$RootPath,
        [string[]]$ExcludeNames,
        [int]$DepthLimit,
        [bool]$IncludeHiddenItems,
        [bool]$ListFiles,
        [bool]$CollectSizes
    )

    $resolved = (Resolve-Path -LiteralPath $RootPath).Path
    $rootInfo = Get-Item -LiteralPath $resolved
    $stats = [ordered]@{
        FolderCount          = 0
        FileCount            = 0
        TotalBytes           = [long]0
        SkippedFolders       = 0
        Errors               = 0
        InaccessibleFolders  = 0
        RootPath             = $resolved
        GeneratedAt          = Get-Date
        MaxDepthReached      = 0
    }

    $root = New-TreeNode -Name $rootInfo.Name -FullPath $resolved -Kind 'Root' `
        -LastWriteTime $rootInfo.LastWriteTime

    $stackDepth = 0

    function Walk {
        param(
            [object]$ParentNode,
            [string]$DirectoryPath,
            [int]$Depth
        )

        if ($Depth -gt $stats.MaxDepthReached) {
            $stats.MaxDepthReached = $Depth
        }

        if ($DepthLimit -gt 0 -and $Depth -ge $DepthLimit) {
            return
        }

        $entries = Get-ChildEntries -DirectoryPath $DirectoryPath -IncludeHiddenItems $IncludeHiddenItems
        if ($null -eq $entries -or -not ($entries -is [hashtable] -or $entries -is [System.Collections.IDictionary])) {
            $stats.Errors++
            $stats.InaccessibleFolders++
            return
        }
        if ($entries.AccessError) {
            $stats.Errors++
            $stats.InaccessibleFolders++
            return
        }

        $childDirs = @($entries.Directories)
        $childFiles = @($entries.Files)

        # Progress heartbeat every ~50 directories
        $script:stackDepth++
        if (($script:stackDepth % 50) -eq 0) {
            Write-Host ("  ... scanned {0} folders, {1} files" -f $stats.FolderCount, $stats.FileCount) -ForegroundColor DarkGray
        }

        foreach ($dir in $childDirs) {
            if (Test-IsExcluded -Name $dir.Name -ExcludeNames $ExcludeNames) {
                $stats.SkippedFolders++
                continue
            }

            $stats.FolderCount++
            $dirNode = New-TreeNode -Name $dir.Name -FullPath $dir.FullName -Kind 'Directory' `
                -LastWriteTime $dir.LastWriteTime

            # Directory nodes always appear so the tree keeps its shape
            # (including FilesOnly mode, where they act as containers).
            $ParentNode.Children.Add($dirNode)
            Walk -ParentNode $dirNode -DirectoryPath $dir.FullName -Depth ($Depth + 1)

            if ($CollectSizes) {
                $sum = [long]0
                foreach ($c in $dirNode.Children) {
                    if ($null -ne $c.SizeBytes) { $sum += [long]$c.SizeBytes }
                }
                $dirNode.SizeBytes = $sum
            }
        }

        foreach ($file in $childFiles) {
            $stats.FileCount++
            $size = $null
            if ($CollectSizes) {
                try {
                    $size = [long]$file.Length
                    $stats.TotalBytes += $size
                }
                catch {
                    $stats.Errors++
                }
            }

            if ($ListFiles) {
                $fileNode = New-TreeNode -Name $file.Name -FullPath $file.FullName -Kind 'File' `
                    -SizeBytes $size -LastWriteTime $file.LastWriteTime
                $ParentNode.Children.Add($fileNode)
            }
        }
    }

    $script:stackDepth = 0
    Write-Host '  Scanning...' -ForegroundColor DarkGray
    Walk -ParentNode $root -DirectoryPath $resolved -Depth 0

    if ($CollectSizes) {
        $sum = [long]0
        foreach ($c in $root.Children) {
            if ($null -ne $c.SizeBytes) { $sum += [long]$c.SizeBytes }
        }
        $root.SizeBytes = $sum
        if ($stats.TotalBytes -eq 0 -and $sum -gt 0) {
            $stats.TotalBytes = $sum
        }
    }

    # Root folder itself is not counted in FolderCount (matches prior tool semantics)
    return @{ Tree = $root; Stats = $stats }
}

#endregion

#region Renderers

function Get-SizeSuffix {
    param(
        [object]$Node,
        [bool]$WithSizes
    )
    if (-not $WithSizes) { return '' }
    if ($null -eq $Node.SizeBytes) { return '' }
    return (' ({0})' -f (Format-ByteSize -Bytes ([long]$Node.SizeBytes)))
}

function ConvertTo-AsciiTreeLines {
    param(
        [object]$Tree,
        [bool]$WithSizes
    )
    $lines = [System.Collections.Generic.List[string]]::new()
    $rootLabel = '{0}{1}' -f $Tree.Name, (Get-SizeSuffix -Node $Tree -WithSizes $WithSizes)
    $lines.Add($rootLabel)

    function Write-TreeChildLines {
        param(
            [System.Collections.Generic.List[object]]$Children,
            [string]$Prefix
        )
        $count = $Children.Count
        for ($i = 0; $i -lt $count; $i++) {
            $child = $Children[$i]
            $isLast = ($i -eq ($count - 1))
            $branch = if ($isLast) { $script:TreeLast } else { $script:TreeBranch }
            $label = '{0}{1}{2}' -f $Prefix, $branch, $child.Name
            $label += Get-SizeSuffix -Node $child -WithSizes $WithSizes
            $lines.Add($label)

            if ($child.Children -and $child.Children.Count -gt 0) {
                $nextPrefix = $Prefix + $(if ($isLast) { $script:TreeBlank } else { $script:TreePipe })
                Write-TreeChildLines -Children $child.Children -Prefix $nextPrefix
            }
        }
    }

    if ($Tree.Children -and $Tree.Children.Count -gt 0) {
        Write-TreeChildLines -Children $Tree.Children -Prefix ''
    }
    return $lines
}

function ConvertTo-MarkdownDocument {
    param(
        [object]$Tree,
        [hashtable]$Stats,
        [bool]$WithSizes,
        [string[]]$ExcludeNames,
        [int]$DepthLimit
    )
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("# $($script:AppName)")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("| Field | Value |")
    [void]$sb.AppendLine("| --- | --- |")
    [void]$sb.AppendLine("| Generated | $($Stats.GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss')) |")
    [void]$sb.AppendLine("| Root | ``$($Stats.RootPath)`` |")
    [void]$sb.AppendLine("| Folders | $($Stats.FolderCount) |")
    [void]$sb.AppendLine("| Files | $($Stats.FileCount) |")
    if ($WithSizes) {
        [void]$sb.AppendLine("| Total size | $(Format-ByteSize -Bytes $Stats.TotalBytes) |")
    }
    [void]$sb.AppendLine("| Max depth reached | $($Stats.MaxDepthReached) |")
    if ($DepthLimit -gt 0) {
        [void]$sb.AppendLine("| Depth limit | $DepthLimit |")
    }
    if ($Stats.InaccessibleFolders -gt 0) {
        [void]$sb.AppendLine("| Inaccessible folders | $($Stats.InaccessibleFolders) |")
    }
    if (@($ExcludeNames).Count -gt 0) {
        [void]$sb.AppendLine("| Excluded | $($ExcludeNames -join ', ') |")
    }
    [void]$sb.AppendLine()
    [void]$sb.AppendLine('```')
    foreach ($line in (ConvertTo-AsciiTreeLines -Tree $Tree -WithSizes $WithSizes)) {
        [void]$sb.AppendLine($line)
    }
    [void]$sb.AppendLine('```')
    return $sb.ToString()
}

function ConvertTo-TextDocument {
    param(
        [object]$Tree,
        [hashtable]$Stats,
        [bool]$WithSizes,
        [string[]]$ExcludeNames,
        [int]$DepthLimit
    )
    $sb = [System.Text.StringBuilder]::new()
    $line = ('=' * 58)
    [void]$sb.AppendLine($line)
    [void]$sb.AppendLine($script:AppName)
    [void]$sb.AppendLine($line)
    [void]$sb.AppendLine(("Directory structure generated on {0}" -f $Stats.GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss')))
    [void]$sb.AppendLine(("Root: {0}" -f $Stats.RootPath))
    [void]$sb.AppendLine(("Total number of folders: {0}" -f $Stats.FolderCount))
    [void]$sb.AppendLine(("Total number of files: {0}" -f $Stats.FileCount))
    if ($WithSizes) {
        [void]$sb.AppendLine(("Total size: {0}" -f (Format-ByteSize -Bytes $Stats.TotalBytes)))
    }
    [void]$sb.AppendLine(("Max depth reached: {0}" -f $Stats.MaxDepthReached))
    if ($DepthLimit -gt 0) {
        [void]$sb.AppendLine(("Depth limit: {0}" -f $DepthLimit))
    }
    if (@($ExcludeNames).Count -gt 0) {
        [void]$sb.AppendLine(("Excluded folders: {0}" -f ($ExcludeNames -join ', ')))
    }
    if ($Stats.SkippedFolders -gt 0) {
        [void]$sb.AppendLine(("Skipped folders: {0}" -f $Stats.SkippedFolders))
    }
    if ($Stats.InaccessibleFolders -gt 0) {
        [void]$sb.AppendLine(("Inaccessible folders: {0}" -f $Stats.InaccessibleFolders))
    }
    [void]$sb.AppendLine($line)
    [void]$sb.AppendLine('')
    foreach ($l in (ConvertTo-AsciiTreeLines -Tree $Tree -WithSizes $WithSizes)) {
        [void]$sb.AppendLine($l)
    }
    return $sb.ToString()
}

function ConvertTo-JsonDocument {
    param(
        [object]$Tree,
        [hashtable]$Stats,
        [bool]$WithSizes,
        [string[]]$ExcludeNames,
        [int]$DepthLimit
    )

    function Convert-Node {
        param([object]$Node)
        $obj = [ordered]@{
            name          = $Node.Name
            path          = $Node.FullPath
            kind          = $Node.Kind
            lastWriteTime = if ($Node.LastWriteTime) { $Node.LastWriteTime.ToString('o') } else { $null }
            children      = @()
        }
        if ($WithSizes -and $null -ne $Node.SizeBytes) {
            $obj['sizeBytes'] = [long]$Node.SizeBytes
            $obj['size'] = Format-ByteSize -Bytes ([long]$Node.SizeBytes)
        }
        if ($Node.Children) {
            $obj['children'] = @($Node.Children | ForEach-Object { Convert-Node -Node $_ })
        }
        return $obj
    }

    $payload = [ordered]@{
        generator = $script:AppName
        version   = $script:AppVersion
        generated = $Stats.GeneratedAt.ToString('o')
        summary   = [ordered]@{
            rootPath        = $Stats.RootPath
            folderCount     = $Stats.FolderCount
            fileCount       = $Stats.FileCount
            totalBytes      = $Stats.TotalBytes
            totalSize       = Format-ByteSize -Bytes $Stats.TotalBytes
            maxDepthReached = $Stats.MaxDepthReached
            depthLimit      = $DepthLimit
            excluded        = @($ExcludeNames)
            skippedFolders       = $Stats.SkippedFolders
            inaccessibleFolders  = $Stats.InaccessibleFolders
            errors               = $Stats.Errors
        }
        tree      = Convert-Node -Node $Tree
    }
    return ($payload | ConvertTo-Json -Depth 100)
}

function ConvertTo-HtmlDocument {
    param(
        [object]$Tree,
        [hashtable]$Stats,
        [bool]$WithSizes,
        [string[]]$ExcludeNames,
        [int]$DepthLimit
    )

    function ConvertTo-HtmlEncoded {
        param([string]$Text)
        if ($null -eq $Text) { return '' }
        return [System.Net.WebUtility]::HtmlEncode($Text)
    }

    $treeText = (ConvertTo-AsciiTreeLines -Tree $Tree -WithSizes $WithSizes) -join "`n"
    $excludeText = if (@($ExcludeNames).Count -gt 0) { ($ExcludeNames -join ', ') } else { '-' }
    $sizeRow = if ($WithSizes) {
        "<tr><th>Total size</th><td>$(ConvertTo-HtmlEncoded (Format-ByteSize -Bytes $Stats.TotalBytes))</td></tr>"
    }
    else { '' }
    $depthRow = if ($DepthLimit -gt 0) {
        "<tr><th>Depth limit</th><td>$DepthLimit</td></tr>"
    }
    else { '' }

    @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>$(ConvertTo-HtmlEncoded $script:AppName)</title>
<style>
  :root {
    --bg: #f6f3ee;
    --ink: #1c1917;
    --muted: #57534e;
    --accent: #0f766e;
    --panel: #ffffff;
    --line: #d6d3d1;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0;
    font-family: "Segoe UI", system-ui, sans-serif;
    color: var(--ink);
    background:
      radial-gradient(1200px 500px at 10% -10%, #ccfbf1 0%, transparent 55%),
      radial-gradient(900px 400px at 100% 0%, #fde68a 0%, transparent 50%),
      var(--bg);
    line-height: 1.5;
  }
  main {
    max-width: 960px;
    margin: 2.5rem auto;
    padding: 0 1.25rem 3rem;
  }
  header h1 {
    margin: 0 0 0.25rem;
    font-size: 1.75rem;
    letter-spacing: -0.02em;
    color: var(--accent);
  }
  header p { margin: 0; color: var(--muted); }
  table.meta {
    width: 100%;
    border-collapse: collapse;
    margin: 1.5rem 0;
    background: var(--panel);
    border: 1px solid var(--line);
  }
  table.meta th, table.meta td {
    text-align: left;
    padding: 0.65rem 0.85rem;
    border-bottom: 1px solid var(--line);
    vertical-align: top;
  }
  table.meta th {
    width: 11rem;
    color: var(--muted);
    font-weight: 600;
  }
  pre.tree {
    margin: 0;
    padding: 1.25rem;
    overflow: auto;
    background: #1c1917;
    color: #f5f5f4;
    border-radius: 4px;
    font-family: Consolas, "Cascadia Mono", monospace;
    font-size: 0.9rem;
    line-height: 1.35;
  }
  footer {
    margin-top: 1.5rem;
    color: var(--muted);
    font-size: 0.85rem;
  }
</style>
</head>
<body>
<main>
  <header>
    <h1>$(ConvertTo-HtmlEncoded $script:AppName)</h1>
    <p>Directory tree report</p>
  </header>
  <table class="meta">
    <tr><th>Generated</th><td>$(ConvertTo-HtmlEncoded $Stats.GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss'))</td></tr>
    <tr><th>Root</th><td>$(ConvertTo-HtmlEncoded $Stats.RootPath)</td></tr>
    <tr><th>Folders</th><td>$($Stats.FolderCount)</td></tr>
    <tr><th>Files</th><td>$($Stats.FileCount)</td></tr>
    $sizeRow
    <tr><th>Max depth</th><td>$($Stats.MaxDepthReached)</td></tr>
    $depthRow
    <tr><th>Excluded</th><td>$(ConvertTo-HtmlEncoded $excludeText)</td></tr>
  </table>
  <pre class="tree">$(ConvertTo-HtmlEncoded $treeText)</pre>
  <footer>Generated by $(ConvertTo-HtmlEncoded $script:AppName) v$(ConvertTo-HtmlEncoded $script:AppVersion)</footer>
</main>
</body>
</html>
"@
}

function Get-ReportContent {
    param(
        [object]$Tree,
        [hashtable]$Stats,
        [string]$FormatName,
        [bool]$WithSizes,
        [string[]]$ExcludeNames,
        [int]$DepthLimit
    )

    switch ($FormatName) {
        'Console' {
            ConvertTo-TextDocument -Tree $Tree -Stats $Stats -WithSizes $WithSizes `
                -ExcludeNames $ExcludeNames -DepthLimit $DepthLimit
        }
        'Text' {
            ConvertTo-TextDocument -Tree $Tree -Stats $Stats -WithSizes $WithSizes `
                -ExcludeNames $ExcludeNames -DepthLimit $DepthLimit
        }
        'Markdown' {
            ConvertTo-MarkdownDocument -Tree $Tree -Stats $Stats -WithSizes $WithSizes `
                -ExcludeNames $ExcludeNames -DepthLimit $DepthLimit
        }
        'Json' {
            ConvertTo-JsonDocument -Tree $Tree -Stats $Stats -WithSizes $WithSizes `
                -ExcludeNames $ExcludeNames -DepthLimit $DepthLimit
        }
        'Html' {
            ConvertTo-HtmlDocument -Tree $Tree -Stats $Stats -WithSizes $WithSizes `
                -ExcludeNames $ExcludeNames -DepthLimit $DepthLimit
        }
        default {
            throw ("Unsupported format for content generation: {0}" -f $FormatName)
        }
    }
}

function Get-ExistingOutputFiles {
    [CmdletBinding()]
    [OutputType([string[]])]
    param([System.Collections.IDictionary]$OutputPaths)

    $existing = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $OutputPaths) {
        foreach ($key in @($OutputPaths.Keys)) {
            $path = [string]$OutputPaths[$key]
            if (-not [string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path -PathType Leaf)) {
                $existing.Add($path)
            }
        }
    }

    $PSCmdlet.WriteObject([string[]]$existing.ToArray(), $false)
}

function Select-PathsForWrite {
    <#
    .SYNOPSIS
        Filters output paths that are safe to write, prompting when needed.
    #>
    [CmdletBinding()]
    param(
        [System.Collections.IDictionary]$OutputPaths,
        [bool]$InteractiveConfirm,
        [bool]$ForceOverwrite
    )

    $approved = [ordered]@{}
    if ($null -eq $OutputPaths) {
        $PSCmdlet.WriteObject($approved, $false)
        return
    }

    # Do not wrap with @() - helper already returns a single string[] via WriteObject(-enumerate:$false).
    [string[]]$existing = Get-ExistingOutputFiles -OutputPaths $OutputPaths
    $overwriteAllowed = $ForceOverwrite

    if ($existing.Count -gt 0 -and -not $ForceOverwrite) {
        if ($InteractiveConfirm) {
            Write-Host ''
            Write-Host '  The following output file(s) already exist:' -ForegroundColor Yellow
            foreach ($path in $existing) {
                Write-Host ("    - {0}" -f $path) -ForegroundColor Yellow
            }
            $overwriteAllowed = Read-YesNo -Prompt '  Overwrite existing file(s)?' -Default $false
            if (-not $overwriteAllowed) {
                Write-Host '  Existing files will be left unchanged.' -ForegroundColor DarkGray
            }
        }
        else {
            throw ("Refusing to overwrite existing file(s) without -Force:`n  - {0}" -f ($existing -join "`n  - "))
        }
    }

    foreach ($key in @($OutputPaths.Keys)) {
        $path = [string]$OutputPaths[$key]
        if ([string]::IsNullOrWhiteSpace($path)) { continue }

        $isExisting = $existing -contains $path
        if ($isExisting -and -not $overwriteAllowed) {
            continue
        }
        $approved[$key] = $path
    }

    $PSCmdlet.WriteObject($approved, $false)
}

function Write-TreeReport {
    param(
        [object]$Tree,
        [hashtable]$Stats,
        [string]$FormatName,
        [string]$Destination,
        [bool]$WithSizes,
        [string[]]$ExcludeNames,
        [int]$DepthLimit
    )

    $content = Get-ReportContent -Tree $Tree -Stats $Stats -FormatName $FormatName `
        -WithSizes $WithSizes -ExcludeNames $ExcludeNames -DepthLimit $DepthLimit

    $dir = Split-Path -Parent $Destination
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }

    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($Destination, $content, $utf8NoBom)
}

function Read-PostRunAction {
    param(
        [string]$Headline = 'Finished.'
    )
    Write-Host ''
    Write-Host $Headline -ForegroundColor Cyan
    Write-Host '  R) Restart wizard'
    Write-Host '  X) Exit'
    return (Read-Choice -Prompt '  Choose' -Valid @('R', 'X') -Default 'X')
}

function Write-ConsoleReport {
    param(
        [object]$Tree,
        [hashtable]$Stats,
        [bool]$WithSizes,
        [string[]]$ExcludeNames,
        [int]$DepthLimit
    )

    $content = Get-ReportContent -Tree $Tree -Stats $Stats -FormatName 'Console' `
        -WithSizes $WithSizes -ExcludeNames $ExcludeNames -DepthLimit $DepthLimit

    Write-Host ''
    Write-Host $content
}

#endregion

#region Wizard

function Read-FormatSelection {
    <#
    .SYNOPSIS
        Multi-select output destinations. Empty / 0 => Console only.
    #>
    $map = @{
        '0' = 'Console'
        '1' = 'Text'
        '2' = 'Markdown'
        '3' = 'Json'
        '4' = 'Html'
    }

    while ($true) {
        Write-Host '  Select one or more numbers, comma-separated.' -ForegroundColor DarkGray
        Write-Host '  0) Console   (print only - no files; alone or with file formats)'
        Write-Host '  1) Text      (.txt)   - classic tree report'
        Write-Host '  2) Markdown  (.md)    - great for GitHub / docs'
        Write-Host '  3) JSON      (.json)  - machine-readable tree'
        Write-Host '  4) HTML      (.html)  - styled report in a browser'
        Write-Host '  Tip: leave blank for Text file. Enter 0 for console only.' -ForegroundColor DarkGray

        $raw = Read-Host '  Destinations [1*]'
        if ([string]::IsNullOrWhiteSpace($raw)) {
            return @('Text')
        }

        $tokens = @($raw -split '[, ]+' | Where-Object { $_ -ne '' })
        if ($tokens.Count -eq 0) {
            return @('Console')
        }

        $invalid = @($tokens | Where-Object { -not $map.ContainsKey($_) })
        if ($invalid.Count -gt 0) {
            Write-Host ("  Invalid choice(s): {0}. Use 0-4." -f ($invalid -join ', ')) -ForegroundColor Red
            continue
        }

        $selected = @(
            $tokens |
                ForEach-Object { $map[$_] } |
                Select-Object -Unique
        )

        # "None" / only whitespace already handled; if somehow empty, console.
        if ($selected.Count -eq 0) {
            return @('Console')
        }
        return $selected
    }
}

function Invoke-SetupWizard {
    Write-Banner
    Write-Host 'Welcome. A short setup configures the scan, then the report is produced.' -ForegroundColor Gray
    Write-Host 'Press Enter to accept defaults shown with *.' -ForegroundColor DarkGray

    $totalSteps = 7
    $config = [ordered]@{
        Path          = $null
        Formats       = @('Text')
        OutputPath    = $null
        OutputPaths   = @{}
        Exclude       = @()
        MaxDepth      = 0
        ShowSizes     = $false
        IncludeHidden = $false
        FilesOnly     = $false
        DirsOnly      = $false
        OpenWhenDone  = $false
    }

    # Step 1 - path
    Write-StepHeader -Step 1 -Total $totalSteps -Title 'Directory to scan'
    Write-Host '  Tip: paste a full path, or "." for the current folder.' -ForegroundColor DarkGray
    while ($true) {
        $inputPath = Read-Host '  Path'
        if ([string]::IsNullOrWhiteSpace($inputPath)) {
            $inputPath = (Get-Location).Path
            Write-Host ("  Using current directory: {0}" -f $inputPath) -ForegroundColor DarkGray
        }
        $inputPath = $inputPath.Trim().Trim('"')
        if (Test-Path -LiteralPath $inputPath -PathType Container) {
            $config.Path = (Resolve-Path -LiteralPath $inputPath).Path
            break
        }
        Write-Host '  That path is not an existing directory. Try again.' -ForegroundColor Red
    }

    # Step 2 - destinations (multi-select)
    Write-StepHeader -Step 2 -Total $totalSteps -Title 'Output destinations'
    $config.Formats = Read-FormatSelection
    $fileFormats = Get-FileFormatList -Formats $config.Formats
    $wantsConsole = Test-HasConsoleFormat -Formats $config.Formats

    # Step 3 - output path (skipped for console-only)
    Write-StepHeader -Step 3 -Total $totalSteps -Title 'Output location'
    if ($fileFormats.Count -eq 0) {
        Write-Host '  Console only selected - no files will be written.' -ForegroundColor DarkGray
        $config.OutputPath = $null
        $config.OutputPaths = @{}
    }
    else {
        if ($fileFormats.Count -eq 1) {
            $ext = Get-FormatExtension -FormatName $fileFormats[0]
            $defaultOut = Join-Path (Get-Location).Path ("visual_directory_structure{0}" -f $ext)
            Write-Host ("  Writing: {0}" -f ($fileFormats -join ', ')) -ForegroundColor DarkGray
            Write-Host ("  Default file: {0}" -f $defaultOut) -ForegroundColor DarkGray
            Write-Host '  Enter a file path, or a folder to place the default filename there.' -ForegroundColor DarkGray
        }
        else {
            $defaultOut = Join-Path (Get-Location).Path 'visual_directory_structure'
            Write-Host ("  Writing: {0}" -f ($fileFormats -join ', ')) -ForegroundColor DarkGray
            Write-Host ("  Default base: {0}.<ext> (one file per format)" -f $defaultOut) -ForegroundColor DarkGray
            Write-Host '  Enter a folder, or a base path without worrying about the extension.' -ForegroundColor DarkGray
        }

        $outInput = Read-Host '  Output path (Enter for default)'
        if ([string]::IsNullOrWhiteSpace($outInput)) {
            $config.OutputPath = $null
        }
        else {
            $config.OutputPath = $outInput.Trim().Trim('"')
        }
        $config.OutputPaths = Resolve-OutputPathMap -FileFormats $fileFormats -OutputPath $config.OutputPath

        Write-Host '  Planned files:' -ForegroundColor DarkGray
        foreach ($fmt in @($config.OutputPaths.Keys)) {
            Write-Host ("    {0,-9} -> {1}" -f $fmt, $config.OutputPaths[$fmt]) -ForegroundColor DarkGray
        }

        [string[]]$alreadyThere = Get-ExistingOutputFiles -OutputPaths $config.OutputPaths
        if ($alreadyThere.Count -gt 0) {
            Write-Host '  Note: some planned files already exist and will require overwrite confirmation.' -ForegroundColor Yellow
            foreach ($path in $alreadyThere) {
                Write-Host ("    exists: {0}" -f $path) -ForegroundColor Yellow
            }
        }

        if (-not $wantsConsole) {
            if (Read-YesNo -Prompt '  Also print the tree to the console?' -Default $false) {
                $config.Formats = @('Console') + @($config.Formats)
            }
        }
    }

    # Step 4 - excludes
    Write-StepHeader -Step 4 -Total $totalSteps -Title 'Folders to exclude'
    Write-Host '  Exact folder names, comma-separated. Spaces around commas are fine.' -ForegroundColor DarkGray
    Write-Host '  Examples: node_modules, .git, bin, obj' -ForegroundColor DarkGray
    $exInput = Read-Host '  Exclude (Enter for none)'
    [string[]]$config.Exclude = Get-NormalizedExcludeList -Names @($exInput)

    # Step 5 - depth
    Write-StepHeader -Step 5 -Total $totalSteps -Title 'Maximum depth'
    Write-Host '  0 = unlimited. 1 = root children only. 3 is a good preview depth.' -ForegroundColor DarkGray
    while ($true) {
        $depthInput = Read-Host '  Max depth [0*]'
        if ([string]::IsNullOrWhiteSpace($depthInput)) {
            $config.MaxDepth = 0
            break
        }
        $parsed = 0
        if ([int]::TryParse($depthInput, [ref]$parsed) -and $parsed -ge 0 -and $parsed -le 256) {
            $config.MaxDepth = $parsed
            break
        }
        Write-Host '  Enter an integer from 0 to 256.' -ForegroundColor Red
    }

    # Step 6 - options menu
    Write-StepHeader -Step 6 -Total $totalSteps -Title 'Scan options'
    $config.ShowSizes = Read-YesNo -Prompt '  Include file / folder sizes?' -Default $true
    $config.IncludeHidden = Read-YesNo -Prompt '  Include hidden / system items?' -Default $false
    Write-Host '  Listing mode:'
    Write-Host '    1) Files and folders (default)'
    Write-Host '    2) Files only (directories still shown as containers)'
    Write-Host '    3) Folders only'
    $mode = Read-Choice -Prompt '  Choose' -Valid @('1', '2', '3') -Default '1'
    $config.FilesOnly = ($mode -eq '2')
    $config.DirsOnly = ($mode -eq '3')

    # Step 7 - review & confirm
    Write-StepHeader -Step 7 -Total $totalSteps -Title 'Review & confirm'
    [string[]]$fileFormats = Get-FileFormatList -Formats @($config.Formats)
    Write-Host ''
    Write-Host '  Configuration' -ForegroundColor Cyan
    Write-Host ("    Path           : {0}" -f $config.Path)
    Write-Host ("    Destinations   : {0}" -f (@($config.Formats) -join ', '))
    if (@($fileFormats).Count -eq 0) {
        Write-Host '    Output files   : (none - console only)'
    }
    else {
        foreach ($fmt in @($config.OutputPaths.Keys)) {
            Write-Host ("    Output {0,-7}: {1}" -f $fmt, $config.OutputPaths[$fmt])
        }
    }
    $excludeList = @($config.Exclude)
    Write-Host ("    Exclude        : {0}" -f $(if ($excludeList.Count -gt 0) { $excludeList -join ', ' } else { '(none)' }))
    Write-Host ("    Max depth      : {0}" -f $(if ($config.MaxDepth -eq 0) { 'unlimited' } else { $config.MaxDepth }))
    Write-Host ("    Show sizes     : {0}" -f $config.ShowSizes)
    Write-Host ("    Include hidden : {0}" -f $config.IncludeHidden)
    $listing = if ($config.DirsOnly) { 'folders only' } elseif ($config.FilesOnly) { 'files (+ dir containers)' } else { 'files and folders' }
    Write-Host ("    Listing        : {0}" -f $listing)
    Write-Host ''

    if (-not (Read-YesNo -Prompt '  Generate report now?' -Default $true)) {
        Write-Host ''
        Write-Host 'Cancelled. Nothing was written.' -ForegroundColor Yellow
        return $null
    }

    if (@($fileFormats).Count -gt 0) {
        $defaultOpen = @($fileFormats) -contains 'Html'
        $config.OpenWhenDone = Read-YesNo -Prompt '  Open output file(s) when finished?' -Default $defaultOpen
    }
    else {
        $config.OpenWhenDone = $false
    }
    return $config
}

#endregion

#region Main

function Invoke-DirectoryTreeGenerator {
    param([hashtable]$Config)

    Write-Host ''
    Write-Host 'Running scan...' -ForegroundColor Cyan

    # Do not wrap these helpers in @() - they already return a single string[] / map
    # via WriteObject(-enumerate:$false). Extra @() would nest them.
    [string[]]$formats = Get-NormalizedFormatList -Formats @($Config.Formats)
    [string[]]$fileFormats = Get-FileFormatList -Formats $formats
    $wantsConsole = Test-HasConsoleFormat -Formats $formats

    $existingPaths = $Config['OutputPaths']
    $existingCount = 0
    if ($null -ne $existingPaths -and $existingPaths -is [System.Collections.IDictionary]) {
        $existingCount = @($existingPaths.Keys).Count
    }
    if ($existingCount -eq 0) {
        $Config['OutputPaths'] = Resolve-OutputPathMap -FileFormats $fileFormats -OutputPath $Config['OutputPath']
    }

    $interactiveConfirm = [bool]$Config['InteractiveConfirm']
    $forceOverwrite = [bool]$Config['ForceOverwrite']
    $writablePaths = Select-PathsForWrite `
        -OutputPaths $Config['OutputPaths'] `
        -InteractiveConfirm $interactiveConfirm `
        -ForceOverwrite $forceOverwrite

    # Default / FilesOnly: files + directory containers.
    # DirsOnly: directories only (ListFiles = $false).
    $listFiles = -not [bool]$Config.DirsOnly

    $result = Get-DirectoryTree `
        -RootPath $Config.Path `
        -ExcludeNames $Config.Exclude `
        -DepthLimit $Config.MaxDepth `
        -IncludeHiddenItems ([bool]$Config.IncludeHidden) `
        -ListFiles $listFiles `
        -CollectSizes ([bool]$Config.ShowSizes)

    if ($wantsConsole) {
        Write-ConsoleReport `
            -Tree $result.Tree `
            -Stats $result.Stats `
            -WithSizes ([bool]$Config.ShowSizes) `
            -ExcludeNames $Config.Exclude `
            -DepthLimit $Config.MaxDepth
    }

    $written = [System.Collections.Generic.List[string]]::new()
    $skipped = [System.Collections.Generic.List[string]]::new()

    foreach ($fmt in $fileFormats) {
        $planned = [string]$Config['OutputPaths'][$fmt]
        if ([string]::IsNullOrWhiteSpace($planned)) {
            throw ("No output path resolved for format '{0}'." -f $fmt)
        }

        if (-not $writablePaths.Contains($fmt)) {
            $skipped.Add($planned)
            continue
        }

        $dest = [string]$writablePaths[$fmt]
        Write-TreeReport `
            -Tree $result.Tree `
            -Stats $result.Stats `
            -FormatName $fmt `
            -Destination $dest `
            -WithSizes ([bool]$Config.ShowSizes) `
            -ExcludeNames $Config.Exclude `
            -DepthLimit $Config.MaxDepth
        $written.Add($dest)
    }

    Write-Host ''
    Write-Host 'Done.' -ForegroundColor Green
    Write-Host ("  Folders : {0}" -f $result.Stats.FolderCount)
    Write-Host ("  Files   : {0}" -f $result.Stats.FileCount)
    if ($Config.ShowSizes) {
        Write-Host ("  Size    : {0}" -f (Format-ByteSize -Bytes $result.Stats.TotalBytes))
    }
    Write-Host ("  Destinations : {0}" -f ($formats -join ', '))
    if ($result.Stats.InaccessibleFolders -gt 0) {
        Write-Host ("  Inaccessible : {0} folder(s) skipped (access denied or unreadable)" -f $result.Stats.InaccessibleFolders) -ForegroundColor Yellow
    }
    if ($written.Count -eq 0 -and $skipped.Count -eq 0) {
        Write-Host '  Output files : (none - console only)'
    }
    else {
        foreach ($path in $written) {
            Write-Host ("  Wrote   : {0}" -f $path)
        }
        foreach ($path in $skipped) {
            Write-Host ("  Skipped : {0} (exists; not overwritten)" -f $path) -ForegroundColor Yellow
        }
    }
    Write-Host ''

    if ($Config.OpenWhenDone) {
        foreach ($path in $written) {
            if (Test-Path -LiteralPath $path) {
                try {
                    Invoke-Item -LiteralPath $path
                }
                catch {
                    Write-Warning ("Could not open output '{0}': {1}" -f $path, $_.Exception.Message)
                }
            }
        }
    }

    return $result
}

function Main {
    $isInteractive = -not $NonInteractive -and [string]::IsNullOrWhiteSpace($Path)

    if ($FilesOnly -and $DirsOnly) {
        throw 'Use only one of -FilesOnly or -DirsOnly.'
    }

    if ($isInteractive) {
        while ($true) {
            try {
                $wizardConfig = Invoke-SetupWizard
                if ($null -eq $wizardConfig) {
                    $action = Read-PostRunAction -Headline 'Wizard cancelled.'
                    if ($action -eq 'R') { continue }
                    break
                }

                $wizardConfig['InteractiveConfirm'] = $true
                $wizardConfig['ForceOverwrite'] = $false
                Invoke-DirectoryTreeGenerator -Config $wizardConfig | Out-Null

                $action = Read-PostRunAction -Headline 'Finished.'
                if ($action -eq 'R') { continue }
                break
            }
            catch {
                Write-Host ''
                Write-Host ("[ERROR] {0}" -f $_.Exception.Message) -ForegroundColor Red
                if ($env:WVDTG_DEBUG -eq '1') {
                    Write-Host $_.ScriptStackTrace -ForegroundColor DarkYellow
                }

                Write-Host ''
                Write-Host 'The scan could not finish cleanly.' -ForegroundColor Yellow
                Write-Host 'Tips:' -ForegroundColor Yellow
                Write-Host '  - Some folders need admin rights or are locked by another program.' -ForegroundColor DarkGray
                Write-Host '  - Try excluding locked folders, lowering Max depth, or running as Administrator.' -ForegroundColor DarkGray
                Write-Host '  - Console-only / a smaller path is useful for a quick retry.' -ForegroundColor DarkGray

                $action = Read-PostRunAction -Headline 'You can restart the wizard or exit.'
                if ($action -eq 'R') { continue }
                break
            }
        }
        exit 0
    }

    # Non-interactive / parameterized path
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'When using -NonInteractive (or any advanced switch without the wizard), -Path is required.'
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw ("Directory does not exist: {0}" -f $Path)
    }

    $resolvedPath = (Resolve-Path -LiteralPath $Path).Path
    [string[]]$formats = Get-NormalizedFormatList -Formats $Format
    [string[]]$fileFormats = Get-FileFormatList -Formats $formats
    $outputPaths = Resolve-OutputPathMap -FileFormats $fileFormats -OutputPath $OutputPath

    $config = @{
        Path               = $resolvedPath
        Formats            = $formats
        OutputPath         = $OutputPath
        OutputPaths        = $outputPaths
        Exclude            = (Get-NormalizedExcludeList -Names $Exclude)
        MaxDepth           = $MaxDepth
        ShowSizes          = [bool]$ShowSizes
        IncludeHidden      = [bool]$IncludeHidden
        FilesOnly          = [bool]$FilesOnly
        DirsOnly           = [bool]$DirsOnly
        OpenWhenDone       = [bool]$OpenWhenDone
        InteractiveConfirm = $false
        ForceOverwrite     = [bool]$Force
    }

    Invoke-DirectoryTreeGenerator -Config $config | Out-Null
}

# Run when executed as a script. Skip when:
# - dot-sourced, or
# - WVDTG_DOTSOURCE=1 (used by Pester to load functions without invoking Main)
$script:IsDotSourced = $MyInvocation.InvocationName -eq '.' -or
    $MyInvocation.Line -match '^\s*\.\s+'
$script:SkipMain = $script:IsDotSourced -or ($env:WVDTG_DOTSOURCE -eq '1')

if (-not $script:SkipMain) {
    try {
        Main
    }
    catch {
        Write-Host ''
        Write-Host ("[ERROR] {0}" -f $_.Exception.Message) -ForegroundColor Red
        if ($env:WVDTG_DEBUG -eq '1') {
            Write-Host $_.ScriptStackTrace -ForegroundColor DarkYellow
        }
        if ($NonInteractive) {
            exit 1
        }
        Write-Host 'Press Enter to close...' -ForegroundColor DarkGray
        [void](Read-Host)
        exit 1
    }
}

#endregion
