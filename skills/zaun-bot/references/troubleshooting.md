# Troubleshooting

Every `zbot` finding prints a code and a `hint:` line that says what to do. Read it before
you guess. `--format json` gives `{ok, diagnostics: [{code, severity, message, hint, file}]}`.

## Build and toolchain

| Symptom | Cause | Fix |
|---|---|---|
| `rustc 1.9x is not supported … zaun-bot@0.8.0 requires rustc 1.95` | old toolchain | `rustup update stable`, or a `rust-toolchain.toml` with `channel = "1.95"` or newer |
| `can't find crate for 'core'` / `target may not be installed` | no wasm target | `rustup target add wasm32-wasip2` (for the toolchain in use) |
| `zbot: cannot run cargo … install Rust` (from `zbot pack`) | `cargo` not on `PATH` | fix `PATH` (`~/.cargo/bin`), or `zbot pack --component path/to.wasm` |
| `npm install` fails with `404 … @zaun/bot` | the SDK is not on npm (0.8.0) | build and `npm pack` it from a zaun-bot checkout (`setup.md`) |
| `ERR_UNSUPPORTED_ESM_URL_SCHEME … 'zaun:'` in `node --test` | `@zaun/bot` imports host modules | test pure modules, or load the SDK's test hooks (`api-typescript.md`) |
| `no method named …` / `cannot find function` on an SDK type | an API from another version or another library | look it up (`docs.md`); 0.8 renamed most things (`docs/upgrading-0.8.md`) |
| `?` can't convert `CustomIdError` | `custom_id::make` returns its own error | `.map_err(\|e\| Error::user(e.to_string()))?` |
| A guide page's code doesn't compile | the page shows the API from before 0.8 | use the zaun-bot repo docs at your tag; see `docs.md` |

## zbot check, pack, release, submit

| Code / message | Fix |
|---|---|
| `warning[E-WORLD] … no zaun-host this zbot knows of runs it yet` | harmless for most bots: `pack` writes the minimum world (often 1.0.0). Check `zbot inspect` |
| unknown key in `zaun-bot.toml` | the manifest refuses typos: check against `docs/manifest.md` |
| warning about `com.example` / an example domain | set `app_id = "io.github.<login>.<name>"` before you release |
| `E-KEY-FILE` | no key, or one others can read: `zbot keygen`, `--key`, or `chmod 600` |
| `E-UNSIGNED` (verify) | you packed with `--unsigned`: `zbot pack` with a key, or `zbot sign` |
| `E-CHANNEL` | `--channel` disagrees with the version: a pre-release part means `prerelease` |
| `E-VERSION-ORDER` | raise `version`; never resubmit a version with another file |
| `E-KEY-UNKNOWN` / `E-OWNERSHIP` | your publisher file (with this key) must be merged first, in its own pull request |
| `E-KEY-CHANGED` | signed with a different key than your last release: use the old key, or follow the key-change process |
| `E-SOURCE-REPO` | pass `--repo-id "$(gh api repos/OWNER/REPO --jq .id)"` |
| `E-ARTIFACT-URL` | `--url` must be `https://github.com/<owner>/<repo>/releases/download/<tag>/<file>` of the listed repo |
| `E-FETCH` | download `catalog.json` and `catalog.json.sig` of the official registry next to your fork, or pass `--official` |
| `E-PARSE` with `TODO(zbot)` | fill in the starter files, delete the marks, run `zbot submit` again |
| `E-LICENSE` | an SPDX expression such as `MIT` or `MIT OR Apache-2.0` in `listing.toml` |
| `E-README` / `E-LINK` | UTF-8 only, no hidden direction characters, no links to IPs, ports or user names |

## At run time

