<#
.SYNOPSIS
  Sets up my-ai-skills on a new Windows machine.

.DESCRIPTION
  1. Installs Git via winget if it is missing.
  2. Clones the repository (or fast-forwards it if it already exists).
  3. Links every skills/<name> folder into the Claude skills directory with a
     junction, so a `git pull` updates the skills everywhere.

  Does NOT copy SSH keys. Generate a new key on each machine and authorize it
  on the servers and on GitHub.

.EXAMPLE
  .\setup.ps1
  .\setup.ps1 -RepoRoot D:\repositorios\my-ai-skills
  .\setup.ps1 -SkillsDir C:\temp\skills-test
#>
[CmdletBinding()]
param(
    [string]$RepoUrl   = 'git@github.com:Tassio-Hex/my-ai-skills.git',
    [string]$RepoRoot  = $(if (Test-Path 'D:\') { 'D:\repositorios\my-ai-skills' } else { Join-Path $env:USERPROFILE 'repositorios\my-ai-skills' }),
    [string]$SkillsDir = (Join-Path $env:USERPROFILE '.claude\skills')
)

$ErrorActionPreference = 'Stop'

function Update-PathFromRegistry {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user    = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user"
}

# 1. Git
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host 'Git not found. Installing with winget...'
    winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
    Update-PathFromRegistry
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw 'Git was installed but is not on PATH yet. Open a new terminal and run setup.ps1 again.'
    }
}

# 2. Clone or update
if (Test-Path (Join-Path $RepoRoot '.git')) {
    Write-Host "Updating $RepoRoot"
    git -C $RepoRoot pull --ff-only
    if ($LASTEXITCODE -ne 0) { throw 'git pull failed (local changes or diverged history). Resolve it manually.' }
} elseif (Test-Path $RepoRoot) {
    throw "$RepoRoot exists but is not a git repository. Choose another -RepoRoot."
} else {
    $parent = Split-Path $RepoRoot -Parent
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent | Out-Null }
    Write-Host "Cloning $RepoUrl into $RepoRoot"
    git clone $RepoUrl $RepoRoot
    if ($LASTEXITCODE -ne 0) {
        throw 'git clone failed. For an SSH URL, make sure this machine has a key authorized on GitHub (or pass -RepoUrl with the HTTPS URL).'
    }
}

# 3. Link skills
if (-not (Test-Path $SkillsDir)) { New-Item -ItemType Directory -Path $SkillsDir -Force | Out-Null }

$skillsSource = Join-Path $RepoRoot 'skills'

# Remove stale links: junctions that point into this repository's skills/ folder
# but whose target no longer exists (skill renamed or deleted). Only the link is
# removed, never the target.
foreach ($stale in Get-ChildItem $SkillsDir -Force -Directory | Where-Object { $_.LinkType -eq 'Junction' }) {
    $target = @($stale.Target)[0]
    if ($target -and $target.StartsWith($skillsSource, [StringComparison]::OrdinalIgnoreCase) -and -not (Test-Path $target)) {
        [System.IO.Directory]::Delete($stale.FullName)
        Write-Host "removed  $($stale.Name) (stale link to $target)"
    }
}

$linked = 0
foreach ($skill in Get-ChildItem $skillsSource -Directory) {
    if (-not (Test-Path (Join-Path $skill.FullName 'SKILL.md'))) { continue }

    $link = Join-Path $SkillsDir $skill.Name
    $existing = Get-Item $link -Force -ErrorAction SilentlyContinue

    if ($existing) {
        $isJunction = $existing.LinkType -eq 'Junction'
        $sameTarget = $isJunction -and (@($existing.Target) -contains $skill.FullName)
        if ($sameTarget) { Write-Host "ok       $($skill.Name) (already linked)"; $linked++; continue }
        Write-Warning "skipped  $($skill.Name): $link already exists and is not a link to this repository."
        continue
    }

    New-Item -ItemType Junction -Path $link -Target $skill.FullName | Out-Null
    Write-Host "linked   $($skill.Name) -> $($skill.FullName)"
    $linked++
}

Write-Host ''
Write-Host "Done. $linked skill(s) available in $SkillsDir"
Write-Host 'Reminder: SSH keys are not copied. Create one on this machine (ssh-keygen -t ed25519) and authorize it on GitHub and on the servers.'
