# Reliability: replays, rate limits, errors, timing

A bot runs inside a host that restarts, updates and reconnects. Write each handler so that
running it twice, late, or after a restart does no harm.

## The execution model

- The host calls the bot. **One handler runs at a time.** Each host call inside it is
  synchronous. There are no threads and no async runtime, so no handler can interleave with
  another, and a check followed by a set inside one handler cannot race with another handler.
- **CPU and memory are capped per call** (default 500 ms and 64 MiB; operators change them).
  A handler that loops or busy-waits traps, the call fails, and the member sees "the bot did
  not respond".
- **Instance state (`self` fields, module variables) is lost** when the host restarts the bot,
  updates it, or reloads it. Keep anything that matters in storage.
- `start` (TypeScript: the `init` event) runs at every start, before events. `ready` comes
  once the bot's connection is up. Rebuild caches and re-arm timers in `start` / `init`.

## Idempotence: events can come twice

zaun-host 0.9.0 and older replayed every channel's history to bots on each restart, and any
host may deliver an event again after a crash or reconnect. Design for at-least-once delivery:

1. **The SDK dedupes message create and delete.** `App<…>` in Rust, a bare `EventHandler`,
   and TypeScript's `Client` all hand a message's `message_create`/`message_delete` to the bot
   once. They remember the last 64 such events under the storage key `zaun-bot:seen` (about
   1.5 KB of `storage_bytes`), or only in memory when the bot has no storage. Edits,
   reactions and member events can really happen twice, so they always pass. Give the bot a
   little storage so this survives restarts.
2. **Keep a cursor for ordered work.** Messages in a channel have a `sequence` that only
   grows. A bot that judges or counts messages stores the highest sequence it handled and
   skips anything at or below it. The official `counting` bot keeps `judged_seq` for this.
3. **Mark one-time effects before or with the effect.** For welcomes, rewards and
   announcements, check a key in storage, act, then set it. Because handlers do not
   interleave, check-then-set inside one handler is safe.
   ```rust
   let welcomed = Store::new("welcomed");
   if welcomed.get_str(&member.member_id)?.is_some() { return Ok(()); }
   /* … send the welcome … */
   welcomed.set_str(&member.member_id, "1")?;
   ```
   On zaun:bot 1.1 hosts, `raw::storage::compare_and_set(key, None, Some(b"1"))` claims a key
   in one step. TypeScript has `client.storage.compareAndSet` / `updateJSON`.
4. **Ignore stale events.** A join from an hour ago that arrives after a restart should not get
   a "welcome!" now. Compare the event's timestamp with `time::now_ms()`. The official
   `welcome` bot skips joins older than a few minutes.
5. **Never answer yourself.** Check `ctx.is_me(&msg.author_id)` (TypeScript:
   `message.author.id === client.user?.id`, or `message.author.bot`) before replying to
   messages. Other bots' messages usually deserve no answer either: `Member.bot_id` is `Some`
   for bots, and from zaun-bot 0.9 `msg.author().is_bot()` / `message.author.bot` answers
   from the SDK's member cache.
6. **Timers do not survive a restart.** `Scheduler` keeps named timers in storage, and
   `restore()` in `start` / `init` re-arms them. Timers that came due while the bot was down
   fire at once, so handle a late firing. `fired(id, tag)` returns `None` for a stale or
   replaced timer: ignore those.
7. **Interactions are not replayed.** Each one is answered once, but a member can click the
   same button twice. Make button handlers safe to repeat (a vote replaces the member's old
   vote instead of adding another).

## Rate limits and BUSY

A refused call returns `HostError { code, detail, retry_after_ms }` (TypeScript:
`ZaunAPIError` with `code`, `detail`, `retryAfterMs`).

- `RATE_LIMITED`: wait at least `retry_after_ms` before trying that kind of call again. In a
  handler, don't sleep (you can't) and don't loop. Either tell the member ("Slow down, try
  again in 8 s"), or schedule a retry with a timer at `retry_after_ms`.
- `BUSY` (voice buffers): back off the same way.
- DM limits: at most 10 new DMs per minute, and at most 5 messages an hour into a DM the
  member never wrote in. Beyond that the result is `RATE_LIMITED` (category `dms`). A member
  can also turn bot DMs off (`dms_closed`). This is normal: handle it and don't log it as a bug.
- Interaction rate: 60 per member per minute and 1,200 per community per minute (defaults).
  Add `cooldown` guards to commands that are expensive or noisy.
- Don't post on a schedule more often than people need. Edit one status message instead of
  posting new ones. Delete your own transient notices with a timer.

## Errors

- **Rust**: every handler returns `Result`, and `?` converts `HostError`, `&str`, `String`,
  and `DurationError`.
  - From `interaction_create` or a route, the invoker sees the error's sentence,
    ephemerally. The host gives `FORBIDDEN`, `NOT_GRANTED`, `NOT_FOUND`, `RATE_LIMITED` and
    other codes plain sentences. Host refusals are also logged.
  - Use `Error::user("…")`, or return a `&str`, for words meant for the member.
  - From other handlers, errors go to the bot's log only.
  - Don't `unwrap()` host results: a panic traps the instance.
- **TypeScript**: `throw new UserError('…')` for the member. A `ZaunAPIError` shows the same
  sentences as Rust. Anything else shows "Something went wrong." and goes to the `error`
  listeners and the log. Always `await` or `.catch` host calls.
- Common codes: `FORBIDDEN` (a permission is missing, or the bot ranks too low: `hierarchy`),
  `NOT_GRANTED` (a capability is missing), `NOT_FOUND`, `BAD_REQUEST`, `CONFLICT` (for
  example a modal after a deferral), `PAYLOAD_TOO_LARGE`, `QUOTA_EXCEEDED` (storage full),
  `UNSUPPORTED` (the host predates the call).
- Degrade gracefully. If an optional capability (`network`, `local_network`, `voice`) was
  not granted, tell the member what is missing instead of failing silently. Do the same for a
  `[config]` value the owner hasn't set.

## The 3-second rule

- The first answer must come within 3 s. Answer with `reply`, `update` or `show_modal`, or
  defer.
- If the bot has not answered 2.5 s after an interaction reached it, the host defers for it,
  even when the handler has not started yet because it was queued behind a slow handler. A
  later reply or update still lands (as an edit of the deferral, or as a follow-up). A later
  modal is refused (`CONFLICT`, detail `deferred`).
- So: open modals first, defer before any HTTP call, and keep every handler short, because a
  slow handler delays every other event.
- Follow-ups and edits work for 15 minutes after the interaction.

## Stored content and privacy

- With `message_content`, the bot always receives `message_delete` and
  `message_delete_bulk`, whatever its `events` list says, including deletions by a channel's
  retention sweep. Delete whatever you stored from those messages.
- Keep nothing older than the channel's `retention` (`max_age_s`, `max_count` on the channel
  record) allows.
- Store ids and counts, not text, when you can.
- Secrets come from `[config]` keys marked `secret = true`. Never put a secret in a
  `default`, in code, or in the log.
