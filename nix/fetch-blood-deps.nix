# Fetches everything pinned by `package.lock` into a Blood package cache.
#
# This runs the real `blood pkg fetch`, so Blood itself checks tags, commits and content hashes.
# The result is a fixed-output derivation, which is what gives it network access.
{ lib, stdenvNoCC, blood, gitMinimal, cacert }:

{ pname, version, src, hash, sourceRoot ? null }:

stdenvNoCC.mkDerivation ({
  name = "${pname}-${version}-blood-deps";
  inherit src;

  nativeBuildInputs = [ blood gitMinimal cacert ];

  dontConfigure = true;
  dontFixup = true;

  impureEnvVars = lib.fetchers.proxyImpureEnvVars;

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR/home BLOOD_PKG_CACHE=$TMPDIR/blood-pkgs BLOOD_GIT=${lib.getExe gitMinimal}
    mkdir -p "$HOME" "$BLOOD_PKG_CACHE"

    if [ ! -e package.lock ]; then
      echo "error: no package.lock found; run 'blood pkg lock' and commit the result" >&2
      exit 1
    fi

    cp package.lock $TMPDIR/package.lock.orig
    blood pkg fetch
    if ! cmp -s package.lock $TMPDIR/package.lock.orig; then
      echo "error: package.lock is out of date; run 'blood pkg lock' and commit the result" >&2
      exit 1
    fi
    runHook postBuild
  '';

  # Keep the package trees and their provenance receipts. The git mirrors aren't reproducible, and
  # `ffi-symbols` is a derived cache; builds need neither.
  installPhase = ''
    runHook preInstall
    rm -rf "$BLOOD_PKG_CACHE/git" "$BLOOD_PKG_CACHE/ffi-symbols"
    cp -R "$BLOOD_PKG_CACHE" $out
    runHook postInstall
  '';

  outputHashMode = "recursive";
  outputHash = if hash == "" then lib.fakeHash else hash;
} // lib.optionalAttrs (sourceRoot != null) { inherit sourceRoot; })
