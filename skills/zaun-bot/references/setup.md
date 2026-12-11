# Project setup and the manifest

## Toolchain

| Tool | Needed for | Get it |
|---|---|---|
| `zbot` | every bot: new, build, check, pack, dev, release | release binary from https://github.com/zaunchat/zaun-bot/releases (check the `.sha256`), or `cargo install --git https://github.com/zaunchat/zaun-bot --tag v0.9.1 zbot` |
| Rust **1.95 or newer** and the `wasm32-wasip2` target | Rust bots | `rustup toolchain install stable && rustup target add wasm32-wasip2` |
| Node.js 22+ and npm | TypeScript bots | your package manager |
| `zaun-host` (Linux x86_64 or aarch64) | `zbot dev`, and local testing | release binary from https://github.com/zaunchat/zaun-community/releases (check the `.sha256`), or Docker `ghcr.io/zaunchat/zaun-host` |
| `zreg` (optional) | running a registry, `zreg validate` | https://github.com/zaunchat/zaun-registry/releases |
| `gh` (optional) | repository ids, releases, pull requests | https://cli.github.com |

`scripts/check-env.sh` (in this skill) reports what is missing. `scripts/install-tools.sh`
downloads `zbot`, `zaun-host` and `zreg`, checks their SHA-256 and installs them to
`~/.local/bin` (or `--dir`). On a machine you don't own, ask before you install anything.

**Version pitfall:** `zaun-bot` 0.8 and 0.9 need rustc 1.95. An older default toolchain fails with
"rustc 1.9x is not supported by the following package: zaun-bot@0.8.0 requires rustc 1.95". Fix
it with `rustup update stable`, or add a `rust-toolchain.toml`:

```toml
[toolchain]
channel = "1.95"          # or newer
targets = ["wasm32-wasip2"]
```

## Rust or TypeScript?

| | Rust (`zaun-bot` crate) | TypeScript (`@zaun/bot`) |
|---|---|---|
| Component size | about 75 to 550 KB | about 24 MB (the JavaScript engine is inside) |
| Start in `zbot dev` | about a second | about 20 seconds |
| Package source | git tag (not on crates.io) | **not on npm yet** (as of 0.9.1): build it from a checkout, below |
| Registry CI (`build-bot.yml`) | works | cannot `npm install` the SDK until it is on npm |
| API shape | `EventHandler` trait, `Create*` builders, `?` on every call | `Client`, `*Builder`s, promises that have already settled |

Pick **Rust** for anything you will publish, unless the project already uses TypeScript.
Before you decide, check whether the SDK is on npm now: `npm view @zaun/bot version`.

## Rust project

```sh
zbot new weather --app-id io.github.<login>.weather && cd weather
```

This writes:

- `Cargo.toml`: a `cdylib` that depends on `zaun-bot` from git, in its own `[workspace]`, with
  a release profile for size.
- `src/lib.rs`: a `/ping` bot.
- `zaun-bot.toml`: the manifest.
- `.gitignore`: `target/`, `dist/`, `*.zbot` and `*.key`.

Then:

- **Pin the SDK.** The scaffold depends on the git default branch. Pin the release you read
  the docs for, as the official bots do. Use the latest release (`gh release list -R
  zaunchat/zaun-bot`), but never 0.9.0:
  ```toml
  zaun-bot = { git = "https://github.com/zaunchat/zaun-bot", tag = "v0.9.1" }
  # features = ["json"] for typed values in kv::Store (save/load) and the AutoMod event
  ```
  Commit `Cargo.lock`. 0.9.0 breaks the bot's native `cargo test` (fixed in 0.9.1).
- If you use `kv::Store::save`/`load`, add `features = ["json"]` and `serde` with `derive`.
- Unit tests in `src/` run with `cargo test` as they are. Add `"rlib"` to `crate-type`
  (`["cdylib", "rlib"]`) only if you want integration tests in `tests/` or a second crate
  that uses the bot's code.

