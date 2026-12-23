{
  description = "Nix packaging for Blood applications";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      systems = [ "aarch64-darwin" "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: lib.genAttrs systems (system: f (import nixpkgs {
        inherit system;
        overlays = [ self.overlays.default ];
      }));
    in
    {
      overlays.default = final: _prev: {
        bloodStdenv = final.callPackage ./nix/blood-stdenv.nix { };
        blood = final.callPackage ./nix/blood.nix { };
        fetchBloodDeps = final.callPackage ./nix/fetch-blood-deps.nix { };
        buildBloodApplication = final.callPackage ./nix/build-blood-application.nix { };
      };

      templates.default = {
        path = ./template;
        description = "A Blood application";
      };

      packages = forAllSystems (pkgs: {
        inherit (pkgs) blood;
        example = pkgs.callPackage ./example/package.nix { };
        update = pkgs.callPackage ./nix/update.nix { };
      });

      checks = forAllSystems (pkgs: {
        inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) example update;
        template = pkgs.callPackage ./template/package.nix { };
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell.override { stdenv = pkgs.bloodStdenv; } {
          packages = [ pkgs.blood ];
        };
      });
    };
}
