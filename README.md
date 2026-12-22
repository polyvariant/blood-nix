# blood-nix

Nix packaging for [Blood](https://github.com/anomalyco/blood) applications, dependencies included.

## Usage

```nix
{
  inputs.blood-nix.url = "github:polyvariant/blood-nix";
  inputs.nixpkgs.follows = "blood-nix/nixpkgs";

  outputs = { nixpkgs, blood-nix, ... }:
    let
      pkgs = import nixpkgs {
        system = "aarch64-darwin";
        overlays = [ blood-nix.overlays.default ];
      };
    in
    {
      packages.aarch64-darwin.default = pkgs.buildBloodApplication {
        pname = "app";
        version = "0.1.0";
        src = ./.;
        entry = "app.main";
        depsHash = pkgs.lib.fakeHash;
      };
    };
}
```

1. Run `blood pkg lock` and commit `package.lock`.
2. Run `nix build`. It fails and prints the right `depsHash`; paste that in.
3. Repeat step 2 whenever `package.lock` changes: set `depsHash` back to `pkgs.lib.fakeHash` first. With a stale hash, Nix can reuse the old dependencies without fetching, and the build then fails.

If the app has no Git dependencies (`.Blood` or `.Git`), use `depsHash = null`.

[`example/`](example) is a complete app that depends on Blood's `semver` package.

## `buildBloodApplication`

| Argument | Default | Meaning |
| --- | --- | --- |
| `pname`, `version`, `src` | required | As in `mkDerivation` |
| `entry` | required | The entry point, such as `app.main` |
| `depsHash` | required | Hash of the fetched dependencies, or `null` |
| `mainProgram` | `pname` | Name of the installed executable |
| `bloodBuildFlags` | `[ ]` | Extra flags for `blood build` |
| `doCheck` | `true` | Whether to run `blood test` |

Everything else goes to `mkDerivation`.

## How it works

- **`blood`** is the prebuilt compiler from the GitHub release. On Linux, Nix has to patch the binary, and Blood's standard library only loads in the exact binary that built it. So the package rebuilds the standard library from source there.
- **`fetchBloodDeps`** runs `blood pkg fetch` in a fixed-output derivation, so Blood itself checks tags, commits and content hashes against `package.lock`.
- **`buildBloodApplication`** builds and tests offline from that cache. Blood checks the package hashes again.

## Updating Blood

In [`nix/blood.nix`](nix/blood.nix), change `version`, the archive hashes (from the release's `SHA256SUMS.txt`) and the source hash. Apps then need `blood pkg lock` and a new `depsHash`, because Blood's own packages are pinned to the compiler's version.
