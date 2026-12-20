# Claude Code Statusline

![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)
![Shell](https://img.shields.io/badge/shell-bash%204.0%2B-121011.svg?logo=gnu-bash&logoColor=white)
![For](https://img.shields.io/badge/for-Claude%20Code-d97757.svg)

A customizable, informative status bar for the [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI. Pure Bash + `jq` — no daemons, no dependencies beyond what you already have.

*Magyar verzio lentebb / [Hungarian version below](#claude-code-statusline-magyar)*

![Claude Code statusline, full profile](screenshots/statusline-full.png)

**Single line** (default):

```
🤖 Fable 5.1 🧠 xhigh │ $0.51 │ [████░░░░░░░░░░░░░░░░] 24% (240k/1000k) │ ⏱ 6m51s │ 📡 5 │ ♻️ 91% ↻47m │ 📊 5h:13% ↻28m 7d:25% ↻2d23h │ +12/-3 │ 🌿 main │ 📁 my-project
```

**Two lines** (`STATUSLINE_LAYOUT=2`) — identity on top, metrics below:

```
🤖 Fable 5.1 🧠 xhigh │ 🌿 main │ 📁 my-project
$0.51 │ [████░░░░░░░░░░░░░░░░] 24% (240k/1000k) │ ⏱ 6m51s │ 📡 5 │ ♻️ 91% ↻47m │ 📊 5h:13% ↻28m │ +12/-3
```

## Table of contents

- [Screenshots](#screenshots)
- [What it shows](#what-it-shows)
- [Colors](#colors)
- [Profiles](#profiles)
- [Layout](#layout)
- [Segment visibility matrix](#segment-visibility-matrix)
- [Requirements](#requirements)
- [Installation](#installation)
- [Configuration](#configuration)
- [Features](#features)
- [How it works (architecture)](#how-it-works-architecture)
- [Icons & Logic](#icons--logic)
- [Customization](#customization)
- [Development & Contributing](#development--contributing)
- [FAQ](#faq)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)
- [Changelog](#changelog)
- [License](#license)

## Screenshots

All shots below are the real script output, rendered from the same sample
stdin JSON — nothing is mocked up by hand.

> The screenshots were taken with v0.6.0: the permission mode, PR badge and Claude
> Code version they show were removed in 0.7.0.

**Quota** — the `📊` percentages are the share **used**, and the dim `↻` says
when each window rolls over. Below 5% left (95%+ used) the value turns blinking
bold red, which a still image can only hint at with a glow.

![Rate limit usage with reset countdown](screenshots/quota.png)

**Feature profiles** — the same session in `minimal`, `standard` and `full`
(default). Each step up adds segments: token detail and API count, then the
prompt cache and rate limits.

![Profiles: minimal, standard, full](screenshots/profiles.png)

**Two-line layout** (`STATUSLINE_LAYOUT=2`) — identity (model, effort,
branch, folder) on the first row, metrics (cost, context,
duration, API calls, cache, rate limits) on the second.

![Two-line layout](screenshots/statusline-two-line.png)

**Model tiers, modes and warnings** — from top to bottom: Fable 5.1 in gold
with `🧠 max` effort and plan mode; Opus 5 with `⚡FAST`, accept-edits and a
cold prompt cache; Sonnet 5 past 200k on a 1M window (cyan `📚 long-ctx`) with
an 83% five-hour rate limit in red; Haiku 4.5 at the real 200k ceiling (red
`⚠️ 200k+`) in bypass-permissions mode inside a worktree.

![Model tiers, permission modes and warning badges](screenshots/states.png)

## What it shows

| Indicator | Description |
|-----------|-------------|
| 🤖 Model | Current model, colored by tier — Fable/Mythos gold, Opus magenta, Sonnet blue, Haiku green (Fable 5.1, Opus 5, Sonnet 5, etc.) |
| ⚡FAST | Fast mode active — shown only when `/fast` is on (Opus 5 / Opus 4.8) |
| 🧠 xhigh | Reasoning effort level (`low` … `max`, follows `/effort`) — `max` red, `xhigh` magenta, `low`/`medium` dim |
| 🎨 style | Output style (when not default) |
| 🤝 agent | Active subagent name |
| 📛 name | Custom session name (set via `--name` / `/rename`) |
| ⚠️ 200k+ / 📚 long-ctx | Token threshold crossed: red `⚠️ 200k+` on 200k models like Haiku 4.5 (at the ceiling), cyan `📚 long-ctx` on 1M-context models — Fable 5.1/5, Opus 5/4.x, Sonnet 5/4.6 (informational) |
| $X.XX | Session cost (API users: actual cost, Pro/Max: $0.00) |
| [████░░] X% | Context usage relative to the auto-compact window, with color-coded progress bar |
| (Xk/1000k) | Tokens in context / full context window |
| ⏱ Xm | Session duration |
| 📡 N | API requests of the main conversation since the session was started or resumed |
| ♻️ X% ↻47m | Prompt-cache hit ratio — green ≥80%, yellow ≥50%, red below, with a dim countdown to the TTL expiry; dim `♻️ cold` when the cache has expired |
| 📊 5h:X% ↻28m 7d:Y% | Claude.ai Pro/Max rate limit **used** share — yellow at ≥60%, red at ≥80%, **blinking red at ≥95%** (under 5% of the quota left) — with a dim `↻` countdown to the window reset |
| +X/-Y | Lines added/removed |
| 🌿 branch | Current git branch (* = uncommitted changes) |
| 📁 folder | Current project folder |
| 🌳 worktree | Active git worktree name — replaces 📁 when both names are the same |

## Colors

### Context window colors

The progress bar changes color with usage:

- 🟢 Green: < 50% used
- 🟡 Yellow: 50–75% used
- 🔴 Red: > 75% used

### Model tier colors

The 🤖 model name is colored by tier so you can tell at a glance which model (and price point) you're on:

- 🟡 Gold (bold): **Fable / Mythos** — frontier tier (e.g. Fable 5.1, Mythos 5.1, Fable 5)
- 🟣 Magenta (bold): **Opus** — premium tier (e.g. Opus 5, Opus 4.8)
- 🔵 Blue: **Sonnet**
- 🟢 Green: **Haiku**

Matching is case-insensitive on the tier word in `model.display_name`, with `model.id` (e.g. `claude-fable-5-1`) as fallback — so new versions and renamed display names are colored automatically with no code change.

### Effort level colors

The 🧠 effort badge (from `effort.level`) is colored by how much the model will spend on reasoning:

- 🔴 Red (bold): **max**
- 🟣 Magenta (bold): **xhigh** — the default in Claude Code for coding / agentic work
- ⚪ Plain: **high**
- ⚫ Dim: **medium** / **low**

On Fable and Mythos thinking is always on, so effort is the only tuning knob — the badge is where you see a `/effort` change take hold. The badge is absent on models that don't support the effort parameter.

## Profiles

The `STATUSLINE_PROFILE` env var controls how much is shown. Default is `full`.

| Profile | Includes |
|---------|----------|
| `minimal` | Base fields + effort (single line by design) |
| `standard` | + fast mode, output style, agent, session name, API count, lines |
| `full` (default) | + rate limits, prompt cache, worktree, 200k+ / long-ctx |

Set it in `~/.claude/settings.json`:

```json
{ "statusLine": { "type": "command", "command": "STATUSLINE_PROFILE=standard ~/.claude/statusline.sh" } }
```

## Layout

The `STATUSLINE_LAYOUT` env var controls line count:

- `1` (default) — single line
- `2` — two lines. **Row 1** (identity): model, fast mode, effort, output style, agent, session name, git branch, project folder, worktree. **Row 2** (metrics): cost, context bar + tokens, duration, API count, prompt cache, rate limits, 200k+ / long-ctx, lines changed.

Recommended with the `full` profile to avoid horizontal wrapping on narrow terminals. The `minimal` profile ignores this setting and stays one line by design.

```json
{ "statusLine": { "type": "command", "command": "STATUSLINE_LAYOUT=2 ~/.claude/statusline.sh" } }
```

Combine with a profile if you want both:

```json
{ "statusLine": { "type": "command", "command": "STATUSLINE_LAYOUT=2 STATUSLINE_PROFILE=standard ~/.claude/statusline.sh" } }
```

## Segment visibility matrix

Which segments appear in each profile. Segments also self-hide when their data is absent (e.g. `🌳 worktree` only shows inside a worktree session, `📊 rate limits` only for Pro/Max).

| Segment | `minimal` | `standard` | `full` |
|---------|:---------:|:----------:|:------:|
| 🤖 model (tier-colored) | ✅ | ✅ | ✅ |
| ⚡FAST fast mode | ➖ | ✅ | ✅ |
| 🧠 effort level | ✅ | ✅ | ✅ |
| 🎨 output style | ➖ | ✅ | ✅ |
| 🤝 agent | ➖ | ✅ | ✅ |
| 📛 session name | ➖ | ✅ | ✅ |
| $ cost | ✅ | ✅ | ✅ |
| [███] context bar + % | ✅ | ✅ | ✅ |
| (Xk/Yk) token detail | ➖ | ✅ | ✅ |
| ⏱ duration | ✅ | ✅ | ✅ |
| 📡 API count | ➖ | ✅ | ✅ |
| +X/-Y lines | ➖ | ✅ | ✅ |
| 🌿 git branch | ✅ | ✅ | ✅ |
| 📁 folder | ✅ | ✅ | ✅ |
| 📊 rate limits | ➖ | ➖ | ✅ |
| ♻️ prompt cache | ➖ | ➖ | ✅ |
| 🌳 worktree | ➖ | ➖ | ✅ |
| ⚠️ 200k+ / 📚 long-ctx | ➖ | ➖ | ✅ |

✅ = shown when data is present · ➖ = not shown in this profile

## Requirements

- **bash** 4.0+
- **jq** (JSON processor)
- **git** (optional, for branch info)
- **Claude Code** CLI
- A terminal with **ANSI 256-color** support (any modern terminal)

## Installation

### One-liner install

```bash
git clone https://github.com/kalmarr/claude-code-statusline.git /tmp/claude-code-statusline && /tmp/claude-code-statusline/install.sh && rm -rf /tmp/claude-code-statusline
```

### Install via Claude Code prompt

Paste this into Claude Code and it will install the statusline for you:

> Install the Claude Code statusline from https://github.com/kalmarr/claude-code-statusline — clone to /tmp, run install.sh, then clean up. Restart Claude Code when done.

### Claude Code slash command

For repeated use, copy `commands/install-statusline.md` to `~/.claude/commands/`, then run `/install-statusline` inside Claude Code anytime.

### Quick install

```bash
git clone https://github.com/kalmarr/claude-code-statusline.git
cd claude-code-statusline
./install.sh
```

The installer asks whether to enable the **two-line layout** (recommended) and writes the matching `settings.json` config for you.

### Manual install

1. Copy the script:
```bash
cp statusline.sh ~/.claude/statusline.sh
chmod +x ~/.claude/statusline.sh
```

2. Add to your Claude Code settings (`~/.claude/settings.json`). Recommended config — two-line layout with a 30-second refresh. Claude Code already re-runs the script on every event; the timer only keeps the countdowns (minute resolution) and the git branch current while the session is idle:

```json
{
  "statusLine": {
    "type": "command",
    "command": "STATUSLINE_LAYOUT=2 ~/.claude/statusline.sh",
    "padding": 0,
    "refreshInterval": 30
  }
}
```

Minimal single-line version (compact, no refreshInterval):

```json
{
  "statusLine": {
    "type": "command",
    "command": "STATUSLINE_PROFILE=minimal ~/.claude/statusline.sh"
  }
}
```

3. Restart Claude Code.

> **Global / multi-project:** the `statusLine` block lives in your **user-level** `~/.claude/settings.json`, so a single install applies to **every project** for that user on that machine. To roll out to several dev servers, copy `~/.claude/statusline.sh` to each one — the user `settings.json` already points every project at it.

## Configuration

### Environment variables

Toggled by prepending them to the `command` in `~/.claude/settings.json`.

| Option | Values | Default | Effect |
|--------|--------|---------|--------|
| `STATUSLINE_LAYOUT` | `1` / `2` | `1` | Single line vs. two lines |
| `STATUSLINE_PROFILE` | `minimal` / `standard` / `full` | `full` | How many fields to show |
| `STATUSLINE_GIT_TTL` | seconds | `10` | How long the branch and dirty flag are reused per directory; `0` queries git on every refresh |
| `DEBUG` | `0` / `1` | `0` | When `1`, saves the raw stdin JSON to `~/.claude/debug_status.json` on every update |

### `statusLine` settings.json fields

| Field | Type | Notes |
|-------|------|-------|
| `type` | string | Always `"command"` |
| `command` | string | The shell command to run (with any env vars prepended) |
| `padding` | integer | Horizontal padding around the bar; `0` for edge-to-edge |
| `refreshInterval` | seconds (≥1) | Re-runs the command on a timer, in addition to the event-driven updates; keeps countdowns and the git branch current in an idle session |

### Debug mode

To inspect exactly what Claude Code sends, start it with:

```bash
DEBUG=1 claude
```

This saves the raw JSON input to `~/.claude/debug_status.json` on every update. The file is git-ignored, so it never gets committed.

## Features

### Fast mode indicator

When you toggle `/fast` in Claude Code, the statusline shows `⚡FAST` in yellow next to the model name, read from the native `fast_mode` stdin field. When fast mode is off nothing is shown (the old gray `STD` badge is gone — it carried no information). `/fast` is available on Opus 5 and Opus 4.8 only; Fable, Mythos, Sonnet and Haiku have no fast mode, so the badge never appears there.

### Effort level

`🧠 xhigh` shows the live reasoning-effort level from the `effort.level` stdin field — it follows `/effort` changes mid-session and is colored by cost: `max` bold red, `xhigh` bold magenta, `high` plain, `medium`/`low` dim. Shown in every profile because it's a property of the model. On Fable 5.1 / Mythos 5.1 thinking is always on and effort is the only knob that changes how hard the model works, so this is the badge to watch there. Absent on models that don't support the effort parameter (Claude Code omits the field).

### Prompt cache

`♻️ 91%` shows the prompt-cache hit ratio of the main conversation from the `prompt_cache` stdin field: green ≥80%, yellow ≥50%, red below. A dim `↻47m` after the ratio counts down the TTL from `prompt_cache.expires_at` — that is how long you have before the next request re-writes the whole prefix. When the cache has gone cold it shows a dim `♻️ cold` instead. Only in the `full` profile, and only once at least one request has been made.

### Not shown on purpose

Claude Code's own footer, right below the statusline, already displays the permission mode, the open PR / MR and the vim insert mode. Up to 0.6.0 the statusline repeated them; since 0.7.0 every piece of information appears only once.

### Context window progress bar

A 20-character progress bar (10 in the `minimal` profile) that changes color based on usage: green under 50%, yellow 50–75%, red above 75%.

The two numbers next to each other measure different things: `10% (39k/1000k)` is not a mistake. The **percentage** is relative to the auto-compact window (Claude Code 2.1.336+; 400k by default on current 1M models), so it tells how close the session is to being compacted. The **token count** is `total_input_tokens` against the model's full context window. The count is left out while it is unknown: before the first response and on old Claude Code versions.

### 1M-context awareness (Claude 5 family)

All current models — Fable 5.1/5, Mythos 5.1, Opus 5/4.8/4.7/4.6, Sonnet 5, Sonnet 4.6 — have a 1M-token context window, where crossing 200k tokens is routine, not a warning — so the bar shows an informational cyan `📚 long-ctx` badge. On 200k-context models (Haiku 4.5), crossing 200k is the real ceiling and stays a red `⚠️ 200k+`. The distinction is data-driven (`context_window_size > 200000`), so it works for future models automatically.

### Git integration

Shows the current branch name and a `*` suffix when there are uncommitted changes. Works with any git repository in the current working directory.

### Lines changed

Tracks total lines added and removed during the session. Shows `±0` when no changes have been made.

### Rate limits (Pro/Max only)

Displays your Claude.ai 5-hour and 7-day rate limit consumption (`📊 5h:42% ↻28m 7d:87% ↻2d23h`) when the `rate_limits` field is present in the JSON input. Only shown in the `full` profile. Each percentage is color-coded: plain below 60%, yellow at 60–79%, red at 80–94%, and **blinking bold red from 95%** — that last one means under 5% of the window is left, the one state worth interrupting you for. Blink is `SGR 5`; terminals that ignore it (some minimal ones do) still show the bold red.

The percentage is the share **already used**, not what is left: `5h:13%` means 13% consumed, 87% still available. The dim `↻` countdown after it is the time until that window rolls over and the used share drops back to zero, computed from `rate_limits.*.resets_at`. It is omitted when the field is absent (older Claude Code) or already in the past — a stale reset time would be worse than none. For exact figures and reset timestamps, use Claude Code's built-in `/usage`.

### Worktree & agent indicators

- `🌳 name` appears when working inside a `git worktree` or a `--worktree` session. It takes the place of `📁 folder` when the two names are the same (full profile).
- `🤝 name` shows the active subagent when one is running.
- `📛 name` shows a custom session name set via `--name` or `/rename`.
- `🎨 name` shows the output style when it's not `default`.

## How it works (architecture)

Claude Code runs the `statusLine.command` on **every status update** and pipes a JSON object to its **stdin**. The script reads that JSON, adds the git branch, and prints one (or two) ANSI-colored lines.

```
Claude Code  ── pipes JSON on stdin ──▶  statusline.sh
                                              │
   1. data=$(cat)                  read entire stdin into $data
   2. one jq call                  extract model, cost, ctx %, sizes, dirs, flags …
   3. compute locally              git branch + dirty flag, duration, colors, bar
   4. assemble per profile/layout  build the ANSI string(s)
                                              │
                                              ▼
                                   status bar line(s) ──▶ rendered by Claude Code
```

**One `jq` call.** All stdin fields are extracted in a single `jq -r` invocation using `@sh` quoting, then `eval`'d into shell variables. `@sh` shell-quotes every interpolated value, so even though stdin is untrusted, the `eval` is injection-safe.

**No transcript access.** Everything except the git state comes from stdin; the session transcript is never opened, so its size doesn't matter.

**Refresh triggers.** The bar re-renders after each assistant message, after `/compact`, when a rate-limit window or the prompt cache expires, and every `refreshInterval` seconds. If a newer update arrives while the script is still running, Claude Code cancels the running one.

**Git cache.** The branch and dirty flag are cached per directory for `STATUSLINE_GIT_TTL` seconds in `$XDG_RUNTIME_DIR/claude-statusline/` (or `/tmp/claude-statusline-<uid>/`). Entries idle for 24 hours are removed, as are the per-session state files left behind by 0.6.0. If neither location is writable, git is queried on every refresh.

### stdin JSON fields used

- `model.display_name` — current model name (drives the tier color)
- `model.id` — model ID (e.g. `claude-fable-5-1`) — fallback for tier detection
- `fast_mode` — whether `/fast` is on (`⚡FAST`)
- `effort.level` — live reasoning effort `low`/`medium`/`high`/`xhigh`/`max` (`🧠`); absent when unsupported
- `prompt_cache.{warm,hit_ratio,requests,expires_at}` — main-conversation cache stats, TTL countdown (`♻️`) and API request count (`📡`)
- `cost.total_cost_usd` — session cost
- `cost.total_duration_ms` — session duration
- `cost.total_lines_added` / `cost.total_lines_removed` — code changes
- `context_window.used_percentage` — context usage %, relative to the auto-compact window (floored)
- `context_window.total_input_tokens` — tokens currently in the context
- `context_window.context_window_size` — max context tokens (200k default, 1M for extended-context models)
- `exceeds_200k_tokens` — whether the session crossed 200k tokens
- `rate_limits.{five_hour,seven_day}.{used_percentage,resets_at}` — Pro/Max rate-limit usage and window reset (`📊`)
- `output_style.name` — active output style
- `agent.name` — active subagent (when running with `--agent`)
- `session_name` — custom name set via `--name` / `/rename`
- `workspace.current_dir` / `workspace.git_worktree` — working dir and worktree
- `worktree.{name,path,branch}` — active worktree info (in `--worktree` sessions)

## Icons & Logic

| Icon | Meaning | Source / Logic |
|------|---------|---------------|
| 🤖 | Model name | `model.display_name` from Claude Code JSON input — colored by tier: Fable/Mythos = gold (frontier), Opus = magenta (premium), Sonnet = blue, Haiku = green |
| ⚡FAST | Fast mode active (yellow) | `fast_mode` stdin field — shown only when `true` (Opus 5 / Opus 4.8) |
| 🧠 level | Reasoning effort | `effort.level` — `max` bold red, `xhigh` bold magenta, `high` plain, `medium`/`low` dim; absent when the model has no effort parameter |
| 🎨 style | Output style | `output_style.name` — shown only when ≠ `default` (standard/full profile) |
| 🤝 agent | Active subagent | `agent.name` — present only during `--agent` sessions (standard/full profile) |
| 📛 name | Custom session name | `session_name` — shown only when set via `--name` / `/rename` (standard/full profile) |
| ⚠️ 200k+ / 📚 long-ctx | Over 200k tokens | `exceeds_200k_tokens` — red `⚠️ 200k+` when `context_window_size` ≤ 200k (at the ceiling), cyan `📚 long-ctx` when > 200k like the 1M Claude 5 models (informational); full profile |
| $X.XX | Session cost | `cost.total_cost_usd` — actual API cost (Pro/Max users see $0.00) |
| [████░░] X% | Context window usage | `context_window.used_percentage` — 20-char progress bar, color-coded: 🟢 <50%, 🟡 50-75%, 🔴 >75% |
| (Xk/Xk) | Tokens used/total | `context_window.total_input_tokens` / `context_window_size`, rounded to k; absent while unknown |
| ⏱ | Session duration | `cost.total_duration_ms` — auto-formats: Xs, XmXs, or XhXm |
| 📡 N | API call count | `prompt_cache.requests` — restarts from zero when a session is resumed; subagent requests not included |
| ♻️ X% ↻ / cold | Prompt cache | `prompt_cache.hit_ratio` × 100 — 🟢 ≥80%, 🟡 ≥50%, 🔴 below; dim `↻` = TTL left from `expires_at`; dim `cold` when `prompt_cache.warm` is false (full profile) |
| 📊 5h:X% ↻ 7d:Y% ↻ | Rate limits | `rate_limits.five_hour` / `rate_limits.seven_day` — used share, Pro/Max only, per-value coloring: 🟡 ≥60%, 🔴 ≥80%, 🔴✨ blinking ≥95%; dim `↻` = time to `resets_at` (full profile) |
| +X/-Y | Lines changed | `cost.total_lines_added` / `cost.total_lines_removed` — green/red colored |
| 🌿 | Git branch | `git branch --show-current` in workspace dir, `*` suffix = uncommitted changes |
| 📁 | Project folder | `basename` of `workspace.current_dir` |
| 🌳 | Git worktree | `worktree.name` or `workspace.git_worktree` (full profile) |
| │ | Separator | Visual divider between sections |

## Customization

You can modify `statusline.sh` to change:

- **Progress bar width**: change `bar_len=20` in the context-window section
- **Color thresholds**: adjust the percentage checks in the context-window section
- **Model tier colors**: edit the `case "${model,,}"` block (the `MODEL TIER COLOR` section)
- **Output format**: modify the output-assembly block at the bottom
- **Remove sections**: comment out or delete any segment you don't need

See `examples/minimal.sh` for a stripped-down version showing only model, cost, and context percentage.

## Development & Contributing

### Which version is deployed?

The script carries its own version and answers without stdin — handy when it's copied to `~/.claude/statusline.sh` on multiple machines:

```bash
~/.claude/statusline.sh --version
# claude-code-statusline v0.7.0
```

Compare with the repo's `statusline.sh` (or the [Changelog](#changelog)) to see if a deployed copy is stale.

### Test locally without Claude Code

The script reads a single JSON object on stdin, so you can feed it sample input directly:

```bash
echo '{"model":{"display_name":"Fable 5.1","id":"claude-fable-5-1"},"effort":{"level":"xhigh"},"fast_mode":false,"prompt_cache":{"warm":true,"hit_ratio":0.91,"requests":14},"context_window":{"used_percentage":60,"total_input_tokens":240000,"context_window_size":1000000},"exceeds_200k_tokens":true,"cost":{"total_cost_usd":1.2},"workspace":{"current_dir":"'"$PWD"'"}}' \
  | STATUSLINE_LAYOUT=2 STATUSLINE_PROFILE=full ./statusline.sh
```

Swap `display_name` to `Opus 5` / `Sonnet 5` / `Haiku 4.5` to see the tier colors, set `"fast_mode":true` for `⚡FAST`, change `effort.level` to `max` / `low`, set `"warm":false` for `♻️ cold`, or set `context_window_size` to `200000` to see the red `⚠️ 200k+` instead of `📚 long-ctx`.

### Capture real input

```bash
DEBUG=1 claude
# then inspect:
cat ~/.claude/debug_status.json | jq .
```

### Code layout (`statusline.sh`)

The script is organized into clearly-commented sections: a single `jq` extraction block, then per-feature blocks (model tier color, context window, duration, API calls, lines, git), profile-gated extras, and finally the output-assembly block with three branches (`minimal`, two-line, single-line).

### Adding a segment

1. Extract any new stdin field in the `jq` block (`@sh "var=\(.path // default)"`).
2. Compute its display string (gate it by profile if needed).
3. Append it to the relevant output branch(es) with the `[ -n "$x" ] && output="${output} │ ${x}"` pattern.
4. Document it in the **What it shows**, **Icons & Logic**, and **Segment visibility matrix** tables.

### Tests

```bash
tests/run.sh               # compares unchanged segments byte for byte with v0.6.0, a few seconds
LIMIT_MS=30 tests/run.sh   # also fails if a refresh takes longer than that
tools/measure.sh before    # Linux: 5-minute system load measurement, for before/after comparison
```

### Pull requests

Keep changes POSIX-friendly where possible, run `bash -n statusline.sh` before committing, and verify with a few sample JSON inputs across profiles. An active feature branch (`feat/permission-mode-and-layouts`) exists on the remote for in-progress work.

## FAQ

**Why does the model show `?`** — The `model.display_name` field is briefly absent during the initial loading phase. It resolves after the first update. If it persists, run `DEBUG=1 claude` and check the JSON.

**Colors aren't showing / I see raw `\033[…` codes** — Your terminal (or the surrounding tool) isn't interpreting ANSI escapes. Use a modern terminal; the script emits standard ANSI color codes.

**Cost shows `$0.00`** — That's expected for Claude.ai Pro/Max users — billing isn't per-request. API-key users see the real cost. Pro/Max users get the `📊` rate-limit segment instead.

**Where did the gray `STD` badge go?** — Removed in 0.4.0. Fast mode now comes from the native `fast_mode` stdin field, and `⚡FAST` is shown only when it's on; "not fast" carried no information, and most models (Fable, Mythos, Sonnet, Haiku) have no fast mode at all.

**The `🧠` effort badge is missing** — Claude Code only sends `effort.level` for models that support the effort parameter. If it's missing on a current model, check that your Claude Code is recent enough (`DEBUG=1 claude` and look for `"effort"` in the JSON).

**The `📚 long-ctx` badge replaced my `⚠️ 200k+`** — Intentional on 1M-context models (Fable 5.1/5, Opus 5/4.x, Sonnet 5/4.6): crossing 200k is normal there, so it's informational (cyan), not a warning (red). 200k models like Haiku 4.5 still show the red warning.

**How do I hide a segment?** — Switch to a smaller profile (`STATUSLINE_PROFILE=minimal`/`standard`), or edit the output-assembly block in `statusline.sh`.

**Does it slow Claude Code down?** — No noticeable impact. Each run is one `jq` call plus a cached git query, about 15 ms.

**Where did the permission mode, PR, vim mode and version go?** — Removed in 0.7.0. Claude Code's own footer shows the first three; the version is static (`claude --version`).

**Why did the `📡` count drop?** — Up to 0.6.0 it counted transcript lines, and one response is stored as several lines. It is now the number of API requests reported by Claude Code, which restarts from zero when a session is resumed.

## Troubleshooting

### Statusline not appearing
- Verify `~/.claude/settings.json` has the `statusLine` config
- Check that `~/.claude/statusline.sh` exists and is executable (`chmod +x`)
- Restart Claude Code after making changes

### Shows "?" for model name
- This is normal during the initial loading phase
- If it persists, run `DEBUG=1 claude` and check `~/.claude/debug_status.json`

### jq errors
- Ensure `jq` is installed: `which jq`
- Install via: `apt install jq` / `brew install jq` / `pacman -S jq`

### Git branch not showing
- The current directory must be inside a git repository
- Ensure `git` is installed and in PATH

### Fast mode not detected
- `/fast` only exists on Opus 5 and Opus 4.8 — on Fable, Mythos, Sonnet and Haiku the badge never appears, by design
- The badge reads the `fast_mode` stdin field; on an old Claude Code without it, run `DEBUG=1 claude` and check `~/.claude/debug_status.json`
- The bar re-renders with the next message or refresh tick (`refreshInterval`), so the badge can lag up to 30 seconds after toggling

## Uninstall

1. Remove (or edit) the `statusLine` block from `~/.claude/settings.json`.
2. Optionally delete the script: `rm ~/.claude/statusline.sh`.
3. Restart Claude Code.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for the full version history.

## License

MIT — see [LICENSE](LICENSE)

---

# Claude Code Statusline (Magyar)

Testreszabhato, informativ status bar a [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI-hez. Tiszta Bash + `jq` — nincs daemon, nincs kulon fuggoseg.

![Claude Code statusline, full profil](screenshots/statusline-full.png)

**Egysoros** (alapertelmezett):

```
🤖 Fable 5.1 🧠 xhigh │ $0.51 │ [████░░░░░░░░░░░░░░░░] 24% (240k/1000k) │ ⏱ 6m51s │ 📡 5 │ ♻️ 91% ↻47m │ 📊 5h:13% ↻28m 7d:25% ↻2d23h │ +12/-3 │ 🌿 main │ 📁 my-project
```

**Ketsoros** (`STATUSLINE_LAYOUT=2`) — identitas felul, metrikak alul:

```
🤖 Fable 5.1 🧠 xhigh │ 🌿 main │ 📁 my-project
$0.51 │ [████░░░░░░░░░░░░░░░░] 24% (240k/1000k) │ ⏱ 6m51s │ 📡 5 │ ♻️ 91% ↻47m │ 📊 5h:13% ↻28m │ +12/-3
```

## Tartalom

- [Kepernyokepek](#kepernyokepek)
- [Mit mutat](#mit-mutat)
- [Szinek](#szinek)
- [Profilok](#profilok)
- [Elrendezes](#elrendezes)
- [Szegmens-lathatosagi matrix](#szegmens-lathatosagi-matrix)
- [Kovetelmenyek](#kovetelmenyek)
- [Telepites](#telepites)
- [Konfiguracio](#konfiguracio)
- [Funkciok](#funkciok)
- [Hogyan mukodik (architektura)](#hogyan-mukodik-architektura)
- [Ikonok es logika](#ikonok-es-logika)
- [Testreszabas](#testreszabas)
- [Fejlesztes es hozzajarulas](#fejlesztes-es-hozzajarulas)
- [GYIK](#gyik)
- [Hibaelharitas](#hibaelharitas)
- [Eltavolitas](#eltavolitas)
- [Valtozasok](#valtozasok)
- [Licenc](#licenc)

## Kepernyokepek

Minden kep a script valodi kimenete, ugyanabbol a minta stdin JSON-bol
rendelve — semmi nincs kezzel osszerakva.

> A kepek a v0.6.0-val keszultek: a rajtuk lathato permission mode, PR jelzo es
> Claude Code verzio a 0.7.0-ban kikerult.

**Keret** — a `📊` szazalekok az **elhasznalt** reszt mutatjak, a halvany `↻`
pedig azt, mikor fordul at az adott ablak. 5% alatti maradeknal (95%+ hasznalat)
az ertek villogo felkover pirosra valt — ezt egy allokep csak derengessel tudja
jelezni.

![Rate limit hasznalat reset-visszaszamlalassal](screenshots/quota.png)

**Profilok** — ugyanaz a session `minimal`, `standard` es `full`
(alapertelmezett) profilban. Minden szint ujabb szegmenseket hoz: token-reszlet
es API-szamlalo, majd prompt cache es rate limitek.

![Profilok: minimal, standard, full](screenshots/profiles.png)

**Ketsoros elrendezes** (`STATUSLINE_LAYOUT=2`) — az elso sorban az identitas
(modell, effort, branch, mappa), a masodikban a metrikak
(koltseg, kontextus, ido, API-hivasok, cache, rate limitek).

![Ketsoros elrendezes](screenshots/statusline-two-line.png)

**Modell-szintek, modok es figyelmeztetesek** — fentrol lefele: Fable 5.1
aranyszinnel, `🧠 max` efforttal es plan modban; Opus 5 `⚡FAST` jelzessel,
accept-edits modban, hideg prompt cache-sel; Sonnet 5 200k folott 1M-es
ablakon (cian `📚 long-ctx`), 83%-os oteorass rate limittel pirosan; Haiku 4.5
a valodi 200k plafonon (piros `⚠️ 200k+`), bypass-permissions modban, worktree-ben.

![Modell-szintek, jogosultsagi modok es figyelmezteto badge-ek](screenshots/states.png)

## Mit mutat

| Jelzo | Leiras |
|-------|--------|
| 🤖 Model | Aktualis modell, tier szerint szinezve — Fable/Mythos arany, Opus magenta, Sonnet kek, Haiku zold (Fable 5.1, Opus 5, Sonnet 5, stb.) |
| ⚡FAST | Fast mode aktiv — csak akkor latszik, ha a `/fast` be van kapcsolva (Opus 5 / Opus 4.8) |
| 🧠 xhigh | Reasoning effort szint (`low` … `max`, koveti az `/effort`-ot) — `max` piros, `xhigh` magenta, `low`/`medium` halvany |
| 🎨 style | Output style (ha nem default) |
| 🤝 agent | Aktiv subagent neve |
| 📛 name | Egyedi session nev (`--name` / `/rename`) |
| ⚠️ 200k+ / 📚 long-ctx | 200k token atlepve: piros `⚠️ 200k+` 200k modellnel mint a Haiku 4.5 (plafon), cyan `📚 long-ctx` 1M-context modellnel — Fable 5.1/5, Opus 5/4.x, Sonnet 5/4.6 (informativ) |
| $X.XX | Session koltseg (API: tenyleges koltseg, Pro/Max: $0.00) |
| [████░░] X% | Context hasznalat az auto-compact ablakhoz merve, szin-kodolt progress barral |
| (Xk/1000k) | Tokenek a contextben / teljes context ablak |
| ⏱ Xm | Session idotartam |
| 📡 N | A fo beszelgetes API keresei a session inditasa vagy folytatasa ota |
| ♻️ X% ↻47m | Prompt-cache talalati arany — zold ≥80%, sarga ≥50%, piros alatta, halvany visszaszamlalassal a TTL lejartaig; halvany `♻️ cold`, ha a cache lejart |
| 📊 5h:X% ↻28m 7d:Y% | Claude.ai Pro/Max rate limit **elhasznalt** aranya — sarga ≥60%, piros ≥80%, **villogo piros ≥95%** (5% alatti maradek) — halvany `↻` visszaszamlalassal az ablak nullazodasaig |
| +X/-Y | Hozzaadott/torolt sorok |
| 🌿 branch | Aktualis git branch (* = nem commitolt valtozasok) |
| 📁 folder | Aktualis projekt mappa |
| 🌳 worktree | Aktiv git worktree neve — azonos nevnel a 📁 helyett |

## Szinek

### Context ablak szinek

A progress bar szine a hasznalattal valtozik:

- 🟢 Zold: < 50% hasznalat
- 🟡 Sarga: 50–75% hasznalat
- 🔴 Piros: > 75% hasznalat

### Modell tier szinek

A 🤖 modellnev tier szerint szinezve, hogy egy pillantasra lasd, melyik modellen (es araron) vagy:

- 🟡 Arany (felkover): **Fable / Mythos** — frontier tier (pl. Fable 5.1, Mythos 5.1, Fable 5)
- 🟣 Magenta (felkover): **Opus** — premium tier (pl. Opus 5, Opus 4.8)
- 🔵 Kek: **Sonnet**
- 🟢 Zold: **Haiku**

A talalat kis/nagybetu-fuggetlenul a `model.display_name` tier-szavara megy, fallbackkent a `model.id`-re (pl. `claude-fable-5-1`) — igy az uj verziok es atnevezett display name-ek is kodmodositas nelkul szinezodnek.

### Effort szint szinek

A 🧠 effort jelzo (az `effort.level` mezobol) aszerint szinezett, mennyit fog a modell gondolkodasra kolteni:

- 🔴 Piros (felkover): **max**
- 🟣 Magenta (felkover): **xhigh** — a Claude Code alapertelmezettje kodolashoz / agentic munkahoz
- ⚪ Sima: **high**
- ⚫ Halvany: **medium** / **low**

Fable-en es Mythoson a thinking mindig be van kapcsolva, igy az effort az egyetlen hangolo kar — ez a jelzo mutatja, hogy egy `/effort` valtas ervenybe lepett. Olyan modellen, ami nem tamogatja az effort parametert, a jelzo nem jelenik meg.

## Profilok

A `STATUSLINE_PROFILE` kornyezeti valtozo szabalyozza, mennyi latszik. Alapertelmezett: `full`.

| Profil | Tartalmaz |
|--------|-----------|
| `minimal` | Alap mezok + effort (mindig egy soros) |
| `standard` | + fast mode, output style, agent, session nev, API szam, sorok |
| `full` (default) | + rate limits, prompt cache, worktree, 200k+ / long-ctx |

Allitsd be a `~/.claude/settings.json`-ban:

```json
{ "statusLine": { "type": "command", "command": "STATUSLINE_PROFILE=standard ~/.claude/statusline.sh" } }
```

## Elrendezes

A `STATUSLINE_LAYOUT` kornyezeti valtozo a sorok szamat szabalyozza:

- `1` (alapertelmezett) — egy sor
- `2` — ket sor. **1. sor** (identitas): modell, fast mode, effort, output style, agent, session nev, git branch, projekt mappa, worktree. **2. sor** (metrikak): koltseg, context bar + tokenek, duration, API szam, prompt cache, rate limits, 200k+ / long-ctx, sorok valtozasa.

Ajanlott a `full` profillal, hogy ne csusszon le a bar keskeny terminalon. A `minimal` profil figyelmen kivul hagyja ezt a beallitast (mindig egy soros marad).

```json
{ "statusLine": { "type": "command", "command": "STATUSLINE_LAYOUT=2 ~/.claude/statusline.sh" } }
```

Profillal kombinalhato:

```json
{ "statusLine": { "type": "command", "command": "STATUSLINE_LAYOUT=2 STATUSLINE_PROFILE=standard ~/.claude/statusline.sh" } }
```

## Szegmens-lathatosagi matrix

Melyik szegmens melyik profilban jelenik meg. A szegmensek akkor is elrejtoznek, ha nincs adat (pl. `🌳 worktree` csak worktree sessionben, `📊 rate limits` csak Pro/Max eseten).

| Szegmens | `minimal` | `standard` | `full` |
|----------|:---------:|:----------:|:------:|
| 🤖 modell (tier-szin) | ✅ | ✅ | ✅ |
| ⚡FAST fast mode | ➖ | ✅ | ✅ |
| 🧠 effort szint | ✅ | ✅ | ✅ |
| 🎨 output style | ➖ | ✅ | ✅ |
| 🤝 agent | ➖ | ✅ | ✅ |
| 📛 session nev | ➖ | ✅ | ✅ |
| $ koltseg | ✅ | ✅ | ✅ |
| [███] context bar + % | ✅ | ✅ | ✅ |
| (Xk/Yk) token reszlet | ➖ | ✅ | ✅ |
| ⏱ idotartam | ✅ | ✅ | ✅ |
| 📡 API szam | ➖ | ✅ | ✅ |
| +X/-Y sorok | ➖ | ✅ | ✅ |
| 🌿 git branch | ✅ | ✅ | ✅ |
| 📁 mappa | ✅ | ✅ | ✅ |
| 📊 rate limits | ➖ | ➖ | ✅ |
| ♻️ prompt cache | ➖ | ➖ | ✅ |
| 🌳 worktree | ➖ | ➖ | ✅ |
| ⚠️ 200k+ / 📚 long-ctx | ➖ | ➖ | ✅ |

✅ = megjelenik, ha van adat · ➖ = ebben a profilban nem latszik

## Kovetelmenyek

- **bash** 4.0+
- **jq** (JSON feldolgozo)
- **git** (opcionalis, branch infohoz)
- **Claude Code** CLI
- **ANSI 256-szines** terminal (barmely modern terminal)

## Telepites

### Egyvonalas telepites

```bash
git clone https://github.com/kalmarr/claude-code-statusline.git /tmp/claude-code-statusline && /tmp/claude-code-statusline/install.sh && rm -rf /tmp/claude-code-statusline
```

### Telepites Claude Code prompttal

Ird be ezt a Claude Code-ba, es elvegzi a telepitest:

> Telepitsd a Claude Code statusline-t a https://github.com/kalmarr/claude-code-statusline repobol — klonozd /tmp-be, futtasd az install.sh-t, majd takarits. Inditsd ujra a Claude Code-ot ha kesz.

### Claude Code slash parancs

Ismetelt hasznalathoz masold a `commands/install-statusline.md` fajlt a `~/.claude/commands/` mappaba, majd futtasd az `/install-statusline` parancsot barmikor.

### Gyors telepites

```bash
git clone https://github.com/kalmarr/claude-code-statusline.git
cd claude-code-statusline
./install.sh
```

A telepito megkerdezi, hogy kapcsolja-e be a **ketsoros elrendezest** (ajanlott), es a megfelelo `settings.json` konfigot is beirja.

### Kezzel

1. Masold a scriptet:
```bash
cp statusline.sh ~/.claude/statusline.sh
chmod +x ~/.claude/statusline.sh
```

2. Add hozza a Claude Code beallitasokhoz (`~/.claude/settings.json`). Ajanlott: ketsoros elrendezes 30 mp-es frissitessel. A Claude Code minden esemenykor ugyis ujrafuttatja a scriptet; az idozito csak a (perc felbontasu) visszaszamlalokat es a git branchet tartja frissen tetlen sessionben:

```json
{
  "statusLine": {
    "type": "command",
    "command": "STATUSLINE_LAYOUT=2 ~/.claude/statusline.sh",
    "padding": 0,
    "refreshInterval": 30
  }
}
```

Tomor egysoros valtozat (minimal profil):

```json
{
  "statusLine": {
    "type": "command",
    "command": "STATUSLINE_PROFILE=minimal ~/.claude/statusline.sh"
  }
}
```

3. Inditsd ujra a Claude Code-ot.

> **Globalis / tobb projekt:** a `statusLine` blokk a **felhasznalo-szintu** `~/.claude/settings.json`-ban van, igy egyetlen telepites **minden projektre** ervenyes az adott gepen. Tobb dev szerverre: masold a `~/.claude/statusline.sh`-t mindegyikre — a felhasznaloi `settings.json` mar mindegyik projektet erre iranyitja.

## Konfiguracio

### Kornyezeti valtozok

A `command` ele toldva a `~/.claude/settings.json`-ban.

| Opcio | Ertekek | Default | Hatas |
|-------|---------|---------|-------|
| `STATUSLINE_LAYOUT` | `1` / `2` | `1` | Egysoros vagy ketsoros kimenet |
| `STATUSLINE_PROFILE` | `minimal` / `standard` / `full` | `full` | Mennyi mezo latszik |
| `DEBUG` | `0` / `1` | `0` | `1` eseten elmenti a nyers stdin JSON-t a `~/.claude/debug_status.json`-ba minden frissiteskor |

### `statusLine` settings.json mezok

| Mezo | Tipus | Megjegyzes |
|------|-------|------------|
| `type` | string | Mindig `"command"` |
| `command` | string | A futtatando parancs (env-valtozokkal elotoldva) |
| `padding` | egesz | Vizszintes margo; `0` a szelig |
| `refreshInterval` | mp (≥1) | Az esemenyek mellett ido alapjan is ujrafuttat; tetlen sessionben frissen tartja a visszaszamlalokat es a git branchet |

### Debug mod

Ahhoz, hogy lasd, pontosan mit kuld a Claude Code, inditsd igy:

```bash
DEBUG=1 claude
```

Ez minden frissiteskor elmenti a nyers JSON bemenetet a `~/.claude/debug_status.json` fajlba. A fajl git-ignored, igy soha nem kerul commitba.

## Funkciok

### Fast mode jelzo

A `/fast` valtaskor a statusline `⚡FAST`-ot mutat sargaban a modellnev mellett, a nativ `fast_mode` stdin mezobol. Kikapcsolt fast mode eseten semmi nem latszik (a regi szurke `STD` jelzo megszunt — nem hordozott informaciot). A `/fast` csak Opus 5-on es Opus 4.8-on elerheto; Fable, Mythos, Sonnet es Haiku modellen nincs fast mode, ott a jelzo soha nem jelenik meg.

### Effort szint

A `🧠 xhigh` az elo reasoning-effort szintet mutatja az `effort.level` stdin mezobol — koveti a session kozbeni `/effort` valtasokat, es koltseg szerint szinezett: `max` felkover piros, `xhigh` felkover magenta, `high` sima, `medium`/`low` halvany. Minden profilban latszik, mert a modell tulajdonsaga. Fable 5.1 / Mythos 5.1 modellen a thinking mindig be van kapcsolva, es az effort az egyetlen kar, ami befolyasolja, mennyit dolgozik a modell — ott ezt a jelzot erdemes figyelni. Olyan modellen, ami nem tamogatja az effort parametert, nem jelenik meg (a Claude Code elhagyja a mezot).

### Prompt cache

A `♻️ 91%` a fo beszelgetes prompt-cache talalati aranyat mutatja a `prompt_cache` stdin mezobol: zold ≥80%, sarga ≥50%, piros alatta. Az arany utani halvany `↻47m` a TTL-t szamolja vissza a `prompt_cache.expires_at` mezobol — ennyi idod van, mielott a kovetkezo keres ujrairja a teljes prefixet. Ha a cache kihult, halvany `♻️ cold` latszik helyette. Csak a `full` profilban, es csak miutan legalabb egy keres tortent.

### Ami szandekosan nem latszik

A Claude Code sajat lablece kozvetlenul a statusline alatt mar mutatja a permission modot, a nyitott PR-t / MR-t es a vim insert modot. A 0.6.0-ig ezeket a statusline megismetelte; a 0.7.0 ota minden adat csak egyszer szerepel.

### Context ablak progress bar

20 karakteres bar (a `minimal` profilban 10), ami szint valt: zold 50% alatt, sarga 50–75%, piros 75% folott.

A ket szam mast mer: a `10% (39k/1000k)` nem hiba. A **szazalek** az auto-compact ablakhoz viszonyit (Claude Code 2.1.336+; az aktualis 1M-es modelleken alapbol 400k), tehat azt mutatja, mennyire van a session a tomoritestol. A **token-szam** a `total_input_tokens`, a modell teljes context ablakahoz merve. Ha nem ismert (az elso valasz elott, regi Claude Code-on), kimarad.

### 1M-context tudatossag (Claude 5 csalad)

Minden aktualis modell — Fable 5.1/5, Mythos 5.1, Opus 5/4.8/4.7/4.6, Sonnet 5, Sonnet 4.6 — 1M tokenes context ablakkal fut, ahol a 200k atlepese rutinszeru, nem figyelmeztetes — ezert informativ cyan `📚 long-ctx` jelet mutat. A 200k-s modelleknel (Haiku 4.5) a 200k a valodi plafon, ott marad a piros `⚠️ 200k+`. A megkulonboztetes adat-vezerelt (`context_window_size > 200000`), igy a jovobeli modellekkel is automatikusan mukodik.

### Git integracio

Az aktualis branch nevet mutatja, `*` utotaggal ha vannak nem commitolt valtozasok.

### Sorok valtozasa

A sessionben hozzaadott/torolt sorok osszege. `±0` ha nincs valtozas.

### Rate limits (csak Pro/Max)

A Claude.ai 5 oras es 7 napos rate limit hasznalatot mutatja (`📊 5h:42% ↻28m 7d:87% ↻2d23h`), ha a `rate_limits` mezo jelen van. Csak a `full` profilban. Az ertekek szinezettek: 60% alatt sima, 60–79% sarga, 80–94% piros, **95%-tol villogo felkover piros** — ez utobbi azt jelenti, hogy 5% alatti a maradek keret, es ez az egyetlen allapot, ami megeri a figyelemelvonast. A villogas `SGR 5`; ha a terminalod nem tamogatja, akkor is felkover pirosat lat.

A szazalek az **elhasznalt** resz, nem a maradek: `5h:13%` azt jelenti, hogy 13% fogyott el, es 87% meg szabad. Az utana allo halvany `↻` visszaszamlalas azt mutatja, mennyi ido mulva fordul at az ablak es esik vissza nullara az elhasznalt resz — a `rate_limits.*.resets_at` mezobol. Ha a mezo hianyzik (regebbi Claude Code) vagy mar a multban van, a visszaszamlalas elmarad — egy elavult reset-ido rosszabb, mint a semmi. Pontos szamokhoz es idopontokhoz a Claude Code beepitett `/usage` parancsa valo.

### Worktree es agent jelzok

- `🌳 name` worktree / `--worktree` sessionben; azonos nevnel a `📁 mappa` helyett (full profil).
- `🤝 name` az aktiv subagent.
- `📛 name` egyedi session nev (`--name` / `/rename`).
- `🎨 name` output style, ha nem `default`.

## Hogyan mukodik (architektura)

A Claude Code minden statusz-frissiteskor lefuttatja a `statusLine.command`-ot, es egy JSON objektumot pipe-ol a **stdin**-jere. A script kiolvassa ezt, hozzateszi a git branchet, es kiir egy (vagy ket) ANSI-szines sort.

```
Claude Code  ── JSON a stdin-en ──▶  statusline.sh
                                          │
   1. data=$(cat)              teljes stdin a $data-ba
   2. egy jq hivas             modell, koltseg, ctx %, meretek, mappak, flagek …
   3. helyi szamitas           git branch + dirty, idotartam, szinek, bar
   4. profil/layout szerint    az ANSI sztring(ek) osszeallitasa
                                          │
                                          ▼
                               status bar sor(ok) ──▶ a Claude Code rendereli
```

**Egy `jq` hivas.** Minden stdin mezo egyetlen `jq -r` hivasban jon ki `@sh` idezessel, majd `eval`-lal valtozokba. Az `@sh` minden erteket shell-idez, igy a megbizhatatlan stdin ellenere az `eval` injekcio-biztos.

**Nem olvas transcriptet.** A git allapoton kivul minden a stdin-rol jon; a session transcriptjet a script meg sem nyitja, igy annak merete nem szamit.

**Frissitesi triggerek.** A bar ujrarenderel minden asszisztens uzenet utan, `/compact` utan, a rate limit ablak vagy a prompt cache lejartakor, es `refreshInterval` masodpercenkent. Ha kozben ujabb frissites erkezik, a Claude Code megszakitja a meg futo scriptet. A git allapot konyvtarankent `STATUSLINE_GIT_TTL` (alapbol 10) masodpercig ujrahasznosul a `$XDG_RUNTIME_DIR/claude-statusline/` alatt.

## Ikonok es logika

| Ikon | Jelentes | Forras / Logika |
|------|----------|-----------------|
| 🤖 | Modell neve | `model.display_name` a Claude Code JSON bemenetbol — tier szerint szinezve: Fable/Mythos = arany (frontier), Opus = magenta (premium), Sonnet = kek, Haiku = zold |
| ⚡FAST | Fast mod aktiv (sarga) | `fast_mode` stdin mezo — csak `true` eseten latszik (Opus 5 / Opus 4.8) |
| 🧠 szint | Reasoning effort | `effort.level` — `max` felkover piros, `xhigh` felkover magenta, `high` sima, `medium`/`low` halvany; nincs, ha a modellnek nincs effort parametere |
| 🎨 style | Output style | `output_style.name` — csak ha ≠ `default` (standard/full profil) |
| 🤝 agent | Aktiv subagent | `agent.name` — csak `--agent` sessionben (standard/full profil) |
| 📛 name | Egyedi session nev | `session_name` — csak `--name` / `/rename` eseten (standard/full profil) |
| ⚠️ 200k+ / 📚 long-ctx | 200k token folott | `exceeds_200k_tokens` — piros `⚠️ 200k+` ha `context_window_size` ≤ 200k (plafon), cyan `📚 long-ctx` ha > 200k mint az 1M-es Claude 5 modellek (informativ); full profil |
| $X.XX | Session koltseg | `cost.total_cost_usd` — valos API koltseg (Pro/Max: $0.00) |
| [████░░] X% | Context ablak hasznalat | `context_window.used_percentage` — 20 karakteres progress bar, szin: 🟢 <50%, 🟡 50-75%, 🔴 >75% |
| (Xk/Xk) | Tokenek (hasznalt/osszes) | `context_window.total_input_tokens` / `context_window_size`, k-ra kerekitve; ismeretlen ertek eseten kimarad |
| ⏱ | Session idotartam | `cost.total_duration_ms` — formatum: Xs, XmXs, vagy XhXm |
| 📡 N | API hivasok szama | `prompt_cache.requests` — folytatott sessionben nullarol indul; a subagentek keresei nincsenek benne |
| ♻️ X% ↻ / cold | Prompt cache | `prompt_cache.hit_ratio` × 100 — 🟢 ≥80%, 🟡 ≥50%, 🔴 alatta; halvany `↻` = hatralevo TTL az `expires_at`-bol; halvany `cold`, ha a `prompt_cache.warm` false (full profil) |
| 📊 5h:X% ↻ 7d:Y% ↻ | Rate limits | `rate_limits.five_hour` / `rate_limits.seven_day` — elhasznalt arany, csak Pro/Max, ertekenkent szinezve: 🟡 ≥60%, 🔴 ≥80%, 🔴✨ villogo ≥95%; halvany `↻` = ido a `resets_at`-ig (full profil) |
| +X/-Y | Sorok valtozasa | `cost.total_lines_added` / `cost.total_lines_removed` — zold/piros |
| 🌿 | Git branch | `git branch --show-current`, `*` = nem commitolt valtozasok |
| 📁 | Projekt mappa | `basename` a `workspace.current_dir`-bol |
| 🌳 | Git worktree | `worktree.name` vagy `workspace.git_worktree` (full profil) |
| │ | Elvalaszto | Vizualis hatarolo a szekciok kozott |

## Testreszabas

A `statusline.sh`-ban modosithatod:

- **Progress bar szelesseg**: `bar_len=20` a context-window szekcioban
- **Szin-kuszobok**: a szazalek-ellenorzesek a context-window szekcioban
- **Modell tier szinek**: a `case "$model"` blokk (a `MODEL TIER COLOR` szekcio)
- **Kimeneti formatum**: a lenti output-osszeallito blokk
- **Szekciok eltavolitasa**: kommenteld ki vagy torold a nem kello szegmenst

Lasd az `examples/minimal.sh`-t egy lecsupasztott valtozathoz.

## Fejlesztes es hozzajarulas

### Melyik verzio van kitelepitve?

A script hordozza a sajat verziojat, es stdin nelkul is valaszol — hasznos, ha tobb gepen van kitelepitve a `~/.claude/statusline.sh`:

```bash
~/.claude/statusline.sh --version
# claude-code-statusline v0.7.0
```

Vesd ossze a repo `statusline.sh`-javal (vagy a Changeloggal), hogy lasd, elavult-e egy kitelepitett peldany.

### Helyi teszt Claude Code nelkul

A script egyetlen JSON objektumot olvas stdin-en, igy kozvetlenul etethetsz minta-bemenetet:

```bash
echo '{"model":{"display_name":"Fable 5.1","id":"claude-fable-5-1"},"effort":{"level":"xhigh"},"fast_mode":false,"prompt_cache":{"warm":true,"hit_ratio":0.91,"requests":14},"context_window":{"used_percentage":60,"total_input_tokens":240000,"context_window_size":1000000},"exceeds_200k_tokens":true,"cost":{"total_cost_usd":1.2},"workspace":{"current_dir":"'"$PWD"'"}}' \
  | STATUSLINE_LAYOUT=2 STATUSLINE_PROFILE=full ./statusline.sh
```

Csereld a `display_name`-t `Opus 5` / `Sonnet 5` / `Haiku 4.5`-re a tier szinekhez, allitsd `"fast_mode":true`-ra az `⚡FAST`-hoz, valtsd az `effort.level`-t `max` / `low`-ra, allitsd `"warm":false`-ra a `♻️ cold`-hoz, vagy a `context_window_size`-t `200000`-re a piros `⚠️ 200k+`-hoz a `📚 long-ctx` helyett.

### Valos bemenet rogzitese

```bash
DEBUG=1 claude
# majd:
cat ~/.claude/debug_status.json | jq .
```

### Kodszerkezet (`statusline.sh`)

A script jol kommentezett szekciokra van bontva: egy `jq` kinyero blokk, majd funkcio-blokkok (modell tier szin, context window, idotartam, API hivasok, sorok, git), profil-gateelt extrak, vegul az output-osszeallito blokk harom aggal (`minimal`, ketsoros, egysoros).

### Uj szegmens hozzaadasa

1. Nyerd ki az uj stdin mezot a `jq` blokkban (`@sh "var=\(.path // default)"`).
2. Szamitsd ki a megjelenitendo sztringet (profil szerint gateelve, ha kell).
3. Fuzd hozza a megfelelo output aghoz a `[ -n "$x" ] && output="${output} │ ${x}"` mintaval.
4. Dokumentald a **Mit mutat**, **Ikonok es logika** es **Szegmens-lathatosagi matrix** tablakban.

### Pull requestek

Tartsd a valtoztatasokat lehetoleg POSIX-baratnak, futtasd a `bash -n statusline.sh`-t commit elott, es ellenorizd par minta JSON-nal a profilok kozott. A remote-on van egy aktiv feature branch (`feat/permission-mode-and-layouts`) a folyamatban levo munkahoz.

## GYIK

**Miert `?` a modell?** — A `model.display_name` rovid ideig hianyzik a kezdeti betoltesnel. Az elso frissites utan megjon. Ha tartos, `DEBUG=1 claude` es nezd meg a JSON-t.

**Nem latszanak a szinek / nyers `\033[…` kodokat latok** — A terminalod nem ertelmezi az ANSI escape-eket. Hasznalj modern terminalt.

**A koltseg `$0.00`** — Ez varhato Claude.ai Pro/Max felhasznaloknak — nincs per-keres szamlazas. API-kulcsos felhasznalok latjak a valos koltseget. Pro/Max felhasznalok a `📊` rate-limit szegmenst kapjak helyette.

**Hova tunt a szurke `STD` jelzo?** — A 0.4.0-ban kikerult. A fast mode mostantol a nativ `fast_mode` stdin mezobol jon, es az `⚡FAST` csak bekapcsolt allapotban latszik; a "nem fast" nem hordozott informaciot, es a legtobb modellen (Fable, Mythos, Sonnet, Haiku) nincs is fast mode.

**Hianyzik a `🧠` effort jelzo** — A Claude Code csak olyan modellnel kuldi az `effort.level`-t, ami tamogatja az effort parametert. Ha aktualis modellen hianyzik, ellenorizd, hogy eleg friss-e a Claude Code (`DEBUG=1 claude`, es keresd az `"effort"` kulcsot a JSON-ban).

**A `📚 long-ctx` lecserelte a `⚠️ 200k+`-t** — Szandekos az 1M-context modelleknel (Fable 5.1/5, Opus 5/4.x, Sonnet 5/4.6): ott a 200k atlepese normalis, ezert informativ (cyan), nem figyelmeztetes (piros). A 200k-s modellek mint a Haiku 4.5 tovabbra is a piros figyelmeztetest mutatjak.

**Hogyan rejtsek el egy szegmenst?** — Valts kisebb profilra (`minimal`/`standard`), vagy szerkeszd az output-osszeallito blokkot a `statusline.sh`-ban.

**Lassitja a Claude Code-ot?** — Nincs erezheto hatas. Minden futas egy `jq` hivas es egy gyorsitotarazott git lekerdezes, kb. 15 ms.

**Hova tunt a permission mode, a PR, a vim mode es a verzio?** — A 0.7.0-ban kikerultek. Az elso harmat a Claude Code sajat lablece mutatja, a verzio statikus adat (`claude --version`).

**Miert lett kisebb a `📡` szam?** — A 0.6.0-ig a transcript sorait szamolta, es egy valasz tobb sorban tarolodik. Most a Claude Code altal jelentett API keresek szama, ami folytatott sessionben nullarol indul.

## Hibaelharitas

### A statusline nem jelenik meg
- Ellenorizd, hogy a `~/.claude/settings.json`-ban van `statusLine` config
- Ellenorizd, hogy a `~/.claude/statusline.sh` letezik es futtathato (`chmod +x`)
- Inditsd ujra a Claude Code-ot

### "?" a modellnevnel
- Ez normalis a kezdeti betoltesnel
- Ha tartos, `DEBUG=1 claude` es nezd meg a `~/.claude/debug_status.json`-t

### jq hibak
- Ellenorizd, hogy a `jq` telepitve van: `which jq`
- Telepites: `apt install jq` / `brew install jq` / `pacman -S jq`

### A git branch nem latszik
- A jelenlegi mappanak git repon belul kell lennie
- A `git` legyen telepitve es a PATH-ban

### A fast mode nem detektalodik
- A `/fast` csak Opus 5-on es Opus 4.8-on letezik — Fable, Mythos, Sonnet es Haiku modellen a jelzo szandekosan soha nem jelenik meg
- A jelzo a `fast_mode` stdin mezot olvassa; regi Claude Code-on, ahol ez nincs, futtass `DEBUG=1 claude`-ot es nezd meg a `~/.claude/debug_status.json`-t
- A bar a kovetkezo uzenetnel vagy frissitesi tickre (`refreshInterval`) renderel ujra, igy a jelzo valtas utan akar 30 masodpercet is keshet

## Eltavolitas

1. Tavolitsd el (vagy szerkeszd) a `statusLine` blokkot a `~/.claude/settings.json`-bol.
2. Opcionalisan tarold a scriptet: `rm ~/.claude/statusline.sh`.
3. Inditsd ujra a Claude Code-ot.

## Valtozasok

A teljes verziotortenet a [CHANGELOG.md](CHANGELOG.md)-ben.

## Licenc

MIT — lasd [LICENSE](LICENSE)
