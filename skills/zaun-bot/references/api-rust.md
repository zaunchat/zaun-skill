# Rust API cheatsheet (zaun-bot 0.8)

Every snippet here compiled against `zaun-bot` v0.8.0 and v0.9.1 and ran in `zbot dev`. For anything
not shown, read `docs/objects.md` (the Rust and TypeScript map side by side) or the rustdoc at
https://zaunchat.github.io/docs/reference/rust/zaun-bot.md. If a name is in neither, it does
not exist.

```rust
use zaun_bot::prelude::*;          // EventHandler, Context, Interaction, Create*, Message, Member, …
use zaun_bot::kv::Store;           // storage helper (feature "json" for save/load)
use zaun_bot::{Scheduler, custom_id, duration, mention};
use zaun_bot::raw::http;           // HTTP has no object wrapper
```

## Shape of a bot

```rust
#[derive(Default)]
pub struct MyBot { timers: Scheduler, api_base: Option<String> }

impl EventHandler for MyBot {
    fn start(&mut self, _: &Context, config: &Config) -> Result {      // every start
        self.api_base = config.get("api_base").map(str::to_owned);
        self.timers.restore()?;                                         // re-arm stored timers
        Ok(())
    }
    fn config_update(&mut self, ctx: &Context, config: &Config) -> Result {
        self.start(ctx, config)                                         // the owner changed a setting
    }
    fn ready(&mut self, ctx: &Context, ready: Ready) -> Result {
        ctx.log().info(format!("ready as {} in {}", ready.member_id, ready.community_id));
        Ok(())
    }
    fn commands(&mut self, _: &Config) -> Vec<CreateCommand> { vec![/* … */] }
    fn interaction_create(&mut self, ctx: &Context, i: Interaction) -> Result { Ok(()) }
}

export_bot!(MyBot);               // or export_bot!(App<MyBot>) with the Router below
```

- Every handler returns `Result`. Use `?` on every call. A `&str`/`String` error or
  `Error::user("…")` from an interaction handler is shown to the invoker, ephemerally. From
  other handlers, errors go to the bot's log (`zaun-host bot logs`).
- `&mut self` is safe: one handler runs at a time. It lasts only as long as the instance, so
  keep anything that must survive a restart in storage.
- `ctx.is_me(id)`, `ctx.mentions_me(&msg)`, `ctx.community()`, `ctx.channel(id)` (a handle for
  an id: `send`, `messages()`, `fetch`, …), `ctx.log().info/warn/error(..)`.

## Commands and options

```rust
fn commands(&mut self, _: &Config) -> Vec<CreateCommand> {
    vec![
        CreateCommand::new("poll", "Start a yes/no poll")
            .option(CreateCommandOption::string("question", "What to ask").required()),
        CreateCommand::new("weather", "Today's weather")
            .option(CreateCommandOption::string("city", "Which city").required().autocomplete()),
        CreateCommand::new("remind", "Reminders")
            .sub_command(
                CreateSubCommand::new("add", "Add a reminder")
                    .option(CreateCommandOption::string("what", "What").required())
                    .option(CreateCommandOption::integer("minutes", "In how many minutes")
                        .required().range(1.0, 1440.0)),
            )
            .sub_command(CreateSubCommand::new("list", "Your reminders")),
        CreateCommand::new("kick", "Kick a member")
            .option(CreateCommandOption::user("user", "Who").required())
            .needs(Permissions::KICK_MEMBERS),        // the host hides and enforces it
    ]
}
```

- Option kinds: `string`, `integer`, `number`, `boolean`, `user`, `channel`, `role`,
  `mentionable`, `attachment`. Modifiers: `.required()` (required options come first),
  `.range(min, max)`, `.min`/`.max`, `.int_choice(..)`, `.channel_types(..)`,
  `.autocomplete()`. Choices and autocomplete can't be used together.
- User and message context-menu commands: `CreateCommand::user(name)` and
  `CreateCommand::message(name)`, then `cmd.target_id()`.
- `.needs(P)` and `.owner_only()` restrict a command, and the host enforces them. The bot never
  sees the invoker's permissions, so don't check them by hand.
- The host checks option values (types, bounds, required) before the bot sees them.

Reading values: `cmd.name()`, `cmd.path()` (`"remind add"`), `cmd.option("what").string()?`,
`.integer()?`, `.number()?`, `.boolean()?`, `.member()?` (a `Member` object), `.role()?`,
`.channel()?`, `.attachment()?`. Append `.ok()` for an optional one. `cmd.get::<T>("name")`
returns `Option<T>`. `cmd.get::<std::time::Duration>("in")` parses text like `1h30m`.

