#!/usr/bin/env bash

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
mindcraft_dir="$root/vendor/mindcraft"
mindcraft_ref=a678dd2a9a63a701b5b6de41af6f2fc021310947
default_model=sweaterdog/andy-4:micro-q8_0
default_ollama_url=http://127.0.0.1:11434
ollama_dir="$HOME/.local/ollama"

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

require_commands() {
    local name
    for name in "$@"; do
        command -v "$name" >/dev/null || die "Missing $name; see the prerequisites in README.md."
    done
}

require_node() {
    require_commands node
    local version
    version=$(node -p 'process.versions.node.split(".")[0]')
    [[ $version -ge 22 ]] || die "Node.js 22 or later is required (found $(node -v))."
}

find_ollama() {
    if [[ -x $ollama_dir/bin/ollama ]]; then
        printf '%s\n' "$ollama_dir/bin/ollama"
    else
        command -v ollama
    fi
}

load_agent_config() {
    [[ -f $root/config/agent.env ]] || return 0
    local line key value
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%$'\r'}
        [[ -z $line || $line == \#* ]] && continue
        [[ $line =~ ^([A-Z_]+)=(.*)$ ]] || die 'Expected KEY=value in config/agent.env.'
        key=${BASH_REMATCH[1]}
        value=${BASH_REMATCH[2]}
        case $key in
            MINECRAFT_HOST|MINECRAFT_PORT|MINECRAFT_VERSION|MINECRAFT_AUTH|BOT_NAME|BASE_PROFILE|MODEL_SPEC|OLLAMA_HOST|GOAL_ID|ALLOW_INSECURE_CODING)
                if [[ ! -v $key ]]; then
                    printf -v "$key" '%s' "$value"
                fi
                ;;
            *) die "Unknown setting in config/agent.env: $key" ;;
        esac
    done < "$root/config/agent.env"
}

ollama_ready() {
    curl -fsS --max-time 2 -- "${OLLAMA_HOST%/}/api/tags" >/dev/null 2>&1
}

stop_ollama() {
    if [[ -n ${ollama_pid:-} ]]; then
        kill "$ollama_pid" 2>/dev/null || true
        wait "$ollama_pid" 2>/dev/null || true
    fi
}

ensure_ollama() {
    [[ $OLLAMA_HOST =~ ^https?://[^[:space:]]+$ ]] || die 'OLLAMA_HOST must be an HTTP(S) URL.'
    if ollama_ready; then
        return
    fi
    local binary attempt
    if [[ ${OLLAMA_HOST%/} == "$default_ollama_url" ]] && binary=$(find_ollama); then
        mkdir -p "$root/logs"
        printf 'Starting Ollama at %s (log: %s/logs/ollama.log)\n' "$OLLAMA_HOST" "$root"
        OLLAMA_HOST=127.0.0.1:11434 "$binary" serve >> "$root/logs/ollama.log" 2>&1 &
        ollama_pid=$!
        trap stop_ollama EXIT
        for ((attempt=0; attempt<30; attempt++)); do
            ollama_ready && return
            kill -0 "$ollama_pid" 2>/dev/null || break
            sleep 1
        done
    fi
    die "Ollama is not reachable at $OLLAMA_HOST. Start it with 'ollama serve' in another terminal, or run './scripts/install.sh --install-ollama-user' to install Ollama locally. For a custom URL, start the server yourself."
}
