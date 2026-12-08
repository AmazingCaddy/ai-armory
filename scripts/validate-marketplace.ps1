#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Validate ai-armory marketplace manifests, plugin manifests, skill frontmatters,
    and repository hygiene.

.DESCRIPTION
    Performs the following checks:
      1. Both .claude-plugin/marketplace.json and .github/plugin/marketplace.json
         exist, are valid JSON, and have identical contents.
      2. Each plugin entry has a valid source directory inside the repository.
      3. Each plugin's plugin.json conforms to Agent Plugins 1.0 closed schema
         (allowed top-level properties only, valid $schema, matching name).
      4. Each plugin's .claude-plugin/plugin.json is valid JSON, has matching name,
         and any declared skills paths exist.
      5. Every skills/<dir>/SKILL.md has valid YAML frontmatter with a kebab-case
         name matching its directory name and a non-empty description.
      6. Repository contains no leftover internal/personal identifiers.
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
)

$ErrorActionPreference = 'Stop'

$errors = [System.Collections.Generic.List[string]]::new()
$passed = [System.Collections.Generic.List[string]]::new()

function Add-Error([string]$Message) {
    $script:errors.Add($Message)
    Write-Host "[FAIL] $Message" -ForegroundColor Red
}

function Add-Pass([string]$Message) {
    $script:passed.Add($Message)
    Write-Host "[PASS] $Message" -ForegroundColor Green
}

function Read-JsonFile([string]$Path, [string]$Label) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Add-Error "$Label does not exist: $Path"
        return $null
    }
    try {
        $raw = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
        return ($raw | ConvertFrom-Json -Depth 20)
    } catch {
        Add-Error "$Label is not valid JSON ($Path): $($_.Exception.Message)"
        return $null
    }
}

function Parse-Frontmatter([string]$FilePath) {
    $content = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
    $normalized = $content -replace "`r`n", "`n"
    if (-not $normalized.StartsWith("---`n")) {
        return $null
    }
    $endIdx = $normalized.IndexOf("`n---`n", 4)
    if ($endIdx -lt 0) {
        if ($normalized.EndsWith("`n---")) {
            $endIdx = $normalized.Length - 4
        } else {
            return $null
        }
    }
    $block = $normalized.Substring(4, $endIdx - 4)
    $fields = @{}
    $lines = $block -split "`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -match '^([A-Za-z0-9_-]+):\s*(.*)$') {
            $key = $Matches[1]
            $val = $Matches[2].Trim()
            if ($val -in @('|', '>', '|-', '>-')) {
                $multiline = [System.Collections.Generic.List[string]]::new()
                while (($i + 1) -lt $lines.Count -and $lines[$i + 1] -match '^\s+(.*)$') {
                    $i++
                    $multiline.Add($Matches[1])
                }
                $val = ($multiline -join ' ').Trim()
            } else {
                if (($val.StartsWith('"') -and $val.EndsWith('"')) -or ($val.StartsWith("'") -and $val.EndsWith("'"))) {
                    if ($val.Length -ge 2) {
                        $val = $val.Substring(1, $val.Length - 2)
                    }
                }
            }
            $fields[$key] = $val
        }
    }
    return $fields
}

Write-Host "Validating marketplace repository at: $RepoRoot"

# 1. Validate dual marketplace.json files exist, parse as JSON, and match identically
$claudeMarketplacePath = Join-Path $RepoRoot '.claude-plugin\marketplace.json'
$githubMarketplacePath = Join-Path $RepoRoot '.github\plugin\marketplace.json'

$claudeMarketplace = Read-JsonFile -Path $claudeMarketplacePath -Label '.claude-plugin/marketplace.json'
$githubMarketplace = Read-JsonFile -Path $githubMarketplacePath -Label '.github/plugin/marketplace.json'

if ($null -ne $claudeMarketplace -and $null -ne $githubMarketplace) {
    $rawClaude = ([System.IO.File]::ReadAllText($claudeMarketplacePath, [System.Text.Encoding]::UTF8)) -replace "`r`n", "`n"
    $rawGithub = ([System.IO.File]::ReadAllText($githubMarketplacePath, [System.Text.Encoding]::UTF8)) -replace "`r`n", "`n"
    if ($rawClaude -ceq $rawGithub) {
        Add-Pass 'Root marketplace manifests (.claude-plugin/marketplace.json & .github/plugin/marketplace.json) are valid JSON and identical.'
    } else {
        Add-Error 'Root marketplace manifests differ between .claude-plugin/marketplace.json and .github/plugin/marketplace.json.'
    }
}

