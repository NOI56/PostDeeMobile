---
name: postdee-production-release
description: Carry out an owner-approved PostDee release by deploying an exact main commit of the API to the Render Production service, building the signed Android release bundle and sending it to Google Play, verifying each step, and recording it. Use only after the owner approves that exact action in the current task, normally after a postdee-release-check report; it does not change Production settings, prices, or store products.
---

Pointer for Claude Code. The canonical skill is shared with Codex and lives at `.agents/skills/postdee-production-release/` in the repository root. Read `.agents/skills/postdee-production-release/SKILL.md` and follow it; resolve its relative links (such as `references/`) from that folder.
