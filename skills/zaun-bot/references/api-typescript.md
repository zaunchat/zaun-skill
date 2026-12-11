# TypeScript API cheatsheet (@zaun/bot 0.8)

Every snippet here typechecked against `@zaun/bot` 0.8.0 and 0.9.1, built with `zbot build`, and ran in
`zbot dev`. First read the npm note in `setup.md`. The API reference is at
https://zaunchat.github.io/docs/reference/js/zaun-bot/readme.md, and `docs/objects.md` in
zaun-bot maps every object and event.

## Rules that differ from other JavaScript bot libraries

- **No `login`, no token.** The host starts the bot. The entry file ends with
  `export default client;`.
- **Every host call is synchronous.** Methods return a `Promise` so that `await` works, but
  the call has already run when the method returns. A refusal rejects with `ZaunAPIError`
  (`code`, `detail`, `retryAfterMs`, `method`). Await calls or `.catch` them.
- **`setTimeout`/`setInterval` never fire.** Use `client.timers` or `Scheduler`, and the
  `timer` event.
- **No collectors or `awaitModalSubmit`.** A modal submit or a click arrives as a new
  interaction. Route it by `customId`.
- **An autocomplete handler calls `respond` before it waits on anything that is not a host
  call.**
- `throw new UserError('…')` shows its text to the invoker, ephemerally. Anything else shows
  "Something went wrong." and goes to the log.
- One community per bot: `client.community` (also `client.guild`).
- Sent messages are partial (`partial: true`). `send`/`reply` return only what the bot sent.

## A bot

```ts
import {
  ActionRowBuilder, ButtonBuilder, ButtonStyle, Client, EmbedBuilder, ModalBuilder, PermissionFlagsBits,
  Scheduler, SlashCommandBuilder, StringSelectMenuBuilder, Store, TextInputBuilder, TextInputStyle, UserError,
  makeCustomId, splitCustomId, userMention,
} from '@zaun/bot';

interface Poll { question: string; yes: number; no: number }

const client = new Client();
const polls = new Store('poll');            // keys "poll:…" in the bot's storage (storage_bytes)
const welcomed = new Store('welcomed');
const timers = new Scheduler();             // timers kept in storage (timers + storage_bytes)

client.on('init', () => { timers.restore(); });          // every start: re-arm stored timers
client.on('ready', (c) => c.log.info(`up as ${c.user?.id}`));

export default client;
```

## Commands, buttons, state in custom ids

```ts
client.commands.add(
  new SlashCommandBuilder().setName('poll').setDescription('Start a yes/no poll')
    .addStringOption((o) => o.setName('question').setDescription('What to ask').setRequired(true).setMaxLength(80)),
  async (interaction) => {
    const poll: Poll = { question: interaction.options.getString('question', true), yes: 0, no: 0 };
    polls.set(interaction.id, poll);
    await interaction.reply(render(interaction.id, poll));
  },
  { cooldown: 10_000 },                                   // guards: cooldown, botNeeds, roles, check
);

function render(id: string, poll: Poll) {
  return {
    embeds: [new EmbedBuilder().setTitle(poll.question).setDescription(`${poll.yes} yes · ${poll.no} no`)],
    components: [new ActionRowBuilder().addComponents(
      new ButtonBuilder().setCustomId(makeCustomId('vote', id, 'yes')).setLabel('Yes').setStyle(ButtonStyle.Success),
      new ButtonBuilder().setCustomId(makeCustomId('vote', id, 'no')).setLabel('No').setStyle(ButtonStyle.Danger),
    )],
  };
}

client.components.add('vote:', async (interaction) => {    // 'vote:' matches every 'vote:…' id
  const [id = '', choice] = splitCustomId(interaction.customId).args;
  const poll = polls.get<Poll>(id);
  if (!poll) throw new UserError('This poll is gone.');
  if (choice === 'yes') poll.yes++; else poll.no++;
  polls.set(id, poll);
  await interaction.update(render(id, poll));             // replaces the whole message
});
```

