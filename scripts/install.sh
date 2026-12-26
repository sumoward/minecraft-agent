#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
    printf 'Usage: %s [--install-ollama-user]\n' "$0"
    printf 'This script does not use sudo. System build prerequisites (see README.md) may need sudo.\n'
}

install_ollama=0
case ${1:-} in
    '') ;;
    --install-ollama-user) install_ollama=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "Unknown option: $1" ;;
esac
[[ $# -eq 0 ]] || die "Unexpected argument: $1"

[[ $(uname -s) == Linux ]] || die 'This installer is for Linux.'
require_commands curl git jq npm
require_node
printf 'Installing in your user account (no sudo). See README.md for system build prerequisites.\n'

load_agent_config
OLLAMA_HOST=${OLLAMA_HOST:-$default_ollama_url}
if ! binary=$(find_ollama); then
    ((install_ollama)) || die "Ollama is missing. Run './scripts/install.sh --install-ollama-user' (no sudo)."
    require_commands tar zstd
    case $(uname -m) in
        x86_64) arch=amd64 ;;
        aarch64|arm64) arch=arm64 ;;
        *) die 'Rootless Ollama installation requires 64-bit x86 or ARM Linux.' ;;
    esac
    mkdir -p "$ollama_dir"
    curl --fail --location --retry 3 "https://ollama.com/download/ollama-linux-$arch.tar.zst" |
        tar --zstd -xf - -C "$ollama_dir"
    binary="$ollama_dir/bin/ollama"
    [[ -x $binary ]] || die "Ollama executable missing at $binary after extraction."
fi

if [[ ! -e $mindcraft_dir ]]; then
    git init -q "$mindcraft_dir"
    git -C "$mindcraft_dir" fetch --depth=1 https://github.com/mindcraft-bots/mindcraft "$mindcraft_ref"
    git -C "$mindcraft_dir" checkout -q --detach FETCH_HEAD
fi
[[ -e $mindcraft_dir/.git && $(git -C "$mindcraft_dir" rev-parse HEAD) == "$mindcraft_ref" ]] ||
    die "Expected Mindcraft v0.2.0 ($mindcraft_ref) at $mindcraft_dir. Move that directory aside and rerun."
(
    cd -- "$mindcraft_dir"
    patch="$root/scripts/andy-legacy.patch"
    git apply --numstat -z "$patch" | cut -z -f3- |
        git --literal-pathspecs restore --pathspec-from-file=- --pathspec-file-nul
    git apply "$patch"
    # Mindcraft's Mineflayer patch does not apply to newer patch releases.
    npm pkg set dependencies.mineflayer=4.39.0
    CI=true npm install --include=dev
)

if [[ ! -e $root/config/agent.env ]]; then
    cp -- "$root/config/agent.env.example" "$root/config/agent.env"
fi

ensure_ollama
export OLLAMA_HOST
"$binary" pull "$default_model"
"$binary" pull embeddinggemma
printf 'Installed Mindcraft v0.2.0 (%s). Open your private world to LAN and run ./scripts/run.sh --port LAN_PORT.\n' "$mindcraft_ref"
