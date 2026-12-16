Second release of the GhostPass server and web app. Nothing changes for an existing instance unless you set the new variable below.

## For self-hosters and hosting providers

**Bootstrap token: who may create the first account.** An instance you set up for someone else is online before that person arrives. Until now, whoever found its address first could create the first account. Set `GHOSTPASS_BOOTSTRAP_TOKEN` (at least 32 characters, for example `openssl rand -hex 32`) and send the future administrator an activation link:

```
https://pass.example.com/#bootstrap=<token>
```

While the instance has no account:

- sign-up requires that token, whatever `GHOSTPASS_REGISTRATION` says. Without it, or with a wrong one, the server answers `403` with `code: "bootstrap_required"`;
- if `GHOSTPASS_ADMIN_EMAILS` is set, the first account must use one of those addresses (`403`, `code: "bootstrap_email"` otherwise), so a forwarded link cannot produce an instance with no administrator;
- `/api/config` reports sign-up as `closed`, so the mobile apps and the extension hide it.

Once the first account exists, the token is ignored. **With a bootstrap token set, sign-up is then closed by default**: the administrator opens it from the *Administration* view if they want to. `GHOSTPASS_REGISTRATION=open` or `closed` still pins it, as before.

The token never chooses the master password: the administrator picks it in their own browser, as for any account, and you never learn it. The token travels in the URL fragment (`#`), which browsers never send to the server, so it stays out of access logs; the web app removes it from the address bar as soon as it has read it. A token shorter than 32 characters stops the server at startup, and the server never writes the token to its logs.

Two simultaneous sign-ups with the right token (a double click, a link opened twice) create one first account, not two.

**Web app.** Since `v0.1.0`, the vault screen has been reworked: a sidebar with folders, menus on every entry, keyboard shortcuts (with a help panel), a large-character display to copy a secret by hand, and a *Security* view that scores the vault and lists weak, reused and breached passwords. The breach check is only run when you ask for it.

**Dependencies.** `serde_json` 1.0.157 in the crypto core (RUSTSEC-2026-0649, RUSTSEC-2026-0650).

## Images

```
ghcr.io/stackopshq/ghostpass:v0.2.0        # API
ghcr.io/stackopshq/ghostpass:v0.2.0-web    # web app behind nginx
```

To run this version: `GHOSTPASS_TAG=v0.2.0` in `.env`, then `podman compose -f compose.selfhost.yml pull` and `up -d`.

## Upgrading

No schema change. Back up your database before upgrading, as for any update. Environment variables are read at startup: after changing `.env`, run `up -d` again (a plain restart does not reread it).
