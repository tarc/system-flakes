# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A single Nix flake providing NixOS + Home Manager configuration for the host `poita` (a NixOS-WSL instance), built on [`flake-parts`] with [`ez-configs`] wiring up the NixOS/home-manager modules, and Cachix for binary caching.

## Commands

- `just switch` — rebuild and activate the NixOS system (`sudo nixos-rebuild switch --flake .#poita`). Requires sudo. Like `just boot`, it leaves out configured substituters that don't answer (`just live-substituters` probes them), since a dead one costs a timeout on every path no other cache has.
- `just preflight` — what `just switch` and `just boot` run first: it fails when `nixpkgs-pins.json` or `nixpkgs-hold.json` is untracked or malformed, and warns when the switch brings a different Nix while other processes hold the store lock.
- `just lint` — checks without changing anything: `nixfmt`, `deadnix`, `statix` (`statix.toml`), `shellcheck` over the recipes, and that no command body uses `$1` without `$0` (placeholders are 0-based). Unlike `nix fmt`, it runs no embedded command.
- `just push` — runs `just lint`, pushes `main` to `origin`, returns the push's exit code and confirms that the remote head matches (`just remote=<url> push` for another remote).
- `just gc` — `devenv gc --no-tui`, then `nix fmt` with a touched `README.md`, whose embedded commands collect the system's garbage (what `/gc` runs).
- `just boot` — same, but only takes effect on next boot.
- `just update` — `nix flake update --flake .` (updates `flake.lock`).
- `just update-held`, `just hold-status` — update everything but nixpkgs, and check a nixpkgs hold (see "Holding nixpkgs" below).
- `just pin-status` — for each package pinned to an older nixpkgs, whether its pin can go (see "Pinning packages to an older nixpkgs" below).
- `just boost-status` — `current` or `stale`: whether the boost integrations match the packaged version.
- `just devenv-pins` — compares the devenv, nix and Ghostty pins with upstream, ending with `status: current` or `status: stale`. `/update-devenv` uses it to skip its sub-commands when nothing moved.
- `just bump-boost`, `just bump-devenv` — move `packages/jfrog-boost` to its latest release, and `packages/devenv` to upstream's main (version label, `src`, nix pin, Ghostty input and `cargoHash` from one commit). Both only edit files and end with a `status:` line; `/update-boost` and `/update-devenv-version` run them and commit.
- `just libgit2-override` — `none`, `needed` or `removable`: whether devenv's Nix fork still needs libgit2 1.x (see "The libgit2 override of devenv's Nix" below).
- `just report new|add|close|render|list` — the run reports of the main custom commands (see "Run reports" below).
- `just fmt` / `nix fmt` — run `treefmt` (nixfmt, deadnix, mdformat, just, mdsh) over the tree. **Warning:** `mdsh` executes shell commands embedded in `README.md` and rewrites their output in place — running `nix fmt` can trigger real commands (e.g. `nix-collect-garbage`).
- `just` (no args) — lists all recipes.
- `flake-archive | cachix-cache push` — push the current flake inputs' closure to the Cachix cache.

There is no test suite; correctness is checked by `just switch` actually building/activating, plus `just lint` and the build checks in `system.checks` (`overlays/default.nix`).

`just` comes from this repo's devenv shell (`devenv.nix`), not the system profile. An interactive shell gets it from the devenv zsh hook, and Claude Code started from such a terminal in the repo inherits that environment (`DEVENV_ROOT` set, `just` on `PATH`), so its Bash tool can run `just switch` directly. If `command -v just` finds nothing (Claude Code started elsewhere, e.g. from another directory or an IDE), run `devenv shell -- just switch` from the repo root instead.

`just switch`, `nix fmt`, `devenv gc --no-tui` and so `just gc` routinely take well over 2 minutes (building `devenv`/other packages from source, fetching treefmt tooling, or scanning the store; `devenv gc` has passed the 10-minute foreground limit) — run them in the background from the start rather than waiting on a foreground timeout to force the conversion.

## Architecture

