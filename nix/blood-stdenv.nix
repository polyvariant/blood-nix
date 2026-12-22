# The C toolchain for Blood: clang, and on Linux a clang that links with LLD by default.
# GNU ld fails to link Blood's test binaries, and having `ld.lld` on PATH isn't enough,
# because `blood test` uses clang's default linker.
{ clangStdenv, llvmPackages, overrideCC }:

if clangStdenv.hostPlatform.isLinux
then overrideCC clangStdenv (clangStdenv.cc.override { inherit (llvmPackages) bintools; })
else clangStdenv
