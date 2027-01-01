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
  depsHash = "sha256-I/c9R1lmhMva8gH1MBGph5TD/oUt+hOHwMcA9yE51kc=";
}
