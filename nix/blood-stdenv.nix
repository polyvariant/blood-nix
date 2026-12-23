# The C toolchain for Blood:
# - On Linux: clang linking with LLD by default. GNU ld fails to link Blood's test binaries,
#   and having `ld.lld` on PATH isn't enough, because `blood test` uses clang's default linker.
# - On Darwin: clang and bintools defaulting to `apple-sdk_15` to match Blood's default
#   macOS 15 target (nixpkgs defaults to macOS 14.4).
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
