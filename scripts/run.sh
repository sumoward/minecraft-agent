#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
    printf 'Usage: %s [--port LAN_PORT] [--host PRIVATE_IP] [--goal GOAL_ID]\n' "$0"
    printf '       [--mode creative|survival] [--model MODEL_SPEC] [--no-init-message]\n'
}

is_private_host() {
    case $1 in 127.0.0.1|localhost|::1) return 0 ;; esac
    local octet a b c d
    octet='(0|[1-9][0-9]{0,2})'
    [[ $1 =~ ^$octet\.$octet\.$octet\.$octet$ ]] || return 1
    read -r a b c d <<< "${1//./ }"
    ((a <= 255 && b <= 255 && c <= 255 && d <= 255)) || return 1
    ((a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168)))
}

load_agent_config
MINECRAFT_HOST=${MINECRAFT_HOST-127.0.0.1}
MINECRAFT_PORT=${MINECRAFT_PORT-25565}
MINECRAFT_VERSION=${MINECRAFT_VERSION-1.21.6}
MINECRAFT_AUTH=${MINECRAFT_AUTH-offline}
BOT_NAME=${BOT_NAME-brian_bot}
BASE_PROFILE=${BASE_PROFILE-creative}
MODEL_SPEC=${MODEL_SPEC-ollama/$default_model}
OLLAMA_HOST=${OLLAMA_HOST-$default_ollama_url}
GOAL_ID=${GOAL_ID-creative_hello_move}
ALLOW_INSECURE_CODING=${ALLOW_INSECURE_CODING-false}
use_init=true

while (($#)); do
    case $1 in
        --port|--host|--goal|--mode|--model)
            [[ $# -ge 2 && -n $2 && $2 != --* ]] || die "Missing value for $1"
            case $1 in
                --port) MINECRAFT_PORT=$2 ;;
                --host) MINECRAFT_HOST=$2 ;;
                --goal) GOAL_ID=$2 ;;
                --mode) BASE_PROFILE=$2 ;;
                --model) MODEL_SPEC=$2 ;;
            esac
            shift 2
            ;;
        --no-init-message) use_init=false; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "Unknown option: $1" ;;
    esac
done

is_private_host "$MINECRAFT_HOST" ||
    die 'Private worlds only, never public servers. Use 127.0.0.1, localhost, ::1, or a private LAN IPv4 address.'
[[ $MINECRAFT_PORT =~ ^[1-9][0-9]{0,4}$ ]] && ((MINECRAFT_PORT <= 65535)) ||
    die 'Minecraft port must be an integer from 1 to 65535.'
[[ $MINECRAFT_VERSION =~ ^(auto|[0-9]+\.[0-9]+(\.[0-9]+)?)$ ]] || die 'Use a Java Edition version number or auto.'
[[ $MINECRAFT_AUTH == offline ]] || die 'Only offline Minecraft authentication is supported.'
[[ $ALLOW_INSECURE_CODING == false ]] || die 'Insecure coding must remain disabled.'
[[ $BOT_NAME =~ ^[A-Za-z0-9_]{1,16}$ ]] || die 'BOT_NAME must be 1–16 letters, digits or underscores.'
[[ $BASE_PROFILE == creative || $BASE_PROFILE == survival ]] || die 'Mode must be creative or survival.'
[[ $MODEL_SPEC =~ ^(ollama|openai|anthropic)/[A-Za-z0-9][A-Za-z0-9._:/-]*$ ]] ||
    die 'Use a model in the format ollama/NAME, openai/NAME, or anthropic/NAME.'

require_commands curl jq
require_node

init_message=null
modes_json=null
if $use_init; then
    goal=$(jq -ce --arg id "$GOAL_ID" '.[] | select(.id == $id)' "$root/config/goals.json") ||
        die "Unknown goal: $GOAL_ID. See config/goals.json."
    goal_mode=$(jq -r '.mode' <<< "$goal")
    [[ $goal_mode == "$BASE_PROFILE" ]] || die "Goal $GOAL_ID requires --mode $goal_mode, or use --no-init-message."
    init_message=$(jq -ce '.init_message | select(type == "string" and length > 0)' <<< "$goal") ||
        die "Goal $GOAL_ID must have a nonempty init_message."
fi

[[ -f $mindcraft_dir/main.js && -d $mindcraft_dir/node_modules ]] || die 'Run ./scripts/install.sh first.'
if $use_init && [[ $GOAL_ID == survival_scout ]]; then
    modes_json=$(jq -ce '.modes | objects | . + {hunting: false, aggression: false, self_defense: false, cowardice: true}' \
        "$mindcraft_dir/profiles/defaults/survival.json")
fi
model_json=$(jq -n --arg model "$MODEL_SPEC" '$model')
case $MODEL_SPEC in
    ollama/*)
        ensure_ollama
        model_json=$(jq -n --arg model "$MODEL_SPEC" --arg url "${OLLAMA_HOST%/}" '{model: $model, url: $url}')
        embedding_json=$(jq -n --arg url "${OLLAMA_HOST%/}" '{model: "ollama/embeddinggemma", url: $url}')
        ;;
    openai/*|anthropic/*)
        key_name=OPENAI_API_KEY
        if [[ $MODEL_SPEC == anthropic/* ]]; then key_name=ANTHROPIC_API_KEY; fi
        jq -e --arg key "$key_name" '.[$key] | strings | test("\\S")' "$mindcraft_dir/keys.json" >/dev/null 2>&1 ||
            die "This paid model requires $key_name in vendor/mindcraft/keys.json."
        embedding_json=null
        printf 'Using paid cloud model %s. Game context will be sent to its provider.\n' "$MODEL_SPEC"
        ;;
esac

# Resolve localhost ourselves rather than allowing a hosts-file entry to change the destination.
[[ $MINECRAFT_HOST != localhost ]] || MINECRAFT_HOST=127.0.0.1
profile="./profiles/$BOT_NAME.json"
settings=$(jq -n --arg host "$MINECRAFT_HOST" --argjson port "$MINECRAFT_PORT" \
    --arg version "$MINECRAFT_VERSION" --arg base "$BASE_PROFILE" --arg profile "$profile" \
    --argjson message "$init_message" '{
        host: $host, port: $port, minecraft_version: $version, auth: "offline",
        base_profile: $base, profiles: [$profile], init_message: $message, load_memory: false,
        allow_insecure_coding: false, log_all_prompts: true, allow_vision: false,
        render_bot_view: false, chat_ingame: true
    }')
mkdir -p "$root/logs" "$mindcraft_dir/profiles"
run_log=$(mktemp "$root/logs/run-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX.log")
jq -n --arg name "$BOT_NAME" --argjson model "$model_json" --argjson embedding "$embedding_json" \
    --argjson modes "$modes_json" '{name: $name, model: $model}
        + (if $embedding == null then {} else {embedding: $embedding} end)
        + (if $modes == null then {} else {modes: $modes} end)' \
    > "$mindcraft_dir/$profile"

printf 'Joining private Minecraft at %s:%s as %s (%s, %s).\n' "$MINECRAFT_HOST" "$MINECRAFT_PORT" "$BOT_NAME" "$BASE_PROFILE" "$MODEL_SPEC"
printf 'Run log: %s\nPrompt/response transcripts: %s/bots/%s/logs/\n' "$run_log" "$mindcraft_dir" "$BOT_NAME"
(
    cd -- "$mindcraft_dir"
    unset PROFILES INSECURE_CODING
    SETTINGS_JSON="$settings" node main.js
) 2>&1 | tee -a "$run_log"
