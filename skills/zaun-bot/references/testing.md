# Testing and running a bot

Test in three layers, from fastest to most realistic:

1. **Unit tests against the SDK's fake host** (`cargo test`): logic, replays, error paths.
2. **`zbot dev`**: the real host engine with a throwaway community and two members. Covers
   commands, buttons, modals and events end to end, offline.
3. **A real local `zaun-host`**: config, grants, install from file, bot logs, and clients
   joining over SimpleX.

## 1. Unit tests (Rust): `zaun_bot::testing`

In a native build (`cargo test`, not wasm), the SDK's objects and managers call a fake host
instead of the real imports. Examples: `message.reply`, `member.kick`, `cmd.reply`,
`ctx.channel(id).send`, `kv::Store`, `Scheduler`. The fake records every call and answers what
the test queued. Unqueued calls get a default: `()` for nothing, an empty list, `None` for a
lookup, `"FAKE"` for a new id (`messages.send`). A call that must return a record (such as
`messages.get`) fails with `NOT_FOUND` ("fake host: no answer queued for …").

```rust
#[cfg(test)]
mod tests {
    use super::*;
    use zaun_bot::testing;
    use zaun_bot::types::{HostError, Mentions};

    fn message(content: &str) -> Message {
        Message {
            message_id: "M1".into(), channel_id: "C1".into(), sequence: 1, author_id: "A".into(),
            created_at: 0, edited_at: None, content: content.into(), embeds: vec![],
            components: vec![], flags: 0, reply_to: None,
            mentions: Mentions { everyone: false, members: vec![], roles: vec![] },
            attachments: vec![], interaction: None,
        }
    }

    #[test]
    fn ping_gets_a_pong() {
        testing::reset();                                            // per test
        testing::answer("messages.send", Ok::<String, HostError>("M2".into()));
        MyBot::default().message_create(&Context::default(), message("!ping")).unwrap();
        let calls = testing::calls();                                // takes the calls
        assert_eq!(calls.len(), 1);
        assert_eq!(calls[0].name, "messages.send");
        assert!(calls[0].args[1].contains("pong"));                  // args are Debug strings
    }

    #[test]
    fn a_replayed_join_is_not_welcomed_twice() {
        testing::reset();
        testing::answer("storage.get", Ok::<Option<Vec<u8>>, HostError>(Some(b"1".to_vec())));
        MyBot::default().member_add(&Context::default(), member("NEW")).unwrap();
        assert_eq!(testing::call_names(), ["storage.get"]);         // nothing sent
    }
}
```

Gotchas, all verified:

- **`testing::calls()` and `call_names()` take the calls they return.** A second call
  returns nothing new, so call one of them once per check.
- **`answer`'s type must equal the function's return type exactly**, for example
  `Result<String, HostError>` for `messages.send`, or `Result<Option<Vec<u8>>, HostError>` for
  `storage.get`. A value of another type is silently ignored. Find the type in the WIT or the
  rustdoc of the `raw` function.
- Call names are `<interface>.<function>` in snake case: `messages.send`, `messages.dm`,
  `storage.get`, `storage.set`, `channels.create`, `channels.set_overrides`,
  `interactions.edit_original`, and so on.
