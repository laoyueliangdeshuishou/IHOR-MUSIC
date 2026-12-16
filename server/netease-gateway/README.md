# IHOR MUSIC Netease Gateway

This optional Node.js 20 gateway adapts a separately operated NeteaseCloudMusicApi Enhanced instance to the app's small, stable API contract.

## Endpoints
- `GET /health`: liveness probe (no authentication).
- `GET /v1/search?q=...`: requires `Authorization: Bearer <IHOR_API_TOKEN>`; returns normalized `{ results: [{ id, title, artist, album, artworkUrl }] }`.
- `GET /v1/stream/:id`: requires the same bearer token; returns a provider stream URL when the upstream account/region/rights allow it.

## Deploy with Docker
1. Deploy your own maintained NeteaseCloudMusicApi Enhanced instance separately, following its license and terms.
2. Copy `.env.example` to an untracked `.env`, set an HTTPS upstream URL and a high-entropy random `IHOR_API_TOKEN`. Add a server-side cookie only if you are entitled to use that account.
3. Run `docker build -t ihor-netease-gateway .`.
4. Run behind a TLS reverse proxy (Caddy/Nginx) and expose only HTTPS publicly. Keep port 8080 private to the reverse proxy.
5. Configure the iOS app with the public HTTPS gateway URL and the same bearer token in Settings.
6. Verify `/health`, then test authenticated search and playback.

## Security
- Never commit `.env`, account cookies, access tokens, or provider credentials.
- Use a unique random gateway token, rotate it if exposed, and restrict server firewall ingress.
- The gateway authenticates clients, applies a per-IP rate limit, validates query/id input, uses request timeouts, and returns only normalized metadata and stream URLs.
- For a public deployment, add persistent distributed rate limiting, monitoring, backups for configuration, and stricter per-user authentication. Do not expose the upstream provider API directly.
- The upstream API is unofficial. Provider changes, account entitlements, region, copyright and availability can prevent playback. This gateway does not bypass DRM or access controls; use only content you are authorized to play.
