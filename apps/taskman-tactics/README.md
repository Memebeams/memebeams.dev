# Taskman Tactics in the clan webapp

The clan webapp runs as one Docker service on Render:

| Part | Address |
|---|---|
| Battleship API | `/api/battleship/...` (unchanged) |
| Bounty bot | Discord, plus `/sync-bounty` (unchanged) |
| Taskman Tactics admin site and API | everything else, when `TT_ENABLED=true` |
| Taskman Tactics bot | Discord, when `TT_RUN_BOT=true` |

With `TT_ENABLED` off, the service behaves as it did before Taskman Tactics was added. The public map is a separate free static site.

The Taskman Tactics code isn't copied here. The `Dockerfile` downloads fixed versions of `tt-admin` and `tt-sherlock`, and `build-map.sh` does the same for `tt-map`. To update one, change its commit there. Only `tt-sherlock` has a license, so get the owner's OK before running the others.

## Moving the live service to Docker

Do this once, with `TT_ENABLED` unset, at a quiet time. The clan bot and API are down briefly while it switches.

1. Render snapshots the disk daily, which covers the data. For a newer copy, download `/var/data` from the service's Shell first.
2. In the service's **Settings > Build > Source > Edit**, keep this repository and the `main` branch, change the runtime from Node to **Docker**, and deploy. The disk stays at `/var/data`.
3. Check in the deploy log that it is building the latest commit on `main`.
4. Check `/bounty` in Discord and the battleship site.

To go back, change the runtime to Node again, with build command `npm run build:render` and start command `npm run serve:render`.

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

1. Create the roles, a tech warnings channel, one category per team, and private categories for the regions.
2. Enter each region's category ID in the admin site first. Otherwise the bot creates territory channels that everyone can see.
3. Set these, then deploy:
   - `TT_RUN_BOT=true`, `TT_DISCORD_TOKEN`, `EVENT_STARTS_AT` (UTC, such as `2027-07-01T18:00:00Z`)
   - `TASKMAN_TACTICS_GUILD_ID`, `TECH_WARNINGS_CHANNEL_ID`
   - `ADMIN_ROLE_ID`, `TECH_MASTER_ROLE_ID`, `CAPTAIN_ROLE_ID`, `LIEUTENANT_ROLE_ID`, `TASKER_ROLE_ID`, `CONTESTANT_ROLE_ID`
   - `TEAM_BANDOS_ROLE_ID`, `TEAM_SARADOMIN_ROLE_ID`, `TEAM_ZAMORAK_ROLE_ID`, `TEAM_ARMADYL_ROLE_ID`
   - `ALAN_USER_ID`, `PHAPHA_USER_ID`, `KELTIC_USER_ID`: three members of your server. All are required.
4. Teams appear after about a minute. Enter each team's category ID in the admin site. Until then the bot stops itself and is retried every minute.

## The map

Create a free Render static site from this repository with:

- Build command: `bash apps/taskman-tactics/build-map.sh`
- Publish directory: `map-dist`
- Environment: `ADMIN_URL=https://memebeams-dev.onrender.com`
- A rewrite from `/*` to `/index.html`

## Good to know

- A push to `main` redeploys everything, both bots included. Turn auto-deploy off during an event.
- The Taskman Tactics database is backed up to `/var/data/taskman/backups` every six hours, newest eight kept. That is the same disk, so download copies during an event.
- Admin invitations and password resets go by email and need `MAIL_MAILER=resend`, `RESEND_API_KEY` and `MAIL_FROM_ADDRESS`.
- The "Schedule" check on the admin site's health page always fails. The scheduler only feeds that page, so it is left off to save memory.
