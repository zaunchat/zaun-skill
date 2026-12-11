# Packaging, signing and publishing

The authoritative guides are `docs/publishing.md` and `docs/zbot-cli.md` in zaun-bot, and
`CONTRIBUTING.md` of the registry you submit to. Read them at the version you use. This page
is the short path and the parts that hurt when they go wrong.

## Three ways a bot reaches a community

| Way | For | How |
|---|---|---|
| A file, installed directly | your own host, private bots, testing | `zaun-host bot install --community ID ./bot.zbot`, or the owner uploads it from the community's bot settings (needs `[bots] allow_remote_install = true`) |
| The community registry (`zaunchat/community-bots`) | sharing with everyone | `zbot release`, a GitHub release, `zbot submit`, two pull requests (below) |
| Your own registry (`zreg`) | a team's bots, or hosts with no internet | see "Running your own registry" |

The official registry (`zaunchat/official-bots`) is for the Zaun project's own bots only.
Hosts ship with both registries' keys built in. Installing by name looks like
`zaun-host bot install --community ID io.github.alice.weather`.

## Keys: the one thing you can't undo

```sh
zbot keygen        # once → ~/.config/zbot/publisher.key (mode 0600) and publisher.key.pub
```

- The key id it prints is your **publisher id**. One key can sign all your bots.
- **Hosts pin the key that signed a bot's first install.** Every update must be signed by the
  same key. A lost key means you can never update that bot: every host must reinstall a
  newly signed one. A changed key is treated as a new bot.
- Back up `publisher.key` offline (a password manager, an encrypted drive) right after
  `keygen`.
- **Never commit, print, paste or upload the secret key.** `zbot` refuses a key file that
  others can read, and never prints it. In CI, store the whole file as the secret
  `ZBOT_SIGNING_KEY`.
- The key is looked up in this order: `--key PATH`, then `ZBOT_SIGNING_KEY`, then
  `$XDG_CONFIG_HOME/zbot/publisher.key`.
- `zbot keygen` never overwrites a key. To keep a second key, use `-o PATH`.
- **Don't rotate keys casually.** Rotate only when the key leaked or was lost. Then follow
  "Changing or losing your key" in `docs/publishing.md`: a pull request to your publisher file
  (new key `active`, old key `retired` or `revoked`), then a release with the
  `key-transition` label. Report a leak privately to the registry first.
- An agent must not create, move or delete the user's real publisher key without asking. To
  try things out, use a throwaway key: `XDG_CONFIG_HOME=$(mktemp -d) zbot keygen`.

## Package and check

```sh
zbot build
zbot check                     # manifest vs the host's rules, and the world
zbot pack                      # signed <app_id>-<version>.zbot   (--unsigned: development only)
zbot verify <file>.zbot        # every check a registry runs on the file
zbot inspect <file>.zbot       # what an owner will be asked to grant, in plain words
```

- Read `zbot inspect` as if you were the owner. Every line should be something the bot really
  needs.
- `pack` writes the oldest `zaun:bot` world that has every call the bot uses (for example
  `zaun:bot/bot@1.0.0 (minimum host world; built for zaun:bot/bot@1.1.0)`). Hosts older than
  that world refuse the package.
- An unsigned package loads only on hosts with `allow_unsigned = true`, and every registry
  refuses it.
- `pack` honours `SOURCE_DATE_EPOCH`, for reproducible packages.

## Release to the community registry

Prerequisites: a public GitHub repository with the bot's source, `gh`, an `app_id` under
`io.github.<your login>` (or your own domain), and a SemVer `version`.

