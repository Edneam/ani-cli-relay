# AniRelay — make `ani-cli` work from regions where allanime is blocked (no VPN)

If `ani-cli` shows **`NEED_CAPTCHA`** or **"Episode is released, but no valid sources!"** even though search works, you're probably in a region (India and some others) where allanime's API is geo-gated by Cloudflare. A VPN fixes it but routes your *video* through a far-away server, so playback lags.

**AniRelay** is a tiny reverse proxy you deploy to your **own** free Vercel account (pinned to a US region). `ani-cli` then sends only its small **API/JSON calls** through the relay; your media player still streams the **video directly from the CDN** — so there's **no added lag** for playback.

It's the same idea as [JioBase](https://github.com/sunithvs/jiobase) (which kept Supabase apps alive when Indian ISPs blocked it) — except allanime blocks by *IP region*, not DNS, so the relay has to **exit in the US**. That's why it's a Vercel deploy (US-pinned), not a one-size proxy.

```
ani-cli ──API calls──▶  your-relay.vercel.app (US)  ──▶  allanime   ✅ no captcha
mpv     ──────────────────── video, direct from CDN ───────────────▶          ⚡ no lag
```

> Self-hosted on purpose. There is **no shared public server** — one shared IP would get throttled by allanime and the bandwidth/legal load would fall on one person. Everyone runs their own free relay. It takes ~2 minutes.

---

## Prerequisites

### Linux/macOS
- `ani-cli`'s usual deps: **curl**, **mpv**, **fzf** (and `ffmpeg`/`yt-dlp` if you download).
- A free **Vercel** account + the Vercel CLI (`npm i -g vercel`, then `vercel login`).
- `~/.local/bin` on your `PATH` (the installer warns if it isn't).

### Windows
- `ani-cli`'s usual deps: **curl**, **mpv**, **fzf** (all can be installed via [Scoop](https://scoop.sh/): `scoop install curl mpv fzf git`).
- A bash environment (like **Git Bash**, which comes with Git for Windows).
- A free **Vercel** account + the Vercel CLI (`npm i -g vercel`, then `vercel login`).

---

## Install

### Linux / macOS

```sh
git clone https://github.com/Edneam/ani-cli-relay
cd ani-cli-relay
vercel login          # if you haven't already
./install.sh
```

The installer **deploys your relay**, then installs a patched `ani-cli` into `~/.local/bin` that points at it. Re-run it any time to update.

### Windows

> [!IMPORTANT]
> Because interactive terminal utilities like `fzf` require a real TTY on Windows, **`ani-cli-relay` must be run from Git Bash** (it will not render properly inside native CMD or PowerShell).

```powershell
# Open PowerShell and run:
powershell -ExecutionPolicy Bypass .\install.ps1
```

The installer will deploy your Vercel relay, patch `ani-cli`, and set up wrapper shims. If **Scoop** is detected, the wrapper is automatically created in your Scoop shims directory so `ani-cli-relay` is available globally in Git Bash immediately. Otherwise, it will save it to a local `bin` folder and guide you on adding it to your PATH.

Already deployed a relay, or want to reuse one? Skip the deploy:

```sh
./install.sh --relay your-relay.vercel.app
```

## Use

Exactly like normal `ani-cli`:

```sh
ani-cli frieren
```

Switch relay without reinstalling:

```sh
ANI_CLI_RELAY=other-relay.vercel.app ani-cli one piece
```

## How it works

- `/a` → `api.allanime.day`, `/b` → `allanime.day` — the tiny GraphQL/JSON calls that get captcha'd from India. Routed through the US relay.
- Video mirrors **wixmp** and **sharepoint** are reachable from India directly, so the player streams them straight from the CDN (lag-free, no relay bandwidth used).
- The one common US-locked mirror (**fast4speed**) is routed through the relay's `/v` passthrough as a fallback, so "gap" shows that only have it still play (buffers a little, uses your relay's bandwidth).

## Caveats (honest)

- **Your own relay = your own IP and free quota.** No shared bottleneck. Vercel's free tier (incl. bandwidth) is plenty for one person.
- **Occasional `no valid sources`:** allanime briefly throttles bursts. The patched `ani-cli` already retries 3×; if it ever happens, just run again.
- **`/v` fallback uses your relay bandwidth** (~200–600 MB per gap-show episode). Direct mirrors use none.
- **It can break when allanime rotates its keys.** When that happens, update: `cd ani-cli-relay && git pull && ./install.sh`.
- Cloudflare Workers / Deno don't work for self-deploy here — they run *near you* (India) and get captcha'd. Vercel's US-pinned region is the point.

## Updating

```sh
cd ani-cli-relay && git pull && ./install.sh --relay <your-existing-relay-host>
```

## Credits & prior art

- [`pystardust/ani-cli`](https://github.com/pystardust/ani-cli) — the tool this patches (GPL-3.0).
- [`sunithvs/jiobase`](https://github.com/sunithvs/jiobase) — the "proxy a blocked service through the edge, no VPN" pattern, for Supabase in India.

## License

GPL-3.0 — because this distributes a modified `ani-cli` (itself GPL-3.0). See [LICENSE](LICENSE) and [DISCLAIMER.md](DISCLAIMER.md).