# 2. Validate marketplace metadata & plugins array
$allowedAgentPlugin10Props = @(
    '$schema',
    'name',
    'version',
    'description',
    'author',
    'homepage',
    'repository',
    'license',
    'keywords'
)
$expectedSchemaUrl = 'https://agent-plugins.org/schemas/1.0.0/plugin.schema.json'
$kebabRegex = '^[a-z0-9]+(-[a-z0-9]+)*$'

if ($null -ne $claudeMarketplace) {
    if ([string]::IsNullOrWhiteSpace($claudeMarketplace.name)) {
        Add-Error 'marketplace.json missing non-empty "name".'
    } elseif ($claudeMarketplace.name -notmatch $kebabRegex) {
        Add-Error "marketplace.json name '$($claudeMarketplace.name)' is not kebab-case."
    } else {
        Add-Pass "Marketplace name valid: $($claudeMarketplace.name)"
    }

    if (-not $claudeMarketplace.owner -or [string]::IsNullOrWhiteSpace($claudeMarketplace.owner.name)) {
        Add-Error 'marketplace.json missing non-empty "owner.name".'
    }

    $plugins = @($claudeMarketplace.plugins)
    if ($plugins.Count -eq 0) {
        Add-Error 'marketplace.json "plugins" array is empty.'
    }

    $seenPluginNames = [System.Collections.Generic.HashSet[string]]::new()
    $normalizedRepoRoot = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')

    foreach ($entry in $plugins) {
        $pName = $entry.name
        if ([string]::IsNullOrWhiteSpace($pName)) {
            Add-Error 'A plugin entry in marketplace.json is missing "name".'
            continue
        }
        if (-not $seenPluginNames.Add($pName)) {
            Add-Error "Duplicate plugin name in marketplace.json: $pName"
        }
        if ($pName -notmatch $kebabRegex) {
            Add-Error "Plugin name '$pName' in marketplace.json is not kebab-case."
        }
        if ([string]::IsNullOrWhiteSpace($entry.source)) {
            Add-Error "Plugin '$pName' is missing 'source' in marketplace.json."
            continue
        }

        $sourceFullPath = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $entry.source))
        $insideRepo = $sourceFullPath.Equals($normalizedRepoRoot, [System.StringComparison]::OrdinalIgnoreCase) -or
            $sourceFullPath.StartsWith($normalizedRepoRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)

        if (-not $insideRepo) {
            Add-Error "Plugin '$pName' source escapes repository root: $($entry.source)"
            continue
        }
        if (-not (Test-Path -LiteralPath $sourceFullPath -PathType Container)) {
            Add-Error "Plugin '$pName' source directory does not exist: $($entry.source)"
            continue
        }
        Add-Pass "Plugin '$pName' source exists: $($entry.source)"

        # 3. Validate Agent Plugins 1.0 plugin.json (closed schema)
        $agentPluginJsonPath = Join-Path $sourceFullPath 'plugin.json'
        $agentPluginJson = Read-JsonFile -Path $agentPluginJsonPath -Label "$($entry.source)/plugin.json"
        if ($null -ne $agentPluginJson) {
            $propNames = @($agentPluginJson.PSObject.Properties.Name)
            $disallowed = @($propNames | Where-Object { $_ -notin $allowedAgentPlugin10Props })
            if ($disallowed.Count -gt 0) {
                Add-Error "Plugin '$pName' plugin.json violates Agent Plugins 1.0 closed schema; disallowed field(s): $($disallowed -join ', ')"
            }
            if ($agentPluginJson.'$schema' -ne $expectedSchemaUrl) {
                Add-Error "Plugin '$pName' plugin.json `$schema must be '$expectedSchemaUrl' (got '$($agentPluginJson.'$schema')')."
            }
            if ($agentPluginJson.name -ne $pName) {
                Add-Error "Plugin '$pName' plugin.json name '$($agentPluginJson.name)' does not match marketplace entry '$pName'."
            }
            if ([string]::IsNullOrWhiteSpace($agentPluginJson.version)) {
                Add-Error "Plugin '$pName' plugin.json missing non-empty 'version'."
            }
            if ([string]::IsNullOrWhiteSpace($agentPluginJson.description)) {
                Add-Error "Plugin '$pName' plugin.json missing non-empty 'description'."
            }
            if ($disallowed.Count -eq 0 -and $agentPluginJson.'$schema' -eq $expectedSchemaUrl -and $agentPluginJson.name -eq $pName) {
                Add-Pass "Plugin '$pName' plugin.json complies with Agent Plugins 1.0 schema."
            }
        }

        # 4. Validate Claude Code .claude-plugin/plugin.json
        $claudePluginJsonPath = Join-Path $sourceFullPath '.claude-plugin\plugin.json'
        $claudePluginJson = Read-JsonFile -Path $claudePluginJsonPath -Label "$($entry.source)/.claude-plugin/plugin.json"
        if ($null -ne $claudePluginJson) {
            if ($claudePluginJson.name -ne $pName) {
                Add-Error "Plugin '$pName' .claude-plugin/plugin.json name '$($claudePluginJson.name)' does not match marketplace entry '$pName'."
            } else {
                Add-Pass "Plugin '$pName' .claude-plugin/plugin.json valid and name matches."
            }
            if ($null -ne $claudePluginJson.skills) {
                $skillPaths = @($claudePluginJson.skills)
                foreach ($sp in $skillPaths) {
                    $resolvedSkillPath = [System.IO.Path]::GetFullPath((Join-Path $sourceFullPath $sp))
                    if (-not (Test-Path -LiteralPath $resolvedSkillPath -PathType Container)) {
                        Add-Error "Plugin '$pName' .claude-plugin/plugin.json references missing skills path: $sp"
                    }
                }
            }
        }

        # 5. Validate skills/<dir>/SKILL.md frontmatter
        $skillsDir = Join-Path $sourceFullPath 'skills'
        if (Test-Path -LiteralPath $skillsDir -PathType Container) {
            $skillDirs = @(Get-ChildItem -LiteralPath $skillsDir -Directory | Sort-Object Name)
            $skillCount = 0
            $skillFailuresBefore = $errors.Count
            foreach ($dir in $skillDirs) {
                $dirName = $dir.Name
                $skillFile = Join-Path $dir.FullName 'SKILL.md'
                if (-not (Test-Path -LiteralPath $skillFile -PathType Leaf)) {
                    Add-Error "Skill directory missing SKILL.md: $($entry.source)/skills/$dirName"
                    continue
                }
                if ($dirName -notmatch $kebabRegex) {
                    Add-Error "Skill directory name is not kebab-case: $dirName"
                }
                $fm = Parse-Frontmatter -FilePath $skillFile
                if ($null -eq $fm) {
                    Add-Error "Missing or malformed YAML frontmatter in: $($entry.source)/skills/$dirName/SKILL.md"
                    continue
                }
                $fmName = $fm['name']
                $fmDesc = $fm['description']
                if ([string]::IsNullOrWhiteSpace($fmName)) {
                    Add-Error "Missing 'name' in frontmatter: $($entry.source)/skills/$dirName/SKILL.md"
                } else {
                    if ($fmName -notmatch $kebabRegex) {
                        Add-Error "Frontmatter name '$fmName' is not kebab-case in: $($entry.source)/skills/$dirName/SKILL.md"
                    }
                    if ($fmName -cne $dirName) {
                        Add-Error "Frontmatter name '$fmName' does not match directory '$dirName' in: $($entry.source)/skills/$dirName/SKILL.md"
                    }
                }
                if ([string]::IsNullOrWhiteSpace($fmDesc)) {
                    Add-Error "Missing or empty 'description' in frontmatter: $($entry.source)/skills/$dirName/SKILL.md"
                }
                $skillCount++
            }
            if ($errors.Count -eq $skillFailuresBefore) {
                Add-Pass "Plugin '$pName' validated $skillCount skill(s) in skills/ (kebab-case name matches dir, description non-empty)."
            }
        }
    }
}

