#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Initialize minimal Spec Kit project state inside a target repository.

.DESCRIPTION
    Creates only the per-repository state files required by speckit@ai-armory
    (no duplicated skills, scripts, or default templates):
      - .specify/.gitignore
      - .specify/init-options.json
      - .specify/integration.json
      - .specify/memory/constitution.md (created from bundled template if absent)
      - .specify/extensions.yml (optional, when -WithGitHooks is specified)

.PARAMETER TargetDir
    Target repository directory. Defaults to current working directory.

.PARAMETER Agent
    Target AI coding agent integration: 'copilot' (default), 'claude', or 'codex'.

.PARAMETER FeatureNumbering
    Feature directory numbering strategy: 'sequential' (default) or 'timestamp'.

.PARAMETER WithGitHooks
    Also generate .specify/extensions.yml enabling the bundled git extension hooks
    (before_specify feature branch creation + optional auto-commit hooks) and a local
    .specify/extensions/git/git-config.yml override template.

.PARAMETER Force
    Overwrite existing generated config files (never overwrites constitution.md unless
    it does not exist, to protect project principles).

.EXAMPLE
    .\plugins\speckit\scripts\init-min-repo.ps1 -TargetDir D:\repos\your-service-repo

.EXAMPLE
    .\plugins\speckit\scripts\init-min-repo.ps1 -TargetDir . -Agent claude -WithGitHooks