- **`zaun_bot::raw::*` calls are the real imports and panic natively** ("entered unreachable
  code"). Atomic storage (`raw::storage::compare_and_set`, `increment`) and `raw::http::fetch`
  belong here. Keep them out of unit-tested paths, or wrap them in a trait that you fake.
- From zaun-bot 0.9, `msg.author()` and `ctx.members()` look a member up once
  (`community.get_member`), and that call shows in `calls()`. Queue
  `Ok::<Member, HostError>(member)` for it to decide who the author is (`bot_id: Some(..)`
  for a bot). Use 0.9.1 or newer: a 0.9.0 bot crate doesn't link natively.
- `Context::default()` is enough for most handlers. Build records (`Message`, `Member`,
  `Channel`, `InteractionContext`) with struct literals. See `tickets/src/tickets.rs` in
  zaunchat/official-bots for a full example.
- The fake host is per thread, and `cargo test` runs tests on several threads. Call
  `testing::reset()` at the start of every test.
- Unit tests in `src/` work with `crate-type = ["cdylib"]`. Add `"rlib"` only for tests in
  `tests/`.
- For storage and timer logic without the fake host, `kv::Memory` / `Store::with_backend`
  and the `Timers` trait take in-memory backends.

TypeScript logic tests are in `api-typescript.md` ("Testing TypeScript logic").

## 2. `zbot dev`: a throwaway community on your machine

```sh
zbot dev                  # in the bot's directory; needs zaun-host on PATH, --host, or ZAUN_HOST_BIN
```

It builds the bot, packs it unsigned, and runs `zaun-host dev` with it. The community has
`#general`, `#moderation` and `#voice` (signalling only) and two members: `you` (the owner) and
`tester`. Nothing reaches a SimpleX relay, and every capability the bot asks for is granted.
Saving a source file rebuilds and reloads the bot, keeping its storage. Build errors show
inline, and the old version keeps running.

Console:

| Type | Does |
|---|---|
| `hello` | say it in the current channel (`//text` says `/text`) |
| `/poll "Lunch?"`, `/remind add what:"tea" minutes:5` | run a slash command; values in order, or `option:value`; sub-commands by name |
| `:click 2` | press button 2 of the last message shown (buttons are numbered `[1 Yes] [2 No]`) |
| `:select 1 red blue` | choose values in select 1 |
| `:submit subject=hi body=more` | answer the modal that is open |
| `:as tester`, `#moderation` | switch member, switch channel |
| `:config key=value`, `:reload`, `:commands`, `:quit` | set a bot setting, rebuild now, list commands, stop |

Options: `--config KEY=VALUE` (repeatable), `--data DIR` (keep state in a folder instead of a
temporary one; it is emptied at each run), `--no-watch`, `--json`.

**For agents: run it without a terminal.** `scripts/dev-session.sh` waits until the bot is
running, types each line, quits, and prints the transcript:

```sh
scripts/dev-session.sh --dir . -- '/poll "Lunch?"' ':click 1' '/weather Lima'
```

```
● Cheat 0.1.0-dev.1 is running in a throwaway local community (dev only: all it asks for is granted)
#general Cheat:
    ┃ Lunch?
    ┃ 0 yes · 0 no
    [1 Yes] [2 No]
#general ? (edited):
    ┃ Lunch?
    ┃ 1 yes · 0 no
    [1 Yes] [2 No]
```

Or pipe into `zbot dev --no-watch` yourself, but wait for the "is running" line before you
type. Lines sent earlier are lost. Its slash commands register a moment later (the
`· commands: /…` line). A TypeScript bot takes about 20 seconds to start. Bot log
lines show as `info │ …`, and crashes show in red with `✗`.

`--json` passes the raw protocol through: one JSON request per line on stdin, for example
`{"command":{"as":"you","channel":"general","name":"ping","args":""}}`,
`{"say":{"as":"tester","channel":"general","text":"hi"}}`,
`{"click":{"as":"you","message_id":"…","custom_id":"…"}}` and `{"quit":{}}`. Output lines are
`ready` (with the channel and member ids), `event`, `log`, `crash`, `reply`.

What `zbot dev` does not show: grants refused by an owner, limits stricter than the defaults,
the operator's network ceiling, real relays, and real clients. Also, a command with
`.needs(P)` is hidden from members who lack `P`: as `tester`, `/kick` answers "no command
/kick", which is correct.

## 3. A real local zaun-host

Use this to test installation, grants, `[config]`, logs and real clients. zaun-host
releases are Linux binaries (x86_64, aarch64). Elsewhere, use the Docker image
`ghcr.io/zaunchat/zaun-host` (see https://zaunchat.github.io/docs/guide/quick-start.md).

```sh
# 1. Get the binary (or scripts/install-tools.sh zaun-host) and make a data directory.
#    Keep the path SHORT: the control socket lives in it, and a long path stops the host
#    ("path must be shorter than SUN_LEN").
D=$HOME/.zaun-dev-host
zaun-host init --data-dir "$D"            # keys (mode 0600), host.db, $D/zaun-host.toml

# 2. Open community creation, and allow unsigned development packages.
sed -i 's/^community_creation = .*/community_creation = "open"/' "$D/zaun-host.toml"
cat >> "$D/zaun-host.toml" <<'EOF'

[bots]
enabled = true
allow_unsigned = true          # development only: never on a real host
# allow_network = true         # if the bot uses `network`
# network_allow_list = ["api.example.org"]
EOF

# 3. Check, then serve (it reaches the official SimpleX relays over the internet).
zaun-host doctor --data-dir "$D"          # offline checks; exits non-zero on any FAIL
zaun-host run --data-dir "$D" > "$D/host.log" 2>&1 &
zaun-host address --data-dir "$D"         # the SimpleX address (after the first run)
zaun-host id --data-dir "$D"              # host id and public_key
```

**4. Create a community.** A client creates it and becomes its owner. With `zaun-client`
(Node 22+, `npm install zaun-client`):

```js
import { Client } from "zaun-client";
const client = await Client.start({ name: "Owner", key: "a store passphrase" });
const community = await client.createCommunity({
  host: "<zaun-host address>", hostKey: "<public_key from zaun-host id>",
  name: "Bot test", displayName: "Owner",
});
console.log(community.id);
// Keep the client's state: client.save() returns bytes; pass them back as
// Client.start({ …, snapshot }) next time, and wait for the "ready" event before commands.
```

Or join with the web app (Zaun Web, https://zaunchat.github.io/docs/guide/web-app.md) using
an invite. Afterwards, set `community_creation` back to `"closed"`.

```sh
# 5. Install the bot from a file, granting everything it asks for (development).
zbot build && zbot pack --unsigned -o bot.zbot
zaun-host bot install --data-dir "$D" --community <ID> --grant-all --yes ./bot.zbot
#    --yes alone grants NOTHING; --grant message_content,timers,storage:1,network:api.example.org picks
zaun-host bot list   --data-dir "$D" --community <ID>
zaun-host bot logs   --data-dir "$D" --community <ID> <app_id> --follow
zaun-host bot config --data-dir "$D" --community <ID> <app_id> --set api_base=https://api.example.org

# 6. Iterate: raise `version` in zaun-bot.toml (an update must be higher), rebuild, then
zaun-host bot update --data-dir "$D" --community <ID> <app_id> ./bot.zbot
#    or remove and install again:
zaun-host bot remove --data-dir "$D" --community <ID> <app_id>
```

The `bot` subcommands talk to the running host through `<data_dir>/control.sock`.
`bot list` prints JSON. Its `worlds` list says which `zaun:bot` worlds the host runs. To
check a host is healthy, run `zaun-host doctor` and `zaun-host status`. Stop the host with
`kill`. Install, update, grant and config need no restart; editing `zaun-host.toml` does.

Voice on a local host also needs a TURN server in `[voice]` (or `[bots] voice_direct = true`,
which shows the host's address to listeners). `zaun-host doctor` warns when neither is set.