```sh
# 1. Release a pushed commit: pack, sign and verify into dist/
git push
zbot release --source-repo OWNER/REPO --source-rev "$(git rev-parse HEAD)" \
  --repo-id "$(gh api repos/OWNER/REPO --jq .id)"
# → dist/<app_id>-<version>.zbot and dist/<app_id>-<version>.release.toml

# 2. A GitHub release, tagged v<version>, holding both files
git tag v0.1.0 && git push origin v0.1.0
gh release create v0.1.0 dist/<app_id>-0.1.0.zbot dist/<app_id>-0.1.0.release.toml \
  --verify-tag --title v0.1.0 --notes "Signed Zaun bot package."

# 3. In your fork of zaunchat/community-bots (gh repo fork zaunchat/community-bots --clone)
curl -fsSL -o ../catalog.json     https://zaunchat.github.io/official-bots/catalog.json
curl -fsSL -o ../catalog.json.sig https://zaunchat.github.io/official-bots/catalog.json.sig
zbot submit --registry . --package <path>/<app_id>-0.1.0.zbot \
  --url https://github.com/OWNER/REPO/releases/download/v0.1.0/<app_id>-0.1.0.zbot \
  --publisher <handle> --github-login <login> --github-id "$(gh api users/<login> --jq .id)"
#    (--github-login/--github-id only the first time)
# Fill in every TODO(zbot) line in bots/<app_id>/listing.toml and README.md (summary,
# 1-3 categories, an SPDX licence, why each permission), delete the marks, run submit again.
zreg validate --repo . --official ../catalog.json      # optional: adds the README rules
```

4. **Open the pull requests.** A new publisher opens two: first one with only
   `publishers/<handle>.toml`, then, after it merges, one with `bots/<app_id>/`. A key can't
   sign a release in the pull request that adds it. `zbot submit` prints the exact Git
   commands. Use one bot per pull request. Never touch `.github/`, `registry.toml`,
   `advisories/` or `collections/`, and never commit a key file.
5. **Review.** CI downloads and re-checks the package, and a maintainer reviews it. Labels
   such as `expands-permissions` and `new-publisher` mark changes that get a closer look.
   After the merge, the registry re-hosts the package and signs a new catalog. Hosts download
   the registry's copy.

Rules:

- **Never replace or delete a release file after you submit it**, because the digest is
  pinned. Turn on immutable releases in the repository settings.
- A version is released once. `zbot release` refuses to overwrite a file in `dist/`, and the
  same version with another file is `E-VERSION-ORDER`.
- A version is a prerelease exactly when it has a pre-release part (`1.0.0-beta.1`).
- In GitHub Actions, the reusable workflow `zaunchat/zaun-registry/.github/workflows/build-bot.yml`
  builds, signs (from the `ZBOT_SIGNING_KEY` secret in a `zbot-release` environment), attests
  and releases on `v*` tags. Pin it by commit SHA, with `zbot-version` and `zbot-sha256`
  inputs (see `docs/publishing.md`, step 5). It can't build TypeScript bots while `@zaun/bot`
  is not on npm.

## Updates

- Raise `version`, then release, upload, `zbot submit` (without `--github-*`) and open one pull
  request. The official catalog must be less than about a month old, so download it again
  when it is older.
- Sign with the same key.
- An update that asks for more permissions, capabilities or network hosts is not applied by
  itself. Hosts keep the old version (`pending_approval`) until the owner grants the new
  request. Keep requests stable, and explain any new one in the listing's `[why]`.
- To withdraw a version, set `yanked = "reason"` on its row in `bots/<app_id>/releases.toml`
  in a pull request. A yank can't be undone, and it doesn't uninstall the version anywhere.
  Report security problems privately to the registry.

## Running your own registry (`zreg`)

Read `spec/private-registries.md` in zaunchat/zaun-registry before you start. The outline:

```sh
zreg keygen keys/acme-registry.key                     # the registry key; its id is the registry id
zreg init acme-bots --profile private --name "Acme Bots" \
  --url https://acme.github.io/acme-bots --key keys/acme-registry.key.pub --source-owner acme
# publishers: zbot release + zbot submit --registry acme-bots …   (as above)
zreg validate --repo acme-bots
zreg build --repo acme-bots --packages packages --first-build --out site
zreg sign --key keys/acme-registry.key site/catalog.json
zreg verify --key keys/acme-registry.key.pub --histories site/catalog.json
# later builds: --previous <last site or its URL> instead of --first-build
```

Publish `site/` (GitHub Pages through the generated `publish.yml`, any static host, or a
directory). Then add the registry to each host:

```toml
[[bots.registry]]
name = "acme"
url = "https://acme.github.io/acme-bots/catalog.json"
key = "<the key line of acme-registry.key.pub>"
# mirror_dir = "/srv/acme-registry"   # read from disk (hosts without internet)
```

The same key rules apply, and more strictly: losing or changing the registry key changes the
registry id, and every host and app must be told the new key. A private registry never shows
the Official or Community mark, and it can't use the `chat.zaun` or `org.zaun` namespaces.
