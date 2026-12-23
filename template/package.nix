{ lib, buildBloodApplication }:

buildBloodApplication {
  pname = "app";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      (lib.fileset.maybeMissing ./package.lock)
      (lib.fileset.fileFilter (file: file.hasExt "blood") ./.)
    ];
  };
  entry = "app.main";
  # After adding a dependency with `blood pkg add`, set this to `lib.fakeHash` and run `nix build`.
  # It fails and prints the hash to put here.
  depsHash = null;
}
