{
  lib,
  autoPatchelfHook,
  fetchurl,
  glibc,
  stdenv,
  zlib,
  systemFlakes,
}:
let
  pname = "jfrog-boost";
  version = "0.17.11";
  system = stdenv.hostPlatform.system;
  systemSplit = lib.strings.splitString "-" system;
  arch = builtins.head systemSplit;
  os = builtins.head (builtins.tail systemSplit);
  arch' =
    if arch == "x86_64" then
      "amd64"
    else if arch == "aarch64" then
      "arm64"
    else
      arch;
in
stdenv.mkDerivation (finalAttrs: {
  inherit pname version;

  src = fetchurl {
    url = "https://github.com/jfrog/boost/releases/download/v${version}/boost-${os}-${arch'}.tar.gz";
    hash = "sha256-OJ9B0DjB1kn3UA8jpb8m+8K2TN37mDrnbew+jbdmT+4=";
  };

  sourceRoot = ".";

  buildInputs = [
    stdenv.cc.cc.lib # Common C++ standard library
    zlib
    glibc
  ];

  nativeBuildInputs = [
    autoPatchelfHook
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin

    cp boost $out/bin/

    chmod +x $out/bin/boost

    runHook postInstall
  '';

  meta = {
    homepage = "https://github.com/jfrog/boost";
    description = "Save tokens. Maximize context, Safely";
    changelog = "https://github.com/jfrog/boost/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    mainProgram = "boost";
    maintainers = with systemFlakes.maintainers; [
      tarc
    ];
  };
})