- **`flake.nix`** — the only flake output definition. Delegates host/module wiring to `ez-configs` (`config.ezConfigs`), which auto-discovers configs under `nixos-configurations/`, `home-configurations/`, `nixos-modules/`, `home-modules/`, and `overlays/` by directory convention — new files in those directories are picked up without touching `flake.nix`. Also defines the `treefmt` formatter used by `nix fmt`.
- **`nixos-configurations/poita.nix`** — the one NixOS host. WSL-specific (via `nixos-wsl`), defines the `tarci` user, secrets via `agenix`, and system packages (includes `jfrog-boost`, `claude-code`, `opencode`, etc.).
- **`nixos-modules/`** — shared NixOS modules, auto-imported by `ez-configs`. `default.nix` sets nix settings (substituters, gc, trusted users) and pulls in `ezModules.cache` (custom module in `nixos-modules/cache.nix`) plus repo `overlays/`.
- **`home-configurations/tarci.nix`** — the one home-manager profile. Wires up git, ssh, secrets (`age.secrets`, decrypted from the private `nix-secrets` flake input), shell env vars pulled from agenix-decrypted files at activation time.
- **`home-modules/claude-code.nix`** + **`home-modules/claude/`** — the user's global `~/.claude/CLAUDE.md` and their own skills (every directory under `home-modules/claude/skills/`, such as `ci-local` and `gh-tracker`). Linked with `config.lib.file.mkOutOfStoreSymlink` into *this working copy*, not the store, because they are edited at runtime (`notes.json`, `stack.json`, `CLAUDE.md`): edits land as uncommitted changes here, links break if the checkout moves from `~/projects/system-flakes`, and a NixOS rollback does not restore their content (git does). Deliberately unmanaged: `settings.json` (Claude Code writes it, so it stays a plain file; see below), `rules/` (`boost init` writes it), `scripts/`, `gsd-core/` and `gsd-*` skills (GSD installer), `synced/`, and runtime state. `programs.claude-code` is not used, to avoid a second `claude-code` package and a read-only `settings.json`. Instead, the module's `claude.settings` option (set in `home-configurations/tarci.nix`) lists the keys held at fixed values, such as `autoCompactWindow`. Its `claude-settings-check` checks this paragraph's rules: `settings.json` is a plain file of valid JSON that holds the pinned values, no per-model `modelSettings` entry overrides a pinned top-level key (a warning, since `/autocompact` saves there), and each link resolves into this working copy. Home Manager's activation runs it with `--fix`, which merges only the pinned keys back in, without failing activation. Its output goes only to the journal (`journalctl -u home-manager-tarci`), so `just switch` runs the check again, prints what's still wrong, and adds it to an open run report. `home-modules/claude/**` is excluded from `treefmt` in `flake.nix`: `mdformat` rewrites `SKILL.md` YAML frontmatter into thematic breaks, which breaks the live skills immediately.
- **`home-modules/`** — shared home-manager modules (bat, clipboard, direnv, weechat, zsh, etc.), auto-imported.
- **`overlays/`** — package overrides/additions, applied both to the system (`overlays/default.nix`) and, redundantly, inside `flake.nix`'s `perSystem.pkgs` for `mdsh`. Notable: `jfrog-boost` and `devenv` are packaged from `packages/` and exposed as overlay outputs; `mdsh` is overridden to a fork (`tarc/mdsh`) pinned by rev; `libghostty-vt` is overridden to build from the `ghostty` flake input (see below) instead of nixpkgs. `overlays/default.nix` receives `inputs` (in addition to `pkgs`/`systemFlakes`) via `ezConfigs.globalArgs`, so an overlay there can reference flake inputs directly — most standalone files under `overlays/` ignore it (`{ ... }:`) since they don't need it.
- **`packages/`** — custom package derivations not in nixpkgs: `jfrog-boost` (fetches a prebuilt release binary — `just bump-boost` moves its version and hash, see below), `devenv`.
- **`lib/`** — small shared helpers exposed as `systemFlakes` (`flake.lib.systemFlakes`), threaded into all modules via `ezConfigs.globalArgs`. `lib/constants.nix` holds cross-cutting constants; `maintainers/maintainer-list.nix` holds the nixpkgs-style maintainer entries referenced from package `meta.maintainers`.
- **`devenv.nix`** — devenv-based dev shell for *this repo* (not the built system). Defines the custom slash commands (`/upgrade-all-then-push`, `/upgrade-system`, `/update-devenv`, `/update-boost`, ...; `opencode.commands` reuses `claude.code.commands` whole, so a new command reaches both runtimes, symlinked into `.claude/commands/` and `.opencode/commands/` at shell entry) and Claude Code's own permission rules for this repo — edit the command bodies here, not in `.claude/commands/`, which are generated symlinks.

## Recomputing fetcher hashes

