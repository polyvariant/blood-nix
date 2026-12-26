# The C toolchain for Blood:
# - On Linux: clang linking with LLD by default. GNU ld fails to link Blood's test binaries,
#   and having `ld.lld` on PATH isn't enough, because `blood test` uses clang's default linker.
# - On Darwin: clang and bintools defaulting to `apple-sdk_15`, because Blood targets macOS 15
#   by default and nixpkgs's default SDK is 14.4. This changes only the SDK: builds in a Nix
#   stdenv still get their minimum macOS version from MACOSX_DEPLOYMENT_TARGET.
{ clangStdenv, llvmPackages, apple-sdk_15, overrideCC }:

if clangStdenv.hostPlatform.isLinux then
  overrideCC clangStdenv (clangStdenv.cc.override { inherit (llvmPackages) bintools; })
else if clangStdenv.hostPlatform.isDarwin then
  overrideCC clangStdenv (clangStdenv.cc.override {
    apple-sdk = apple-sdk_15;
    bintools = clangStdenv.cc.bintools.override { apple-sdk = apple-sdk_15; };
  })
else
  clangStdenv
