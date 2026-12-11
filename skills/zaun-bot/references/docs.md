# Where the Zaun docs live

Fetch the docs; don't guess. Every source below is plain text or Markdown, so an agent can read
it with a normal web fetch (or `curl -fsSL`).

## The docs site: https://zaunchat.github.io/docs/

| Resource | URL |
|---|---|
| Index of every page, as Markdown links with one-line summaries | https://zaunchat.github.io/docs/llms.txt |
| The whole site in one file (large: fetch it only when you need many pages) | https://zaunchat.github.io/docs/llms-full.txt |
| JSON index of pages (`id`, `title`, `section`, `url`, `markdown`) | https://zaunchat.github.io/docs/api/index.json |
| Any page as Markdown | the page path plus `.md`: `/docs/guide/bots/events/` becomes `https://zaunchat.github.io/docs/guide/bots/events.md` |
| Rust API of the `zaun_bot` crate (rustdoc as Markdown) | https://zaunchat.github.io/docs/reference/rust/zaun-bot.md, and one page per item (`…/reference/rust/zaun-bot/<kind>-<path>.md`, all listed in `llms.txt`) |
| TypeScript API of `@zaun/bot` | https://zaunchat.github.io/docs/reference/js/zaun-bot/readme.md, then `…/classes/<name>.md`, `…/functions/<name>.md` (lower-case names) |

Start with `llms.txt`, find the pages you need, then fetch only those.

### Version check

The generated references (`/docs/reference/…`) are built from the current release, and the
page title says the version (for example "zaun-bot 0.8.0"). **Some hand-written guide pages
under `/docs/guide/bots/` still show the API from before 0.8**:

| A page that shows this… | …is older than 0.8. In 0.8 it is |
|---|---|
| `impl Bot for X`, `on_command(ctx, command)`, `on_message_create` | `impl EventHandler for X`, `interaction_create(ctx, Interaction)`, `message_create` |
| `SlashCommand::new(..).build()`, `ApplicationCommand` | `CreateCommand::new(..)` |
| `ctx.reply("…")`, `Reply::new(..).ephemeral()` | `cmd.reply(..)`, `CreateReply::new().content(..).ephemeral(true)` |
| `EmbedBuilder`, `Button`, `ActionRow` (Rust) | `CreateEmbed`, `CreateButton`, `CreateActionRow` |
| `zaun_bot::messages::send` | `zaun_bot::raw::messages::send` |
| TypeScript `new Bot()`, `bot.command(..)`, `export const { init, … } = bot.exports()` | `new Client()`, `client.commands.add(..)`, `export default client` |

When you see these, use the guide in the zaun-bot repository for the same topic. To translate
older code, use the migration table in `docs/upgrading-0.8.md` (or in `CHANGELOG.md`).
Host-side pages (`/docs/guide/host/…`, `guide/bots/installing.md`) and concept pages are not
affected.

## The SDK repository: https://github.com/zaunchat/zaun-bot

The guides in `docs/` are versioned with the code. Read them at the tag you build against:

```
https://raw.githubusercontent.com/zaunchat/zaun-bot/v0.9.1/docs/<page>.md
```

To find the version in use, look at the `zaun-bot` line in `Cargo.toml` or `Cargo.lock`,
`@zaun/bot` in `package.json`, and `zbot --version`. Use `main` instead of a tag for what is
not released yet.

| Task | Page(s) in `docs/` |
|---|---|
| First bot, Rust or TypeScript | `getting-started-rust.md`, `getting-started-ts.md` |
| Objects, managers, every event, Rust beside TypeScript | `objects.md` (the main API map) |
| Manifest: permissions, capabilities, events, config | `manifest.md`, `events.md` |
| Commands, options, autocomplete | `commands.md`, `interactions.md` |
| Buttons, selects, Components V2, modals | `components.md` |
| Embeds, mentions | `embeds.md`, `mentions.md` |
| Storage, timers, HTTP, `local_network` | `storage-timers-http.md` |
| Router, guards, cooldowns, `Store`, `Scheduler`, `Seen`, durations, custom ids | `sdk-helpers.md` |
| Who a member is (bot or person, name, roles) without a host call (0.9+) | `members.md` |
| Members, roles, channels, bans, AutoMod, search, audit log | `community-data.md`, `moderation.md` |
| DMs, presence, voice and music, holding posts for review | `direct-messages.md`, `presence.md`, `voice-and-music.md`, `review.md` |
| Limits (sizes, counts, rates, CPU and memory) | `limits.md` |
| Which host versions run which world | `host-requirements.md`, `zaun-bot-1.1.md` |
| Packaging, signing, updates | `packaging-and-updates.md` |
| Registry publishing, `zbot` commands | `publishing.md`, `zbot-cli.md` |
| Moving a bot from another platform | `migrating.md` |
| What changed | `../CHANGELOG.md`, `upgrading-0.8.md` |

Also useful in the repository:

- `examples/rust/*` and `examples/ts/*`: ping, poll-buttons, feedback-modal, welcome-dm,
  word-filter and music, the same bots in both languages.
- `wit/`: the WIT contract (`host.wit`, `types.wit`). It is the source of truth for record
  fields and error codes.
- `crates/zaun-bot/src/`, for Rust signatures when the rustdoc page is not enough.
  `cargo doc --open` in your bot project builds the same docs locally.

## Real-world bots: https://github.com/zaunchat/official-bots

`sources/` holds the official bots, written in Rust against a pinned zaun-bot tag. These are
good models:

- `tickets`: private channels per ticket, overrides, buttons, persisted state, and fake-host
  tests in `src/tickets.rs`.
- `counting`: `message_content`, a cursor (`judged_seq`) so a message handed over again is
  never judged twice, timers that delete notices, and a commented manifest.
- `giveaway`: durations, timers that survive restarts, and a draw with `Rng`.
- `welcome`, `reminders`, `poll`, `moderation`, `dice`, `quran`.

Their `zaun-bot.toml` files show the house style: a comment above each permission and
capability that says why the bot needs it.

## Host and registries

| Topic | Where |
|---|---|
| Install and configure `zaun-host` | https://zaunchat.github.io/docs/guide/host/installing.md, `…/host/configuration.md`, `…/host/first-run.md` |
| Install, grant, configure, update and remove bots on a host | https://zaunchat.github.io/docs/guide/bots/installing.md, and `zaun-host help` |
| Host source and releases | https://github.com/zaunchat/zaun-community |
| Registry spec and `zreg` | https://github.com/zaunchat/zaun-registry (`spec/`, `crates/zreg/README.md`, `spec/private-registries.md`) |
| Community registry rules | https://github.com/zaunchat/community-bots/blob/main/CONTRIBUTING.md |

## CLIs answer too

`zbot <command> --help`, `zaun-host help` and `zreg <command> --help` print the exact options
of the binary you have. Trust them over any page when they disagree.
