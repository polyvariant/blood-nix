# blood-nix

Nix packaging for [Blood](https://github.com/anomalyco/blood) applications, dependencies included.

## Start a new app

```sh
mkdir app && cd app && git init
nix flake init -t github:polyvariant/blood-nix
git add .
nix run
```

`nix develop` gives you a shell with `blood`.

## Add it to an existing app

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

## Binary cache

The Blood toolchain is cached at [blood-nix.cachix.org](https://blood-nix.cachix.org). This mostly helps on Linux, where the standard library is otherwise rebuilt from source. Run `cachix use blood-nix`, or add this to your Nix configuration:

```
extra-substituters = https://blood-nix.cachix.org
extra-trusted-public-keys = blood-nix.cachix.org-1:Rn5z1w6gncVJEeeT/Ym9s8AWbNj0b3lVwe9UP3d5tgI=
```

The cache only has builds made with the nixpkgs in this repo's `flake.lock`, so follow `blood-nix/nixpkgs` as in the example above.

## The macOS sandbox

Nix doesn't sandbox builds on macOS by default. If you've turned that on, use `sandbox = relaxed` instead of `sandbox = true`. Blood looks up `/usr/bin/clang` even when it uses another compiler, and gives up if the sandbox denies that, so its packages ask for an exception that only `relaxed` allows. It lets a build see that the file exists, but not read or run it.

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

- **`blood`** is the prebuilt compiler from the GitHub release, bundled with Git, Clang, LLD (including `wasm-ld`), and the macOS 15 SDK on Darwin, so it works on its own. Set `BLOOD_CC` to use another compiler. On Linux, Nix has to patch the binary, and Blood's standard library only loads in the exact binary that built it. So the package rebuilds the standard library from source there.
- **`fetchBloodDeps`** runs `blood pkg fetch` in a fixed-output derivation, so Blood itself checks tags, commits and content hashes against `package.lock`.
- **`buildBloodApplication`** builds and tests offline from that cache. Blood checks the package hashes again.

## Using a different Blood

`buildBloodApplication` and the dependency fetcher take the compiler from the `blood` package. To build one app with your own:

```nix
(pkgs.buildBloodApplication.override { blood = myBlood; }) {
  # ...
}
```

To replace it everywhere, add an overlay after this one:

```nix
overlays = [
  blood-nix.overlays.default
  (final: prev: { blood = myBlood; })
];
```

`myBlood` can be any package with a `bin/blood` that finds its standard library. For another release of the prebuilt compiler, use `pkgs.blood.override { sources = ...; }` with the same structure as [`nix/sources.json`](nix/sources.json).

Blood's own packages are pinned to the compiler's version, so a different version needs a new `package.lock` and `depsHash`.

## Not tested yet

Apps that link native C libraries, and workspaces with several packages.

## Updating Blood

A [daily workflow](.github/workflows/update-blood.yml) opens a pull request for each new release. To update by hand:

```sh
nix run .#update          # latest release
nix run .#update 0.0.30   # a specific one
nix flake check
```

This rewrites `nix/sources.json`, then relocks the example app and updates its `depsHash`. If anything fails, it puts the old files back. The archive hashes come from the release's own `SHA256SUMS.txt`.

## License

Apache 2.0; see [`LICENSE`](LICENSE). Blood itself is MIT-licensed.
