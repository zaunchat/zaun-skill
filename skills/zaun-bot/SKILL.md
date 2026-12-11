---
name: zaun-bot
description: "Build, test, run and publish Zaun bots, the sandboxed WebAssembly bots that run inside a community's own zaun-host. They are written in Rust (the zaun-bot crate) or TypeScript (@zaun/bot) and built, packed and signed with the zbot CLI. Use this skill to create or change a Zaun bot or its zaun-bot.toml manifest: slash commands, options, autocomplete, buttons, selects, modals, embeds, events, storage, timers, HTTP or voice. Also use it to test a bot with the SDK's fake host, zbot dev or a local zaun-host, and to sign a bot and submit it to a Zaun bot registry."
license: MIT OR Apache-2.0
metadata:
  sdk-version: "0.9.1"
  zaun-host-version: "0.11.0"
---

# Zaun bots

A Zaun bot is a WebAssembly component that runs **inside the community's own host**
(`zaun-host`), in a sandbox. It has no files, no environment and no sockets, and it can use
only the permissions and capabilities the owner granted. You write it with an SDK, compile it
with `zbot build`, and pack it into a signed `.zbot` package. The host's operator or the
community's owner installs it after reading a plain-words review of what it asks for.

This skill was checked against **zaun-bot 0.8.0 and 0.9.1** (the Rust crate, `@zaun/bot`,
and `zbot` 0.8.0 and 0.9.0) and **zaun-host 0.11.0**. 0.9 adds a member cache
(`msg.author().is_bot()`, `ctx.members()`); the rest of the API is the same. Things change
fast. Before you trust any API name below, check the version in use and look it up (see
"Look it up, don't guess").

## When to use this skill

- Someone asks for a Zaun bot, or there is a `zaun-bot.toml` in the project.
- The code uses `zaun_bot::prelude::*`, `EventHandler`, `export_bot!`, or `@zaun/bot`'s `Client`.
- The task mentions `zbot`, `.zbot` packages, `zaun-host bot …`, or a Zaun bot registry.

It does not cover bots that join as members from outside the host. Those use `zaun-client`,
which is covered by https://zaunchat.github.io/docs/guide/bots/external-bots.md.

## Look it up, don't guess

