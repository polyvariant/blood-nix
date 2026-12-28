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
  depsHash = "sha256-C+dhe/kO1mQYDFShkJ7Ovw2R1Baw8i5d0uHIJgq3oB0=";
}
