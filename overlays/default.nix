{
  systemFlakes,
  pkgs,
  inputs,
  ...
}:
let
  inherit (pkgs) callPackage;
  devenv = callPackage ../packages/devenv/package.nix { };
  jfrog-boost = callPackage ../packages/jfrog-boost/package.nix { inherit systemFlakes; };
in
{
  # devenv links whatever `pkgs.libghostty-vt` is, and a revision other than
  # the one its vendored libghostty-vt-sys expects builds fine but crashes the
  # interactive shell (see "Keeping `libghostty-vt` in sync with devenv" in
  # CLAUDE.md). Fail the system build instead.
  system.checks = [
    (pkgs.runCommand "devenv-ghostty-pin"
      {
        inherit (devenv) cargoDeps;
        pinned = inputs.ghostty.rev;
      }
      ''
        build=$(find -L "$cargoDeps" -path '*libghostty-vt-sys*' -name build.rs | head -n 1)
        want=""
        if [ -n "$build" ]; then
          want=$(sed -n 's/^const GHOSTTY_COMMIT: &str = "\(.*\)";$/\1/p' "$build")
        fi
        if [ -z "$want" ]; then
          echo "devenv-ghostty-pin: no GHOSTTY_COMMIT found in devenv's vendored libghostty-vt-sys; update this check" >&2
          exit 1
        fi
        if [ "$want" != "$pinned" ]; then
          echo "devenv-ghostty-pin: devenv needs Ghostty $want, but the ghostty input in flake.nix is $pinned; run /sync-devenv-ghostty" >&2
          exit 1
        fi
        echo "$want" > $out
      ''
    )
  ];

  nixpkgs = {
    overlays = [
      (final: prev: {
        inherit devenv;
        inherit jfrog-boost;
        # nixpkgs' own libghostty-vt lags devenv's Cargo.lock (which bumps
        # the native library often, pre-1.0 with no ABI stability). Build
        # from the exact commit pinned by the `ghostty` input instead of
        # letting it drift and crash devenv at runtime with e.g. "terminal
        # error: invalid value" — see the `ghostty` input's comment in
        # flake.nix for how to keep this in sync.
        libghostty-vt = final.callPackage "${inputs.ghostty}/nix/libghostty-vt.nix" {
          optimize = "ReleaseSafe";
        };
      })
      (import ./weechat.nix { inherit systemFlakes; })
      (import ./embedme.nix { inherit systemFlakes; })
      (import ./mdsh.nix { inherit systemFlakes; })
      (import ./nixpkgs-pins.nix { inherit systemFlakes; })
    ];
  };
}
