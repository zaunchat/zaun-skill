# zaun-skill

An [Agent Skill](https://agentskills.io) that teaches AI coding agents (Claude Code, Codex,
Cursor, Gemini CLI, GitHub Copilot, OpenCode and others) to **build, test, run and publish
Zaun bots**.

A [Zaun](https://zaunchat.github.io/docs/) bot is a small, signed WebAssembly component that
runs inside a community's own `zaun-host`, in a sandbox, with only the permissions its owner
granted. It is written in Rust (the `zaun-bot` crate) or TypeScript (`@zaun/bot`), and built,
packed and signed with the `zbot` CLI.

With the skill installed, an agent:

- sets up a bot project correctly (`zbot new`, toolchain, a manifest that asks for the least);
- writes the 0.8 object-style API, and looks names up in the docs instead of guessing;
- makes handlers idempotent across host restarts, respects rate limits and the 3-second rule;
- unit-tests against the SDK's fake host, runs the bot end to end in `zbot dev` (scripted, no
  terminal needed), and installs it on a local `zaun-host`;
- packs, signs and submits it to a Zaun bot registry, without putting the publisher key at
  risk.

Checked against zaun-bot 0.8.0 and 0.9.1 (zbot 0.8.0 and 0.9.0), zaun-host 0.11.0 and zreg 0.1.4.

## What's inside

```
skills/zaun-bot/
  SKILL.md                     when to use it, the golden path, hard rules
  references/
    docs.md                    where the docs live (llms.txt, per-page Markdown, API refs)
    setup.md                   toolchain, Rust or TypeScript, zaun-bot.toml
    api-rust.md                Rust cheatsheet (every snippet compiled and run)
    api-typescript.md          TypeScript cheatsheet (typechecked and run)
    reliability.md             replays, idempotence, rate limits, errors, timing
    testing.md                 fake host, zbot dev, a real local zaun-host
    publishing.md              keys, zbot release/submit, registries, zreg
    troubleshooting.md         error messages and fixes
    checklist.md               before you call a bot done
  scripts/
    check-env.sh               what is missing from the toolchain
    install-tools.sh           zbot, zaun-host, zreg release binaries, SHA-256 checked
    dev-session.sh             run a bot in zbot dev without a terminal, print the transcript
.claude-plugin/                Claude Code plugin and marketplace manifests
```

Agents load `SKILL.md` when a task matches and open a reference only when they need it.

## Install

### Claude Code

As a plugin, from this repository's marketplace:

```
/plugin marketplace add zaunchat/zaun-skill
/plugin install zaun-bot@zaun
```

From a shell, the same commands are `claude plugin marketplace add zaunchat/zaun-skill`
and `claude plugin install zaun-bot@zaun` (add `--scope project` to share the plugin with a
repository's collaborators). The skill then shows up as `/zaun-bot:zaun-bot`, and Claude also
uses it on its own when a task is about Zaun bots.

Or copy the skill folder, with no plugin:

```sh
git clone --depth 1 https://github.com/zaunchat/zaun-skill /tmp/zaun-skill
mkdir -p ~/.claude/skills && cp -r /tmp/zaun-skill/skills/zaun-bot ~/.claude/skills/   # for you
# or, for one project:  mkdir -p .claude/skills && cp -r /tmp/zaun-skill/skills/zaun-bot .claude/skills/
```

### Any agent, with the `skills` installer

[`skills`](https://github.com/vercel-labs/skills) installs into the right folder for each agent
(Claude Code, Codex, Cursor, Gemini CLI, GitHub Copilot, OpenCode, Windsurf and many more):

```sh
npx skills add zaunchat/zaun-skill                    # asks which agents, project or global
npx skills add zaunchat/zaun-skill -g -a codex -y     # one agent, for your user, no prompts
```

### Codex

Codex reads skills from `.agents/skills/` in a repository and `~/.agents/skills/` for your
user. Either ask its built-in installer in a Codex session:

```
$skill-installer install https://github.com/zaunchat/zaun-skill/tree/main/skills/zaun-bot
```

or copy the folder:

```sh
mkdir -p ~/.agents/skills && cp -r /tmp/zaun-skill/skills/zaun-bot ~/.agents/skills/
```

Then use `$zaun-bot`, or let Codex pick it up from the task.

### Gemini CLI

```sh
gemini skills install https://github.com/zaunchat/zaun-skill --path skills/zaun-bot
```

### Cursor, GitHub Copilot, OpenCode

These read the same folder format. Copy `skills/zaun-bot` to the project's `.agents/skills/`.
Cursor also reads `.cursor/skills/`, Copilot `.github/skills/`, and OpenCode
`.opencode/skills/`, and all three read `.claude/skills/`. You can also use `npx skills add`
(above).

### Agents without skills support

Add this to the project's `AGENTS.md` (or the agent's rules file), so the agent fetches the
skill when it needs it:

```markdown
## Zaun bots
When working on a Zaun bot (zaun-bot.toml, zbot, zaun_bot / @zaun/bot), first read
https://raw.githubusercontent.com/zaunchat/zaun-skill/main/skills/zaun-bot/SKILL.md and follow
it; fetch the references it links (same folder, references/*.md) as needed. Look APIs up in
https://zaunchat.github.io/docs/llms.txt instead of guessing.
```

Or paste that raw `SKILL.md` URL into the chat.

## Update

| Installed with | Update with |
|---|---|
| Claude Code plugin | `claude plugin update zaun-bot@zaun`, or `/plugin` → Marketplaces → update (auto-update is off for third-party marketplaces until you turn it on there); then `/reload-plugins` |
| `npx skills` | `npx skills update` (`npx skills check` lists what changed) |
| Codex `$skill-installer`, Gemini CLI, or a copy | install again over the old folder, or `git pull` in a clone you copied or linked from |

## Contributing

Keep the skill accurate. Run every command and compile every snippet you add against the
released tools, then note the versions at the top of `SKILL.md`. Keep `SKILL.md` short and put
details in `references/`. When the docs already explain something, link to them rather than
copying them.

Check the plugin manifests with `claude plugin validate .`.

## Licence

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option, like
the zaun-bot SDKs.
