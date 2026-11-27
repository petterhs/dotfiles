{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  libnl,
}:
let
  # Match the provider shipped in python-matter-server 8.1.2's Dockerfile.
  version = "2025.9.0";
  releases = {
    x86_64-linux = {
      arch = "x86-64";
      hash = "sha256-RVDfevZSnkYgRj0cASf4MOwkBMgXrUxjQ7KeMs7AFE4=";
    };
    aarch64-linux = {
      arch = "aarch64";
      hash = "sha256-4GirbEBQ4j6qbM2pv37M3Et5KiUU4QmMvBK0FM1kqn4=";
    };
  };
  release = releases.${stdenv.hostPlatform.system};
in
stdenvNoCC.mkDerivation {
  pname = "chip-ota-provider-app";
  inherit version;

  src = fetchurl {
    url = "https://github.com/home-assistant-libs/matter-linux-ota-provider/releases/download/${version}/chip-ota-provider-app-${release.arch}";
    inherit (release) hash;
  };

  dontUnpack = true;
  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    libnl
    stdenv.cc.cc.lib
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/chip-ota-provider-app"
    runHook postInstall
  '';

  meta = {
    description = "Official Matter OTA provider binary for Python Matter Server";
    homepage = "https://github.com/home-assistant-libs/matter-linux-ota-provider";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames releases;
    mainProgram = "chip-ota-provider-app";
  };
}
