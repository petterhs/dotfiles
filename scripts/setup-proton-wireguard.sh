#!/usr/bin/env bash
# Update the production host's WireGuard secret; plaintext stays outside Git.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
conf="${1:-}"
sops_file="$root/secrets/prepotente.yaml"
[[ $# == 1 && -f $conf && ! -L $conf ]] || { echo 'Usage: bash scripts/setup-proton-wireguard.sh /private/path/proton.conf' >&2; exit 1; }
[[ $(stat -c %u "$conf") == "$(id -u)" ]] || { echo 'Profile must belong to you.' >&2; exit 1; }
mode=$(stat -c %a "$conf")
(( (8#$mode & 077) == 0 )) || { echo 'Run chmod 600 on the profile first.' >&2; exit 1; }
[[ $(realpath "$conf") != "$root/"* ]] || { echo 'Keep plaintext profiles outside the repository.' >&2; exit 1; }
[[ $(stat -c %s "$conf") -le 65536 ]] || { echo 'Profile is unexpectedly large.' >&2; exit 1; }
[[ -f $sops_file ]] || { echo 'Host secrets file is missing.' >&2; exit 1; }
for pattern in '^\[Interface\]' '^\[Peer\]' '^DNS[[:space:]]*=' '^Endpoint[[:space:]]*='; do
  grep -qi "$pattern" "$conf" || { echo 'Expected a complete Proton WireGuard profile.' >&2; exit 1; }
done
command -v sops >/dev/null
command -v jq >/dev/null
jq -Rs . < "$conf" | sops set --value-stdin "$sops_file" '["proton_wireguard_conf"]'
echo 'Updated prepotente WireGuard ciphertext; review the diff and rebuild prepotente.'