```rust
fn interaction_create(&mut self, _: &Context, interaction: Interaction) -> Result {
    match interaction {
        Interaction::Autocomplete(a) => {                     // ≤ 25 choices, answer at once
            let typed = a.query().to_lowercase();
            a.respond(["Berlin", "Cairo", "Lagos", "Lima"].into_iter()
                .filter(|c| c.to_lowercase().starts_with(&typed))
                .map(|c| text_choice(c, c))
                .collect());
        }
        Interaction::Command(cmd) => match cmd.path().as_str() {
            "weather" => {
                let city = cmd.option("city").string()?;
                cmd.reply(CreateEmbed::new().title(format!("Weather in {city}")).field("Now", "24 °C", true))?;
            }
            "kick" => {
                cmd.option("user").member()?.kick(Some("asked by a moderator"))?;
                cmd.reply(CreateReply::new().content("Done.").ephemeral(true))?;
            }
            _ => {}
        },
        _ => {}
    }
    Ok(())
}
```

## Answering an interaction (within 3 s)

| Call | When |
|---|---|
| `cmd.reply(x)` | a message. `x` is a `&str`, `String`, `CreateEmbed` or `CreateReply`. Add `.ephemeral(true)` to show it only to the invoker |
| `cmd.defer()?` / `cmd.defer_ephemeral()?`, then `cmd.edit_reply(..)?` | work that may take longer than 3 s |
| `cmd.follow_up(..)?` | up to 10 more messages within 15 min |
| `click.update(..)?` / `click.defer_update()?` | replace the clicked message (components) |
| `cmd.show_modal(..)?` | open a form; it must be the **first** answer |
| `a.respond(choices)` | autocomplete |

```rust
"slow" => {
    cmd.defer_ephemeral()?;                         // "thinking…", in time
    let text = self.fetch_text("/slow")?;           // up to the HTTP timeout
    cmd.edit_reply(CreateReply::new().content(text))?;
}
```

## Buttons and state in custom ids

```rust
#[derive(serde::Serialize, serde::Deserialize, Default)]
struct Poll { question: String, yes: u32, no: u32, closed: bool }

fn polls() -> Store { Store::new("poll") }           // keys "poll:<id>"; needs storage_bytes

/// Custom ids carry the state a click brings back: "vote:<poll>:yes" (1-100 bytes).
fn render(id: &str, poll: &Poll) -> std::result::Result<CreateReply, Error> {
    let vote = |c: &str| custom_id::make("vote", &[id, c]).map_err(|e| Error::user(e.to_string()));
    Ok(CreateReply::new()
        .embed(CreateEmbed::new().title(&poll.question)
            .description(format!("{} yes · {} no", poll.yes, poll.no)))
        .row(CreateActionRow::buttons([
            CreateButton::success(vote("yes")?, "Yes"),
            CreateButton::danger(vote("no")?, "No"),
        ])))
}

// in interaction_create:
Interaction::Command(cmd) if cmd.name() == "poll" => {
    let poll = Poll { question: cmd.option("question").string()?.to_owned(), ..Poll::default() };
    polls().save(cmd.id(), &poll)?;                   // storage, not a field
    cmd.reply(render(cmd.id(), &poll)?)?;
}
Interaction::Button(click) => {
    let (name, mut args) = custom_id::split(click.custom_id());
    if name == "vote" {
        let id = args.next().ok_or("Broken button.")?;
        let choice = args.next().ok_or("Broken button.")?;
        let mut poll: Poll = polls().load(id)?.ok_or("This poll is gone.")?;
        if poll.closed { return Err("This poll is closed.".into()); }
        if choice == "yes" { poll.yes += 1 } else { poll.no += 1 }
        polls().save(id, &poll)?;
        click.update(render(id, &poll)?)?;            // replaces the whole message: re-send the buttons
    }
}
```

Buttons: `CreateButton::primary|secondary|success|danger(custom_id, label)`,
`CreateButton::link(url, label)` (`https://` only, and readers confirm before it opens),
`.emoji("👋")`, `.disabled(true)`. Each action row holds up to 5 buttons or 1 select, and a
message holds up to 5 rows.

## Selects and modals

```rust
"color" => {
    let menu = CreateSelectMenu::strings("color", &[("Red", "red"), ("Blue", "blue")]).placeholder("Pick one");
    cmd.reply(CreateReply::new().content("Colour?").row(CreateActionRow::select(menu)))?;
}
// …
Interaction::Select(pick) if pick.custom_id() == "color" => {
    let choice = pick.values().first().cloned().unwrap_or_default();
    pick.update(format!("You picked {choice}."))?;
}

"feedback" => cmd.show_modal(                          // first thing in the handler
    CreateModal::new("feedback", "Feedback")
        .input("Subject", CreateInputText::short("subject").length(1, 80))
        .input("Details", CreateInputText::paragraph("body").required(false)),
)?,
// …
Interaction::Modal(form) if form.custom_id() == "feedback" => {
    let subject = form.value("subject").unwrap_or_default();
    form.reply(CreateReply::new().content(format!("Thanks: {subject}")).ephemeral(true))?;
}
```

