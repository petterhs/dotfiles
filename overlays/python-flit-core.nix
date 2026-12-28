# Several Python packages still pin flit_core<4. nixos-unstable now ships
# flit-core 4.2, so those packages fail to build until the pins are relaxed.
final: prev: {
  calibre-web = prev.calibre-web.overrideAttrs (old: {
    pythonRelaxDeps = (old.pythonRelaxDeps or [ ]) ++ [ "sqlalchemy" ];
    # Upstream distribution name is calibreweb; the metadata hook looks up pname.
    dontCheckPythonMetadata = true;
  });
  # Install checks run pytest-xdist on every core. On this 16 GiB host that
  # OOMs while production services are running.
  music-assistant = prev.music-assistant.overrideAttrs (_: {
    doInstallCheck = false;
  });
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (
      pyfinal: pyprev: {
        # Matches NixOS/nixpkgs#607175.
        flask-principal = pyprev.flask-principal.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace pyproject.toml \
              --replace-fail 'author = [{ name = "Ali Afshar" }]' 'authors = [{ name = "Ali Afshar" }]' \
              --replace-fail 'requires = ["flit_core<4"]' 'requires = ["flit_core"]'
          '';
        });
        flask-dance = pyprev.flask-dance.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace pyproject.toml \
              --replace-fail 'requires = ["flit_core >=3.2,<4"]' 'requires = ["flit_core >=3.2"]'
          '';
        });
        comicapi = pyprev.comicapi.overrideAttrs (old: {
          pythonRelaxDeps = (old.pythonRelaxDeps or [ ]) ++ [ "importlib-metadata" ];
        });
        # aresponses still depends on pytest-asyncio 0.26, which crashes on pytest 9.2.
        pydaikin = pyprev.pydaikin.overrideAttrs (_: {
          doCheck = false;
          doInstallCheck = false;
        });
      }
    )
  ];
}
