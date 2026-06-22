// AniRelay — a tiny US-region reverse proxy that lets ani-cli work from regions
// where allanime is geo-gated (e.g. India gets {"message":"NEED_CAPTCHA"}).
//
// Deploy this to YOUR OWN Vercel account (region pinned to US in vercel.json).
// ani-cli then sends only its small API/JSON calls here; your media player still
// streams the video DIRECTLY from the CDN, so there's no added lag for playback.
//
// Routes:
//   /a/...          -> https://api.allanime.day/...   (GraphQL API)   [tiny JSON]
//   /b/...          -> https://allanime.day/...        (link extraction)[tiny JSON]
//   /v?u=<full-url> -> streams that video URL from the US edge          [video]
//
// /a and /b are the lag-free default (player streams video direct). /v is a
// fallback for the few mirrors that are themselves US-region-locked
// (fast4speed): it routes that one video through the relay so it plays at all.
//
// No data is stored or logged. Headers (Referer/Origin/User-Agent) are forwarded
// from the client so the relay keeps working if ani-cli updates them upstream.

const { Readable } = require("stream");

const HOSTS = { "/a": "https://api.allanime.day", "/b": "https://allanime.day" };

// Fallbacks used only if the client didn't send them.
const DEFAULT_REFERER = "https://youtu-chan.com";
const DEFAULT_UA =
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0";

// Video hosts allowed through /v (so this can't be used as a generic open proxy).
const VIDEO_HOSTS = ["fast4speed.rsvp", "mp4upload.com", "myanime", "sharepoint.com", "wixstatic.com"];

function pickHeaders(req, extra) {
  const h = {
    "User-Agent": req.headers["user-agent"] || DEFAULT_UA,
    Referer: req.headers["referer"] || req.headers["referrer"] || DEFAULT_REFERER,
  };
  if (req.headers["origin"]) h.Origin = req.headers["origin"];
  return Object.assign(h, extra || {});
}

function readBody(req) {
  if (req.body !== undefined && req.body !== null) {
    return Promise.resolve(
      typeof req.body === "string" ? req.body : JSON.stringify(req.body)
    );
  }
  return new Promise((resolve) => {
    let data = "";
    req.on("data", (c) => (data += c));
    req.on("end", () => resolve(data));
    req.on("error", () => resolve(""));
  });
}

async function handleVideo(req, res) {
  // URL passed as a query param: /v?u=<full url>. Grab everything after "u="
  // (the inner URL can itself contain ? and =), decode if percent-encoded.
  const m = req.url.match(/[?&]u=(.*)$/);
  let target = m ? m[1] : "";
  if (target.includes("%")) {
    try { target = decodeURIComponent(target); } catch (_) {}
  }
  if (/^https?:\/\//.test(target) === false) target = "https://" + target;
  if (!VIDEO_HOSTS.some((h) => target.includes(h))) {
    res.statusCode = 403;
    res.end("relay: video host not allowed");
    return;
  }
  const headers = pickHeaders(req);
  if (req.headers.range) headers.Range = req.headers.range;
  const r = await fetch(target, { headers, redirect: "follow" });
  res.statusCode = r.status;
  ["content-type", "content-length", "content-range", "accept-ranges"].forEach((h) => {
    const v = r.headers.get(h);
    if (v) res.setHeader(h, v);
  });
  res.setHeader("Access-Control-Allow-Origin", "*");
  if (!r.body) { res.end(); return; }
  Readable.fromWeb(r.body).pipe(res);
}

module.exports = async (req, res) => {
  const url = req.url || "/";
  try {
    if (url.startsWith("/v?")) return await handleVideo(req, res);

    const prefix = url.slice(0, 2);
    const base = HOSTS[prefix];
    if (!base) {
      res.statusCode = 404;
      res.end("AniRelay: bad route. Use /a, /b, or /v?u=. See https://github.com/Edneam/ani-cli-relay");
      return;
    }
    let rest = url.slice(2);
    if (rest === "") rest = "/";
    const headers = pickHeaders(req);
    const init = { method: req.method, headers };
    if (req.method !== "GET" && req.method !== "HEAD") {
      headers["Content-Type"] = req.headers["content-type"] || "application/json";
      init.body = await readBody(req);
    }
    const r = await fetch(base + rest, init);
    const text = await r.text();
    res.statusCode = r.status;
    res.setHeader("Content-Type", r.headers.get("content-type") || "application/json");
    res.setHeader("Access-Control-Allow-Origin", "*");
    res.end(text);
  } catch (e) {
    res.statusCode = 502;
    res.end("relay error: " + (e && e.message ? e.message : String(e)));
  }
};
