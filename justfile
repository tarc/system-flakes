flags := "--show-trace --accept-flake-config"

# Recipes record their outcome with this while a run report is open (see "Run reports" in CLAUDE.md)
record := "node scripts/run-report.mjs add --if-open"

# Where `just push` pushes main
remote := "origin"

# The devenv flake `just bump-devenv` moves to
devenv_ref := "github:cachix/devenv"

default:
    @just --list

# Run `nixos-rebuild` with generic argument, leaving out unreachable substituters
[group('rebuild')]
nixos-rebuild COMMAND:
    #!/usr/bin/env bash
    set -uo pipefail
    just preflight || exit 1
    cmd={{ COMMAND }}
    live=""
    dead=""
    { read -r live; read -r dead; } < <(just live-substituters)
    opts=()
    skipped=""
    if [ -n "$live" ]; then
      opts=(--option substituters "$live")
      skipped=", leaving out unreachable $dead"
    fi
    log=$(mktemp)
    trap 'rm -f "$log"' EXIT
    before=$(readlink /run/current-system)
    start=$SECONDS
    sudo nixos-rebuild {{ COMMAND }} --flake .#poita --show-trace "${opts[@]}" 2>&1 | tee "$log"
    rc=${PIPESTATUS[0]}
    took=$((SECONDS - start))
    after=$(readlink /run/current-system)
    if [ "$rc" -eq 0 ]; then
      same=""
      if [ "$cmd" = switch ] && [ "$after" = "$before" ]; then same=", with the system path unchanged"; fi
      {{ record }} step "\`just {{ COMMAND }}\` succeeded in ${took}s$same$skipped" || true
      if [ "$cmd" = switch ]; then
        {{ record }} result "The system is on \`$(basename "$after" | cut -c1-7)…\` ($(basename "$after" | cut -d- -f2-))" || true
        # Home Manager's activation already ran it with --fix, but its output
        # only reaches the journal: show what is still wrong here.
        check="$HOME/.nix-profile/bin/claude-settings-check"
        if [ -x "$check" ]; then
          if ! out=$("$check" 2>&1); then
            printf '%s\n' "$out" >&2
            {{ record }} open "claude-settings-check after the switch: $(grep -E '^(error|warning):' <<<"$out" | paste -sd ';' - | sed 's/;/; /g')" || true
          elif grep -q '^warning:' <<<"$out"; then
            printf '%s\n' "$out" >&2
            {{ record }} note "claude-settings-check after the switch: $(grep '^warning:' <<<"$out" | paste -sd ';' - | sed 's/;/; /g')" || true
          fi
        fi
      fi
    else
      err=$(grep -m1 'error:' "$log" | cut -c1-240)
      {{ record }} step "\`just {{ COMMAND }}\` failed after ${took}s$skipped: ${err:-exit $rc}" || true
    fi
    exit "$rc"

# Rebuild-switch the system
[group('rebuild')]
switch: (nixos-rebuild 'switch')

# Rebuild-boot the system
[group('rebuild')]
boot: (nixos-rebuild 'boot')

