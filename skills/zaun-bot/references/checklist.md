# Before you call a bot done

Go down the list and fix anything that is not true. Say which items you couldn't check, and
why.

## Code

- [ ] Every API used exists in the SDK version the project pins. It was looked up, not
      guessed.
- [ ] Every interaction is answered within 3 s: a reply, an update, a modal, or `defer` first.
      Modals are opened first thing. Nothing slow runs before the first answer.
- [ ] Handlers never answer the bot itself (`ctx.is_me`), and usually ignore other bots.
- [ ] Every event handler is safe to run twice. One-time effects are marked in storage,
      ordered work keeps a cursor, and stale events are skipped.
- [ ] State that must survive a restart is in storage, not only in fields. Timers use
      `Scheduler`, and `restore()` runs in `start` / `init`.
- [ ] Errors for members are sentences (`Error::user`, `UserError`). No `unwrap()` on host
      results, and no unawaited promises.
- [ ] `RATE_LIMITED` and `BUSY` are handled by waiting `retry_after_ms`, never by a retry loop.
      Noisy commands have a cooldown.
- [ ] Mentions are explicit (`mention_member`, `allowedMentions`), and `@everyone` is used only
      if that is the point of the bot.
- [ ] Stored message content is deleted on `message_delete` / `message_delete_bulk`, and
      retention is respected. Ids are stored instead of text where possible.
- [ ] Settings and secrets come from `[config]` (secrets with `secret = true`), not constants.
      The bot says what is missing when a setting is unset or a capability was not granted.

## Manifest (`zaun-bot.toml`)

- [ ] `app_id` is under a namespace you hold (`io.github.<login>.<name>` or your domain),
      not `com.example`.
- [ ] `version` was raised for this release, as SemVer.
- [ ] Only the permissions and capabilities the code uses are listed, each with a comment
      saying why. No `ADMINISTRATOR` unless it is unavoidable, and no `message_content` if
      commands would do.
- [ ] `events` lists only the groups that have handlers, and their capabilities are present.
- [ ] `name` (1-32) and `description` (≤ 400) say plainly what the bot does.
- [ ] `zbot check` passes, and `zbot inspect` shows only what you expect an owner to grant.

## Tests and runs

- [ ] `cargo test` passes (or `node --test` for TypeScript logic), with tests for each command
      or handler, the replay or duplicate cases, and the main refusals.
- [ ] `cargo clippy` / `tsc --noEmit` is clean.
- [ ] `zbot build` succeeds, and the size is sane (Rust: hundreds of KB).
- [ ] Each command, button, select and modal was exercised in `zbot dev`
      (`scripts/dev-session.sh`), as the owner and as `tester`.
- [ ] For bots that need real grants, config or network: installed on a local `zaun-host`, and
      `zaun-host bot logs` is clean.

## Release

- [ ] The SDK is pinned (`tag = "v…"`, or an exact npm version), and `Cargo.lock` /
      `package-lock.json` is committed.
- [ ] No key file, `.zbot`, `dist/` or `target/` is committed (the scaffold's `.gitignore`
      covers them).
- [ ] The package is signed with the publisher key you will keep using, and the key is backed
      up. `zbot verify` passes.
- [ ] For a registry: `zbot release` from a pushed commit, a GitHub release `v<version>` with
      both files, and `zbot submit` with no `TODO(zbot)` left. `zreg validate` passes if
      available. The listing explains every permission.
- [ ] A README for the bot says what it does, its commands, the permissions and why, and its
      settings.