Sub-commands: `client.commands.add(def).subcommand('tickets open', handler, guards)`. The
longest path wins. Options: `addStringOption`, `addIntegerOption`, `addNumberOption`,
`addBooleanOption`, `addUserOption`, `addChannelOption`, `addRoleOption`,
`addMentionableOption`, `addAttachmentOption`. Read them with
`interaction.options.getString('x', true)`, `getInteger`, `getMember`, `getChannel`,
`getRole`, `getAttachment`, `getSubcommand`, `getFocused`.

## Autocomplete, selects, modals, restricted commands

```ts
const CITIES = ['Berlin', 'Cairo', 'Lagos', 'Lima'];
client.commands.add(
  new SlashCommandBuilder().setName('weather').setDescription("Today's weather")
    .addStringOption((o) => o.setName('city').setDescription('Which city').setRequired(true).setAutocomplete(true)),
  async (interaction) => {
    const city = interaction.options.getString('city', true);
    await interaction.reply({ embeds: [new EmbedBuilder().setTitle(`Weather in ${city}`).addFields({ name: 'Now', value: '24 °C', inline: true })] });
  },
  {
    autocomplete: (interaction) => {
      const typed = interaction.options.getFocused().toLowerCase();
      interaction.respond(CITIES.filter((c) => c.toLowerCase().startsWith(typed)).map((c) => ({ name: c, value: c })));
    },
  },
);

client.commands.add(new SlashCommandBuilder().setName('color').setDescription('Pick a colour'), (interaction) =>
  interaction.reply({
    content: 'Colour?',
    components: [new ActionRowBuilder().addComponents(
      new StringSelectMenuBuilder().setCustomId('color').setPlaceholder('Pick one')
        .addOptions({ label: 'Red', value: 'red' }, { label: 'Blue', value: 'blue' }),
    )],
  }));
client.components.add('color', (interaction) =>
  interaction.isStringSelectMenu() ? interaction.update({ content: `You picked ${interaction.values[0]}.`, components: [] }) : undefined);

// Show a modal first thing: after the host's 2.5 s auto-defer, a modal is refused.
client.commands.add(new SlashCommandBuilder().setName('feedback').setDescription('Send feedback'), (interaction) =>
  interaction.showModal(new ModalBuilder().setCustomId('feedback').setTitle('Feedback')
    .addTextInput('Subject', new TextInputBuilder().setCustomId('subject').setStyle(TextInputStyle.Short).setMaxLength(80))));
client.modals.add('feedback', (interaction) =>
  interaction.reply({ content: `Thanks: ${interaction.fields.getTextInputValue('subject')}`, ephemeral: true }));

client.commands.add(
  new SlashCommandBuilder().setName('kick').setDescription('Kick a member')
    .addUserOption((o) => o.setName('user').setDescription('Who').setRequired(true))
    .setDefaultMemberPermissions(PermissionFlagsBits.KickMembers),   // the host hides and enforces it
  async (interaction) => {
    await interaction.options.getMember('user')?.kick('asked by a moderator');
    await interaction.reply({ content: 'Done.', ephemeral: true });
  },
  { botNeeds: PermissionFlagsBits.KickMembers },                     // checks the bot's own permissions
);
```

To answer slow work, call `await interaction.deferReply({ ephemeral: true })` first, then
`await interaction.editReply('…')`. `followUp` sends up to 10 more messages within 15 minutes.

## Timers and events

```ts
client.commands.add(
  new SlashCommandBuilder().setName('remind').setDescription('Remind me')
    .addIntegerOption((o) => o.setName('minutes').setDescription('In how many minutes').setRequired(true).setMinValue(1).setMaxValue(1440))
    .addStringOption((o) => o.setName('what').setDescription('What').setRequired(true)),
  async (interaction) => {
    const minutes = interaction.options.getInteger('minutes', true);
    timers.schedule(`r:${interaction.id}`, minutes * 60_000, { channel: interaction.channelId, text: interaction.options.getString('what', true) });
    await interaction.reply({ content: 'Noted.', ephemeral: true });
  },
);
client.on('timer', async (event) => {
  const fired = timers.fired<{ channel: string; text: string }>(event);
  const channel = fired && (await client.channels.fetch(fired.payload.channel));
  if (fired && channel?.isTextBased()) await channel.send(fired.payload.text);
});

// Needs events = ["members"] and [capabilities] members = true.
client.on('guildMemberAdd', async (member) => {
  if (welcomed.get(member.id)) return;                    // handed over again: welcome once
  const channel = client.community.systemChannel;
  if (!channel?.isTextBased()) return;
  await channel.send({ content: `Welcome, ${userMention(member.id)}!`, allowedMentions: { users: [member.id] } });
  welcomed.set(member.id, true);
});
```