| Symptom | Cause | Fix |
|---|---|---|
| "the bot did not respond" | no answer within 3 s and the handler trapped, or a modal after the auto-defer | answer or `defer()` first; show modals first; check `bot logs` for a panic or trap |
| `CONFLICT` (detail `deferred`) on `show_modal` | the host auto-deferred after 2.5 s (the handler queued behind a slow one) | open the modal first thing; keep handlers short |
| `NOT_GRANTED` | the capability is not in the manifest, or the owner didn't grant it | add it to `[capabilities]` and explain why; the owner must grant it (`zaun-host bot grant`) |
| `FORBIDDEN` (detail `hierarchy`) | the bot's role ranks below the target, or a permission is missing in that channel | ask for the permission; tell the owner to move the bot's role up |
| message `content` is always `""` | no `message_content` | use slash commands, or handle mentions/replies/DMs only, or request `message_content` (privileged) |
| a handler never runs | its event group is not in `events`, or lacks its capability (`members`, `presence`, `dms`) | add the group and the capability; rebuild |
| `RATE_LIMITED` | too many calls (DMs: 10 new a minute, 5 an hour into a silent DM) | wait `retry_after_ms`; add a cooldown; don't retry in a loop |
| `dms_closed` | the member turned bot DMs off, or closed the DM | normal: fall back to an ephemeral answer |
| `QUOTA_EXCEEDED` | storage full | raise `storage_bytes` (≤ the host's `max_storage_mb`), store less, expire keys |
| `UNSUPPORTED` | the host predates the call (a zaun:bot 1.1 call on a 1.0 host) | upgrade the host (0.10.0+ for 1.1), or avoid the call |
| HTTP `not-granted` | host not in `network`, or not in the operator's `network_allow_list`, or `allow_network = false` | add the host; the operator must allow it |
| HTTP to `127.0.0.1` refused | `network` refuses private and loopback addresses | `local_network = ["127.0.0.1:8787"]` (operator-only), and make it optional |
| timers stopped after a restart | raw timers are not persisted | `Scheduler` and `restore()` in `start` / `init` |
| a welcome, reward or count happened twice | an event was delivered again | idempotence (`reliability.md`): mark it in storage, keep cursors, ignore stale events |
| the bot replies to itself in a loop | no self check | `if ctx.is_me(&msg.author_id) { return Ok(()) }` |
| a mention didn't notify | mentions are explicit | `.mention_member(id)` / `allowedMentions` |
| `setTimeout` never fires (TypeScript) | no JS timers between host calls | `client.timers` or `Scheduler` |
| unhandled rejection (TypeScript) | a host call wasn't awaited | `await` it, or `.catch` it |

## zbot dev

| Symptom | Fix |
|---|---|
| `zaun-host` not found | put it on `PATH`, pass `--host PATH`, or set `ZAUN_HOST_BIN` (`scripts/install-tools.sh zaun-host`) |
| lines typed before "is running" did nothing | wait for that line (`scripts/dev-session.sh` does). A TypeScript bot takes about 20 s |
| `✗ command: DEV no command /x` | the command isn't registered, or this member lacks its `.needs(..)` permission (try `:as you`) |
| a build error after a save | fix it. The previous build keeps running until a build succeeds |

## A real zaun-host

| Symptom | Fix |
|---|---|
| the host stops at once: `path must be shorter than SUN_LEN` | the data directory path is too long for its control socket. Use a short path (`~/.zaun-dev-host`), or a short symlink set as `data_dir` |
| `bot control: … No such file` | the host isn't running, or you passed another `--data-dir` / `--config` |
| unsigned package refused | `[bots] allow_unsigned = true` (development hosts only) |
| installed, but the bot can do nothing | `--yes` alone grants nothing. Use `--grant-all` or `--grant cap,…`, or `zaun-host bot grant` |
| an update is not applied | the version isn't higher, it was signed by another key, or it asks for more (`pending_approval` until the owner grants it) |
| `doctor` warns `no turn: server` | only matters for voice: add TURN to `[voice]` |
| the owner can't upload a bot from the app | `[bots] allow_remote_install = true` |
| where are the bot's logs? | `zaun-host bot logs --community ID BOT --follow` (log lines, panics, host refusals) |
