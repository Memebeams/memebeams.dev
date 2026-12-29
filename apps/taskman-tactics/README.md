# Taskman Tactics in the clan webapp

The clan webapp runs as one Docker service on Render:

| Address | What |
|---|---|
| `/` | Placeholder page (`apps/home`) |
| `/clan` | Clan website |
| `/battleship/` | Battleship website |
| `/api/battleship/...`, `/sync-bounty` | Battleship API and bounty sync |
| `/map/` | Taskman Tactics map, when `TT_ENABLED=true` |
| `/tt-admin` | Taskman Tactics admin site, when `TT_ENABLED=true` |
| `/api/...` | Taskman Tactics API, when `TT_ENABLED=true` |

The bounty bot runs in the same service, and so does the Taskman Tactics bot when `TT_RUN_BOT=true`. The same addresses work on `memebeams.dev` and `memebeams-dev.onrender.com`. Use the admin site at `https://memebeams-dev.onrender.com/tt-admin`.

The battleship website and the Taskman Tactics code aren't copied here. The `Dockerfile` downloads fixed versions of them, so a change to `osrs-battleship` shows up on this site once `BATTLESHIP_REF` there is updated. `one-address.sh` and `patch-bot.sh` hold the small changes made to them. Only `tt-sherlock` has a license, so get the owner's OK before running the rest of Taskman Tactics.

## Moving the live service to Docker

Do this once, with `TT_ENABLED` unset, at a quiet time. The clan bot and API are down briefly while it switches.

1. Render snapshots the disk daily, which covers the data. For a newer copy, download `/var/data` from the service's Shell first.
2. In the service's **Settings > Build > Source > Edit**, keep this repository and the `main` branch, change the runtime from Node to **Docker**, and deploy. The disk stays at `/var/data`.
3. Check in the deploy log that it is building the latest commit on `main`.
4. Check `/bounty` in Discord and the battleship site.

To go back, change the runtime to Node again, with build command `npm run build:render` and start command `npm run serve:render`.

## Using memebeams.dev

1. On the service, open **Settings > Custom Domains** and add `memebeams.dev`. Render adds `www.memebeams.dev` too, as a redirect.
2. At your DNS provider, add:
   - for `memebeams.dev` itself, an ANAME or ALIAS record to `memebeams-dev.onrender.com`, or else an A record to `216.24.57.1`. On Cloudflare, use a CNAME.
   - for `www`, a CNAME record to `memebeams-dev.onrender.com`.
3. Remove any other A, AAAA or CNAME records on those two names. Leave MX and TXT records alone.
4. Back in Render, click **Verify** on both.

## Turning on Taskman Tactics

Set these on the service, then deploy:

- `TT_ENABLED=true`
- `FIRST_ADMIN_EMAIL` and `FIRST_ADMIN_PASSWORD` (12 or more characters). They are only used while there are no admins, so remove the password after signing in.

Load the sample game data from the Shell:

```bash
cd /app/admin
export DB_CONNECTION=sqlite DB_DATABASE=/var/data/taskman/taskman.sqlite LARAVEL_STORAGE_PATH=/var/data/taskman/admin-storage
for s in RegionSeeder TerritorySeeder ActivitySeeder TaskSeeder; do php artisan db:seed --class=$s --force; done
chown -R www-data:www-data /var/data/taskman
```

That covers 17 of the map's 43 territories. Change the slug `kharyll` to `kharyrll`, then add the rest, the borders and the starting owners in the admin site.

## Turning on its bot

Taskman Tactics needs its own Discord bot, separate from the bounty bot, with the Server Members and Message Content intents on.

1. Create the roles, a tech warnings channel, one private category per team, and private categories for the regions.
2. Enter each region's category ID in the admin site first. Otherwise the bot creates territory channels that everyone can see.
3. Set these, then deploy:
   - `TT_RUN_BOT=true`, `TT_DISCORD_TOKEN`, `EVENT_STARTS_AT` (UTC, such as `2027-07-01T18:00:00Z`)
   - `TASKMAN_TACTICS_GUILD_ID`, `TECH_WARNINGS_CHANNEL_ID`
   - `ADMIN_ROLE_ID`, `TECH_MASTER_ROLE_ID`, `CAPTAIN_ROLE_ID`, `LIEUTENANT_ROLE_ID`, `TASKER_ROLE_ID`, `CONTESTANT_ROLE_ID`
   - `TEAM_BANDOS_ROLE_ID`, `TEAM_SARADOMIN_ROLE_ID`, `TEAM_ZAMORAK_ROLE_ID`, `TEAM_ARMADYL_ROLE_ID`
   - `ALAN_USER_ID`, `PHAPHA_USER_ID`, `KELTIC_USER_ID`: three members of your server. All are required.
4. Teams appear after about a minute. Enter each team's category ID in the admin site. Until then the bot stops itself and is retried every minute.

## The map

The map is at `/map/` as soon as `TT_ENABLED` is on. The bot's links in Discord go to `https://memebeams.dev/map`, set by `TT_MAP_URL` in the `Dockerfile`.

## Good to know

- A push to `main` redeploys everything, both bots included. Turn auto-deploy off during an event.
- The Taskman Tactics database is backed up to `/var/data/taskman/backups` every six hours, newest eight kept. That is the same disk, so download copies during an event.
- Admin invitations and password resets go by email and need `MAIL_MAILER=resend`, `RESEND_API_KEY` and `MAIL_FROM_ADDRESS`.
- The "Schedule" check on the admin site's health page always fails. The scheduler only feeds that page, so it is left off to save memory.
