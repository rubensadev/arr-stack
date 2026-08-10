# AGENTS.md — arr-stack

## Project at a glance

- **What it is:** a single-file Bash script (`arr-stack.sh`) for Proxmox VE that creates one LXC container and installs a user-chosen set of *arr apps into it.
- **Architecture:** it never writes its own install/update logic. It reuses Community Scripts (community-scripts/ProxmoxVE) **at runtime** by fetching and executing their official code via `curl`/`source`.
- **Two modes** (auto-detected via `pveversion`): *host* (create a new container) and *container* (update/add apps inside an existing container).
- **Goal:** stay simple and maintainable. Avoid over-engineering; a single readable script is a feature, not a smell.

## Working on this repo

The product is effectively `arr-stack.sh` + `README.md`. `docs/`, `lib/`, `tests/` exist but are intentionally empty — don't add scaffolding, placeholder files, or structure that has no content yet.

## Coding style

- Bash, `#!/usr/bin/env bash`, 2-space indentation for nested blocks.
- Bash-only features are fine (associative arrays, `[[ ]]`, `${var:-default}`) — target is bash 5.x on Debian/Proxmox.
- Quote every variable expansion. Prefer `[[ ]]` over `[ ]`.
- Keep the explanatory header comment and inline "why" comments (e.g. the note about `-u`) — they document non-obvious decisions.
- Keep the existing app-metadata pattern: one associative array per concern (`APP_LABELS`, `APP_PORTS_DEFAULT`, `APP_DETECT_OVERRIDE`, `APP_MIN_CPU/RAM`, ...).
- Match the existing style of the file; do not reformat existing code while making a functional change.

## Bash safety and compatibility

- `set -Eeo pipefail` at the top is intentional. **Do not add `-u`** (nounset): fetched Community Scripts code references unset vars (e.g. `$SSH_CLIENT`), which crashes under `-u`. This is documented in the script header — preserve that reasoning.
- Do not change the shebang or the `set` flags.
- Line endings: shell scripts must use LF. `.gitattributes` (`*.sh text eol=lf`) enforces this, so don't introduce CRLF. `arr-stack.sh` previously had CRLF endings, which triggered ShellCheck `SC1017` and prevented direct execution; fixed in commit `2093bb9` as an isolated whitespace-only change.

## Community Scripts dependency handling

- **Never fork, vendor, or "improve" Community Scripts code.** All upstream code is fetched at runtime from `raw.githubusercontent.com/community-scripts/ProxmoxVE/main/...`:
  - `misc/core.func`, `misc/install.func` — shared helpers
  - `ct/debian.sh` — container creation
  - `ct/<app>.sh` — per-app update logic
  - `install/<app>-install.sh` — per-app install logic
- If upstream code is broken, the fix belongs upstream, not here. Here we only adapt how we call/fetch it.
- Keep every URL on the same `.../community-scripts/ProxmoxVE/main/` base. Do **not** point at personal mirrors, Gitea instances, or private hosts — a stale Gitea URL was a real bug in this project.
- **Adding a new app:** first confirm the official scripts exist upstream (`install/<app>-install.sh` and `ct/<app>.sh`). Then add the metadata to the matching tables in `arr-stack.sh` (label, order, default port, detection override, min CPU/RAM if required). Follow the existing patterns exactly.
- If the repo location, script name, or install command ever changes, update both `ARR_STACK_URL` (in `install_update_alias`) and the README install command together.

## Testing and validation

- After every change run, in this order:
  1. `bash -n arr-stack.sh` (syntax check)
  2. `shellcheck arr-stack.sh`
- Known ShellCheck findings that are currently accepted — don't churn on them:
  - `SC1090` — `source <(curl ...)` is intentionally dynamic.
  - `SC2188` / `SC2215` / `SC2288` — false positives around `whiptail` line continuations and `3>&1 1>&2 2>&3`.
  - `SC2016` (line 247) — benign false positive caused by the intentional use of a `printf` format string containing `\n`; `printf` interprets the escape in its format argument regardless of quoting. Treat as accepted unless the surrounding code is functionally changed.
- Full runtime testing requires a real Proxmox host; it is not available in CI or unit tests. For metadata changes, verify by inspection: every key in `APP_LABELS` must exist in `ALL_KNOWN_APPS`/`APP_ORDER`, and `APP_PORTS_DEFAULT` must cover all apps that have a web UI.
- If CI is ever added: `shellcheck` + `bash -n` only.

## Documentation

- Any behavior-affecting change must keep these in sync:
  - `README.md` — install command, app list, ports, resource defaults, mode behavior.
  - The header comment in `arr-stack.sh` — usage, available apps, and the "no `-u`" rationale.
- No README/comment updates for cosmetic or no-op changes.

## Git practices

- **Commit or push only when explicitly asked.** Otherwise leave the working tree alone.
- Small, focused commits with concise imperative-mood summaries; one logical change per commit/PR.
- Separate functional changes from whitespace/line-ending/doc changes.
- Never commit secrets, `.env`, or local config. Never reintroduce internal/private URLs.

## When to avoid refactoring

- **Don't split `arr-stack.sh` into `lib/` modules or many functions without a strong, explicit reason.** Single-file simplicity is a stated project goal.
- Don't rewrite the dual-mode (`container_exec` / `container_run_script` / mode detection) mechanism or the runtime `source <(curl ...)` approach.
- Don't "fix" the `eval`-based parsing of `whiptail` checklist output in passing — it mirrors upstream style; if it must change, propose it as its own reviewed change.
- Don't refactor while fixing a bug — ship the minimal fix.
- If a cleanup would change behavior, touch upstream code paths, or alter the `set` flags, it is out of scope for a routine change and needs separate discussion.

## Keep changes small and reviewable

- Prefer the smallest diff that solves the problem.
- Separate concerns: metadata additions, bug fixes, and docs each get their own change.
- In the change description, state how the change affects **host mode** vs **container mode** — most logic paths differ between them.
- When in doubt, ask rather than guess: this script is executed as root on Proxmox hosts and inside containers, so correctness matters more than cleverness.
