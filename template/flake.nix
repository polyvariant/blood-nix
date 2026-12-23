{
  description = "A Blood application";

  inputs.blood-nix.url = "github:polyvariant/blood-nix";
  inputs.nixpkgs.follows = "blood-nix/nixpkgs";

  outputs = { nixpkgs, blood-nix, ... }:
    let
      systems = [ "aarch64-darwin" "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f (import nixpkgs {
        inherit system;
        overlays = [ blood-nix.overlays.default ];
      }));
    in
    {
      packages = forAllSystems (pkgs: {
        default = pkgs.callPackage ./package.nix { };
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell.override { stdenv = pkgs.bloodStdenv; } {
          packages = [ pkgs.blood ];
        };
      });
    };
}