There are user, role, channel and mentionable selects too (`CreateSelectMenu::entities`), as
well as select menus inside modals (`.select(label, menu)`) and Components V2 layouts
(`Container`, `CreateReply::v2()`). See `docs/components.md`. A modal's submit comes back as a
new interaction, because a bot can't wait inside a handler.

## Messages and events

Events need `events = [...]` in the manifest (see `setup.md`).

```rust
fn message_create(&mut self, ctx: &Context, msg: Message) -> Result {
    if ctx.is_me(&msg.author_id) { return Ok(()); }   // never answer yourself
    if ctx.mentions_me(&msg) {                         // text arrives without message_content here
        msg.react("👋")?;                              // ADD_REACTIONS
        msg.reply(CreateMessage::new().content("You called?").mention_member(&msg.author_id))?;
    }
    Ok(())
}

fn member_add(&mut self, ctx: &Context, member: Member) -> Result {
    let welcomed = Store::new("welcomed");             // idempotent: a replayed join is ignored
    if welcomed.get_str(&member.member_id)?.is_some() { return Ok(()); }
    ctx.channel("WELCOME_CHANNEL_ID")
        .send(format!("Welcome, {}!", mention::member(&member.member_id)))?;
    welcomed.set_str(&member.member_id, "1")?;
    Ok(())
}
```

- `Message`: `content`, `author_id`, `channel_id`, `sequence` (its order in the channel),
  `mentions`, `attachments`, and `reply`, `edit`, `delete`, `react`, `unreact`, `pin`,
  `unpin`, `reactions()`, `channel()`.
- `Member`: `member_id`, `display_name`, `role_ids`, `bot_id` (`Some` for bots), and
  `roles().add/remove/has`, `kick`, `ban`, `timeout_for(d, reason)`, `remove_timeout`,
  `set_nickname`, `voice()`, `send` (a DM, needs `dms`).
- Community: `ctx.community().members().fetch(id)`, `.list()`, `.search(..)`;
  `.channels().fetch(id)`, `.create(..)`; `.roles().fetch(id)`, `.create(..)`; `.bans()`;
  `.invites()`.
- A message's text is "" unless the bot has `message_content`, is mentioned or replied to, or
  it is a DM.
- Mentions notify only when named: `.mention_member(id)`, `.mention_role(id)`. `<@id>` written
  in the text alone notifies nobody (`mention::member(id)` writes that text).

## Who wrote it: the member cache (zaun-bot 0.9 and newer)

From 0.9.0, the SDK has a built-in member cache, so a bot needs no cache of its own:

```rust
fn message_create(&mut self, ctx: &Context, msg: Message) -> Result {
    if ctx.is_me(&msg.author_id) || msg.author().is_bot() {
        return Ok(());                                   // never answer yourself or other bots
    }
    let name = ctx.members().display_name(&msg.author_id).unwrap_or_default();
    if msg.author().has_role("MOD_ROLE_ID") { /* … */ }
    Ok(())
}
```

- `ctx.members()` returns a `MemberCache` with `is_bot`, `display_name`, `has_role`,
  `permissions` (an estimate from roles), `get`/`summary` (no host call), `fetch` (cached
  while trusted), `forget`, `clear` and `configure(capacity, ttl_ms)` (defaults: 5,000 members
  and 10 minutes). `msg.author()` and `reaction.member()` return a `MemberRef` that answers
  the same questions.
- On zaun-host after 0.11.0 (zaun:bot 1.2), the host hands over each event's member, so these
  answers need no host call. On older hosts, a miss asks `community.get_member` once, which
  needs the `members` capability for a member the bot hasn't seen. A refusal counts as
  "a person".
- In native tests, that lookup shows up as a `community.get_member` call. To make the author a
  bot, queue a member with `bot_id: Some(..)` for it (`testing::answer`).
- **Pin 0.9.1 or newer, not 0.9.0.** In 0.9.0, `export_bot!` breaks native linking, so a
  bot's own `cargo test` fails. Details: `docs/members.md` and `CHANGELOG.md`.

## Router (one handler per route, with guards)