# When a configured substituter doesn't answer: print the ones that do, then the ones that don't
live-substituters:
    #!/usr/bin/env bash
    set -uo pipefail
    live=()
    dead=()
    for s in $(nix config show substituters | tr ' ' '\n' | sed 's#/$##' | sort -u); do
      if curl -fsS -o /dev/null -m 5 "$s/nix-cache-info" 2>/dev/null; then live+=("$s"); else dead+=("$s"); fi
    done
    if [ ${#dead[@]} -gt 0 ]; then
      echo "leaving out unreachable substituters: ${dead[*]}" >&2
      echo "${live[*]}"
      echo "${dead[*]}"
    fi

# Update every flake input
update:
    #!/usr/bin/env bash
    set -uo pipefail
    out=$(nix flake update --flake . 2>&1)
    rc=$?
    printf '%s\n' "$out"
    moved=$(sed -n "s/.*Updated input '\([^']*\)'.*/\1/p" <<<"$out" | paste -sd, - | sed 's/,/, /g')
    if [ "$rc" -eq 0 ]; then
      {{ record }} step "\`just update\` moved: ${moved:-nothing}" || true
    else
      {{ record }} step "\`just update\` failed (exit $rc)" || true
    fi
    exit "$rc"

# Restore flake.lock, then update every input except nixpkgs
update-held:
    #!/usr/bin/env bash
    set -uo pipefail
    git restore flake.lock || exit
    inputs=$(jq -r '.nodes.root.inputs | to_entries[] | select(.value | type == "string") | .key | select(startswith("nixpkgs-unstable") | not)' flake.lock)
    # shellcheck disable=SC2086
    out=$(nix flake update --flake . $inputs 2>&1)
    rc=$?
    printf '%s\n' "$out"
    moved=$(sed -n "s/.*Updated input '\([^']*\)'.*/\1/p" <<<"$out" | paste -sd, - | sed 's/,/, /g')
    kept=$(jq -r '.nodes["nixpkgs-unstable"].locked.rev' flake.lock | cut -c1-7)
    if [ "$rc" -eq 0 ]; then
      {{ record }} step "\`just update-held\` kept nixpkgs at \`$kept\` and moved: ${moved:-nothing}" || true
    else
      {{ record }} step "\`just update-held\` failed (exit $rc)" || true
    fi
    exit "$rc"

# Print whether nixpkgs-hold.json still blocks the locked nixpkgs: none, held or released
hold-status:
    #!/usr/bin/env bash
    set -euo pipefail
    hold=nixpkgs-hold.json
    if [ ! -e "$hold" ]; then
      echo none
      exit 0
    fi
    rev=$(jq -er .rev "$hold")
    attr=$(jq -er .attr "$hold")
    stale=$(jq -er .stale "$hold")
    since=$(jq -r '.since // "?"' "$hold")
    note=$(jq -r '.note // empty' "$hold")
    fix=$(jq -r '.fix // empty' "$hold")
    locked=$(jq -er '.nodes["nixpkgs-unstable"].locked.rev' flake.lock)
    if [ "$locked" = "$rev" ]; then
      verdict=held
    else
      # A failed evaluation also counts as released: the switch then shows what is wrong.
      hash=$(nix eval --raw ".#nixosConfigurations.poita.pkgs.$attr.outputHash" || true)
      if [ "$hash" = "$stale" ]; then verdict=held; else verdict=released; fi
    fi
    echo "$verdict"
    far=""
    if [ -n "$fix" ] && [ "$locked" != "$rev" ]; then
      cmp=$(GH_TOKEN=${GITHUB_TOKEN:-} gh api "repos/NixOS/nixpkgs/compare/$locked...$fix" --jq '.status + " " + (.ahead_by|tostring)' 2>/dev/null || true)
      case "$cmp" in
        ahead*) far="; the fix \`${fix:0:7}\` is ${cmp#ahead } commits ahead of it" ;;
        behind* | identical*) far="; it contains the fix \`${fix:0:7}\`" ;;
      esac
    fi
    held_line="nixpkgs is held at \`${rev:0:7}\` since $since: \`$attr\` has a stale hash${note:+ ($note)}"
    if [ "$verdict" = held ]; then
      {{ record }} status:Nixpkgs 'hold still in effect' || true
      {{ record }} log:Nixpkgs "$held_line" || true
      if [ "$locked" = "$rev" ]; then
        {{ record }} log:Nixpkgs "nixpkgs-unstable hasn't moved past the held revision" || true
      else
        {{ record }} log:Nixpkgs "This run tried nixpkgs-unstable \`${locked:0:7}\`, which still has the stale hash$far" || true
      fi
    else
      {{ record }} log:Nixpkgs "This run tried nixpkgs-unstable \`${locked:0:7}\`: \`$attr\` no longer evaluates to the stale hash$far, so the switch tries it" || true
    fi

