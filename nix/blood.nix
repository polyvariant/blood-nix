# The prebuilt Blood toolchain: the compiler and its precompiled standard library.
{ lib
, stdenv
, bloodStdenv
, fetchurl
, fetchFromGitHub
, autoPatchelfHook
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

  nativeBuildInputs = lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook;
  buildInputs = lib.optional stdenv.hostPlatform.isLinux stdenv.cc.cc.lib;

  dontConfigure = true;
  dontBuild = true;
  # Stripping would break the code signature on macOS.
  dontStrip = true;
  # Done by hand in `installPhase`, because the standard library must be built afterwards.
  dontAutoPatchelf = true;

  # `blood` finds `std-store` next to its own executable, so keep them together.
  installPhase = ''
    runHook preInstall
    mkdir -p $out/libexec/blood $out/bin
    cp -R . $out/libexec/blood/
    ln -s $out/libexec/blood/blood $out/bin/blood
  '' + lib.optionalString stdenv.hostPlatform.isLinux ''
    # `std-store` only loads in the exact compiler binary that built it, and patching the ELF
    # interpreter changes that binary. So patch first, then rebuild `std-store` from source.
    autoPatchelf $out
    rm -rf $out/libexec/blood/std-store
    cp -R ${bloodSource} $TMPDIR/blood-source
    chmod -R u+w $TMPDIR/blood-source
    (
      cd $TMPDIR/blood-source
      HOME=$TMPDIR BLOOD_CC=${bloodStdenv.cc}/bin/cc \
        $out/bin/blood build --std-store $out/libexec/blood/std-store
    )
  '' + ''
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    HOME=$TMPDIR $out/bin/blood --version | grep -F "blood ${version}"
  '';

  meta = {
    description = "Compiler and tooling for the Blood programming language";
    homepage = "https://github.com/anomalyco/blood";
    license = lib.licenses.mit;
    platforms = lib.attrNames archives;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "blood";
  };
}
