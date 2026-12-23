# my-ai-skills

Personal agent skills for day-to-day OP Pro / Jigsaw work, packaged as an [Agent Plugins 1.0](https://agent-plugins.org) plugin. They are read by Claude Code and by Copilot in VS Code.

## Skills

| Skill | Use it when | Main files |
| --- | --- | --- |
| [`oppro-server-ops`](skills/oppro-server-ops/SKILL.md) | Working on **real OP Pro / Jigsaw servers and field equipment**: fresh install, restored or cloned VM, network/IP move, VPN, JAMS/GVOS/PostgreSQL faults, MASEP 2.26 / 3.x / 4.x device connectivity. | `SKILL.md`, [`references/field-lessons.md`](skills/oppro-server-ops/references/field-lessons.md) (commands, logs and symptom → cause patterns from real incidents), [`references/masep4-core-display-update-install-ota.md`](skills/oppro-server-ops/references/masep4-core-display-update-install-ota.md) (server artifact update, USB install, panel checks, OTA) |
| [`oppro-distro`](skills/oppro-distro/SKILL.md) | Working on **OpPro Distro**, the Docker-based OP Pro stack that runs on your own machine: `src/run init/up/down/cleanup/info`, `launcher.env` / `distro.env`, Emoo/MASEP virtual targets, WSL2 / VirtualBox / Ubuntu host preparation. | `SKILL.md` |

**Which one?** A real server or device → `oppro-server-ops`. The local Docker stack → `oppro-distro`. A fault inside OP Pro, GVOS, JAMS or MASEP *running in the Distro* → use both together.

## Repository layout

```text
my-ai-skills/
├── plugin.json              plugin manifest (name, version)
├── setup.ps1                new-machine setup for Claude Code (see below)
└── skills/
    ├── oppro-server-ops/
    │   ├── SKILL.md         entry point: purpose, workflow, constraints
    │   └── references/      extra material the skill links to
    └── oppro-distro/
        └── SKILL.md
```

## Set up a machine

### Claude Code (Windows)

`setup.ps1` installs Git (winget) if needed, clones or updates this repository and links every `skills/<name>` folder into `~/.claude/skills`. Every chat then loads the skills, and a `git pull` updates them. It is safe to run again: it also removes links to skills that were renamed or deleted.

```powershell
git clone git@github.com:Tassio-Hex/my-ai-skills.git D:\repositorios\my-ai-skills
D:\repositorios\my-ai-skills\setup.ps1
```

Without Git yet, download `setup.ps1` from GitHub and run it; it installs Git and clones the repository. Run it again after adding or renaming a skill.

SSH keys are **not** copied. Generate a new one on each machine (`ssh-keygen -t ed25519`) and authorize it on GitHub and on the servers.

### VS Code (Copilot)

Install from your **local** VS Code (not a remote window) so the skills are forwarded to every remote session:

1. Command Palette → **Chat: Install Plugin from Source**.
2. Enter `https://github.com/Tassio-Hex/my-ai-skills` and choose **User**.

## Add or change a skill

- **Name:** `oppro-<area>[-<what>]`, lowercase letters, numbers and hyphens, so related skills sort together. The folder name and the `name` field must match.
- **Description:** one or two sentences saying *what it does* and *when to use it*; the agent decides from this text alone whether to load the skill.
- **Layout:** put the entry point in `skills/<name>/SKILL.md` and move long, situational material to `skills/<name>/references/`, linked from `SKILL.md`.
- **No site data:** keep real IPs, customer names, credentials and keys out of the repository. Skills describe how to discover them.
- **Version:** bump `version` in `plugin.json` when a skill is added, renamed or changed in a way that matters.

```markdown
---
name: oppro-example
description: What it does and when to use it.
---
```