Event names (`messageCreate`, `messageUpdate`, `messageDelete`, `messageReactionAdd`,
`guildMemberAdd`, `guildMemberUpdate`, `guildMemberRemove`, `channelCreate`, `roleCreate`,
`voiceStateUpdate`, `presenceUpdate`, `dmCreate`, `interactionCreate`, `timer`, …) and the
manifest group each needs are in `docs/objects.md` under "Events".

## Who wrote it: the member cache (@zaun/bot 0.9 and newer)

```ts
client.on('messageCreate', (message) => {
  if (message.author.bot) return;                          // right even for members never seen
  const members = client.community.members;
  if (members.hasRole(message.author.id, MOD_ROLE)) { /* … */ }
  const name = members.displayName(message.author.id);   // null when unknown
});
```

Also: `isBot(id)`, `permissionsOf(id)`, `summary(id)`, `forget(id)`, and
`members.fetch(id, { force: true })` to skip the cache. Set the limits with
`new Client({ cache: { members: 20_000, memberTtl: 60_000 } })`. Before 0.9,
`message.author.bot` was `false` for a member the bot had not seen. See `docs/members.md`.

## Storage and HTTP

```ts
const res = client.http.fetch('https://api.example.org/now', { timeoutMs: 2_000 });   // network = ["api.example.org"]
const data = res.json<{ temp?: number }>();               // HttpError (kind 'not-granted', 'timeout', …) when refused
client.storage.increment('uses');                         // bigint; zaun:bot 1.1 hosts
client.storage.updateJSON<number>('score:M1', (v) => (v ?? 0) + 5);   // compare-and-set, retried
client.storage.setExpiring('cooldown:M1', new Uint8Array(), 30_000);
client.timers.after(60_000, 'tick');                      // a plain timer: lost on restart
```

`client.http.stream(url)` reads a body in pieces (server-sent events, NDJSON). There are no
WebSockets.

## Testing TypeScript logic

`@zaun/bot` imports the host's `zaun:bot/*` modules, which Node cannot load on its own
(`ERR_UNSUPPORTED_ESM_URL_SCHEME`). Two ways around it:

1. Keep pure logic (parsing, scoring, rendering data) in modules that import no runtime
   value from `@zaun/bot` (type imports are fine), and test them with `node --test`.
2. Borrow the SDK's own test harness from the same tag. Copy `sdk/js/test/hooks.mjs` and
   `sdk/js/test/mocks/` into your `test/` folder. They map `zaun:bot/*` to recording mocks.
   Then use `MemoryStorage` for `Store`, and `host.reset()`, `host.answer(fn, value)` and
   `host.calls` to fake the host:

   ```ts
   // test/tally.test.ts      run: node --import ./test/hooks.mjs --test test/*.test.ts
   import { test } from 'node:test';
   import assert from 'node:assert/strict';
   import { MemoryStorage, Store } from '@zaun/bot';
   import { host } from './mocks/host.mjs';
   import { vote } from '../src/tally.ts';

   test('a vote is counted and stored', () => {
     const polls = new Store('poll', new MemoryStorage());
     polls.set('P1', { question: 'Lunch?', yes: 0, no: 0 });
     assert.deepEqual(vote(polls, 'P1', 'yes'), { question: 'Lunch?', yes: 1, no: 0 });
   });

   test('host calls are recorded', () => {
     host.reset();
     new Store('poll').set('P2', { question: 'Tea?', yes: 0, no: 0 });
     assert.equal(host.calls[0].fn, 'storage.set');
   });
   ```

   Node 22.18 and newer, and Node 24, run `.ts` files directly.

For whole flows (commands, buttons, modals), use `zbot dev` (see `testing.md`).