`zbot build` runs `cargo build --release --target wasm32-wasip2` and prints where it wrote the
component (`target/wasm32-wasip2/release/<name>.wasm`). `zbot pack` needs `cargo` on `PATH`,
too, to find that file.

## TypeScript project

```sh
zbot new weather --lang ts --app-id io.github.<login>.weather && cd weather
```

This writes `package.json` (depends on `@zaun/bot` at zbot's version, with esbuild, jco and
componentize-js as dev dependencies), `tsconfig.json`, `src/index.ts` and `zaun-bot.toml`.
`npm install` fails while `@zaun/bot` is not on npm. To build the SDK from a checkout instead:

```sh
git clone --depth 1 --branch v0.9.1 https://github.com/zaunchat/zaun-bot ../zaun-bot
(cd ../zaun-bot && npm ci && cd sdk/js && npm pack)      # writes zaun-bot-0.9.1.tgz
npm install ../zaun-bot/sdk/js/zaun-bot-0.9.1.tgz          # package.json: "file:…tgz"
npm install
zbot build                                                  # → target/bot.wasm
npx tsc --noEmit                                            # typecheck
```

npm may warn that install scripts were skipped (`npm install-scripts`). The build still works.

The entry exports the client: `export default client;`. `zbot build` bundles it with esbuild
and compiles it with jco, using the copies in `node_modules`.

## The manifest: `zaun-bot.toml`

`zbot pack` turns it into the package's signed JSON manifest. **Unknown keys are refused**, so
a typo is an error, not a silent no-op. `zbot check` checks it with the host's own rules.
The full reference is `docs/manifest.md` in zaun-bot.

```toml
app_id = "io.github.alice.weather"   # reverse-DNS, lowercase, 3-64 bytes; one install per community
version = "0.1.0"                    # MAJOR.MINOR.PATCH[-pre]; every update must raise it
name = "Weather"                     # the bot member's display name, 1-32
description = "Forecasts on demand." # ≤ 400; shown to owners and members
# Answering its own interactions needs nothing; SEND_MESSAGES is for posting on its own.
permissions = ["VIEW_CHANNEL", "SEND_MESSAGES"]
# Event groups (default: interactions only). See the table below.
events = []

[capabilities]
# timers = true                    # schedule timers
# storage_bytes = 65536            # private key-value storage (≤ 1 GiB; the host may cap it lower)
# network = ["api.open-meteo.com"] # HTTPS hosts; the host's IP address is visible to them

[config.units]                       # settings the owner fills in, changed live
description = "metric or imperial"
default = "metric"

[config.api_key]
description = "Your weather service key"
secret = true                        # never shown or logged; cannot have a default
```

### Ask for the least, and say why

Owners read every request in plain words before they grant it (`zbot inspect` prints the same
text), and every member sees the bot card. Put a comment above each permission and capability
that says why the bot needs it, the way `official-bots/sources/*/zaun-bot.toml` do. Remove
anything the code does not use.

**Permissions** (names): `VIEW_CHANNEL`, `SEND_MESSAGES`, `READ_MESSAGE_HISTORY`,
`MANAGE_MESSAGES`, `PIN_MESSAGES` (not implied by `MANAGE_MESSAGES`), `ADD_REACTIONS`,
`ATTACH_FILES`, `EMBED_LINKS`, `MENTION_EVERYONE`, `MANAGE_CHANNELS`, `MANAGE_ROLES`,
`MANAGE_COMMUNITY`, `MANAGE_NICKNAMES`, `CHANGE_NICKNAME`, `KICK_MEMBERS`, `BAN_MEMBERS`,
`TIMEOUT_MEMBERS`, `APPROVE_MEMBERS`, `CREATE_INVITE`, `MANAGE_INVITES`, `VIEW_AUDIT_LOG`,
`BYPASS_SLOWMODE`, `USE_APPLICATION_COMMANDS`, `MANAGE_REPORTS`, `MANAGE_SAFETY`,
`ADMINISTRATOR` (avoid it). Moderation also needs the bot's role to rank above its target.