#>
[CmdletBinding()]
param(
    [string]$TargetDir = (Get-Location).Path,

    [ValidateSet('copilot', 'claude', 'codex')]
    [string]$Agent = 'copilot',

    [ValidateSet('sequential', 'timestamp')]
    [string]$FeatureNumbering = 'sequential',

    [switch]$WithGitHooks,

    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$resolvedTarget = Resolve-Path -LiteralPath $TargetDir -ErrorAction SilentlyContinue
if (-not $resolvedTarget -or -not (Test-Path -LiteralPath $resolvedTarget.Path -PathType Container)) {
    throw "Target directory does not exist: $TargetDir"
}

$repoRoot = $resolvedTarget.Path
$pluginRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$specifyDir = Join-Path $repoRoot '.specify'
$memoryDir = Join-Path $specifyDir 'memory'

New-Item -ItemType Directory -Path $memoryDir -Force | Out-Null

$created = @()
$skipped = @()

function Write-Utf8File {
    param(
        [string]$Path,
        [string]$Content,
        [bool]$AllowOverwrite
    )
    if ((Test-Path -LiteralPath $Path) -and -not $AllowOverwrite) {
        $script:skipped += $Path
        return
    }
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
    $script:created += $Path
}

# 1. .specify/.gitignore (aligned with upstream Spec Kit default)
$gitignoreContent = @"
# Machine-local Spec Kit state — not meant to be shared.
# Managed by the Specify CLI; safe to edit (your changes are preserved on refresh).

# Local pointer to the current feature directory. Rewritten every time you
# switch features, so it is per-checkout state rather than something to share.
feature.json

# Per-machine extension config overrides.
extensions/*/local-config.yml

# Executable adapter packages and their per-checkout provenance registry.
# Execution consent is stored separately in the user's local trust registry.
integrations/packages/
integrations/packages.json
"@ + "`n"
Write-Utf8File -Path (Join-Path $specifyDir '.gitignore') -Content $gitignoreContent -AllowOverwrite:$Force

# 2. .specify/init-options.json (aligned with upstream Spec Kit CLI schema)
$initOptions = [ordered]@{
    ai = $Agent
    ai_skills = $true
    allow_symlinks = $false
    feature_numbering = $FeatureNumbering
    here = $true
    integration = $Agent
    script = 'ps'
    speckit_version = '1.4.5'
} | ConvertTo-Json -Depth 4
Write-Utf8File -Path (Join-Path $specifyDir 'init-options.json') -Content ($initOptions + "`n") -AllowOverwrite:$Force

# 3. .specify/integration.json (aligned with upstream Spec Kit CLI schema)
$integrationSettings = [ordered]@{}
$integrationSettings[$Agent] = [ordered]@{
    script = 'ps'
    invoke_separator = '-'
}
$integrationJson = [ordered]@{
    version = '1.4.5'
    integration_state_schema = 1
    installed_integrations = @($Agent)
    integration_settings = $integrationSettings
    integration = $Agent
    default_integration = $Agent
} | ConvertTo-Json -Depth 5
Write-Utf8File -Path (Join-Path $specifyDir 'integration.json') -Content ($integrationJson + "`n") -AllowOverwrite:$Force

# 4. .specify/memory/constitution.md (never overwrite existing constitution)
$constitutionPath = Join-Path $memoryDir 'constitution.md'
if (-not (Test-Path -LiteralPath $constitutionPath)) {
    $bundledConstitution = Join-Path $pluginRoot 'templates\constitution-template.md'
    if (Test-Path -LiteralPath $bundledConstitution -PathType Leaf) {
        Copy-Item -LiteralPath $bundledConstitution -Destination $constitutionPath
        $created += $constitutionPath
    } else {
        Write-Utf8File -Path $constitutionPath -Content "# Project Constitution`n" -AllowOverwrite:$false
    }
} else {
    $skipped += $constitutionPath
}

# 5. Optional git extension hooks & config override
if ($WithGitHooks) {
    $extensionsYml = @"
# Spec Kit extension hook registrations (managed for speckit@ai-armory)
hooks:
  before_specify:
    - extension: git
      command: speckit.git.feature
      enabled: true
      optional: true
      prompt: Create a feature branch before generating the specification?
      description: Automatically create and checkout a git feature branch
      condition: null
  after_specify:
    - extension: git
      command: speckit.git.commit
      enabled: true
      optional: true
      prompt: Auto-commit specification changes?
      description: Auto-commit after specify (controlled by git-config.yml)
      condition: null
  after_plan:
    - extension: git
      command: speckit.git.commit
      enabled: true
      optional: true
      prompt: Auto-commit plan changes?
      description: Auto-commit after plan (controlled by git-config.yml)
      condition: null
  after_tasks:
    - extension: git
      command: speckit.git.commit
      enabled: true
      optional: true
      prompt: Auto-commit tasks changes?
      description: Auto-commit after tasks (controlled by git-config.yml)
      condition: null
  after_implement:
    - extension: git
      command: speckit.git.commit
      enabled: true
      optional: true
      prompt: Auto-commit implementation changes?
      description: Auto-commit after implement (controlled by git-config.yml)
      condition: null
"@
    Write-Utf8File -Path (Join-Path $specifyDir 'extensions.yml') -Content $extensionsYml -AllowOverwrite:$Force

    $gitConfigTarget = Join-Path $specifyDir 'extensions\git\git-config.yml'
    $bundledGitConfig = Join-Path $pluginRoot 'extensions\git\git-config.yml'
    if ((Test-Path -LiteralPath $bundledGitConfig -PathType Leaf) -and ($Force -or -not (Test-Path -LiteralPath $gitConfigTarget))) {
        $gitConfigParent = Split-Path -Parent $gitConfigTarget
        New-Item -ItemType Directory -Path $gitConfigParent -Force | Out-Null
        Copy-Item -LiteralPath $bundledGitConfig -Destination $gitConfigTarget -Force
        $created += $gitConfigTarget
    } elseif (Test-Path -LiteralPath $gitConfigTarget) {
        $skipped += $gitConfigTarget
    }
}

Write-Host "Initialized minimal Spec Kit state in: $repoRoot"
if ($created.Count -gt 0) {
    Write-Host "Created / Updated:"
    $created | ForEach-Object { Write-Host "  + $_" }
}
if ($skipped.Count -gt 0) {
    Write-Host "Skipped (already exists):"
    $skipped | ForEach-Object { Write-Host "  = $_" }
}
