# https://serversideup.net/open-source/docker-php/docs/getting-started/installation
# Pinned by digest because the tag is republished in place (the 2026-12-15 rebuild broke
# `install-php-extensions bcmath`). Nothing floats: Dependabot proposes each new digest, the
# Auto-update workflow each new PHP version, and CI merges them once the image builds and boots.
FROM serversideup/php:8.5-fpm-nginx-alpine@sha256:e5bd5da2bcca2977d98ae2b2a445ec0b296711bb6988676fda70ac702bee9919 AS base

ENV PHP_OPCACHE_ENABLE=1
ENV HEALTHCHECK_PATH=/up

# Build-time only: an ENV would leave the Satis token readable by the running app.
ARG COMPOSER_AUTH

##############################################################################

USER root

# Laravel medialibrary requirements - https://spatie.be/docs/laravel-medialibrary/v11/installation-setup#content-setting-up-optimization-tools
# Node comes from the base image's own Alpine: copying it from a node image breaks apk
# as soon as the two images are on different Alpine releases.
RUN docker-php-serversideup-dep-install-alpine "ffmpeg jpegoptim optipng pngquant gifsicle libavif nodejs npm"

RUN install-php-extensions \
    # Laravel requirements
    bcmath intl \
    # Laravel medialibrary
    # imagick: the master commit CI built on 2026-12-17, pinned so builds do not drift.
    exif gd imagick/imagick@6e058f221ce6e51173608b99da6e47e45b621934

# There is no npm lock file, so the 3-day release age is applied when npm resolves.
ARG NPM_BEFORE_SECONDS=259200
RUN npm install -g --no-audit --before="$(date -u -d "@$(($(date +%s) - NPM_BEFORE_SECONDS))" +%Y-%m-%dT%H:%M:%SZ)" svgo

USER www-data

##############################################################################

# The system layers above come first so that a code change does not rebuild them.
WORKDIR /var/www/html

COPY --chown=www-data:www-data . .


# Fix permissions
# TODO: find alternative way to fix permissions
RUN chown -R www-data:www-data storage && \
    chmod -R 775 storage

RUN composer install --no-dev --prefer-dist --optimize-autoloader --no-interaction

# Spatie Mailcoach CalculateTransactionalStatisticsJob bug workaround:
# In CalculateTransactionalStatisticsJob, contentItem is eager-loaded selecting only:
# 'contentItem:id,model_id,model_type,statistics_calculated_at'.
# However, dispatchCalculateStatistics() dispatches CalculateStatisticsJob which calls
# $this->contentItem->uuid for uniqueId(), throwing a fatal MissingAttributeException.
# Because spatie/laravel-mailcoach is proprietary software distributed via private Satis
# (satis.spatie.be) rather than a public git repository, we patch this inline post-composer install.
# The grep assertion ensures the Docker build halts deterministically if Spatie alters this file upstream.
RUN sed -i 's/contentItem:id,model_id/contentItem:id,uuid,model_id/' vendor/spatie/laravel-mailcoach/src/Domain/TransactionalMail/Jobs/CalculateTransactionalStatisticsJob.php && \
    grep -q 'contentItem:id,uuid,model_id' vendor/spatie/laravel-mailcoach/src/Domain/TransactionalMail/Jobs/CalculateTransactionalStatisticsJob.php

##############################################################################

RUN npm install --include=dev --no-audit --before="$(date -u -d "@$(($(date +%s) - NPM_BEFORE_SECONDS))" +%Y-%m-%dT%H:%M:%SZ)" && \
    # Laravel medialibrary requirements
    npm cache clean --force

RUN npm run build

##############################################################################

# Pre-deploy scripts
RUN composer run-script predeploy
