# Usage: nix run .#update [VERSION]
# Without VERSION, uses the latest release. Run it from the root of the blood-nix checkout.

repo=anomalyco/blood
sources=nix/sources.json
example=example/package.nix

if [ ! -e "$sources" ] || [ ! -e "$example" ]; then
  echo "error: run this from the root of a blood-nix checkout" >&2
  exit 1
fi

nix() { command nix --extra-experimental-features 'nix-command flakes' "$@"; }

tmp=$(mktemp -d)
cp "$sources" "$tmp/sources.json.orig"
cp "$example" "$tmp/package.nix.orig"
cp example/package.lock "$tmp/package.lock.orig"
finish() {
  status=$?
  if [ "$status" -ne 0 ]; then
    cp "$tmp/sources.json.orig" "$sources"
    cp "$tmp/package.nix.orig" "$example"
    cp "$tmp/package.lock.orig" example/package.lock
    echo "error: update failed; restored the previous files" >&2
  fi
  rm -rf "$tmp"
}
trap finish EXIT

current=$(jq -r .version "$sources")
version=${1:-}
if [ -z "$version" ]; then
  auth=()
  if [ -n "${GITHUB_TOKEN:-}" ]; then auth=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
  version=$(curl -fsSL "${auth[@]}" "https://api.github.com/repos/$repo/releases/latest" | jq -er .tag_name)
  if [ "${version#v}" = "$current" ]; then
    echo "blood $current is already the latest release"
    exit 0
  fi
fi
version=${version#v}
echo "blood $current -> $version"

curl -fsSL "https://github.com/$repo/releases/download/v$version/SHA256SUMS.txt" -o "$tmp/sums"
source_hash=$(nix flake prefetch --json "github:$repo/v$version" | jq -er .hash)

jq --arg version "$version" --arg source "$source_hash" '.version = $version | .source = $source' \
  "$sources" > "$tmp/sources.json"
for system in $(jq -r '.archives | keys[]' "$sources"); do
  host=$(jq -r --arg s "$system" '.archives[$s].host' "$sources")
  file="blood-$version-$host.tar.gz"
  sha256=$(sed -nE "s/^([0-9a-f]{64})  $file\$/\1/p" "$tmp/sums")
  if [ -z "$sha256" ]; then
    echo "error: release v$version has no $file" >&2
    exit 1
  fi
  jq --arg s "$system" --arg h "$sha256" '.archives[$s].sha256 = $h' "$tmp/sources.json" > "$tmp/next.json"
  mv "$tmp/next.json" "$tmp/sources.json"
done
cp "$tmp/sources.json" "$sources"

# Blood's own packages are pinned to the compiler's version, so the example needs a new lock.
blood=$(nix build "path:$PWD#blood" --no-link --print-out-paths)
mkdir -p "$tmp/example" "$tmp/home"
cp example/*.blood "$tmp/example/"
(cd "$tmp/example" && HOME="$tmp/home" "$blood/bin/blood" pkg lock)
cp "$tmp/example/package.lock" example/package.lock

# Ask Nix for the new dependency hash by building with one that can't match.
fake="sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
sed -i -E "s|depsHash = \"[^\"]*\"|depsHash = \"$fake\"|" "$example"
nix build "path:$PWD#example.bloodDeps" --no-link 2> "$tmp/log" || true
deps_hash=$(sed -nE 's/^ *got: *(sha256-[A-Za-z0-9+/]+=*)$/\1/p' "$tmp/log")
if [ -z "$deps_hash" ]; then
  cat "$tmp/log" >&2
  exit 1
fi
sed -i "s|$fake|$deps_hash|" "$example"

# Keep the README's example command current.
sed -i -E "s|(nix run \.#update )[0-9][^ ]*|\1$version|" README.md

echo "updated to blood $version; run 'nix flake check' to test it"
