# Minecraft agent for the Dell

Run a second player in your **private Minecraft Java Edition** world. The bot uses the normal game connection with offline authentication (no second account). Mindcraft is pinned to v0.2.0, commit `a678dd2a9a63a701b5b6de41af6f2fc021310947`. The default chat model runs locally in Ollama, with no API key or usage fee.

**Private worlds only. Never connect this bot to a public server or forward its ports.** Open to LAN can make your world visible to other devices on your network, so use only a trusted private network. Model-generated code is disabled. Make a copy of a world you care about before letting a bot change it.

## Set up once

Linux paths and commands are case-sensitive: type `scripts`, not `Scripts`. The following system packages are for Debian/Ubuntu. **Installing system packages requires an administrator (`sudo`)**; skip it if the prerequisites are already installed. Java 21 is only needed for the optional test server.

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl git jq zstd build-essential pkg-config python3 python-is-python3 \
  libcairo2-dev libpango1.0-dev libjpeg-dev libgif-dev librsvg2-dev \
  libgl1-mesa-dev libgles2-mesa-dev libosmesa6-dev libxi-dev libxinerama-dev libxrandr-dev
```

Use **Node.js 22** (the scripts require 22 or later). If you already have it, skip this block. These commands install Node in your home directory with [nvm](https://github.com/nvm-sh/nvm), **no sudo**:

```bash
curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
export NVM_DIR="$HOME/.nvm"
. "$NVM_DIR/nvm.sh"
nvm install 22
nvm use 22
```

Clone the repo, **no sudo**. If you received an archive instead, extract it and open a terminal in the extracted `minecraft-agent` directory; skip the clone.

```bash
git clone https://github.com/sumoward/minecraft-agent.git
cd minecraft-agent
```

If Ollama is installed, run `./scripts/install.sh`. Otherwise, run the rootless install below. **Neither command needs sudo.** The first install downloads Mindcraft, its dependencies, and the local chat and embedding models (several GB total). It leaves any existing `config/agent.env` untouched.

```bash
./scripts/install.sh --install-ollama-user
```

The installer applies a small compatibility patch: the default Ollama model can emit older Mindcraft syntax, so the launcher accepts that syntax for the four starter-goal commands only. Model-generated code remains disabled.

Reinstalling discards unstaged edits only to the Mindcraft files touched by `scripts/andy-legacy.patch`. Back up any edits to those files before reinstalling. Unrelated local edits, `keys.json`, and bot logs are kept.

## Run in your Creative world

1. On the Dell, open a private **Java Edition 1.21.6** world in **Creative**. Pick a safe, flat spot for the bot to walk.
2. In Minecraft, press **Esc → Open to LAN**, choose **Creative** as the game mode for joining players, and select **Start LAN World**. Note the port printed in chat. It may change when you reopen the world.
3. In the repo terminal, run this block and enter the port from Minecraft. **No sudo.**

   ```bash
   read -r -p 'LAN port shown in Minecraft chat: ' LAN_PORT
   ./scripts/run.sh --port "$LAN_PORT"
   ```

The installation defaults to the same Dell (`127.0.0.1`), offline auth, and the player name `brian_bot`. The starter goal asks the bot to check its stats, greet players, and walk eight blocks. Wait for the first model response; CPU inference may take a while. Press **Ctrl+C** in the terminal to stop the bot. If it cannot connect, check the port, Java Edition version, and LAN settings. The launcher uses the configured LAN port as-is; it does not change Minecraft's authentication settings.

## Goals, models, and logs

- **Other goals:** Open `config/goals.json` for the full prompts. In an empty Creative test area: `./scripts/run.sh --port "$LAN_PORT" --goal creative_place_marker`. For survival, first set both the world and the LAN joining mode to **Survival**, then run `./scripts/run.sh --port "$LAN_PORT" --mode survival --goal survival_scout`. Use `--no-init-message` to join without sending a preset goal; the bot waits until you speak to it. To persist settings, edit `config/agent.env` using literal `KEY=value` lines (no quotes).
- **Other local models:** Use `--model ollama/NAME`, pulling the model with Ollama first. With the rootless install, the Ollama executable is `$HOME/.local/ollama/bin/ollama`. The scripts start Ollama at the default local address if needed. For a custom `OLLAMA_HOST`, start Ollama yourself.
- **Optional paid cloud models:** Skip this unless you intend to pay and are comfortable sending in-game context to the provider. In the repo, run `cp -n vendor/mindcraft/keys.example.json vendor/mindcraft/keys.json` (no sudo), then open `vendor/mindcraft/keys.json` in a text editor and set `OPENAI_API_KEY` or `ANTHROPIC_API_KEY`. Do not paste keys into chat or commit them. Then run `./scripts/run.sh --port "$LAN_PORT" --model openai/gpt-4o-mini` or `./scripts/run.sh --port "$LAN_PORT" --model anthropic/claude-3-5-sonnet-latest` if your provider account offers that model.
- **Logs:** The launcher prints the run log in `logs/run-*.log` and Mindcraft's prompt and response logs in `vendor/mindcraft/bots/brian_bot/logs/`. The logs can contain private world details and chat, so review them before sharing. If Ollama fails to start, check `logs/ollama.log`.

## Optional: a disposable local test world

If you don't have Java 21, on Ubuntu releases that package it use `sudo apt-get install -y openjdk-21-jre-headless` (**admin**), or set `JAVA_HOME` to an existing Java 21 installation. Read the [Minecraft EULA](https://www.minecraft.net/eula). If you agree, run this in the repo (**no sudo**):

```bash
./scripts/start-test-server.sh --accept-eula
```

Wait for `Done`, then run `./scripts/run.sh` in a second repo terminal, also **no sudo**. This server is offline, Creative, flat, peaceful, and bound to `127.0.0.1:25565`; it is not reachable by other devices. You can connect your Java Edition 1.21.6 client via **Multiplayer → Direct Connection → 127.0.0.1:25565** to watch. Type `stop` in the server terminal to shut it down.
