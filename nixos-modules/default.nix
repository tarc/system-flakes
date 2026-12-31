{
  ezModules,
  pkgs,
  ...
}:
{
  imports = [
    ezModules.cache
    ../overlays
  ];

  environment.systemPackages = with pkgs; [
    file
    wget
    vim
    home-manager
    nssTools
    openssl
    kdePackages.okular
    kdePackages.dolphin
    google-chrome
  ];

  cache = {
    enable = true;
    name = "tarcisio-system-flakes";
    publicKey = "0aH1vqCStSra4G5ndJGn81naNM5RSugt9yhxQsoYlNA=";
  };

  nix = {
    extraOptions = "experimental-features = nix-command flakes pipe-operators ca-derivations";

    settings = {
      trusted-users = [
        "tarci"
        "root"
        "@wheel"
      ];
      extra-substituters = [
        "https://cache.nixos.org"
        "https://nix-community.cachix.org"
        "https://devenv.cachix.org"
        "https://cache.iog.io"
      ];
      extra-trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
        "hydra.iohk.io:f/Ea+s+dFdN+3Y/G+FDgSq+a5NEWhJGzdjvKNGv0/EQ="
      ];
      auto-optimise-store = false;
      # Cap build parallelism: the defaults (max-jobs = 20, cores = 0 on
      # 20 CPUs) let local builds of devenv's nix run hundreds of compilers
      # at ~0.8 GB each, which exhausted this 15 GB machine on 2026-11-28.
      # At most max-jobs * cores (16) compiler processes now run at once.
      # Few jobs with more cores each, because big Rust crates need gigabytes
      # per rustc: with 4 jobs, two factorseal builds next to nix's own ran
      # out of memory on 2026-12-30.
      max-jobs = 2;
      cores = 8;
    };

    optimise = {
      automatic = true;
    };

    gc = {
      automatic = true;
      options = "--delete-older-than 3d";
    };
  };
}
