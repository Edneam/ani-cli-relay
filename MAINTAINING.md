# Maintaining

`ani-cli` in this repo is `pystardust/ani-cli` with a few surgical edits. When upstream
releases a new version (e.g. allanime rotated keys and `ani-cli -U` fixed it), refresh
our copy by re-applying these edits to the new upstream script. There are only four.

1. **Point the host vars at the relay** (near the other `allanime_*` vars, ~line 485):
   ```sh
   # replace:
   allanime_base="allanime.day"
   allanime_api="https://api.${allanime_base}"
   # with:
   allanime_relay="${ANI_CLI_RELAY:-__RELAY_HOST__}"
   relay_v="https://${allanime_relay}/v?u="
   allanime_base="${allanime_relay}/b"
   allanime_api="https://${allanime_relay}/a"
   ```
   Keep the `__RELAY_HOST__` placeholder — `install.sh` substitutes the user's relay.

2. **Route fast4speed through the relay** (in `get_links`, the `*tools.fast4speed.rsvp*` case):
   ```sh
   episode_link=$(printf "%s\n" "Yt >${relay_v}$*")   # was: "Yt >$*"
   ```

3. **Add provider 7** (in `generate_link`'s `case`, after provider 4):
   ```sh
   7) provider_init "youtube" "/Yt-mp4 :/p" ;;
   ```

4. **Sequential providers + retry + provider list** (in `get_episode_url`): wrap the
   api fetch + provider loop in a `while` retry loop, run providers without `&`/`wait`,
   and set `providers="1 3 7"`. See the current `ani-cli` here for the exact block.

Then `git commit`. The relay (`relay/api/relay.js`) rarely needs changes — it forwards
the client's Referer/Origin/UA, so it tracks upstream header changes automatically.

Test after updating:
```sh
INSTALL_BIN_DIR=/tmp/t ./install.sh --relay <your-relay-host>
ANI_CLI_PLAYER=echo /tmp/t/ani-cli -S 1 -e 1 -q best --exit-after-play "one piece"
```
