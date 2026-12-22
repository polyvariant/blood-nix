# Updates `nix/sources.json` to a Blood release, then relocks the example app to match.
{ writeShellApplication, curl, jq, nix, gitMinimal, gnused }:

writeShellApplication {
  name = "update-blood";
  runtimeInputs = [ curl jq nix gitMinimal gnused ];
  text = builtins.readFile ./update.sh;
}
