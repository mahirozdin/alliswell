# Self-hosting AllisWell

Run your own AllisWell in a few minutes. Two published images, your own
database, your own domain — no account with anyone, no data leaving your server.

| Image                              | What it is                                                                                                           |
| ---------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `ghcr.io/mahirozdin/alliswell-api` | The Node/Fastify API. Applies its own database migrations on start.                                                  |
| `ghcr.io/mahirozdin/alliswell-web` | The Flutter web app behind nginx. Reads your API address at **container start**, so one image fits every deployment. |

Both are published on every release for `linux/amd64` and `linux/arm64`, tagged
`X.Y.Z`, `X.Y` and `latest`.

Each [release](https://github.com/mahirozdin/alliswell/releases/latest) also carries the
desktop app: a Windows zip (`alliswell-windows-x64.zip`) and a Linux tar.gz
(`alliswell-linux-x64.tar.gz`); macOS builds from source. The same binary serves every
instance: on first start, choose your server on the sign-in screen. The web bundle
(`alliswell-web-X.Y.Z.tar.gz`) is there too, for serving behind your own API without the
image.

> **Self-hosting this inside a company?** Two things are worth knowing before you start.
> The licence draws its line at person versus company — a business running AllisWell for
> its team needs a commercial licence, at any size ([Licence and commercial
> use](../README.md#-licence--commercial-use)). And if what you actually need is teams,
> permissions, units, a service desk with SLAs or a public request portal, those are the
> **[Enterprise edition](https://alliswell.space/enterprise)** ([Türkçe](https://alliswell.space/enterprise/tr)), which is installed
> the same way — your hardware, your database. Everything below applies to both.

---

## 1. Quick start

```bash
# 1. Get the stack definition and the config template
curl -O https://raw.githubusercontent.com/mahirozdin/alliswell/main/docker-compose.selfhost.yml
curl -o .env https://raw.githubusercontent.com/mahirozdin/alliswell/main/.env.selfhost.example

# 2. Generate the two required secrets (they must differ)
echo "JWT_ACCESS_SECRET=$(openssl rand -hex 32)"  >> .env
echo "JWT_REFRESH_SECRET=$(openssl rand -hex 32)" >> .env

# 3. Edit .env — set your domains and database passwords
#    ALLISWELL_API_URL, CORS_ORIGIN, DATABASE_PASSWORD, MYSQL_ROOT_PASSWORD
nano .env

# 4. Start
docker compose -f docker-compose.selfhost.yml up -d
```

That is it. The API creates the schema itself on first boot; open the web app,
register the first account, and you are running.

By default both containers bind to **loopback** (`127.0.0.1:3000` for the API,
`127.0.0.1:8080` for the web app) because they speak plain HTTP — put a TLS
proxy in front (§3).

## 2. The two addresses that must match

This is the only part people get wrong:

- **`ALLISWELL_API_URL`** — where the _browser_ reaches your API, e.g.
  `https://api.alliswell.example`. It is injected into the web bundle at
  container start.
- **`CORS_ORIGIN`** — where the web app is served from, e.g.
  `https://alliswell.example`. The API rejects browser calls from anywhere else.

If the app loads but every action fails with a network error, these two are
almost always inconsistent with the domains you actually browse to.

## 3. TLS / reverse proxy

Terminate TLS in front of the containers. Any proxy works; the two rules that
matter are **WebSocket upgrade** (live sync uses Socket.IO over WebSocket only)
and forwarding the client IP.

Also let request bodies up to **10 MB** through to the API. The import wizard
sends a Todoist or TickTick export in one request, and nginx's default limit
(1 MB) answers a larger backup with `413`. Caddy has no limit by default.

<details>
<summary>Caddy (simplest — automatic certificates)</summary>

```caddy
alliswell.example {
    reverse_proxy 127.0.0.1:8080
}

api.alliswell.example {
    reverse_proxy 127.0.0.1:3000
}
```

Caddy proxies WebSockets and sets `X-Forwarded-*` on its own.
</details>

<details>
<summary>Nginx</summary>

```nginx
server {
    server_name api.alliswell.example;
    client_max_body_size 10m;   # imports from Todoist/TickTick send up to 10 MB
    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;   # WebSocket
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}

server {
    server_name alliswell.example;
    location / { proxy_pass http://127.0.0.1:8080; }
}
```

</details>

<details>
<summary>Apache</summary>

Needs `mod_proxy`, `mod_proxy_http`, `mod_proxy_wstunnel` and `mod_rewrite`.

```apache
ProxyPreserveHost On
RewriteEngine On
RewriteCond %{HTTP:Upgrade} =websocket [NC]
RewriteRule ^/?(.*) ws://127.0.0.1:3000/$1 [P,L]
# AI chat streams as Server-Sent Events (docs/AI.md §3): the stream must reach
# the client UNBUFFERED, or "thinking…" and "broken" become indistinguishable.
# 1) keep mod_deflate away from event streams, 2) flush proxy packets as they
# arrive, 3) keep the idle timeout ABOVE the 15 s heartbeat (AI_HEARTBEAT_MS).
SetEnvIf Request_URI "/ai/chat$" no-gzip=1
ProxyPass        / http://127.0.0.1:3000/ flushpackets=on
ProxyPassReverse / http://127.0.0.1:3000/
ProxyTimeout 120
```

After changing the conf, prove it with a curl — buffered SSE looks exactly like
a hung model, so the proof is non-negotiable (the OPH-217 checklist): a POST to
`/api/v1/workspaces/…/ai/chat` with `curl -N` must print `event:` frames
INCREMENTALLY, not in one burst at the end.

</details>

Keep `TRUST_PROXY=true` (the default in the compose file) so the API reads the
real client IP from `X-Forwarded-For`. Without it every request looks like it
came from the proxy and the per-IP rate limits collapse into one shared bucket.

### Rate limits

All per minute ([ADR-0045](adr/0045-rate-limits-count-who-is-asking.md)). A
signed-in person counts against their own budget wherever they connect from,
so a whole office behind one NAT address no longer shares one; the defaults
fit a team as they are.

| Variable | Default | Counts |
| --- | --- | --- |
| `RATE_LIMIT_MAX` | 300 | per signed-in user; per IP for anonymous requests |
| `RATE_LIMIT_AUTH_MAX` | 10 | sign-in / sign-up / refresh, per IP **and** account |
| `RATE_LIMIT_AUTH_IP_MAX` | 10 × `RATE_LIMIT_AUTH_MAX` | the same endpoints, per IP across all accounts |
| `API_KEY_RATE_LIMIT_MAX` | 300 | per API key |

A large site whose people all sign in at the start of a shift from one address
may raise `RATE_LIMIT_AUTH_IP_MAX`; `RATE_LIMIT_AUTH_MAX` is the brute-force
guard for one account and rarely needs to move.

## 4. Upgrading — your data stays

```bash
docker compose -f docker-compose.selfhost.yml pull
docker compose -f docker-compose.selfhost.yml up -d
```

The API applies any new migrations on start. Migrations are **append-only**:
they add to the schema, never rewrite your rows. Your data lives in the named
volumes (`mysql_data`, `redis_data`) which survive `pull`, `up`, `down` and
image changes — only `docker compose down -v` destroys them.

Pin a version instead of following `latest` by setting `ALLISWELL_VERSION=0.4.0`
in `.env`.

**Back up before upgrading** (recommended):

```bash
docker compose -f docker-compose.selfhost.yml exec -T mysql \
  mysqldump -ualliswell -p"$DATABASE_PASSWORD" --single-transaction alliswell \
  | gzip > alliswell-backup-$(date +%F).sql.gz
```

## 4b. Backups, and getting back

Three things have to survive, and only one of them is the database.

| What | Where it lives | If you lose it |
|---|---|---|
| **The database** | MySQL | Everything |
| **The objects** | your S3 bucket / `storage` volume | Every attachment; the rows that name them survive and point at nothing |
| **The keys in `.env`** | `.env` | Explained below, and it is the one people miss |

Settings ▸ Data ▸ "Export everything" is not this backup: it is one person's own copy of their
tasks, projects, tags and notes, made on their device, with no attachments and no way to restore
a server from it.

### Take a backup

```bash
docker compose -f docker-compose.selfhost.yml exec -T mysql \
  mysqldump -ualliswell -p"$DATABASE_PASSWORD" \
  --single-transaction --no-tablespaces alliswell \
  | gzip > alliswell-backup-$(date +%F).sql.gz
```

`--single-transaction` takes the dump from one consistent point without locking
anybody out. `--no-tablespaces` is there because the application's own database
user has no `PROCESS` privilege: without the flag mysqldump prints a line
beginning with `Error:` about tablespaces, and **still exits 0 with a complete
dump**. That is worse than a failure — an operator either panics at a healthy
backup or learns to ignore stderr from backup jobs, and the second one is how a
real failure gets missed a year later.

### Put it back

```bash
gzip -dc alliswell-backup-2026-08-31.sql.gz \
  | docker compose -f docker-compose.selfhost.yml exec -T mysql \
    mysql -ualliswell -p"$DATABASE_PASSWORD" alliswell
```

Restore into an EMPTY database. The dump carries `DROP TABLE IF EXISTS` for what
it knows about, and nothing for what it does not — restoring over a newer schema
leaves the tables that were added since, half-populated and unaccounted for.

### **Back up `.env` with the database, or the restore is half a restore**

Several things in the database are encrypted at rest, each under its own key
from `.env`: calendar tokens (`CALENDAR_TOKEN_KEY`), AI provider keys
(`AI_TOKEN_KEY`), two-factor secrets (`AUTH_TOTP_KEY`). Those keys are **not in
the dump** — that is the point of them.

Restore a database with different keys and the restore looks perfect: every
table is back, every row is there, and the encrypted columns are permanently
unreadable. For two-factor secrets that means **everybody who set up an
authenticator can no longer sign in**, with correct passwords, into a database
that is entirely intact.

Keep `.env` wherever you keep the dumps, and keep them together.

### Prove it, before you need it

A backup nobody has restored is a hope with a filename. Once — on a scratch
database, not production:

```bash
gzip -dc alliswell-backup-2026-08-31.sql.gz | mysql -uroot -p scratch_db
```

then check that a row you recognise is in there. The one number worth writing
down is how long the restore took, because that is your recovery time and it is
the only figure in this section you cannot guess.

## 5. Optional: file attachments (Cloudflare R2 / any S3)

Attachments are off until you configure a bucket; the app says so honestly
rather than failing. Bytes go direct — the API hands out short-lived
presigned URLs and the browser talks to the bucket, so your server pays no
bandwidth for them.

There is one exception and it is small enough to plan for: a page that cannot
run JavaScript cannot sign its own upload, so if you run the enterprise
overlay's public request page, a file attached there is posted to your API and
relayed to the bucket. It is capped at 5 MB and one file per submission, with
its own rate ceiling. Budget for that bandwidth only if you publish such a
link; nothing else in the product relays bytes (ADR-0011's amendment).

1. Create a bucket (R2, MinIO, B2, S3 — anything S3-compatible) and an API
   token scoped to it.
2. **Keep the bucket private.** Do not enable public access: the only way in is
   a presigned URL the API mints for an authenticated member.
3. Add a CORS rule so browsers may upload/download:
   ```json
   [
     {
       "AllowedOrigins": ["https://alliswell.example"],
       "AllowedMethods": ["GET", "PUT"],
       "AllowedHeaders": ["content-type"],
       "MaxAgeSeconds": 3600
     }
   ]
   ```
4. Fill `STORAGE_S3_*` in `.env` and restart. `STORAGE_MAX_UPLOAD_MB` (default 10) is enforced _before_ an upload starts, and an upload that lies about its
   size has its object deleted. `STORAGE_USER_QUOTA_MB` (default 0 = no limit) caps how much one person keeps across the
   workspaces they own ([ADR-0073](adr/0073-per-person-storage-quota.md)).

Details: [ATTACHMENTS.md](ATTACHMENTS.md).

## 6. Optional: Google Calendar two-way sync

1. Google Cloud Console → create an **OAuth client (Web application)**.
2. Add the redirect URI `https://api.alliswell.example/api/v1/integrations/google/callback`.
3. Set `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `GOOGLE_REDIRECT_URI` and
   `CALENDAR_TOKEN_KEY` (`openssl rand -hex 32` — it encrypts the stored OAuth
   tokens) in `.env`, then restart.

Setting `GOOGLE_WEBHOOK_URL` additionally asks Google to push changes the moment
they happen. Google only pushes to a domain it has verified (Search Console →
Google Cloud domain verification); until then AllisWell polls every few minutes
on its own, so sync works either way.

## 6a. Optional: iCloud or any CalDAV calendar

Off by default. Turning it on lets your users mirror their tasks into an iCloud calendar
(with an Apple app-specific password) or any CalDAV server — Nextcloud, Radicale, Fastmail —
two-way, from this server, on every platform ([CALDAV.md](CALDAV.md),
[ADR-0059](adr/0059-caldav-connector.md)).

1. Set `CALENDAR_TOKEN_KEY` (`openssl rand -hex 32`) — it encrypts the stored calendar
   passwords; production refuses to start with CalDAV on and a placeholder key.
2. Set `CALDAV_ENABLED=true` in `.env` and restart.

**What you take on:** this server then **stores your users' calendar passwords**
(encrypted, never shown again, checked before they are kept). Whoever runs the server
and holds the key can read those calendars — the app says so before a user connects.
Back up `CALENDAR_TOKEN_KEY` with the database (§4b).

CalDAV has no push: accounts are polled every `CALENDAR_SYNC_SWEEP_SEC` (300 s).

**A Nextcloud on your LAN, or plain http:** by default the connector only talks to public
`https://` hosts — every address is checked when it connects, so a user cannot point the
server at your router or another internal service. `CALDAV_ALLOW_PRIVATE_HOSTS=true` lifts
that for a LAN Nextcloud. **Every user of this instance can then make the server send
requests into your network.** Only turn it on for an instance where you trust everyone
with an account.

## 6b. AI (on by default — BYOK)

The embedded AI track (Epic 20, [AI.md](AI.md)) is **bring-your-own-key**: users
add their own Anthropic / OpenAI / Gemini / OpenRouter key (or an Ollama base
URL) in Settings, so the instance needs no AI credentials of its own. What the
instance owner controls:

- **`AI_TOKEN_KEY`** (`openssl rand -hex 32`) encrypts stored user keys at rest.
- **`AUTH_TOTP_KEY`** (`openssl rand -hex 32`) does the same for two-factor secrets, and
  signs the recovery-code digests. Its own key on purpose: losing one of these must not
  cost you the others. Set it before anybody enrols — changing it later makes every
  existing authenticator and recovery code unreadable, which locks those people out.
  **Required in production while AI is enabled (the default)** — upgrading to
  v0.9.0 means either generating this key or setting `AI_ENABLED=false`.
- **`AI_ENABLED=false`** withdraws the feature honestly: every `/ai/*` endpoint
  answers 404 and the app hides every AI surface.
- Optional **instance-wide keys** (`AI_ANTHROPIC_API_KEY`, `AI_OPENAI_API_KEY`,
  `AI_GEMINI_API_KEY`, `AI_OPENROUTER_API_KEY`, `AI_OLLAMA_BASE_URL`) let
  members use the instance's provider account (`instance_env` connections);
  `AI_DAILY_TOKEN_CAP` bounds each user's daily spend on those.

## 6c. AI in Claude / ChatGPT (the MCP connector)

Users can add AllisWell to their own Claude or ChatGPT account so the AI works
against their workspace on their subscription — AllisWell spends no model money.
Set **`API_PUBLIC_URL`** to your instance's public origin (HTTPS in production);
it is the OAuth issuer and MCP resource identity. **`MCP_ENABLED=false`**
withdraws the connector (every `/mcp` and `/oauth/*` route answers 404). This
switch is **independent of `AI_ENABLED`**.

Your users' **connector URL is `<API_PUBLIC_URL>/mcp`** — on the API's origin,
not the web app's (the app shows it under Settings → Integrations). Check it
from outside before you hand it out: `curl -i https://<your-api>/mcp` must
answer **401** with a `www-authenticate: Bearer resource_metadata=…` header; an
HTML page means the request reached a website instead of the API. Clients may
register dynamically or name themselves by a metadata URL
(`MCP_CIMD_ENABLED`, on by default). Full setup, troubleshooting and the tool
list: [MCP.md](MCP.md).

The connector's sign-in page offers **Continue with Google / Apple** when
`SIGN_IN_GOOGLE_WEB_CLIENT_ID` / `SIGN_IN_APPLE_SERVICE_ID` are set (Apple needs
an https `API_PUBLIC_URL`). Register `<API_PUBLIC_URL>/oauth/authorize/callback`
as an authorized redirect URI on the Google *Web application* client and as a
Return URL on the Apple Services ID ([ADR-0049](adr/0049-mcp-consent-social-sign-in-and-second-factor.md)).

## 6d. Optional: push (and why reminders work without it)

Reminders are scheduled **on the device**, from its own copy of your data
([NOTIFICATIONS.md](NOTIFICATIONS.md) §0). That is why an alarm fires in
aeroplane mode, and it does not change. Push is for the two cases local
scheduling cannot reach:

- a device that has not been running since you changed something, and
- a **browser**, which cannot schedule a local notification at all — no browser
  can, so a tab that is not open at 07:30 can only be alerted from here.

Leave all of it unset and nothing registers, nothing is sent, and your instance
behaves exactly as it did before this existed. The credentials are the switch.

**Browsers (Web Push).** Generate a key pair and set all three, or none — half a
block is a boot error rather than a browser quietly refusing to subscribe:

```bash
npx web-push generate-vapid-keys
```

```
PUSH_VAPID_PUBLIC_KEY=…
PUSH_VAPID_PRIVATE_KEY=…
PUSH_VAPID_SUBJECT=mailto:you@example.com
```

The subject must be a `mailto:` address or an `https://` URL — a push service
uses it to reach you when something is wrong with what you are sending.

**Android and iPhone (FCM).** Firebase console → project settings → service
accounts → generate a private key, and save it **beside your `.env`** as
`fcm-service-account.json` — the two secrets then live, and get backed up,
together.

The API runs in a container that mounts nothing from your host, so the file has
to be handed to it explicitly. Add both lines:

```yaml
# docker-compose.selfhost.yml, under the `api` service
volumes:
  - ./fcm-service-account.json:/app/fcm-service-account.json:ro
```

```
PUSH_FCM_SERVICE_ACCOUNT_FILE=/app/fcm-service-account.json
```

Add the mount only once the file exists: Docker answers a bind mount whose
source is missing by creating a *directory* there, and the API then fails to
boot complaining that its service account is not JSON. The container runs as
uid 1000, so the file must be readable by it (`chmod 644`).

Never put the JSON itself in a variable: a private key in the environment ends
up in `ps`, in a crash dump, and in whatever collects the process environment.
iPhones are reached through FCM's APNs relay, so there is no second integration
to set up — you upload your APNs key to Firebase, not to AllisWell.

**What crosses Google's, Apple's or Mozilla's servers.** Identifiers, and the
*name* of a fixed message — never a task's title or contents
([ADR-0038](adr/0038-server-to-device-delivery.md)). The device already has the
text; the push only says which row to look at. `npm run check:push-payload` is
the gate that keeps that true.

## 6e. Optional: "Forgot password?" by email

"Forgot password?" on the sign-in screen works on every install
([ADR-0064](adr/0064-password-reset-links.md)). What it does depends on whether the API can send
mail.

**Without SMTP (the default)** the app says "This server doesn't send email" and shows the
command below. Whoever runs the server creates the link and passes it on by hand:

```bash
docker compose -f docker-compose.selfhost.yml exec api \
  node apps/api/src/cli/password-reset-link.js person@example.com
```

It prints a link that works once, for 24 hours. Any earlier link for that account stops working.
Without `APP_PUBLIC_URL` and with more than one `CORS_ORIGIN`, it prints only the code. In the app,
open "Forgot password?" → "I have a link" and paste it. From a source checkout, run
`npm run password:reset-link -- person@example.com`.

**With SMTP** the link is mailed. It works once, for an hour (`PASSWORD_RESET_TTL_MIN`). Set these
in `.env` and restart:

```bash
APP_PUBLIC_URL=https://alliswell.example   # where the web app is served; links open here
SMTP_HOST=smtp.example.com
SMTP_PORT=587                               # SMTP_SECURE=true for 465
SMTP_USER=…                                 # leave both empty for an open relay
SMTP_PASSWORD=…
SMTP_FROM=AllisWell <no-reply@alliswell.example>
```

The block is all-or-nothing. A host without `SMTP_FROM` or `APP_PUBLIC_URL`, or a user without a
password, stops the API at boot with the missing names. The form gives the same answer whether an
address has an account or not. It mails at most three links per account per hour. Setting the new
password signs the account out everywhere, and a second factor stays on.

## 6f. Do people stay? The cohort report

If other people use your server, one command says whether they found a use for it
([ADR-0075](adr/0075-product-metrics-from-the-operators-own-database.md)):

```bash
docker compose -f docker-compose.selfhost.yml exec api \
  node apps/api/src/cli/cohort-report.js --weeks 12
```

It prints one row per week of sign-ups (weeks start on Monday, UTC): how many people signed up, made
something in their first 10 minutes and first day, were active in weeks 1, 2 and 4, and came back
after three quiet days; then which doors (app, MCP, import) and platforms they use, how many
silenced an alarm, and how many asked for their account to be deleted. `--weeks` takes 1 to 104
(default 12) and `--json` prints the same for a script. From a source checkout, run
`npm run cohort:report -- --weeks 12`.

It only reads your database and sends nothing anywhere. It prints groups, never a name, an address
or an id, and never a group smaller than five:

| Cell | Means |
| --- | --- |
| `<5` | one to four people |
| `>15` | everyone but one to four people |
| `*` | withheld, because it would give a group of one to four away |
| `—` | not known: the period is not over for everyone in that week, or, for "deletion pending", such accounts are purged by now |

Accounts already purged leave no row, so they are missing from every number.

## 7. Using your own database or Redis

Point the API at them and drop the bundled services: set `DATABASE_HOST`,
`DATABASE_PORT`, `REDIS_URL` in `.env`. **MySQL 8.0+ and MariaDB 10.11+** are
both supported — the schema picks a compatible collation per server on its own.

## 8. Troubleshooting

| Symptom                                                       | Cause                                                                                                                           |
| ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| App loads, everything fails with a network error              | `ALLISWELL_API_URL` / `CORS_ORIGIN` do not match your real domains (§2).                                                        |
| Changes do not appear on other devices until reload           | WebSocket upgrade is not passing through the proxy (§3).                                                                        |
| Everyone gets rate-limited at once                            | `TRUST_PROXY` is off behind a proxy (§3).                                                                                       |
| `Unknown collation` on first start                            | The database is older than MySQL 8.0 / MariaDB 10.11.                                                                           |
| Uploads fail only in the browser                              | The bucket has no CORS rule for your web origin (§5).                                                                           |
| `rsync`/`scp` to the server fails with "is your shell clean?" | A login script or MOTD prints to stdout on every SSH session; silence it (`>/dev/null 2>&1`) or copy with `tar \| ssh` instead. |

Check what the API thinks of itself at any time:

```bash
curl https://api.alliswell.example/health/ready
# {"status":"ok","checks":{"mysql":{"status":"up"},"redis":{"status":"up"}}}
```

`"status":"degraded"` names the failing dependency in the same response.
