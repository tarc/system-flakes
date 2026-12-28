{
  lib,
  stdenv,
  fetchFromGitHub,
  gitMinimal,
  makeBinaryWrapper,
  installShellFiles,
  rustPlatform,
  testers,
  cachix,
  nixVersions,
  aws-lc,
  openssl,
  dbus,
  protobuf,
  sqlite,
  pkg-config,
  cmake,
  glibcLocalesUtf8,
  boehmgc,
  libgit2,
  libghostty-vt,
  zstd,
  llvmPackages,
  nixd,
  bash,
  devenv, # required to run version test
}:

let
  version = "2.5.0";
  devenvNixVersion = "2.36";
  devenvNixRev = "5c2e35ac82dcc8ca0b5bf70b7b53a881840efc23";

  devenvNixSrc = fetchFromGitHub {
    name = "devenv-nix-${devenvNixVersion}-source";
    owner = "cachix";
    repo = "nix";
    rev = devenvNixRev;
    hash = "sha256-SeLAGbf9GkWqAEiXW0nEvtlhRIjqtQXuLZLfJk+n+zU=";
  };

  nix_components = (nixVersions.nixComponents_git.overrideSource devenvNixSrc).overrideScope (
    finalScope: prevScope: {
      version = devenvNixVersion;
      # nixComponents_git builds with libgit2 2.0, whose status API this Nix
      # 2.36 fork doesn't support. Drop once the fork moves to libgit2 2.0.
      inherit libgit2;
    }
  );
in
rustPlatform.buildRustPackage {
  pname = "devenv";
  inherit version;

  src = fetchFromGitHub {
    owner = "cachix";
    repo = "devenv";
    rev = "ab309ab888fadaf674f89aab418740a11a2b6123";
    hash = "sha256-RJXFDkp8G9X9NIsqso/xU2mO8gRvty4N4FDDK/fg1f8=";
  };

  cargoHash = "sha256-D7zVEqoEe5hKu8de9aHet6qhyOUS0X1AyYUjWFPNC3c=";

  # Link libghostty-vt dynamically: statically linking its Zig-built archive
  # fails with GCC 16 (`ld.bfd: .eh_frame_hdr refers to overlapping FDEs`).
  # Mirrors nixpkgs' devenv package.
  postPatch = ''
    substituteInPlace Cargo.toml \
      --replace-fail '"pkg-config",' '"pkg-config", "link-dynamic",'
  '';

  env = {
    RUSTFLAGS = "--cfg tracing_unstable";
    LIBSQLITE3_SYS_USE_PKG_CONFIG = "1";
    DEVENV_IS_RELEASE = true;
  };

  cargoBuildFlags = [
    "-p"
    "devenv"
    "-p"
    "devenv-run-tests"
  ];

  nativeBuildInputs = [
    installShellFiles
    makeBinaryWrapper
    pkg-config
    protobuf
    cmake
    rustPlatform.bindgenHook
  ];

  # nixpkgs' cargo setup hook makes crates link system libraries
  # (`cargoUseSystemLibs`), so aws-lc-sys and zstd-sys need them here.
  # Mirrors nixpkgs' devenv package (84f55dc24).
  buildInputs = [
    aws-lc
    openssl
    sqlite
    dbus
    libghostty-vt
    llvmPackages.clang-unwrapped
    nix_components.nix-expr-c
    nix_components.nix-store-c
    nix_components.nix-util-c
    nix_components.nix-flake-c
    nix_components.nix-cmd-c
    nix_components.nix-fetchers-c
    nix_components.nix-main-c
    zstd
  ];

  nativeCheckInputs = [
    gitMinimal
    bash
  ];

  preCheck = ''
    # Initialize git repo for tests that use git-root-relative imports
    pushd $NIX_BUILD_TOP/source
    git init -b main
    git config user.email "test@example.com"
    git config user.name "Test User"
    git add -A
    popd

    # SecretSpec's as_path secrets run a `secretspec` helper: $SECRETSPEC_BIN,
    # else one beside the running executable, else PATH. A release test binary
    # sits in target/<triple>/release/deps, but the `secretspec` bin this
    # build produces sits one level up, so point the tests at it. Absolute:
    # nextest runs each test binary from its crate's directory.
    export SECRETSPEC_BIN=$(find "$PWD/target" -path '*/release/secretspec' -type f | head -n1)
    test -n "$SECRETSPEC_BIN"
  '';

  useNextest = true;
  cargoTestFlags = [
    "-p"
    "devenv"
  ];

  postInstall =
    let
      setDefaultLocaleArchive = lib.optionalString (glibcLocalesUtf8 != null) ''
        --set-default LOCALE_ARCHIVE ${glibcLocalesUtf8}/lib/locale/locale-archive
      '';
    in
    ''
      wrapProgram $out/bin/devenv \
        --prefix PATH ":" "$out/bin:${lib.getBin cachix}/bin:${lib.getBin nixd}/bin" \
        ${setDefaultLocaleArchive}

      wrapProgram $out/bin/devenv-run-tests \
        --prefix PATH ":" "$out/bin:${lib.getBin cachix}/bin:${lib.getBin nixd}/bin" \
        ${setDefaultLocaleArchive}

      # Generate manpages
      cargo xtask generate-manpages --out-dir man
      installManPage man/*

      # Generate shell completions (devenv must be in PATH)
      compdir=./completions
      export PATH="$out/bin:$PATH"
      for shell in bash fish zsh; do
        cargo xtask generate-shell-completion $shell --out-dir $compdir
      done

      installShellCompletion --cmd devenv \
        --bash $compdir/devenv.bash \
        --fish $compdir/devenv.fish \
        --zsh $compdir/_devenv
    '';

  passthru.tests = {
    version = testers.testVersion {
      package = devenv;
      command = "export XDG_DATA_HOME=$PWD; devenv version";
    };
  };

  meta = {
    changelog = "https://github.com/cachix/devenv/releases";
    description = "Fast, Declarative, Reproducible, and Composable Developer Environments";
    homepage = "https://github.com/cachix/devenv";
    license = lib.licenses.asl20;
    mainProgram = "devenv";
    maintainers = with lib.maintainers; [
      domenkozar
      sandydoo
    ];
  };
}
