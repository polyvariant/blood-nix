# The prebuilt Blood toolchain: the compiler, its precompiled standard library, the C compiler it
# links with, and Git for `blood pkg`.
{ lib
, stdenv
, bloodStdenv
, apple-sdk_15
, llvmPackages
, fetchurl
, fetchFromGitHub
, autoPatchelfHook
, makeWrapper
, writeShellScriptBin
, gitMinimal
  # The version and hashes; `nix run .#update` rewrites this file.
, sources ? lib.importJSON ./sources.json
}:

let
  inherit (sources) version archives;

  # Only needed to rebuild the standard library on Linux; see `installPhase`.
  bloodSource = fetchFromGitHub {
    owner = "anomalyco";
    repo = "blood";
    tag = "v${version}";
    hash = sources.source;
  };

  system = stdenv.hostPlatform.system;
  archive = archives.${system} or (throw "blood ${version} has no prebuilt archive for ${system}");

  # Blood inspects the basename of BLOOD_CC (`link_cc_is_clang`) to enable LTO, PGO,
  # direct_ld, and lld/mold, so this wrapper must be named `clang` inside a `bin/` directory.
  # WebAssembly targets bypass the Nix cc-wrapper so host hardening flags (such as
  # `-fzero-call-used-regs` inside a devShell or mkDerivation) are not injected.
  bloodCc = writeShellScriptBin "clang" ''
    prev=""
    for arg in "$@"; do
      if [ "$arg" = "--" ]; then
        break
      fi
      case "$arg" in
        --target=wasm32*|-target=wasm32*|--target=wasm64*|-target=wasm64*)
          exec ${lib.getExe' bloodStdenv.cc.cc "clang"} "$@"
          ;;
      esac
      if [ "$prev" = "-target" ] || [ "$prev" = "--target" ]; then
        case "$arg" in
          wasm32*|wasm64*)
            exec ${lib.getExe' bloodStdenv.cc.cc "clang"} "$@"
            ;;
        esac
      fi
      prev="$arg"
    done
    export NIX_CC_WRAPPER_SUPPRESS_TARGET_WARNING="''${NIX_CC_WRAPPER_SUPPRESS_TARGET_WARNING:-1}"
    exec ${lib.getExe' bloodStdenv.cc "clang"} "$@"
  '';
in
stdenv.mkDerivation {
  pname = "blood";
  inherit version;

  src = fetchurl {
    url = "https://github.com/anomalyco/blood/releases/download/v${version}/blood-${version}-${archive.host}.tar.gz";
    inherit (archive) sha256;
  };
  # The archive has no top-level directory.
  unpackPhase = ''
    runHook preUnpack
    mkdir source
    tar -xzf $src -C source
    cd source
    runHook postUnpack
  '';

  nativeBuildInputs = [ makeWrapper ]
    ++ lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook;
  buildInputs = lib.optional stdenv.hostPlatform.isLinux stdenv.cc.cc.lib;
  # Give downstream devShells and derivations that put blood in nativeBuildInputs the same SDK.
  # They still target nixpkgs's minimum macOS version, through MACOSX_DEPLOYMENT_TARGET.
  depsTargetTargetPropagated = lib.optionals stdenv.hostPlatform.isDarwin [ apple-sdk_15 ];

  dontConfigure = true;
  dontBuild = true;
  # Stripping or re-signing would break the code signature and std-store hash on macOS.
  dontStrip = true;
  darwinDontCodeSign = true;
  # Done by hand in `installPhase`, because the standard library must be built afterwards.
  dontAutoPatchelf = true;

  # `blood` finds `std-store` next to its own executable, so keep them together.
  installPhase = ''
    runHook preInstall
    mkdir -p $out/libexec/blood $out/bin
    cp -R . $out/libexec/blood/
    # Blood can't build anything without Clang, so bring one. Setting BLOOD_CC still overrides it.
    # Bundle LLD (for `ld.lld` on Linux and `wasm-ld` everywhere), LLVM's tools (such as
    # `llvm-profdata`, for `blood profile`) and Git for `blood pkg`.
    # On macOS, Blood would otherwise prefer the SDK of the host's Xcode to the bundled one.
    makeWrapper $out/libexec/blood/blood $out/bin/blood \
      --set-default BLOOD_CC ${lib.getExe bloodCc} \
      --suffix PATH : ${lib.makeBinPath [ llvmPackages.lld llvmPackages.llvm gitMinimal ]}${lib.optionalString stdenv.hostPlatform.isDarwin " --set-default SDKROOT ${apple-sdk_15.sdkroot}"}
  '' + lib.optionalString stdenv.hostPlatform.isLinux ''
    # `std-store` only loads in the exact compiler binary that built it, and patching the ELF
    # interpreter changes that binary. So patch first, then rebuild `std-store` from source.
    autoPatchelf $out
    rm -rf $out/libexec/blood/std-store
    cp -R ${bloodSource} $TMPDIR/blood-source
    chmod -R u+w $TMPDIR/blood-source
    (
      cd $TMPDIR/blood-source
      HOME=$TMPDIR $out/bin/blood build --std-store $out/libexec/blood/std-store
    )
  '' + ''
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    HOME=$TMPDIR $out/bin/blood --version | grep -F "blood ${version}"

    # It must build and run a program with nothing else installed.
    mkdir $TMPDIR/standalone
    cd $TMPDIR/standalone
    echo 'Package { name: "standalone" }' > package.blood
    printf 'namespace standalone\n\npub fn main() -> u8 { 0 }\n' > main.blood
    env -i HOME=$TMPDIR PATH=/nonexistent $out/bin/blood build standalone.main -o ./standalone
    ./standalone
  '' + lib.optionalString stdenv.hostPlatform.isDarwin ''
    # It must use the bundled SDK, not one from the host.
    otool -l ./standalone | grep -E '^ *sdk ${lib.escapeRegex (lib.versions.majorMinor apple-sdk_15.version)}$'
  '' + ''
    # Verify WebAssembly compilation works under stdenv's hardening flags without PATH.
    HOME=$TMPDIR PATH=/nonexistent $out/bin/blood build --target wasm32-unknown-unknown standalone.main -o ./standalone.wasm
  '';

  passthru.cc = bloodCc;

  meta = {
    description = "Compiler and tooling for the Blood programming language";
    homepage = "https://github.com/anomalyco/blood";
    license = lib.licenses.mit;
    platforms = lib.attrNames archives;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "blood";
  };
}