# For each package in nixpkgs-pins.json, print whether its pin can go: `<name> pinned` or `<name> releasable`
pin-status:
    #!/usr/bin/env bash
    set -euo pipefail
    pins=nixpkgs-pins.json
    if [ ! -e "$pins" ]; then
      echo none
      exit 0
    fi
    rev=$(jq -er .rev "$pins")
    since=$(jq -r '.since // "?"' "$pins")
    locked=$(jq -er '.nodes["nixpkgs-unstable"].locked.rev' flake.lock)
    system=$(nix eval --impure --raw --expr builtins.currentSystem)
    for name in $(jq -r '.packages | keys[]' "$pins"); do
      reason=$(jq -r --arg n "$name" '.packages[$n]' "$pins")
      if [ "$locked" = "$rev" ]; then
        # A lock at the pinned revision (a held nixpkgs) says nothing about newer ones.
        verdict=pinned
        why="the locked nixpkgs is the pinned revision itself, so there is nothing newer to check"
      else
        # The unpinned package of the locked nixpkgs, as cache.nixos.org builds it.
        out=$(nix eval --raw "github:NixOS/nixpkgs/$locked#legacyPackages.$system.$name.outPath" 2>/dev/null || true)
        if [ -z "$out" ]; then
          verdict=pinned
          why="it doesn't evaluate in nixpkgs \`${locked:0:7}\`"
        elif [ "$(curl -s -o /dev/null -w '%{http_code}' -m 20 "https://cache.nixos.org/$(basename "$out" | cut -d- -f1).narinfo")" = 200 ]; then
          verdict=releasable
          why="cache.nixos.org has \`$(basename "$out" | cut -d- -f2-)\` for nixpkgs \`${locked:0:7}\`"
        else
          verdict=pinned
          why="cache.nixos.org has no \`$(basename "$out" | cut -d- -f2-)\` for nixpkgs \`${locked:0:7}\` yet"
        fi
      fi
      echo "$name $verdict"
      if [ "$verdict" = pinned ]; then
        {{ record }} status:Pins 'pins still in effect' || true
        {{ record }} log:Pins "\`$name\` stays pinned to nixpkgs \`${rev:0:7}\` since $since ($reason): $why" || true
      else
        {{ record }} log:Pins "\`$name\` can leave its pin to nixpkgs \`${rev:0:7}\`: $why" || true
      fi
    done

# Print whether the boost integrations match the packaged version: current or stale
boost-status:
    #!/usr/bin/env bash
    set -euo pipefail
    installed=$(sed -n 's/^# boost-skill-version: v//p' ~/.claude/rules/boost-awareness.md)
    packaged=$(sed -n 's/^  version = "\(.*\)";$/\1/p' packages/jfrog-boost/package.nix)
    if [ "$installed" = "$packaged" ]; then
      echo current
    else
      echo stale
    fi

# Compare the devenv pins with upstream, ending with `status: current` or `status: stale`
devenv-pins:
    #!/usr/bin/env bash
    set -euo pipefail
    pkg=packages/devenv/package.nix
    field() { sed -n "s/^ *$1 = \"\(.*\)\";.*/\1/p"; }
    src=$(grep -A4 '^  src = fetchFromGitHub' "$pkg")
    owner=$(field owner <<<"$src")
    rev=$(field rev <<<"$src")
    latest=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/cachix/devenv/releases/latest)
    main=$(GIT_TERMINAL_PROMPT=0 git ls-remote https://github.com/cachix/devenv.git HEAD | cut -f1)
    meta=$(nix flake metadata "github:$owner/devenv/$rev" --json)
    temp=$(git ls-remote --heads git@github.com:tarc/devenv.git '*-temp')
    verdict=current
    moved=()
    check() {
      if [ "$2" = "$3" ]; then
        printf '%-14s %s\n' "$1" "$2"
      else
        printf '%-14s %s (want %s)\n' "$1" "$2" "$3"
        verdict=stale
        moved+=("$1")
      fi
    }
    nix_version=$(field devenvNixVersion <"$pkg")
    ghostty=$(jq -r '.nodes.ghostty.locked.rev' flake.lock)
    check owner "$owner" cachix
    check version "$(field version <"$pkg")" "${latest##*/tag/v}"
    check rev "$rev" "$main"
    check nix-version "$nix_version" "$(jq -r '.locks.nodes.nix.original.ref' <<<"$meta" | sed 's/devenv-//')"
    check nix-rev "$(field devenvNixRev <"$pkg")" "$(jq -r '.locks.nodes.nix.locked.rev' <<<"$meta")"
    check ghostty "$ghostty" "$(jq -r '.locks.nodes.ghostty.locked.rev' <<<"$meta")"
    check temp-branches "$temp" ""
    echo "status: $verdict"
    if [ "$verdict" = current ]; then
      {{ record }} step "\`just devenv-pins\`: devenv \`${rev:0:7}\`, its nix $nix_version and Ghostty \`${ghostty:0:7}\` are all current, so the sub-commands were skipped" || true
    else
      {{ record }} step "\`just devenv-pins\`: stale (${moved[*]}), so the sub-commands run" || true
    fi

# Move jfrog-boost to its latest release (version and hash), ending with `status: current` or `status: updated`; commits nothing
bump-boost:
    #!/usr/bin/env bash
    set -euo pipefail
    pkg=packages/jfrog-boost/package.nix
    current=$(sed -n 's/^  version = "\(.*\)";$/\1/p' "$pkg")
    latest=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/jfrog/boost/releases/latest)
    version=${latest##*/tag/v}
    if ! [[ $version =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
      echo "bump-boost: no release version in '$latest'" >&2
      exit 1
    fi
    if [ "$version" = "$current" ]; then
      echo "status: current"
      {{ record }} step "\`just bump-boost\`: no change, $current is the latest" || true
      exit 0
    fi
    # The asset name, as the package derives it from the system.
    system=$(nix eval --impure --raw --expr builtins.currentSystem)
    arch=${system%%-*}
    os=${system#*-}
    case "$arch" in
      x86_64) arch=amd64 ;;
      aarch64) arch=arm64 ;;
    esac
    # A fresh directory, so a leftover download can never be hashed instead (see NIX-HASH-RECIPES.md).
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    curl -fsSL -o "$tmp/boost.tar.gz" "https://github.com/jfrog/boost/releases/download/v$version/boost-$os-$arch.tar.gz"
    hash=$(nix hash file "$tmp/boost.tar.gz")
    sed -i -e "s|^  version = \".*\";|  version = \"$version\";|" -e "s|^    hash = \"sha256-.*\";|    hash = \"$hash\";|" "$pkg"
    echo "version      $current -> $version"
    echo "hash         $hash"
    echo "status: updated"
    {{ record }} step "\`just bump-boost\`: jfrog-boost $current to $version" || true

# Move the devenv package to upstream main: version, src, nix pin, Ghostty input and cargoHash, ending with `status: current`, `updated` or `overridden`; commits nothing
bump-devenv:
    #!/usr/bin/env bash
    set -euo pipefail
    pkg=packages/devenv/package.nix
    field() { sed -n "s/^ *$1 = \"\(.*\)\";.*/\1/p"; }
    src=$(grep -A4 '^  src = fetchFromGitHub' "$pkg")
    owner=$(field owner <<<"$src")
    if [ "$owner" != cachix ]; then
      echo "bump-devenv: src points at $owner/devenv, a fork override: follow /update-devenv-version" >&2
      echo "status: overridden"
      exit 0
    fi
    old_version=$(field version <"$pkg")
    old_rev=$(field rev <<<"$src")
    old_nix_version=$(field devenvNixVersion <"$pkg")
    old_nix_rev=$(field devenvNixRev <"$pkg")
    old_cargo=$(field cargoHash <"$pkg")
    old_ghostty=$(jq -er '.nodes.ghostty.locked.rev' flake.lock)

    # The release is only a label: src follows main.
    latest=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/cachix/devenv/releases/latest)
    version=${latest##*/tag/v}
    if ! [[ $version =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
      echo "bump-devenv: no release version in '$latest'" >&2
      exit 1
    fi
    # One query, so src and the pins it carries all come from the same commit.
    meta=$(nix flake metadata "{{ devenv_ref }}" --json)
    rev=$(jq -er '.locked.rev' <<<"$meta")
    hash=$(jq -er '.locked.narHash' <<<"$meta")
    nix_version=$(jq -er '.locks.nodes.nix.original.ref' <<<"$meta" | sed 's/^devenv-//')
    nix_rev=$(jq -er '.locks.nodes.nix.locked.rev' <<<"$meta")
    nix_hash=$(jq -er '.locks.nodes.nix.locked.narHash' <<<"$meta")
    ghostty=$(jq -er '.locks.nodes.ghostty.locked.rev' <<<"$meta")

    sed -i \
      -e "s|^  version = \".*\";|  version = \"$version\";|" \
      -e "s|^  devenvNixVersion = \".*\";|  devenvNixVersion = \"$nix_version\";|" \
      -e "s|^  devenvNixRev = \".*\";|  devenvNixRev = \"$nix_rev\";|" \
      -e "/^  devenvNixSrc = fetchFromGitHub {/,/^  };/ s|hash = \".*\";|hash = \"$nix_hash\";|" \
      -e "/^  src = fetchFromGitHub {/,/^  };/ { s|rev = \".*\";|rev = \"$rev\";|; s|hash = \".*\";|hash = \"$hash\";|; }" \
      "$pkg"

    if [ "$ghostty" != "$old_ghostty" ]; then
      sed -i "s|^    ghostty.url = \".*\";|    ghostty.url = \"github:ghostty-org/ghostty/$ghostty\";|" flake.nix
      nix flake update ghostty
      if [ "$(jq -r '.nodes.ghostty.locked.rev' flake.lock)" != "$ghostty" ]; then
        echo "bump-devenv: flake.lock doesn't have Ghostty $ghostty after the update" >&2
        exit 1
      fi
    fi

    cargo=$old_cargo
    if [ "$rev" != "$old_rev" ]; then
      # Nix reuses a vendor directory it already has for a known hash, even a
      # stale one (see NIX-HASH-RECIPES.md), so ask with an empty hash.
      sed -i 's|^  cargoHash = ".*";|  cargoHash = "";|' "$pkg"
      deps='.#nixosConfigurations.poita.pkgs.devenv.cargoDeps'
      if out=$(nix build "$deps" --no-link 2>&1); then
        echo "bump-devenv: the vendor build succeeded with an empty cargoHash, so there is no hash to read" >&2
        exit 1
      fi
      cargo=$(sed -n 's/^ *got: *\(sha256-[A-Za-z0-9+\/=]*\).*/\1/p' <<<"$out" | head -n 1)
      if [ -z "$cargo" ]; then
        sed -i "s|^  cargoHash = \"\";|  cargoHash = \"$old_cargo\";|" "$pkg"
        printf '%s\n' "$out" | tail -n 30 >&2
        echo "bump-devenv: the vendor build failed without reporting a hash; cargoHash is back at the old value" >&2
        exit 1
      fi
      sed -i "s|^  cargoHash = \"\";|  cargoHash = \"$cargo\";|" "$pkg"
      # With the real hash this also runs rustPlatform's Cargo.lock consistency check.
      nix build "$deps" --no-link
    fi

    moved=()
    show() {
      if [ "$2" = "$3" ]; then
        printf '%-12s %s\n' "$1" "$3"
      else
        printf '%-12s %s -> %s\n' "$1" "$2" "$3"
        moved+=("$1")
      fi
    }
    show version "$old_version" "$version"
    show rev "$old_rev" "$rev"
    show nix-version "$old_nix_version" "$nix_version"
    show nix-rev "$old_nix_rev" "$nix_rev"
    show ghostty "$old_ghostty" "$ghostty"
    show cargoHash "$old_cargo" "$cargo"
    if [ ${#moved[@]} -eq 0 ]; then
      echo "status: current"
      {{ record }} step "\`just bump-devenv\`: nothing moved, devenv is at \`${rev:0:7}\`" || true
    else
      echo "status: updated"
      {{ record }} step "\`just bump-devenv\`: devenv \`${old_rev:0:7}\` to \`${rev:0:7}\`, moved: ${moved[*]}" || true
    fi

# Print whether devenv's Nix fork still needs the libgit2 override: none, needed or removable
libgit2-override:
    #!/usr/bin/env bash
    set -euo pipefail
    pkg=packages/devenv/package.nix
    if ! grep -q '^ *inherit libgit2;' "$pkg"; then
      echo none
      exit 0
    fi
    rev=$(sed -n 's/^ *devenvNixRev = "\(.*\)";.*/\1/p' "$pkg")
    # git_status_list is libgit2 1.x API: 2.0 dropped it, and a Nix that builds with 2.0 no longer uses it.
    source=$(curl -fsSL "https://raw.githubusercontent.com/cachix/nix/$rev/src/libfetchers/git-utils.cc")
    if grep -q git_status_list <<<"$source"; then
      echo needed
      {{ record }} step "\`just libgit2-override\`: still needed, the Nix fork \`${rev:0:7}\` uses the libgit2 1.x API" || true
    else
      echo removable
      {{ record }} step "\`just libgit2-override\`: removable, the Nix fork \`${rev:0:7}\` no longer uses the libgit2 1.x API" || true
    fi

# Garbage-collect the devenv store, then format the tree; the README's commands collect the system's garbage (see /gc)
gc:
    #!/usr/bin/env bash
    set -uo pipefail
    gcout=$(devenv gc --no-tui 2>&1)
    rc=$?
    printf '%s\n' "$gcout"
    if [ "$rc" -ne 0 ]; then
      {{ record }} step "\`devenv gc\` failed (exit $rc)" || true
      exit "$rc"
    fi
    summary=$(grep -a -m1 -oE 'Deleted [0-9]+ store paths, freed [^.]*' <<<"$gcout" | sed 's/^Deleted/deleted/' || true)
    live=""
    read -r live < <(just live-substituters)
    touch README.md
    if [ -n "$live" ]; then NIX_CONFIG="substituters = $live" nix fmt; else nix fmt; fi
    rc=$?
    if [ "$rc" -ne 0 ]; then
      {{ record }} step "\`nix fmt\` failed (exit $rc)" || true
      exit "$rc"
    fi
    freed=$(grep -E 'store paths deleted' README.md | sed 's/ store paths deleted, / paths, /; s/ freed$//' | paste -sd ';' - | sed 's/;/; /g')
    {{ record }} step "\`just gc\`: \`devenv gc\` ${summary:-printed no summary}; the README's garbage collections (user, then root) freed ${freed:-nothing}" || true

# Check what a switch depends on: the pin and hold files, and a newer Nix behind a held store lock
preflight:
    #!/usr/bin/env bash
    set -uo pipefail
    errors=0
    err() {
      echo "preflight: error: $*" >&2
      errors=$((errors + 1))
    }
    # A flake only sees tracked files: an untracked pin or hold file does nothing, silently.
    check() {
      local file=$1 filter=$2
      [ -e "$file" ] || return 0
      git ls-files --error-unmatch "$file" >/dev/null 2>&1 || err "$file is not tracked, so the flake ignores it: git add $file"
      jq -e "$filter" "$file" >/dev/null 2>&1 || err "$file is malformed (its format is in CLAUDE.md)"
    }
    check nixpkgs-pins.json '(.rev | test("^[0-9a-f]{40}$")) and (.narHash | startswith("sha256-")) and (.packages | type == "object" and length > 0)'
    check nixpkgs-hold.json '(.rev | test("^[0-9a-f]{40}$")) and (.attr | type == "string") and (.stale | startswith("sha256-"))'
    if [ "$errors" -gt 0 ]; then exit 1; fi
    # A newer Nix may bring a store migration, which waits until every other
    # nix-daemon client disconnects (see "a newer Nix waiting for the store lock" in CLAUDE.md).
    next=$(nix eval --raw '.#nixosConfigurations.poita.config.nix.package.outPath' 2>/dev/null || true)
    if [ -n "$next" ] && ! nix-store -q --references /run/current-system/sw | grep -qxF "$next"; then
      holders=$(sudo lslocks -n -o PID,PATH 2>/dev/null | grep -c big-lock || true)
      msg="this switch brings a different Nix ($(basename "$next" | cut -d- -f2-)) while $holders processes hold the store lock; if it stalls after copying nixos-rebuild-ng, see the store lock section of CLAUDE.md"
      echo "preflight: warning: $msg" >&2
      {{ record }} note "\`just preflight\`: $msg" || true
    fi

# Lint without changing anything: formatting, dead code, statix, the recipes' shell and the commands' placeholders
lint:
    #!/usr/bin/env bash
    set -uo pipefail
    failed=()
    # The flake's own nixpkgs, so the versions match the ones `nix fmt` uses.
    tool() { nix run --inputs-from . "nixpkgs#$1" -- "${@:2}"; }
    mapfile -t nixfiles < <(git ls-files '*.nix')
    tool nixfmt --check "${nixfiles[@]}" || failed+=(nixfmt)
    tool deadnix --fail --no-lambda-pattern-names --no-lambda-arg "${nixfiles[@]}" || failed+=(deadnix)
    tool statix check . || failed+=(statix)
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    while read -r name params; do
      args=()
      for ((i = 0; i < params; i++)); do args+=(x); done
      just --dry-run "$name" "${args[@]}" 2>"$tmp/$name.sh"
    done < <(just --dump --dump-format json | jq -r '.recipes[] | select(.shebang) | "\(.name) \(.parameters | length)"')
    tool shellcheck -s bash "$tmp"/*.sh || failed+=(shellcheck)
    # Command placeholders are 0-based: a body that uses $1 but never $0 renders a literal "$1".
    for body in .claude/commands/*.md; do
      [ -e "$body" ] || continue
      # shellcheck disable=SC2016
      if grep -qE '\$[1-9]' "$body" && ! grep -q '\$0' "$body"; then
        echo "lint: $body uses \$1 or higher without \$0; the first argument is \$0" >&2
        failed+=(placeholders)
      fi
    done
    if [ ${#failed[@]} -gt 0 ]; then
      echo "lint: failed: ${failed[*]}" >&2
      exit 1
    fi
    echo "lint: ok"

# Lint, push main and confirm the remote head matches
push:
    #!/usr/bin/env bash
    set -uo pipefail
    just lint || exit 1
    head=$(git rev-parse main)
    old=$(git ls-remote {{ remote }} refs/heads/main | cut -f1)
    # Never through a pipe: the pipe's exit status would hide a failed push.
    git push {{ remote }} main
    rc=$?
    if [ "$rc" -ne 0 ]; then
      {{ record }} step "\`just push\` failed (exit $rc); \`main\` is still at \`${old:0:7}\` on {{ remote }}" || true
      exit "$rc"
    fi
    now=$(git ls-remote {{ remote }} refs/heads/main | cut -f1)
    if [ "$now" != "$head" ]; then
      echo "push: {{ remote }} has main at ${now:0:7}, not ${head:0:7}" >&2
      {{ record }} step "\`just push\` exited 0, but {{ remote }} has \`main\` at \`${now:0:7}\`, not \`${head:0:7}\`" || true
      exit 1
    fi
    if [ "$old" = "$head" ]; then
      echo "push: nothing to push, {{ remote }} already has ${head:0:7}"
      {{ record }} step "\`just push\`: nothing to push, {{ remote }} already has \`${head:0:7}\`" || true
    else
      echo "push: ${old:0:7}..${head:0:7}, and the remote head matches"
      {{ record }} step "\`just push\`: \`${old:0:7}..${head:0:7}\` to {{ remote }}, and the remote head matches" || true
    fi

# Keep a run report for a custom command: new, add, close, render or list (see CLAUDE.md)
[positional-arguments]
report *ARGS:
    @node scripts/run-report.mjs "$@"

# Auto-format the project tree; this also runs the README's embedded commands, which collect garbage
fmt:
    nix fmt
