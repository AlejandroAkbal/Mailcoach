<div align="center">

<img width="500" alt="Mailcoach" src="https://github.com/spatie/Mailcoach/assets/3626559/be10e73d-e1f5-42ea-870f-38c40176939e">

# Self-Hosted Mailcoach for Coolify 4

**Turnkey, production-ready Docker Compose deployment for Spatie Mailcoach Self-Hosted with Laravel Horizon, Redis, MySQL & Amazon SES.**

[![Coolify](https://img.shields.io/badge/Coolify-v4-purple.svg?style=flat-square&logo=docker)](https://coolify.io)
[![PHP](https://img.shields.io/badge/PHP-8.5-777BB4.svg?style=flat-square&logo=php)](https://www.php.net)
[![Laravel](https://img.shields.io/badge/Laravel-12.x-FF2D20.svg?style=flat-square&logo=laravel)](https://laravel.com)
[![Horizon](https://img.shields.io/badge/Laravel-Horizon-4054B2.svg?style=flat-square&logo=laravel)](https://laravel.com/docs/horizon)
[![Spatie Mailcoach](https://img.shields.io/badge/Mailcoach-v10.5-00D984.svg?style=flat-square)](https://mailcoach.app/self-hosted)
[![License](https://img.shields.io/badge/License-Proprietary%20%2F%20MIT-blue.svg?style=flat-square)](#-license)

[Features](#-key-features) • [Architecture](#%EF%B8%8F-architecture) • [Coolify Quickstart](#-quickstart-for-coolify-4) • [Configuration](#%EF%B8%8F-configuration) • [Maintenance & Updates](#-maintenance--updating) • [Operational Tips](#%EF%B8%8F-operational-tips--best-practices)

</div>

---

## 📖 Overview

[Mailcoach](https://mailcoach.app/self-hosted) by Spatie is a premier self-hosted email marketing and newsletter platform. It offers list management, drip campaigns, split testing, and transactional email tracking at a fraction of the cost of SaaS alternatives by integrating directly with high-volume senders like Amazon SES, Postmark, and Mailgun.

Because Spatie distributes Mailcoach exclusively as a proprietary Composer package via their private Satis repository and **does not publish official Docker images**, self-hosting in containerized environments typically requires rolling a custom build.

This repository provides an **automated, battle-tested Docker Compose template designed specifically for [Coolify 4](https://coolify.io)**. It packages the web application, queue workers, task scheduler, and Redis cache into a zero-drift, self-healing stack.

---

## ✨ Key Features

- 🚀 **Turnkey Coolify 4 Support:** Pre-configured `docker-compose.prod.yml` that works seamlessly with Coolify's Docker Compose build pack.
- ⚡ **Full Laravel Horizon Worker:** Dedicated queue processing container with configured queues (`mailcoach-general`, `mailcoach-heavy`, `mailcoach-feedback`) and health checks.
- ⏱️ **Built-in Laravel Scheduler:** Dedicated single-replica `laravel-scheduler` container running `php artisan schedule:work` with `healthcheck-schedule` and graceful `SIGTERM` shutdown — no Coolify scheduled task needed.
- 🔒 **Satis Authentication:** The license (`COMPOSER_AUTH`) is a Docker build argument: it stays out of git and out of the running app's environment, but it is visible in the image history on the server.
- 🔄 **Automatic Updates:** Upstream, Composer (majors too), the PHP version, the base image and GitHub Actions arrive as PRs that CI tests and merges (see `FORK.md`).
- 🛡️ **Zero Downtime & Isolated Resources:** Portable image tagging (`${COOLIFY_RESOURCE_UUID:-mailcoach}-laravel:latest`) that prevents image collisions across multi-tenant servers.
- 📧 **Enterprise Email Ready:** Built-in support for Amazon SES (with SNS webhook feedback for bounces/complaints), Postmark, Mailgun, and SendGrid.

---

## 🏛️ Architecture

```
                                  ┌───────────────────────────────┐
                                  │ Coolify / Reverse Proxy (SSL) │
                                  └───────────────┬───────────────┘
                                                  │ HTTP :80
                                                  ▼
┌─────────────────────────┐             ┌───────────────────┐             ┌─────────────────────────┐
│     Redis (Alpine)      │◄────────────┤   laravel (Web)   ├────────────►│         MySQL 8         │
│  Queues, Cache, Session │             │ Nginx + PHP-8.5   │             │   Persistent Storage    │
└────────────▲────────────┘             └───────────────────┘             └────────────▲────────────┘
             │                                                                         │
             ├─────────────────────────────────────────┐                               │
             │                                         │                               │
┌────────────┴────────────┐             ┌──────────────┴────────────┐                  │
│ laravel-horizon (Worker)│             │ laravel-scheduler (Cron)  │                  │
│  Background Jobs & SES  │             │   artisan schedule:work   ├──────────────────┘
└─────────────────────────┘             └───────────────────────────┘
```

---

## 🚀 Quickstart for Coolify 4

### Step 1: Create Resource in Coolify
1. In your Coolify dashboard, navigate to **Projects** → Select your Environment → **New Resource**.
2. Select **Public / Private Git Repository**.
3. Repository URL: `https://github.com/AlejandroAkbal/Mailcoach` (or your private fork).
4. Set the **Build Pack** to **Docker Compose**.
5. Set **Docker Compose Location** to `/docker-compose.prod.yml`.

---

## ⚙️ Configuration

### Step 2: Configure Build Secrets
Under your Application settings in Coolify, go to **Environment Variables** and add your build-time Composer license credentials:

* Mark as **Build-time variable** (`COMPOSER_AUTH`):
```json
{"http-basic":{"satis.spatie.be":{"username":"YOUR_SPATIE_EMAIL","password":"YOUR_MAILCOACH_LICENSE_KEY"}}}
```

### Step 3: Configure Runtime Environment Variables
Add the standard runtime secrets under **Environment Variables**:

| Variable | Recommended / Default | Description |
| :--- | :--- | :--- |
| `APP_NAME` | `Mailcoach` | Application display name |
| `APP_ENV` | `production` | Environment mode |
| `APP_KEY` | *(Generate via `php artisan key:generate`)* | 32-character AES encryption key |
| `APP_URL` | `https://mailcoach.yourdomain.com` | Public HTTPS URL for your deployment |
| `DB_PASSWORD` | *(Generate a secure password)* | MySQL root & application database password |
| `DB_DATABASE` | `mailcoach_db` | MySQL database name |
| `DB_USERNAME` | `mailcoach_user` | MySQL database username |

*(Database and Redis connection variables are automatically linked via Docker Compose service discovery).*

### Step 4: Scheduler (Built-in)
Mailcoach requires the Laravel scheduler to run every minute for automations, scheduled campaigns, and feedback processing.

This is handled automatically by the dedicated `laravel-scheduler` service in `docker-compose.prod.yml`, which runs `php /var/www/html/artisan schedule:work` with `healthcheck-schedule` and graceful `SIGTERM` shutdown.

* **Do not add a Coolify Scheduled Task** for `schedule:run` — an external scheduled task duplicates runs and can target the wrong container while Compose services are recreating during redeploys.
* **Keep `laravel-scheduler` at a single replica** so scheduled tasks are not executed twice concurrently.

### Step 5: Deploy & Create Admin User
1. In the Application's **General** settings, set **Post-deployment command** to `/usr/bin/composer run-script postdeploy` in container `laravel` (it migrates the database), then click **Deploy** in Coolify.
2. Once healthy, open the terminal in the `laravel` container (or run via Coolify's Execute Command tool):
```bash
php artisan mailcoach:make-user
```
3. Follow the interactive prompts to create your primary administrator email and password.
4. Log in at `https://mailcoach.yourdomain.com`!

---

## 🔄 Maintenance & Updating

Updates are automatic: upstream syncs, Composer packages (3-day cooldown, security fixes at once, majors too), the PHP version and digest of the Docker base image, and GitHub Actions each arrive as a pull request that CI tests and merges, and a merge to `main` deploys. See [`FORK.md`](../FORK.md) for how it works and what to do when an update PR stays open (for example, when Mailcoach ships new migrations, which must be added by hand).

During deployment, Coolify runs `composer run-script postdeploy` (`php artisan optimize`, then `php artisan migrate --force --isolated`).

---

## 🛡️ Operational Tips & Best Practices

- **Amazon SES Rate Limits:** If sending large campaigns on new SES accounts, set reasonable throttling in Mailcoach (**Settings** → **Mailers**) to match your AWS SES sending quota.
- **Horizon Monitoring:** Horizon dashboard is accessible at `/horizon` to authenticated admin users. Check queue draining and throughput in real-time.
- **Storage for Media & Uploads:** By default, attachments and templates use the `mailcoach-storage` Docker volume. For multi-node or stateless scaling, configure an S3/R2 bucket in `.env` (`MEDIA_DISK=s3`).

---

## 📄 License

- This Docker & Coolify configuration template is open-source under the MIT License.
- **Mailcoach Self-Hosted** is proprietary commercial software developed by [Spatie](https://spatie.be). You must purchase a valid license from [spatie.be/products/mailcoach](https://spatie.be/products/mailcoach) to use it.
