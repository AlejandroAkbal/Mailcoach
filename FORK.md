# Fork notes

This is `spatie/Mailcoach`, deployed by Coolify (app `rockcso`) at https://mailcoach.akbal.dev.
Keep upstream files as they are, so that syncing upstream stays a clean merge. Put our changes
in files of our own, and list every edit to an upstream file below.

## How it stays up to date

| What | How | When (UTC) |
|---|---|---|
| Upstream (`spatie/Mailcoach` main) | `.github/workflows/auto-update.yml`, job `upstream`: merges into `auto/upstream` | daily 02:30 |
| Composer packages, indirect ones included | same workflow, job `composer`: `composer update` with the 3-day cooldown set in `composer.json`; a package with a security advisory gets its fix at once (`--no-cooldown`) | daily 02:30 |
| Docker base image (pinned by digest), GitHub Actions | Dependabot (`.github/dependabot.yml`), 3-day cooldown | 03:00 |
| npm packages (no lock file) | `npm install --before` = 3 days ago, at image build | each build |

Each update arrives as a pull request. `.github/workflows/ci.yml` builds the production image
from `docker-compose.prod.yml`, boots web, Horizon, MySQL and Redis, runs the post-deployment
command (which migrates an empty database), requires `/login` 200 and Horizon running, and
then merges the bot's PR. A merge to `main` deploys through Coolify's GitHub webhook.
Majors (Composer constraints, PHP version, Actions majors) stay manual.

A PR that stays open means CI failed: read its CI run. The two usual causes:

- **Upstream conflict:** the `upstream` job fails and names the files. Merge
  `spatie/Mailcoach` main by hand, keeping the edits listed below.
- **New Mailcoach migrations:** Mailcoach ships schema changes as stubs in
  `vendor/spatie/laravel-mailcoach/database/migrations`, which are not published on update.
  When they change, CI stops. Write a migration in `database/migrations` with the schema
  change (see `2026_09_23_000000_update_mailcoach_tables_to_v10_5.php`), then update
  `.github/mailcoach-migrations.sha256` (`sha256sum *` in that folder).

Never commit to the `auto/*` branches: the workflow refuses to overwrite a human commit,
and updates stop until that branch is merged or deleted.

## Divergence from upstream

Files only we have:

- `FORK.md` (this file) and `docs/coolify-deployment.md` (Coolify setup notes, formerly our README).
- `Dockerfile`, `docker-compose.prod.yml`: the production image and stack Coolify builds.
  `docker-compose.yml` is a Laravel Sail file for local use.
- `.github/`: CI, auto-update, Dependabot, and the Mailcoach migration checksums.
- `composer.lock`: upstream ignores it because it is a `create-project` template; a deployed
  app needs it so that CI tests exactly what production installs. It is tracked despite the
  upstream `.gitignore` entry, which therefore needs no change.
- `database/migrations/2024_01_00_00000{1,2,3}_*`, `2026_02_17_*`, `2026_09_23_*`: the
  published Mailcoach migrations and the ones we wrote for later Mailcoach versions.
  `2024_01_00_000001` skips `users.welcome_valid_until` when it exists, so a new
  database can migrate; production ran it long before that check was added.

Upstream files we edit:

- `composer.json`: production requirements and PHP extensions, `predeploy`/`postdeploy`
  scripts (Coolify runs `composer run-script postdeploy` after each deploy), the cooldown
  policy, and `require-published-time: false` for Satis (it publishes no release times).
- `.gitignore`: tracks `database/migrations`; ignores `.phpunit.result.cache`.
- `.env.example`: `COMPOSER_AUTH` (Satis license, a build argument in Coolify).
- `bootstrap/app.php`: `trustProxies('*')`, as the app runs behind Coolify's proxy.
- `database/migrations/0001_01_01_00000{0,2,3}_*`: `hasTable` guards, because production's
  tables were created by older migrations.