@NIX-HASH-RECIPES.md documents the recipe for recomputing a fetcher's content hash (`hash`, `cargoHash`, ...) whenever its identity attribute (`rev`, `url`, `version`) changes — used by `just bump-boost`, `just bump-devenv`, and the `update-devenv-version`, `update-devenv-nix`, `update-devenv` and `rebase-devenv-branch` custom commands defined in `devenv.nix`.

## Updating `jfrog-boost`

`packages/jfrog-boost/package.nix` fetches a prebuilt GitHub release tarball, so its `hash` has to move with its `version`. `just bump-boost` does both: it reads the latest release, downloads the matching `boost-<os>-<arch>.tar.gz` into a fresh temporary directory and hashes it with `nix hash file`.

`/update-boost` runs it and commits, and `/upgrade-system` chains that with `just update` → `just switch` → (`boost init` if `just boost-status` prints `stale`) → `/gc` (`just gc`) → commit. `/upgrade-all-then-push` runs `/update-devenv`, then `/upgrade-system`, then `just push`.

## Run reports

`/upgrade-all-then-push`, `/update-devenv` and `/upgrade-system` each keep a run report, filled in while they run rather than summarized at the end. `just report` (`scripts/run-report.mjs`) keeps one JSON file per invocation in `.run-reports/` (gitignored), so two runs of the same command, even inside one parent, get separate reports.

- `just report new <command>` starts a report. If another report is still open, the new one becomes its child, so a parent's report includes every sub-command's report, in the order they ran. `new --root` starts fresh and marks anything left open by an interrupted run as interrupted; `/upgrade-all-then-push` uses it. Reports left open more than 3 hours count as interrupted too.
- `just report add <section> '<text>'` adds a fact to the innermost open report. Run it in the same Bash call that establishes the fact. For text with an apostrophe, pass it on stdin with a quoted heredoc (`just report add note <<'EOF'`). Sections: `headline` (the outcome, written last; it replaces any earlier one), `step`, `result`, `note`, `open`, and `log:<Name>` and `status:<Name>` for tracked state such as the nixpkgs hold.
- `just report close` closes the innermost report. For an outermost report it prints the rendered report and saves it as `.md` next to the JSON: relay that as the final message, editing only for flow. Inside a parent it prints `nested`, and the parent's report will include it. If nothing called the command, the parent is left over from an interrupted run: run the `just report render` that `close` names, and relay that.
- `just report render [file]` renders a report (by default the latest outermost one), and `just report list [count]` lists recent reports.

Recipes record their own outcome while a report is open (`add --if-open`, which skips a stale report): `just switch` and `just boot` (outcome, time, skipped substituters, and for a switch the system path as `result`), `just update`, `just update-held`, `just hold-status` (the nixpkgs log of a hold still in effect, with the fix distance when the hold has a `fix`), `just pin-status` (the pins log), `just devenv-pins`, `just bump-boost`, `just bump-devenv`, `just libgit2-override`, `just preflight` (its warning), `just push` and `just gc`. Don't repeat what they record: add what needs judgment, such as commits, holds that start or end, notes, open items and the headline.

Write each entry so it reads on its own, since it can end up nested under a parent's step. The rendered template:

```markdown
<headline: the outcome, the final head, the tree state>

**<Name> log: <newest status>**
- <log items from every report, oldest first>

**By step**
- **/<sub-command>:** <its headline>
  - <its steps, with commits as `<sha>: <what>`>
- <own steps>

**Result**
- <result lines of the report that recorded one last: the state the run ended in>

**Worth noting**
- <notes from every report, oldest first>

**Still open**
- <open items from every report, oldest first>
```

Sections with nothing in them are left out.

## Holding nixpkgs

A nixpkgs channel sometimes ships a package with a stale fixed-output hash, which fails `just switch` on something this repo doesn't own. `/upgrade-system` handles that on its own, in both directions:

- **Hold:** when a switch fails with a hash mismatch whose `specified:` hash isn't in this repo, it keeps nixpkgs at the revision committed in `flake.lock`, updates every other input (`just update-held`), writes `nixpkgs-hold.json` and carries on. Any other failure still stops the run.
- **Release:** every run still starts with a full `just update`. `just hold-status` evaluates the hold's `attr` under the new lock, without building anything. It prints `held` while the hash is still `stale`. Once it prints `released`, the run tries the new nixpkgs, and removes the file if the switch succeeds. If a different stale hash fails that switch, the hold is rewritten and keeps its `since`.

Each run reports a new, continuing or released hold at the end, and records it in the commit body. `git log -- nixpkgs-hold.json` is the full history.

`nixpkgs-hold.json` exists only during a hold:

```json
{
  "rev": "<nixpkgs-unstable revision committed in HEAD's flake.lock, the one being held>",
  "since": "<date the hold started, YYYY-MM-DD>",
  "attr": "<attribute of the failing derivation under pkgs, such as opencode.node_modules>",
  "stale": "<the specified: hash from the failure>",
  "got": "<the got: hash from the failure>",
  "note": "<what failed, and the upstream fix if known>",
  "fix": "<optional: the upstream fix commit; `just hold-status` then reports how far the tried revision is from it>"
}
```

## Pinning packages to an older nixpkgs

A hold keeps all of nixpkgs back. A pin keeps back single packages instead, while the rest of nixpkgs moves on, for a package the new nixpkgs can't provide here. The first case: zed-editor 1.27.0 wasn't on cache.nixos.org, and building it locally ran out of memory, since its final crate alone needs about 10 GB.

`nixpkgs-pins.json` lists the pinned top-level packages and the revision they come from. `overlays/nixpkgs-pins.nix` takes each of them from that revision (a locked `fetchTree` of nixpkgs, so no flake input), and does nothing when the file doesn't exist:

```json
{
  "rev": "<nixpkgs revision the pinned packages come from, one that built here>",
  "narHash": "<its narHash, as in flake.lock>",
  "since": "<date the pins started, YYYY-MM-DD>",
  "packages": {
    "<attribute>": "<why it's pinned>"
  }
}
```

Pins come off on their own: right after `just update`, `/upgrade-system` runs `just pin-status`, which checks whether cache.nixos.org has each package's build for the newest nixpkgs, without building anything. It runs before a hold can put the lock back, and it keeps every pin when the lock is the pinned revision itself. It drops the entries reported `releasable`, removes the file once it's empty, and logs every pin it keeps or drops in the run report and the commit body. Adding a pin is a manual decision: add the entry, then `git add` the file, since a flake only sees tracked files. `just preflight` fails the switch when the file is untracked or malformed.

## Keeping `libghostty-vt` in sync with devenv

`packages/devenv/package.nix` builds `devenv` with Cargo's `pkg-config` feature for its native VT library, `libghostty-vt`, rather than building it from source. That means the actual native library linked in is whatever `pkgs.libghostty-vt` resolves to — and nixpkgs' own `libghostty-vt` package lags devenv's `Cargo.lock` badly (the library is pre-1.0 with no ABI stability, and devenv bumps it often).

A mismatched revision **builds successfully** but crashes devenv's interactive shell at runtime instead of failing to compile (observed: `Shell session error / terminal error during VT creation (WxH): invalid value`, with the terminal size itself perfectly valid) — so the build checks it: the `devenv-ghostty-pin` entry of `system.checks` (`overlays/default.nix`) reads `GHOSTTY_COMMIT` from devenv's vendored `libghostty-vt-sys` and fails `just switch` when the `ghostty` input is on another revision. It also fails when it can't find that constant, so it can't pass by looking in the wrong place.

**Verifying a fix/removal of this override requires an actual interactive shell session** (e.g. `cd` into a directory that auto-activates `devenv` via direnv, in a real terminal) — a non-interactive smoke test like `devenv shell -- echo ok` does **not** reproduce the crash, because it never allocates a real interactive VT the way an attached terminal does. This was tried once (removing the override on the theory nixpkgs had caught up, "verified" with `devenv shell -- echo ...`) and shipped a broken interactive shell to production before being caught and reverted — a clean `just switch` plus a non-interactive smoke test are both necessary but not sufficient here.

`overlays/default.nix` works around this by overriding `libghostty-vt` to build from the `ghostty` flake input instead of nixpkgs, pinned to the exact commit devenv's `Cargo.lock` requires. When bumping `packages/devenv/package.nix` to a newer devenv revision:

1. Check whether the required commit moved: either the `GHOSTTY_COMMIT` constant in `crates/libghostty-vt-sys/build.rs` of the `libghostty-rs` repo devenv vendors, or more directly devenv's own `flake.nix`, which pins the same `ghostty` input for the same reason (see its comment there: "Keep this in sync with the Ghostty revision pinned by libghostty-rs").
1. If it moved, update the `ghostty` input's URL in this repo's `flake.nix` to match, before running `just update`.

`just bump-devenv` does both steps while `src` follows upstream, moving the input in the same pass as `src`. For a fork override, `/sync-devenv-ghostty` does them, reading the pin from the fork commit `src` builds. Neither can check the interactive shell for you.

## The libgit2 override of devenv's Nix

