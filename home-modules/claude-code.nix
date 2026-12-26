{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption;

  cfg = config.claude;
  jsonFormat = pkgs.formats.json { };

  # Out-of-store links into the working copy, not store copies: Claude Code and
  # the skills edit these files at runtime (notes.json, stack.json, CLAUDE.md).
  # Must be an absolute string; a path literal would point into the flake's
  # read-only store copy.
  repo = "${config.home.homeDirectory}/projects/system-flakes/home-modules/claude";
  link = path: { source = config.lib.file.mkOutOfStoreSymlink "${repo}/${path}"; };

  # Every directory under ./claude/skills is a managed skill (a flake only
  # sees tracked files, so a new one needs `git add`). gsd-* and synced/ in
  # ~/.claude/skills are installed by their own tools and must stay untouched.
  skills = lib.attrNames (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./claude/skills)
  );

  # Paths under ~/.claude that are links into the working copy.
  linked = [ "CLAUDE.md" ] ++ map (s: "skills/${s}") skills;

  pinned = jsonFormat.generate "claude-settings-pinned.json" cfg.settings;

  # settings.json stays a plain file, because Claude Code writes it (/config,
  # /autocompact, permission approvals, installers adding hooks). This checks
  # what the file must keep instead of owning it: with --fix it merges the
  # pinned keys back in and leaves every other key alone.
  check = pkgs.writeShellApplication {
    name = "claude-settings-check";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    # The single-quoted $ are jq variables, not shell ones.
    excludeShellChecks = [ "SC2016" ];
    text = ''
      fix=0
      case "''${1:-}" in
        --fix) fix=1 ;;
        "") ;;
        *)
          echo "usage: claude-settings-check [--fix]" >&2
          exit 2
          ;;
      esac

      # Claude Code reads its settings from CLAUDE_CONFIG_DIR when it is set.
      file=''${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json
      pinned=${pinned}
      errors=0
      err() {
        echo "error: $*" >&2
        errors=$((errors + 1))
      }

      # Home Manager links these into the working copy, not the store, so
      # they break when the checkout moves from ${repo}.
      for rel in ${lib.escapeShellArgs linked}; do
        path=$HOME/.claude/$rel
        want=${repo}/$rel
        if [ ! -L "$path" ]; then
          err "$path is not a link; Home Manager links it to $want"
        elif [ ! -e "$want" ]; then
          err "$want is missing, so $path has nothing to point at (did the checkout move?)"
        elif [ ! -e "$path" ]; then
          err "$path is a broken link to $(readlink "$path"), not to $want"
        elif [ "$(readlink -f "$path")" != "$(readlink -f "$want")" ]; then
          err "$path resolves to $(readlink -f "$path"), not $want"
        fi
      done

      # Every pinned leaf whose current value differs. Objects are walked, and
      # anything else (arrays included) is compared whole, as jq's `*` merges.
      leaves='def leaves: if type == "object" then to_entries[] | .key as $k | .value | leaves | [$k] + . else [] end;'
      drift() {
        jq -r --slurpfile p "$pinned" "$leaves"'
          . as $cur | $p[0] as $want
          | $want | leaves
          | . as $path
          | (try ($cur | getpath($path)) catch null) as $have
          | ($want | getpath($path)) as $value
          | select($have != $value)
          | "\($path | map(tostring) | join(".")): \($have | tojson) -> \($value | tojson)"
        ' "$file"
      }

      changed=""
      if [ -L "$file" ]; then
        err "$file is a link to $(readlink "$file"); Claude Code writes it, so it must stay a plain file"
      elif [ ! -e "$file" ]; then
        if [ "$fix" -eq 1 ]; then
          mkdir -p "$(dirname "$file")"
          jq . "$pinned" > "$file"
          changed="created $file with the pinned keys"
        else
          err "$file is missing"
        fi
      elif ! jq empty "$file" 2> /dev/null; then
        err "$file is not valid JSON; leaving it alone"
      else
        changed=$(drift)
        if [ -n "$changed" ]; then
          if [ "$fix" -eq 1 ]; then
            tmp=$(mktemp "$file.XXXXXX")
            jq --slurpfile p "$pinned" '. * $p[0]' "$file" > "$tmp"
            chmod --reference="$file" "$tmp"
            mv "$tmp" "$file"
          else
            while IFS= read -r line; do err "drift: $line"; done <<< "$changed"
            changed=""
          fi
        fi

        # A per-model value replaces the top-level one for that model (and
        # /autocompact saves there), so a differing one undoes the pin.
        jq -r --slurpfile p "$pinned" '
          . as $cur
          | $p[0] | to_entries[] | select(.value | type != "object") | . as $e
          | ($cur.modelSettings // {}) | to_entries[]
          | select((.value | type) == "object" and (.value | has($e.key)))
          | select(.value[$e.key] != $e.value)
          | "modelSettings.\(.key).\($e.key) = \(.value[$e.key] | tojson) overrides the pinned \($e.key) = \($e.value | tojson) for that model"
        ' "$file" | while IFS= read -r line; do echo "warning: $line" >&2; done
      fi

      if [ -n "$changed" ]; then
        while IFS= read -r line; do echo "fixed: $line"; done <<< "$changed"
      fi
      if [ "$errors" -gt 0 ]; then
        exit 1
      fi
      echo "claude-settings-check: ok ($(jq '[def leaves: if type == "object" then to_entries[] | .value | leaves else 1 end; leaves] | length' "$pinned") pinned, ${toString (builtins.length linked)} links)"
    '';
  };
in
{
  options.claude.settings = mkOption {
    inherit (jsonFormat) type;
    default = { };
    example = {
      autoCompactWindow = 1000000;
    };
    description = ''
      Keys held at these values in ~/.claude/settings.json. The file stays
      writable and Claude Code keeps every other key: each switch merges these
      back in (objects merge, other values replace), so change a pinned key
      here, not in the file.
    '';
  };

  config = {
    home.file = {
      ".claude/CLAUDE.md" = link "CLAUDE.md";
    }
    // lib.genAttrs (map (s: ".claude/skills/${s}") skills) (
      name: link (lib.removePrefix ".claude/" name)
    );

    home.packages = [ check ];

    # Activation output only reaches the journal (hm-activate-<user>), so
    # `just switch` runs the check again where it can be seen. Never fail the
    # activation over it.
    home.activation.claudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${lib.getExe check} --fix || warnEcho "claude-settings-check found problems; run claude-settings-check"
    '';
  };
}
