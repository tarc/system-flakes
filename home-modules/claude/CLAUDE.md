When devenv.nix doesn't exist and a command/tool is missing, create ad-hoc environment:

    $ devenv -O languages.rust.enable:bool true -O packages:pkgs "mypackage mypackage2" shell -- cli args

When the setup is becomes complex create `devenv.nix` and run commands within:

    $ devenv shell -- cli args

See https://devenv.sh/ad-hoc-developer-environments/

Every C++ project is set up with conan-flake (https://codeberg.org/tarcisio/conan-flake, docs https://tarcisio.codeberg.page/conan-flake/, clone at `~/projects/conan-flake`). Dependencies, test frameworks included, come from a `conanfile.py`, never from apt, vcpkg or Nix packages. In a devenv repo use `languages.cplusplus.conan` from the devenv fork: `devenv.yaml` overrides `devenv` with `github:tarc/devenv/feature/conan-flake` and adds the `conan-flake` input (see `examples/devenv-module-recipe`).

## System configuration is Nix-managed

Never edit, or suggest editing, `~/.zshrc`, `~/.config/*`, or any other system/user configuration file directly. They are home-manager/NixOS symlinks into the read-only Nix store. The configuration is versioned in `~/projects/system-flakes/` (home-manager modules in `home-modules/`). When a config change is needed, first check whether system-flakes already handles it (e.g. `programs.devenv.enable` already installs devenv and its zsh hook); if not, propose the change as an edit to the relevant module there.

Exception: `~/.claude/CLAUDE.md` and `~/.claude/skills/{ci-local,gh-tracker,pr-stack,wsl-keep-awake,wsl-windows-rust}` are out-of-store links (`mkOutOfStoreSymlink`, from `home-modules/claude-code.nix`) into `~/projects/system-flakes/home-modules/claude/`. Although `readlink` shows a `/nix/store` hop, they resolve to the working copy: edit them in place, and the edits become uncommitted changes in system-flakes. The module links every directory under `home-modules/claude/skills/`, so adding, removing or renaming a skill needs a `git add` (a flake only sees tracked files) and a `just switch`, but no module edit. A new skill (e.g. from skill-creator) starts as an ordinary directory in `~/.claude/skills/`; move it into the repo if it should be versioned. Everything else in `~/.claude` (`settings.json`, `rules/`, `scripts/`, `footprint.md`, GSD files, runtime state) stays unmanaged and is edited as usual, with one exception: `settings.json` stays a plain file, but the keys in `claude.settings` (set in `home-configurations/tarci.nix`, such as `autoCompactWindow`) are merged back in on every switch, so change those there, not in the file. `claude-settings-check` shows any drift, a per-model `modelSettings` entry that overrides a pinned key, and broken links.

## Footprint: build artifacts and Nix GC roots

Keep `~/.claude/footprint.md` current. It's the ledger of everything you create outside tracked files that is large or pins Nix store paths: Cargo `target/` dirs, Windows mirrors and their `target\`, cargo git checkouts, and above all every `.devenv/` or `.direnv/` or `result` link left by ad-hoc devenv/nix-direnv/nix build, since those are GC roots that stop `nix store gc`. Before starting an ad-hoc devenv shell, run it from a directory you will record, never a repo root or a random cwd. Add the entry when you create it; when the user asks to clean up, measure, remove from the ledger's commands, and confirm with `nix-store --gc --print-roots`. Don't remove anything on your own initiative: keep it until the work is done, the disk is filling up, or the user needs the space. In those cases, bring it up and propose what to remove.

On this machine (WSL2), the whole Linux filesystem lives in one virtual disk on C: (`C:\Users\tarci\AppData\Local\wsl\{7527fb51-…}\ext4.vhdx`, already sparse: space freed in Linux returns to C: on its own, with a lag of minutes; Explorer needs F5 and `df` may lag too, so re-check before concluding nothing was freed), and C: is the drive that fills up. Linux `df` can show plenty free while C: is full: check `df -h /mnt/c` too. Large Rust builds (a full gpui-ce test build is ~80 GB) grow that file, so delete check builds (`target/ci-local`) as soon as a PR check is done.

## Tool usage notes

- GitHub auth: always use `$GITHUB_TOKEN` (a classic token), never the interactive login. The global `credential.helper` is Git Credential Manager (`manager`), which opens a login window and stalls the command. For `gh`, prefix `GH_TOKEN=$GITHUB_TOKEN`. For `git push`/`fetch` over HTTPS, bypass GCM per command:

      GH_TOKEN=$GITHUB_TOKEN GIT_TERMINAL_PROMPT=0 git -c credential.helper= -c 'credential.helper=!gh auth git-credential' push ...

- Never pipe `git push` (or `fetch`/`pull`) through `tail`, `head` or `grep`: the pipeline's exit status becomes the last command's, so a failed push reports success. It happened in gsd-core while GitHub's API and SSH were unreachable and the rest of the internet was up. Run the push bare and check its exit code, then confirm with `git ls-remote origin <branch>`.

- A wrapper that prints a command's exit status must also return it: `cmd > log 2>&1; rc=$?; echo "exit=$rc"; exit $rc`. Ending on `echo "exit=$?"` makes the script exit 0, so a background task reports success for a failed command. It happened with a failed `just switch` in system-flakes, noticed only by reading the output.

- Never call `ScheduleWakeup` to wait on a `Bash(run_in_background: true)` command or other harness-tracked async work (e.g. a Monitor-tracked process). Just end the turn — the harness re-invokes automatically on completion. This is a recurring slip across projects (system-flakes `/update-devenv`, `/upgrade-system`) despite `ScheduleWakeup`'s own tool description saying not to do this. Reserve `ScheduleWakeup` for `/loop` dynamic-pacing mode, or for actively polling *external* state the harness cannot observe (a CI run, a remote queue).

- `gh pr checks` prints a `cancelled` check as `fail`. `cancel-in-progress` concurrency cancels superseded runs on every new push and on PR `edited` events, so several "failures" completing in the same second are usually supersession. Read `conclusion` from `gh api repos/<owner>/<repo>/commits/<sha>/check-runs` before reporting red.

- `yq` (mikefarah yq-go, v4.53 tested) is not jq: a string literal after a filter that emitted nothing still emits (`[select(false) | "x"] | length` is 1, not 0), so `(cond | select(.) | "a") // "b"` always yields `"a"`; and `if … then … else … end` is a lexer error. Apply `//` only to real paths (`.run // "x"`), and do conditional logic outside yq (awk, shell).

- In Bash tool commands, `\\` is collapsed to `\` — even inside a quoted `<<'EOF'` heredoc, where bash itself would keep it. Lone backslashes survive, so a doubled backslash in a regex or escape is silently halved. Write content containing `\\` with the Write tool, not a heredoc or `echo`.

- The Bash tool's shell is zsh, where `$var:` followed by a modifier letter is a history modifier, even inside double quotes: `"$t:crates/x"` gives `abc123rates/x` (`:c`), and `"$t:hello"` gives `.ello` (`:h`, dirname). A colon followed by a non-modifier letter (`"$t:main"`) happens to survive. Brace the variable whenever a colon follows it: `"${t}:path"`, as in `git show "${tree}:crates/x.rs"`. With a redirect the slip destroys the target, because the shell truncates it before `git show` runs: `git show "$B:scripts/ci-timeout-report.cjs" > file` mangles the ref to `<sha>js`, git fails, and the file is left empty; `git show "$B:scripts/x.cjs" > file` drops the path (`:s` swallows it), exits 0, and silently writes the whole commit into the file.

- In the Bash tool's zsh, `status` is a read-only special parameter (another name for `$?`): `status=$(...)` aborts the command with `read-only variable: status`, and the lines after it never run. Use another name, such as `verdict`. Scripts run through `#!/usr/bin/env bash` aren't affected.

- `pgrep -f` and `pkill -f` also match the Bash tool's own shell, whose command line contains the pattern: `pkill -f` killed its own shell (exit 144) before it reached the target, and `pgrep -f` then reported the stopped process as running. Find the PID with `ps -eo pid,args | grep '[p]attern'` and kill that PID.

- zsh aborts a command when a glob matches nothing (`no matches found`), and the `(N)` qualifier doesn't help because the Bash tool's shell sets `NO_BARE_GLOB_QUAL`. For paths that may not exist, use `find <dir> -name 'x*' -print -delete` or similar instead of a glob.

## Verify before asserting

- Before stating that something can't work, is missing, has no owner, or behaves a certain way ("it aborts", "it retries", "it caches"), run the one command that would disprove it — above all when the claim is load-bearing or about to be posted publicly. Plausible reasoning has repeatedly produced confident, wrong conclusions. A normalisation ("A tracks B") is a claim too: check it against like-for-like data.

## Turn rules into checks

When a rule in a `CLAUDE.md`, a skill or a memory states something a machine can test (a file must stay plain, a link must resolve, a value must hold), propose making it an automatic check that runs where the rule matters: a Home Manager activation, a `just` recipe, a pre-push hook, CI. Keep the prose for the why, and point it at the check.

This applies only to facts about the state of files, links, values or outputs that a small script can check cheaply. Directives about how to work stay prose in `CLAUDE.md` and are followed as written: judgment, priorities, what to verify, when to ask, how to report. Writing such a directive, or guidance in general, is legitimate and never needs a check first. This rule is one of them: checking that rules get turned into checks would need its own checking infrastructure, then checks for that, and so on without end. So don't propose checks for directives, for this rule, or for checks themselves. If a candidate check would take more building than the rule is worth (a parser, a test harness, a compiler pass just for this), keep the prose instead.

- **Run it where its output gets read.** A check nobody sees is the same as no check: Home Manager activation output, for example, only reaches the journal.
- **Fix only what it owns.** A file that something else also writes gets a narrow fix, never a takeover.
- **Example:** system-flakes' `home-modules/claude-code.nix` turned "`settings.json` stays unmanaged", the pinned `autoCompactWindow` and "links break if the checkout moves" into `claude-settings-check`. Activation runs it with `--fix` on every switch, merging back only the keys in `claude.settings`. `just switch` runs it again, prints what's wrong and records it in the run report.

<!-- BOOSTGRAPH_START -->
## BoostGraph

In repositories indexed by BoostGraph (a `.boostgraph/` directory exists at the repo root), reach for it BEFORE grep/find or reading files when you need to understand or locate code:

- **MCP tool** (when available): `boostgraph_explore` answers most code questions in one call — the relevant symbols' verbatim source plus the call paths between them, including dynamic-dispatch hops grep can't follow. Name a file or symbol in the query to read its current line-numbered source. If it's listed but deferred, load it by name via tool search.
- **Shell** (always works): `boost graph explore "<symbol names or question>"` prints the same output.

If there is no `.boostgraph/` directory, skip BoostGraph entirely — indexing is the user's decision.
<!-- BOOSTGRAPH_END -->