`packages/devenv/package.nix` builds devenv's Nix fork from nixpkgs' `nixComponents_git`, which since nixpkgs c6886d4 (2026-12-24) uses libgit2 2.0. The fork is still written for libgit2 1.x and doesn't compile against 2.0, so the package sets `libgit2` back to nixpkgs' default version, for that Nix only.

The override can go once the fork supports libgit2 2.0. `just libgit2-override` checks the fork's source at `devenvNixRev` for `git_status_list`, which only libgit2 1.x has. `/update-devenv` runs it after moving that revision, because `just devenv-pins` runs before the move and would check the old source. When it prints `removable`, the command deletes the override, and the switch that follows tests the removal.

## Known environment gotcha: sudo via PATH

`sudo` (e.g. via `just switch` → `nixos-rebuild switch`) can intermittently fail with:

```
sudo: /run/current-system/sw/bin/sudo must be owned by uid 0 and have the setuid bit set
```

This is not a broken system — it's a `PATH` ordering issue. NixOS ships two `sudo` binaries:

- `/run/current-system/sw/bin/sudo` — a plain, non-setuid copy (not runnable as-is)
- `/run/wrappers/bin/sudo` — the real one, setuid root, meant to actually be used

If `/run/current-system/sw/bin` comes before `/run/wrappers/bin` in `PATH`, plain `sudo` resolves to the non-setuid copy and refuses to run (sudo checks that its own binary is setuid root before doing anything). This ordering isn't stable across shell sessions — plain `just switch` sometimes succeeds outright — so try it as-is first rather than pre-emptively reaching for the workaround below.

Fix: call the wrapper directly instead of relying on `PATH`, e.g.:

```
/run/wrappers/bin/sudo nixos-rebuild switch --flake .#poita --show-trace
```

Do not attempt to fix this by changing permissions/ownership on `/run/current-system/sw/bin/sudo` or `/nix/store/*/bin/sudo` — that binary is intentionally non-setuid; the setuid wrapper is what to use instead.

## Known environment gotcha: a newer Nix waiting for the store lock

A `just switch` that brings a newer Nix can hang without any error: the log stops after `copying path '…-nixos-rebuild-ng-…'`, and `nix-instantiate --find-file nixos-system` sits at 0% CPU. nixos-rebuild-ng re-execs into the new configuration's own nixos-rebuild, whose Nix runs as root and opens the store directly. When that Nix brings a store database migration, it first waits for an exclusive lock on `/nix/var/nix/db/big-lock`. Nix 2.34.9 → 2.35.6 brought `20260309-drop-redundant-indexreferrer`, and the switch waited 6.5 hours on 2026-11-12. Every nix-daemon worker holds that lock shared for as long as its client stays connected. The workers of `devenv shell` and `devenv mcp` stay connected for the whole session, so the wait never ends. `/nix/var/nix/db/schema` doesn't change; migrations are rows of the database's `SchemaMigrations` table.

`just preflight` warns before such a switch: it compares the new configuration's Nix with the running system's, and counts the processes holding the lock.

To check:

```
sudo lslocks -o PID,COMMAND,MODE,BLOCKER,PATH | grep big-lock   # a WRITE* waiter, and the workers (nix-daemon <client pid>) blocking it
nix run nixpkgs#sqlite -- -readonly /nix/var/nix/db/db.sqlite 'select * from SchemaMigrations;'
```

Fix: apply the migration with the new Nix while no worker holds the lock, then switch. The older Nix ignores migration names it doesn't know, so the running system keeps working. The new Nix is already in the store; the hung switch's log names it (`copying path '…-nix-<version>'`):

```
sudo /nix/store/<hash>-nix-<version>/bin/nix --extra-experimental-features nix-command store info --store local
```

It returns at once when nothing else holds the lock, and waits otherwise. Clearing the holders is up to the user:

- Claude Code usually runs inside a `devenv shell` that holds one of the locks, and its own `devenv mcp` holds another.
- The workers ignore SIGTERM, and Claude Code's auto mode refuses to `kill -9` them.
- So the user exits the devenv shells (or runs `sudo kill -9 <worker pids>`), or shuts WSL down. On 2026-11-12, the waiting switch applied the migration while WSL shut down.
- Restarting nix-daemon doesn't help: with `KillMode=process`, old workers keep running.

Don't leave the migration to the new system either: its nix-daemon runs the new Nix, so its fresh workers would wait behind the old ones in the same way.

[`ez-configs`]: https://github.com/ehllie/ez-configs
[`flake-parts`]: https://flake.parts
