{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  python3,
  makeWrapper,
}:
let
  python = python3.withPackages (
    ps: with ps; [
      requests
      python-dateutil
      pyyaml
      pyyaml-env-tag
      packaging
      watchdog
    ]
  );
in
stdenvNoCC.mkDerivation {
  pname = "decluttarr";
  version = "2-unstable-2026-09-30";
  src = fetchFromGitHub {
    owner = "ManiMatter";
    repo = "decluttarr";
    rev = "193725099875819b48c9a4f6316253b4051944b2";
    hash = "sha256-36XOEnNE5aJg9QkVK2nI8xK3RiugNH3Xjhswt3dhj+s=";
  };
  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/decluttarr $out/bin
    cp -r main.py src $out/lib/decluttarr/
    makeWrapper ${python}/bin/python $out/bin/decluttarr \
      --add-flags "$out/lib/decluttarr/main.py"
    runHook postInstall
  '';
  meta = {
    description = "Monitor stalled and failed arr downloads";
    homepage = "https://github.com/ManiMatter/decluttarr";
    license = lib.licenses.mit;
    mainProgram = "decluttarr";
    platforms = lib.platforms.linux;
  };
}
