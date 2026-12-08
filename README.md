# my-ai-skills

Personal agent skills packaged as an [Agent Plugins 1.0](https://agent-plugins.org) plugin.

## Skills

| Skill | Purpose |
| --- | --- |
| [`configure-troubleshoot-oppro`](skills/configure-troubleshoot-oppro/SKILL.md) | Configure and troubleshoot OP Pro / Jigsaw servers and field devices (JAMS, GVOS, network moves, MASEP 2.26/3.x/4.x). |
| [`oppro-distro`](skills/oppro-distro/SKILL.md) | Set up, run, configure and debug OpPro Distro, the Docker-based local OP Pro stack with Emoo/MASEP virtual targets (`src/run`, `launcher.env`/`distro.env`, host preparation). |

## Install in VS Code

Install from your **local** VS Code (not a remote window) so the skills are forwarded to every remote session:

1. Command Palette → **Chat: Install Plugin from Source**.
2. Enter `https://github.com/Tassio-Hex/my-ai-skills` and choose **User**.

## Set up a new machine (Claude Code)

On a new Windows PC, run `setup.ps1`. It installs Git (winget) if needed, clones or updates this repository and links each `skills/<name>` folder into `~/.claude/skills`, so every chat loads the skills and a `git pull` updates them.

```powershell
git clone git@github.com:Tassio-Hex/my-ai-skills.git D:\repositorios\my-ai-skills
D:\repositorios\my-ai-skills\setup.ps1
```

Without Git yet, download `setup.ps1` from GitHub and run it; it installs Git and clones the repository. SSH keys are **not** copied: generate a new one on each machine (`ssh-keygen -t ed25519`) and authorize it on GitHub and on the servers.

## Add a skill

Create `skills/<skill-name>/SKILL.md` with YAML frontmatter. `name` must match the folder name and use only lowercase letters, numbers and hyphens:

```markdown
---
name: skill-name
description: What it does and when to use it.
---
```
