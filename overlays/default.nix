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
