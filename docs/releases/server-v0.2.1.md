A fix release. If your instance sits behind a reverse proxy, as `compose.selfhost.yml` intends, users no longer share one rate limit.

## For self-hosters and hosting providers

**Rate limits now count per user, not per instance.** Until this release the server did not read `X-Forwarded-For`, so the client address it saw was the address of nginx (the `-web` image). Every user of an instance therefore shared the same counters: 100 requests a minute overall, and 10 sign-ins a minute on `/api/auth/login` and `/api/auth/register`. A load test with fifteen accounts on a hosted instance hit `429 Too Many Requests` within the first minute.

The server now takes the client address from `X-Forwarded-For`, **but only when the request comes from a trusted proxy**. A header sent by anyone else is ignored, so a client cannot pick its own address to slip past the limits. The server walks the chain from the right and stops at the first address that is not a trusted proxy.

- `GHOSTPASS_TRUSTED_PROXIES`: trusted proxies, as addresses or CIDR ranges separated by commas, or the names `loopback`, `linklocal`, `uniquelocal`. Empty (the default): `loopback,uniquelocal`, that is loopback and private addresses, which covers podman and Docker container networks. `none`: trust no proxy. A value that would trust every address (`*`, `true`, `0.0.0.0/0`, `::/0`) stops the server at startup, as does an unreadable one.
- If clients reach your instance **directly from a private network**, with no proxy in front of `web`, the default would take them for proxies: set `GHOSTPASS_TRUSTED_PROXIES` to the exact addresses of your proxies.
- Your TLS terminator must set `X-Forwarded-For`. Caddy and nginx do by default; the nginx of the `-web` image appends to it.
- `GHOSTPASS_RATE_LIMIT_MAX` (default `100`) and `GHOSTPASS_RATE_LIMIT_AUTH_MAX` (default `10`, sign-up and sign-in) set the limits, in requests per minute per client address. Raise them if a whole team leaves through one address (NAT).

Sign-in limits stay per address and are not keyed by account as well: an account key would let one address try every account at the full rate. Second-factor attempts were and remain counted per account.

The server logs at startup which proxies it trusts and the limits in force.

**`/health` reports the version.** It now answers `{"status":"ok","version":"v0.2.1"}`. The version is set when the image is built (the release tag, or `sha-<commit>` for `main`); a locally built image says `dev`.

**Memory limits in `compose.selfhost.yml`.** `mem_limit` is set on every service (API and PostgreSQL 512 MB, nginx 64 MB), so a leak in one container cannot take the machine down. Measured on a fifteen-account instance: API 146 MB, PostgreSQL 55 MB, nginx 3 MB. Raise them for a large instance.

## Images

```
ghcr.io/stackopshq/ghostpass:v0.2.1        # API
ghcr.io/stackopshq/ghostpass:v0.2.1-web    # web app behind nginx
```

To run this version: `GHOSTPASS_TAG=v0.2.1` in `.env`, then `podman compose -f compose.selfhost.yml pull` and `up -d`.

## Upgrading

No schema change. Back up your database before upgrading, as for any update. If clients reach your instance from a private network without a proxy in front, set `GHOSTPASS_TRUSTED_PROXIES` before upgrading. Environment variables are read at startup: after changing `.env`, run `up -d` again (a plain restart does not reread it).