# 6. Hygiene check: ensure no internal/legacy identifiers remain anywhere in repo
$forbiddenTerms = @(
    ('wangwenb' + '_microsoft'),
    ('CMD-Svc' + '-Tenant')
)
$hygieneHits = [System.Collections.Generic.List[string]]::new()
$allFiles = Get-ChildItem -LiteralPath $RepoRoot -Recurse -File -Force | Where-Object {
    $rel = $_.FullName.Substring($RepoRoot.Length).TrimStart('\', '/')
    -not ($rel -match '(^|[\\/])\.git([\\/]|$)')
}
foreach ($file in $allFiles) {
    try {
        $text = [System.IO.File]::ReadAllText($file.FullName, [System.Text.Encoding]::UTF8)
    } catch {
        continue
    }
    foreach ($term in $forbiddenTerms) {
        if ($text.IndexOf($term, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $relPath = $file.FullName.Substring($RepoRoot.Length).TrimStart('\', '/')
            $hygieneHits.Add("$relPath (contains forbidden term '$term')")
        }
    }
}
if ($hygieneHits.Count -gt 0) {
    foreach ($hit in $hygieneHits) {
        Add-Error "Hygiene check failed: $hit"
    }
} else {
    Add-Pass 'Repository hygiene check passed (no leftover internal identifiers).'
}

Write-Host ""
Write-Host "Summary: $($passed.Count) passed, $($errors.Count) failed."
if ($errors.Count -gt 0) {
    exit 1
}
exit 0
