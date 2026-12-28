# Builds a Blood application, offline, from its source and `package.lock`.
#
#   buildBloodApplication {
#     pname = "app";
#     version = "0.1.0";
#     src = ./.;
#     entry = "app.main";
#     depsHash = lib.fakeHash; # Nix prints the right one; use null if there are no Git dependencies
#   }
#
# Other arguments go to `mkDerivation`. Put native libraries in `buildInputs`.
#
# To use another compiler: `buildBloodApplication.override { blood = myBlood; }`.
{ lib, bloodStdenv, blood, fetchBloodDeps }:

lib.extendMkDerivation {
  constructDrv = bloodStdenv.mkDerivation;

  excludeDrvArgNames = [ "depsHash" "entry" "bloodBuildFlags" ];

  extendDrvArgs = finalAttrs:
    { pname
    , version
    , src
      # The entry point, such as `app.main`.
    , entry
      # Hash of the fetched dependencies, or null when there are none.
    , depsHash
      # Name of the installed executable.
    , mainProgram ? pname
      # Extra flags for `blood build`.
    , bloodBuildFlags ? [ ]
    , nativeBuildInputs ? [ ]
    , passthru ? { }
    , meta ? { }
    , ...
    }@args:
    let
      bloodDeps = if depsHash == null then null else (fetchBloodDeps.override { inherit blood; }) ({
        inherit pname version src;
        hash = depsHash;
      } // lib.optionalAttrs (args ? sourceRoot) { inherit (args) sourceRoot; });
    in
    {
      nativeBuildInputs = [ blood ] ++ nativeBuildInputs;

      # Blood picks its own compiler unless told otherwise; use the wrapped one, which knows
      # about `buildInputs`. Keep a `clang` basename so Blood's `link_cc_is_clang` check
      # stays true (enabling LTO and direct_ld), and reuse `blood`'s wasm-safe wrapper when
      # available.
      BLOOD_CC = if blood ? cc then lib.getExe blood.cc else "${bloodStdenv.cc}/bin/clang";
      BLOOD_OFFLINE = "1";

      configurePhase = args.configurePhase or ''
        runHook preConfigure
        export HOME=$TMPDIR/home
        mkdir -p "$HOME"
        # A checkout's own store would hold stale state from the developer's machine.
        rm -rf .blood
        ${lib.optionalString (bloodDeps != null) ''
          # Blood refuses a package cache owned by another user, as the Nix store is.
          export BLOOD_PKG_CACHE=$TMPDIR/blood-pkgs
          cp -R ${bloodDeps} "$BLOOD_PKG_CACHE"
          chmod -R u+w "$BLOOD_PKG_CACHE"
        ''}
        runHook postConfigure
      '';

      buildPhase = args.buildPhase or ''
        runHook preBuild
        blood build ${lib.escapeShellArg entry} -o "$TMPDIR/blood-out" ${lib.escapeShellArgs bloodBuildFlags}
        runHook postBuild
      '';

      doCheck = args.doCheck or true;
      checkPhase = args.checkPhase or ''
        runHook preCheck
        blood test
        runHook postCheck
      '';

      installPhase = args.installPhase or ''
        runHook preInstall
        install -Dm755 "$TMPDIR/blood-out" "$out/bin/${mainProgram}"
        runHook postInstall
      '';

      passthru = { inherit bloodDeps; } // passthru;
      meta = { inherit mainProgram; platforms = blood.meta.platforms or lib.platforms.all; } // meta;
    };
}
