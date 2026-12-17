ARG PHP_VERSION=8
ARG NODE_VERSION=22

FROM node:${NODE_VERSION}-alpine AS node
# https://serversideup.net/open-source/docker-php/docs/getting-started/installation
FROM serversideup/php:${PHP_VERSION}-fpm-nginx-alpine AS base

ENV PHP_OPCACHE_ENABLE=1
ENV HEALTHCHECK_PATH=/up

ARG COMPOSER_AUTH
ENV COMPOSER_AUTH="${COMPOSER_AUTH}"

##############################################################################

COPY --from=node /usr/lib /usr/lib
COPY --from=node /usr/local/lib /usr/local/lib
COPY --from=node /usr/local/include /usr/local/include
COPY --from=node /usr/local/bin /usr/local/bin

##############################################################################

WORKDIR /var/www/html

COPY --chown=www-data:www-data . .


# Fix permissions
# TODO: find alternative way to fix permissions
RUN chown -R www-data:www-data storage && \
    chmod -R 775 storage

##############################################################################

USER root

# Laravel medialibrary requirements - https://spatie.be/docs/laravel-medialibrary/v11/installation-setup#content-setting-up-optimization-tools
RUN docker-php-serversideup-dep-install-alpine "ffmpeg jpegoptim optipng pngquant gifsicle libavif"

RUN install-php-extensions \
    # Laravel requirements
    bcmath intl \
    # Laravel medialibrary
    exif gd imagick/imagick@master

# TODO: Restore imagick version when imagick supports PHP 8.3 officially

RUN npm install -g --no-audit --before="$(date -u -d "@$(($(date +%s) - 259200))" +%Y-%m-%dT%H:%M:%SZ)" svgo

USER www-data

RUN composer install --no-dev --prefer-dist --optimize-autoloader --no-interaction

# Mailcoach ships schema changes as migrations that must be published by hand, so halt
# if they differ from the set database/migrations was written for.
# After adding the migration, update database/mailcoach-migrations.sha256.
RUN cd vendor/spatie/laravel-mailcoach/database/migrations && \
    sha256sum * | diff /var/www/html/database/mailcoach-migrations.sha256 -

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

# No npm lock file, so the 3-day release age is applied at resolve time.
RUN npm install --include=dev --no-audit --before="$(date -u -d "@$(($(date +%s) - 259200))" +%Y-%m-%dT%H:%M:%SZ)" && \
    # Laravel medialibrary requirements
    npm cache clean --force

RUN npm run build

##############################################################################

# Pre-deploy scripts
RUN composer run-script predeploy
