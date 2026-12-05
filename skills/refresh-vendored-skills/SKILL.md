---
name: refresh-vendored-skills
description: Refresh the upstream skills vendored in the home dotfiles repository. Use when asked to update the selected Grafana, Honeycomb, Lightdash, or Awesome Copilot skills.
---

# Refresh vendored skills

Work from the home repository root. Read the upstream lockfiles and licenses in
`skills/.upstream/`. Keep the current skill selection and any unrelated work.

- Confirm the upstream source and revision before refreshing a snapshot. Install
  the selected skills in a scratch directory with
  `npx --yes skills@1.7.4 add <upstream-url> --skill <names> --agent codex --copy --yes`.
- Compare the scratch files with the maintained skill directories. Copy the
  intended changes and update the corresponding upstream lockfile and license.
- Keep Grafana's flattened skill layout and relative links. Keep Honeycomb's EU
  MCP endpoint in the Codex defaults. Replace plugin-root references with paths
  relative to the file that uses them.
- Check that Lightdash's `effective-dbt-sql` was imported. If the installer skips
  it because its upstream description is invalid YAML, copy it from the same
  revision and quote the description. Keep the bundled Lightdash JSON schemas as
  regular files.

Run `git diff --check`, check changed links and frontmatter, and verify skill
discovery in a fresh Codex session.