**Capabilities**:

| Key | Grants | Notes |
|---|---|---|
| `message_content` | the text of every message | privileged and shown to all members. Without it, text arrives only when the message mentions the bot, replies to it, or is a DM. It also obliges the bot to drop stored text on deletion and to respect retention |
| `members` | listing members; the `members` and `invites` event groups | |
| `presence` | others' online status; the `presence` group | |
| `timers` | `after`/`every` timers, `Scheduler` | |
| `storage_bytes` | private key-value storage, this many bytes | `QUOTA_EXCEEDED` when full |
| `attachments` | uploading files | |
| `dms` | direct messages with members; the `dms` group | members can turn bot DMs off |
| `voice` | joining voice channels and playing audio | the host also needs TURN or `voice_direct` |
| `review` | holding posts for a verdict before anyone sees them | privileged |
| `network = [hosts]` | HTTPS to these public hosts (`*.example.org` allowed as the leading label) | ≤ 32; the operator's allow-list is a ceiling |
| `local_network = ["host:port"]` | http(s) to a helper server next to the host | operator-only; most hosts refuse it, so the bot must work without it |

**Events** (`events = [...]`): groups or exact types, or `"*"`.

| Group | Rust handlers | Needs |
|---|---|---|
| `messages` | `message_create` (`direct_message` for a DM), `message_update`, `message_delete`, `message_delete_bulk` | text only with `message_content` (see above) |
| `reactions` | `reaction_add`, `reaction_remove` | |
| `members` | `member_add`, `member_update`, `member_remove`, `member_roles_update`, `member_timeout`, `ban_add`, `ban_remove`, `removed` | capability `members`; bans also need `BAN_MEMBERS` or `VIEW_AUDIT_LOG` |
| `channels`, `roles` | `channel_*`, `role_*` | |
| `typing`, `presence`, `community`, `commands`, `voice`, `invites`, `dms`, `automod` | see `docs/events.md` | some need a capability |

The TypeScript event names (`messageCreate`, `guildMemberAdd`, …) are in `docs/objects.md`.

### Limits that shape a design

- 100 slash, 15 user and 15 message commands per bot; ≤ 25 options and ≤ 25 choices each.
- Message ≤ 4,000 characters; ≤ 10 embeds; ≤ 5 action rows (≤ 5 buttons, or 1 select each).
- `custom_id` 1-100 bytes; a modal has 1-5 items.
- A first answer within 3 s; follow-ups and edits within 15 min, at most 10 follow-ups.
- Per handler call: 64 MiB of memory and 500 ms of CPU by default (operators change these).
- Repeating timers ≥ 1 s; the voice queue holds ≤ 100 tracks.

The full table is in `docs/limits.md`.

## App ids and versions

- `app_id` must sit under a namespace you hold. Use `io.github.<GitHub login>` (claimed by
  your publisher file in a registry), or a domain you own reversed (proved by
  `https://<domain>/.well-known/zaun-publisher.txt` listing your key id).
  `com.example.*`, `*.example` and `*.test` are refused by registries. `chat.zaun` and
  `org.zaun` are reserved.
- Changing `app_id` later makes it a different bot. Pick it once.
- `version` is SemVer. A pre-release part (`1.2.0-beta.1`) makes it a prerelease. Hosts
  accept only a higher version as an update.
- `zbot pack` writes the oldest `zaun:bot` world that has every function the bot imports. A
  bot that uses only 1.0 calls runs on 1.0 hosts. Calls new in 1.1 (role editing, atomic
  storage, streamed HTTP, reactions lists, …) need zaun-host 0.10.0 or newer. On older hosts
  they fail with `UNSUPPORTED`.
