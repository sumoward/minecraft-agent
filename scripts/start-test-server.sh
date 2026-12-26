#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

version=1.21.6
server_dir="$root/test-server"
accept_eula=false
case ${1:-} in
    '') ;;
    --accept-eula) accept_eula=true; shift ;;
    -h|--help)
        printf 'Usage: %s [--accept-eula]\nStarts a loopback-only Java Edition %s test server.\n' "$0" "$version"
        exit 0 ;;
    *) die "Unknown option: $1" ;;
esac
[[ $# -eq 0 ]] || die "Unexpected argument: $1"

java_major() {
    local output
    output=$("$1" -version 2>&1) || return 1
    [[ $output =~ version\ \"([0-9]+) ]] || return 1
    printf '%s\n' "${BASH_REMATCH[1]}"
}

java_bin=
path_java=$(command -v java || true)
for candidate in "${JAVA_HOME:+$JAVA_HOME/bin/java}" "$path_java"; do
    [[ -n $candidate ]] || continue
    if major=$(java_major "$candidate") && ((major >= 21)); then
        java_bin=$candidate
        break
    fi
done
[[ -n $java_bin ]] || die 'Java 21 or later is required. Install it or set JAVA_HOME to your Java 21 directory.'
require_commands curl jq sha1sum

if ! $accept_eula && ! { [[ -f $server_dir/eula.txt ]] && grep -qx 'eula=true' "$server_dir/eula.txt"; }; then
    die "Read https://www.minecraft.net/eula, then rerun './scripts/start-test-server.sh --accept-eula' if you agree."
fi

mkdir -p "$server_dir"
cd -- "$server_dir"
jar="server-$version.jar"
if [[ ! -s $jar ]]; then
    manifest=https://piston-meta.mojang.com/mc/game/version_manifest_v2.json
    metadata_url=$(curl -fsSL --retry 3 "$manifest" | jq -er --arg version "$version" '.versions[] | select(.id == $version) | .url')
    metadata=$(curl -fsSL --retry 3 "$metadata_url")
    jar_url=$(jq -er '.downloads.server.url' <<< "$metadata")
    jar_sha1=$(jq -er '.downloads.server.sha1' <<< "$metadata")
    partial=$(mktemp "$jar.part.XXXXXX")
    trap 'rm -f -- "$partial"' EXIT
    curl -fsSL --retry 3 --output "$partial" "$jar_url"
    printf '%s  %s\n' "$jar_sha1" "$partial" | sha1sum --check
    mv -- "$partial" "$jar"
    trap - EXIT
fi

printf 'eula=true\n' > eula.txt
printf '%s\n' \
    'online-mode=false' \
    'enforce-secure-profile=false' \
    'gamemode=creative' \
    'server-ip=127.0.0.1' \
    'server-port=25565' \
    'difficulty=peaceful' \
    'level-type=minecraft:flat' \
    'generator-settings={"layers":[{"block":"minecraft:bedrock","height":1},{"block":"minecraft:dirt","height":2},{"block":"minecraft:grass_block","height":1}],"biome":"minecraft:plains","lakes":false,"features":false,"structure_overrides":[]}' \
    'level-name=agent-test-world' \
    'generate-structures=false' \
    'spawn-protection=0' \
    'view-distance=6' \
    'simulation-distance=5' \
    'enable-query=false' \
    'enable-rcon=false' > server.properties

printf 'Starting private Java Edition %s test server on 127.0.0.1:25565. Wait for "Done"; type "stop" to quit.\n' "$version"
exec "$java_bin" -Xms512M -Xmx2G -jar "$jar" nogui
