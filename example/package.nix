{ lib, buildBloodApplication }:

buildBloodApplication {
  pname = "example";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./package.blood
      ./package.lock
      (lib.fileset.fileFilter (file: file.hasExt "blood") ./.)
    ];
  };
  entry = "example.main";
  depsHash = "sha256-chvP/qSsGr5z9YTUMr7w5YfP/tSfjtZ9exR9XALtgNs=";
}
