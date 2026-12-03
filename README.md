# my-ai-skills

Personal agent skills packaged as an [Agent Plugins 1.0](https://agent-plugins.org) plugin.

## Skills

| Skill | Purpose |
| --- | --- |
| [`configure-troubleshoot-oppro`](skills/configure-troubleshoot-oppro/SKILL.md) | Configure and troubleshoot OP Pro / Jigsaw servers and field devices (JAMS, GVOS, network moves, MASEP 2.26/3.x/4.x). |

## Install in VS Code

Install from your **local** VS Code (not a remote window) so the skills are forwarded to every remote session:

1. Command Palette → **Chat: Install Plugin from Source**.
2. Enter `https://github.com/Tassio-Hex/my-ai-skills` and choose **User**.

## Add a skill

Create `skills/<skill-name>/SKILL.md` with YAML frontmatter. `name` must match the folder name and use only lowercase letters, numbers and hyphens:

```markdown
---
name: skill-name
description: What it does and when to use it.
---
```
