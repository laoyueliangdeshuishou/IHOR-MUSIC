import express from "express";
import { timingSafeEqual } from "node:crypto";
import helmet from "helmet";
import { rateLimit } from "express-rate-limit";

const app = express();
app.disable("x-powered-by");
app.use(helmet());
app.use(express.json({ limit: "16kb" }));
app.use(rateLimit({ windowMs: 60_000, limit: 60, standardHeaders: "draft-7", legacyHeaders: false }));

const port = Number(process.env.PORT || 8080);
const apiBase = process.env.NETEASE_API_BASE_URL;
const apiToken = process.env.IHOR_API_TOKEN;
const upstreamCookie = process.env.NETEASE_COOKIE || "";

if (!apiBase || !apiToken || !/^https:\/\//i.test(apiBase)) {
  throw new Error("NETEASE_API_BASE_URL (HTTPS) and IHOR_API_TOKEN are required");
}

function authenticate(req, res, next) {
  const supplied = req.get("authorization") || "";
  const expected = `Bearer ${apiToken}`;
  if (supplied.length !== expected.length || !safeEqual(supplied, expected)) {
    return res.status(401).json({ error: "unauthorized" });
  }
  next();
}
function safeEqual(a, b) {
  const aa = Buffer.from(a); const bb = Buffer.from(b);
  return aa.length === bb.length && timingSafeEqual(aa, bb);
}
async function upstream(path) {
  const url = new URL(path, apiBase);
  const headers = { "User-Agent": "IHOR-MUSIC-Gateway/1.0" };
  if (upstreamCookie) headers.Cookie = upstreamCookie;
  const response = await fetch(url, { headers, signal: AbortSignal.timeout(12_000) });
  if (!response.ok) throw new Error(`upstream status ${response.status}`);
  return response.json();
}

app.get("/health", (_req, res) => res.json({ status: "ok" }));
app.use("/v1", authenticate);

app.get("/v1/search", async (req, res) => {
  const q = String(req.query.q || "").trim().slice(0, 100);
  if (!q) return res.status(400).json({ error: "q is required" });
  try {
    const data = await upstream(`/search?keywords=${encodeURIComponent(q)}&type=1&limit=20`);
    const songs = data?.result?.songs || [];
    const results = songs.map(song => ({
      id: Number(song.id),
      title: String(song.name || "Unknown"),
      artist: (song.artists || song.ar || []).map(a => a.name).join(", ") || "Unknown",
      album: song.album?.name || song.al?.name || null,
      artworkUrl: song.album?.picUrl || song.al?.picUrl || null
    })).filter(song => Number.isSafeInteger(song.id) && song.id > 0);
    res.set("Cache-Control", "private, max-age=30").json({ results });
  } catch (error) {
    res.status(502).json({ error: "music provider unavailable" });
  }
});

app.get("/v1/stream/:id", async (req, res) => {
  if (!/^\d{1,15}$/.test(req.params.id)) return res.status(400).json({ error: "invalid track id" });
  try {
    const data = await upstream(`/song/url/v1?id=${req.params.id}&level=standard`);
    const item = data?.data?.[0];
    if (!item?.url) return res.status(404).json({ error: "no playable stream for this track" });
    const url = new URL(item.url);
    if (!["http:", "https:"].includes(url.protocol)) return res.status(502).json({ error: "invalid upstream URL" });
    res.set("Cache-Control", "no-store").json({ url: url.toString() });
  } catch {
    res.status(502).json({ error: "music provider unavailable" });
  }
});

app.listen(port, "0.0.0.0", () => process.stdout.write(`IHOR gateway listening on ${port}\n`));
