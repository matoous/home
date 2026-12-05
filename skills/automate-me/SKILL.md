---
name: automate-me
description: Create or revise a personal mode skill that captures how the user wants agents to work across tasks. Use when the user asks to automate their working style or update their personal mode.
license: MIT
---

# Automate me

Turn the user's recurring working preferences into a short `<name>-mode` skill. Use the skill-creator guide for authoring and validation and [Unslop](../unslop/SKILL.md) for the wording. For a single recurring workflow, use skill-creator to make a task-specific skill instead.

## Find the existing mode

Check the current project's skill directories and the user's configured skill directories for an existing mode for this user. If one exists, prefer updating it in place. Keep its name, location, and guidance that still applies. For an update, focus on what has changed since it was last edited.

## Capture the preferences

Start with what the user has said and the guidance already in the project. If recent conversations would help, use only history the user supplied or made available for this workspace. Pull out recurring corrections about replies, autonomy, delegation, verification, code, or review. Keep transcript excerpts and personal details out of the skill.

Treat explicit preferences as authoritative. Look for repetition before turning an observed habit into a rule, and ask a short question when an important preference is still unclear. On an update, ask about the missing or changed guidance.

## Draft and finish

- Write only the guidance that would change how an agent works. Group related rules and link to existing skills or project instructions where they already explain the details.
- Give a new skill a description that identifies the user's mode. Default to the project's `.agents/skills/<name>-mode/` directory, using the established location if the repository has one. Set `policy.allow_implicit_invocation: false` in `agents/openai.yaml` for a new mode unless the user asks for automatic use. Preserve the policy of an existing mode.
- Show the draft or focused diff and invite corrections. Validate the skill's metadata and links once the text is ready. If the user asks for a draft, keep it in chat. If they ask to create or update the skill, save it in the chosen location. Commit or open a pull request only when asked.

Adapted from [pstack/automate-me](https://github.com/cursor/plugins/blob/main/pstack/skills/automate-me/SKILL.md). See [LICENSE](LICENSE).