```rust
impl Framework for Mod {
    fn router() -> Router<Self> {
        Router::new()
            .command(
                CreateCommand::new("mute", "Time a member out")
                    .option(CreateCommandOption::user("user", "Who").required())
                    .option(CreateCommandOption::string("for", "How long, like 10m").required())
                    .needs(Permissions::TIMEOUT_MEMBERS),
                Self::mute,
            )
            .bot_needs(Permissions::TIMEOUT_MEMBERS)   // guards apply to the route just added
            .cooldown(std::time::Duration::from_secs(5))
            .command(CreateCommand::new("roll", "Roll a die"), |_, _, cmd: &CommandInteraction| {
                cmd.reply(format!("🎲 {}", Rng::new().range(1, 6)))?;
                Ok(())
            })
            // .on("tickets open", Self::open) for sub-commands; .component("vote", f); .modal("form", f)
    }
}

impl Mod {
    fn mute(&mut self, _: &Context, cmd: &CommandInteraction) -> Result {
        let member = cmd.option("user").member()?;
        let d = duration::parse_within(cmd.option("for").string()?,
            std::time::Duration::from_secs(60), std::time::Duration::from_secs(28 * 86_400))?;
        member.timeout_for(d, Some("muted by a moderator"))?;
        cmd.reply(CreateReply::new().content(format!("Muted for {}.", duration::describe(d, 2))).ephemeral(true))?;
        Ok(())
    }
}

export_bot!(App<Mod>);   // App also hands a message create/delete to the bot once (Seen)
```

Interactions that no route takes go to `interaction_create`. Component and modal routes get
the custom id's `Args` as a fourth argument.

## Storage, timers, HTTP

```rust
let s = Store::new("user");                  // keys "user:…"; needs storage_bytes
s.set_str("M1", "hello")?;  let v: Option<String> = s.get_str("M1")?;
let n = s.incr("count", 1)?;  let keys = s.keys()?;  s.delete("M1")?;
s.save("M1", &value)?;  let v: Option<T> = s.load("M1")?;         // feature "json"

// Timers that survive restarts (needs timers + storage_bytes):
self.timers.schedule(&format!("r:{}", cmd.id()), d, &payload)?;   // once
self.timers.repeat("hourly", std::time::Duration::from_secs(3600), "")?;
fn timer(&mut self, ctx: &Context, id: u64, tag: String) -> Result {
    if let Some(fired) = self.timers.fired(id, &tag)
        && let Some((channel, text)) = fired.payload.split_once('\n')
    {
        ctx.channel(channel).send(text)?;
    }
    Ok(())
}

// HTTP (needs network = ["api.example.org"]); there is no object wrapper:
let res = http::fetch(&http::Request {
    method: "GET".into(), url: format!("{base}/slow"), headers: vec![], body: None,
    timeout_ms: Some(2_000),
}).map_err(|e| Error::user(format!("The service did not answer ({e:?}).")))?;
let body = String::from_utf8_lossy(&res.body);
```

Atomic storage on zaun:bot 1.1 hosts: `zaun_bot::raw::storage::increment`, `compare_and_set`
and `set_expiring`. **`raw::*` calls are the real host imports, so they panic in native
`cargo test`.** Keep them out of code you unit-test, or put them behind a small trait.
`kv::Store` and the object methods are recorded by the fake host.

## Roles, moderation, voice, presence

```rust
fn reaction_add(&mut self, ctx: &Context, reaction: Reaction) -> Result {   // events = ["reactions"]
    if reaction.emoji == "✅" && !ctx.is_me(&reaction.member_id) {
        let member = ctx.community().members().fetch(&reaction.member_id)?;
        member.roles().add("ROLE_ID")?;                                     // MANAGE_ROLES, and rank
    }
    Ok(())
}

// Voice (capability voice): join the caller's channel and play an Ogg Opus URL.
let channel = cmd.member().voice().channel_id().ok_or("Join a voice channel first.")?;
cmd.defer()?;
Voice::join(&channel)?;
Voice::play_url("https://example.org/track.ogg", Some("A track"))?;
cmd.edit_reply(CreateReply::new().content("Playing."))?;

// Presence:
zaun_bot::presence::set(zaun_bot::presence::Status::Online, zaun_bot::presence::Activity::listening("/help"));
```

Voice also has `enqueue_url`, `skip`, `pause`, `resume`, `stop`, `leave`, `state()`, the
queue, seek and volume, and the `voice_event` handler. See `docs/voice-and-music.md` and
`examples/rust/music`. A host needs TURN (or `voice_direct`) for bots to join voice.

## Low level

`zaun_bot::raw::{messages, community, roles, storage, http, timers, log, voice, …}` are the WIT
calls, one module per interface. The records they use are in `zaun_bot::types`. Use them only
for what the objects don't cover.