The Zaun APIs look like other chat-bot SDKs, but they differ in many small ways (see "Hard
rules"). **Fetch the docs before you write an API you have not seen in this project.**

| What | Where |
|---|---|
| Index of every docs page, as Markdown links | https://zaunchat.github.io/docs/llms.txt |
| Any docs page as Markdown | add `.md` to its path, e.g. `https://zaunchat.github.io/docs/guide/bots/events.md` |
| Rust API (rustdoc as Markdown; its title names the version) | https://zaunchat.github.io/docs/reference/rust/zaun-bot.md and the per-item pages listed in `llms.txt` |
| TypeScript API (generated; may trail a fresh release by a day) | https://zaunchat.github.io/docs/reference/js/zaun-bot/readme.md and `…/classes/<name>.md` |
| SDK guides at the exact version | `https://raw.githubusercontent.com/zaunchat/zaun-bot/v0.9.1/docs/<page>.md` (`objects.md`, `events.md`, `manifest.md`, `sdk-helpers.md`, …) |
| What changed between versions | https://raw.githubusercontent.com/zaunchat/zaun-bot/main/CHANGELOG.md |
| The contract (WIT) | `wit/` in https://github.com/zaunchat/zaun-bot |

**Warning: some docs-site guide pages are older than the SDK.** The pages under
`/docs/guide/bots/` show the API from before 0.8: `impl Bot`, `on_command`, `SlashCommand`,
`new Bot()`, `bot.command(..)`. The 0.8 API is `EventHandler`, `CreateCommand` and `Client`.
For 0.8, read the generated references and the zaun-bot repo's `docs/` instead. To translate
older code, use `docs/upgrading-0.8.md`. [references/docs.md](references/docs.md) has the
full map, including which pages to read for which task.

## The golden path

```sh
# 0. Tools (once). Run scripts/check-env.sh to see what is missing.
rustup toolchain install stable && rustup target add wasm32-wasip2   # rustc 1.95 or newer
# zbot (and zaun-host, for zbot dev): scripts/install-tools.sh, or cargo install (below)

# 1. Scaffold. Use an app id under a namespace you hold, never com.example.
zbot new weather --app-id io.github.<login>.weather && cd weather

# 2. Write the bot (src/lib.rs) and the manifest (zaun-bot.toml): ask for the least.

# 3. Unit-test the logic against the SDK's fake host (native, no wasm).
cargo test

# 4. Build the component, check the manifest the way a host does.
zbot build && zbot check

# 5. Run it in a throwaway local community and talk to it.
zbot dev                      # needs zaun-host on PATH or ZAUN_HOST_BIN

# 6. Ship: sign, verify, then install it on a host or submit it to a registry.
zbot keygen                   # once; back up the key
zbot release --source-repo OWNER/REPO --source-rev "$(git rev-parse HEAD)" \
  --repo-id "$(gh api repos/OWNER/REPO --jq .id)"
```

Each step has a reference with the details:

1. [references/setup.md](references/setup.md): toolchain, `zbot new`, Rust or TypeScript,
   project layout, `zaun-bot.toml` (permissions, capabilities, events, config).
2. [references/api-rust.md](references/api-rust.md) and
   [references/api-typescript.md](references/api-typescript.md): short, verified examples
   for commands, options and autocomplete, components, modals, embeds, events, storage,
   timers, HTTP, roles and voice.
3. [references/reliability.md](references/reliability.md): replays and idempotence, rate
   limits, errors, the 3-second rule, and retention of stored content.
4. [references/testing.md](references/testing.md): the fake host (`zaun_bot::testing`),
   `zbot dev` (interactive or scripted), and a real local `zaun-host`.
5. [references/publishing.md](references/publishing.md): keys, `zbot release`, GitHub
   releases, `zbot submit` to a registry, updates, yanking, and running your own registry
   with `zreg`.
6. [references/troubleshooting.md](references/troubleshooting.md): error messages and
   their fixes.
7. [references/checklist.md](references/checklist.md): go through it before you call a bot
   done.

Scripts (run them; you don't need to read them first):

- `scripts/check-env.sh [--ts]`: reports what is missing from the toolchain. It changes
  nothing.
- `scripts/install-tools.sh [--dir DIR] [zbot|zaun-host|zreg[@VERSION]]...`: downloads
  release binaries, checks their SHA-256 and installs them (default `~/.local/bin`). Ask the
  user before you install tools on their machine.
- `scripts/dev-session.sh [--dir DIR] -- '/cmd args' ':click 1' …`: runs the bot in
  `zbot dev` without a terminal and prints the transcript. This is how you test a change
  end to end.

## Minimal bot (Rust, zaun-bot 0.8)

```rust
use zaun_bot::prelude::*;

#[derive(Default)]
struct Hello;

impl EventHandler for Hello {
    fn commands(&mut self, _: &Config) -> Vec<CreateCommand> {
        vec![CreateCommand::new("hello", "Say hello")
            .option(CreateCommandOption::string("name", "Who to greet"))]
    }

    fn interaction_create(&mut self, _: &Context, interaction: Interaction) -> Result {
        if let Interaction::Command(cmd) = interaction
            && cmd.name() == "hello"
        {
            let who = cmd.option("name").string().unwrap_or("there");
            cmd.reply(CreateReply::new().content(format!("Hello, {who}!")).ephemeral(true))?;
        }
        Ok(())
    }
}

export_bot!(Hello);
```

```toml
# zaun-bot.toml
app_id = "io.github.alice.hello"
version = "0.1.0"
name = "Hello"
description = "Says hello."
permissions = []          # answering an interaction needs no SEND_MESSAGES
```

The TypeScript version of this bot is in
[references/api-typescript.md](references/api-typescript.md).

## Hard rules

These are the things agents most often get wrong.

1. **Handlers are synchronous, and they run one at a time.** Every host call has finished
   when it returns. There is no async runtime, `tokio`, thread, socket or file in Rust. In
   TypeScript, `setTimeout` never fires: use `client.timers` and the `timer` event. A slow
   handler blocks every other event.
2. **Answer every interaction within 3 seconds.** Use `reply`, `update`, `show_modal`, or
   `defer()` followed later by `edit_reply`. The host defers for you after 2.5 s, but by then
   it is too late to open a modal (`CONFLICT`), so open modals first thing in the handler.
3. **Ask for the fewest permissions and capabilities.** Owners see every request in plain
   words, and members see the bot card. Comment each entry in `zaun-bot.toml` with why it is
   needed. `ADMINISTRATOR` and `message_content` are good reasons for an owner to refuse a bot.
4. **Without `message_content`, message text is empty.** The exceptions are messages that
   mention the bot, reply to it, or are DMs. Prefer slash commands to parsing text.
5. **Events arrive only for the groups in `events = [...]`.** Some groups also need a
   capability. For example, `members` needs `[capabilities] members = true`. With no
   `events`, the bot gets only interactions.
6. **Never answer yourself, and usually not other bots.** Use `ctx.is_me(&msg.author_id)`,
   and from 0.9 also `msg.author().is_bot()` (TypeScript: `message.author.bot`).
7. **Be idempotent across restarts.** A host can deliver an event again. Keep state in
   storage (`kv::Store` / `Store`), not only in fields. Keep cursors (for example the last
   message `sequence` you handled), and claim one-time work with compare-and-set. Timers do
   not survive a restart: use `Scheduler` and call `restore()` in `start` / `init`. See
   [references/reliability.md](references/reliability.md).
8. **Treat `RATE_LIMITED` and `BUSY` as a pause, not as a bug.** Wait `retry_after_ms`
   (TypeScript: `retryAfterMs`). Never retry in a loop, and never spam DMs (at most 10 new DMs
   a minute, and 5 messages an hour into a DM the member never wrote in).
9. **Content you store must go when the message goes.** Handle `message_delete` and
   `message_delete_bulk`, and respect a channel's `retention`.
10. **Mentions are explicit.** Nobody is notified unless the message names them
   (`mention_member`, `allowedMentions`). Pictures are attachments, not URLs. Link buttons are
   `https://` only.
11. **HTTP needs the `network` capability.** It reaches only the listed public HTTPS hosts,
    and the remote server sees the host's IP address. Rust has no object wrapper for HTTP: use
    `zaun_bot::raw::http`. Make server addresses `[config]` settings, not constants.
12. **Never invent an API.** If a method is not in the reference or the rustdoc for the
    version in use, it does not exist. Look it up, or use `raw` calls that match the WIT.
13. **Keys.** The publisher key (`~/.config/zbot/publisher.key`) is a secret. Never commit
    it, print it or paste it anywhere. Hosts pin the key that signed a bot's first install,
    so a lost or rotated key means every host must reinstall the bot. Don't rotate it
    casually. Use `--unsigned` only for local development.
14. **App ids** are reverse-DNS under a namespace you hold: `io.github.<login>.<name>`, or a
    domain you own. `com.example.*` and other example domains are refused by every registry.
    `chat.zaun` and `org.zaun` are reserved.
15. **Rust needs rustc 1.95 or newer and the `wasm32-wasip2` target.** The TypeScript SDK
    `@zaun/bot` is not on npm (as of 0.9.1). See [references/setup.md](references/setup.md)
    for how to build it from a checkout. A TypeScript component is about 24 MB; a Rust one is
    75 to 550 KB.

## Done means

- `cargo test` (or `node --test` for TypeScript logic) passes, and the tests cover each
  command and the replay or duplicate cases.
- `zbot build`, `zbot check` and `zbot pack` succeed. `zbot inspect` lists only what the bot
  needs.
- The bot answered in `zbot dev` (or on a local `zaun-host`) for each command and component.
- The full list is in [references/checklist.md](references/checklist.md).
