ARG PHP_VERSION=8.5

# ---- php: what every variant shares (PHP, extensions, Composer) --------------
FROM php:${PHP_VERSION}-fpm-trixie AS php

COPY --from=ghcr.io/mlocati/php-extension-installer:2 /usr/bin/install-php-extensions /usr/local/bin/
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer

# Defaults that a site can override with environment variables
ENV PHP_MEMORY_LIMIT=256M \
    PHP_UPLOAD_LIMIT=32M \
    PHP_FPM_MAX_CHILDREN=10 \
    TZ=UTC \
    COMPOSER_ALLOW_SUPERUSER=1

# The official image has no pecl since PHP 8.6, PIE replaces it for redis.
# PIE is only mounted for this step, it is not kept in the image.
RUN --mount=type=bind,from=ghcr.io/php/pie:bin,source=/pie,target=/usr/local/bin/pie \
    set -eux; \
    export DEBIAN_FRONTEND=noninteractive; \
    apt-get update; \
    apt-get upgrade -y; \
    apt-get install -y --no-install-recommends git unzip zip; \
    install-php-extensions \
        bcmath bz2 exif gd gmp intl ldap mbstring mysqli opcache \
        pcntl pdo_mysql pdo_pgsql pgsql soap xsl zip; \
    if command -v pecl; then \
        install-php-extensions redis; \
    else \
        pie install phpredis/phpredis; \
        rm -rf /root/.pie /root/.config/pie /root/.composer; \
    fi; \
    cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"; \
    rm -rf /var/lib/apt/lists/*

COPY rootfs-php/ /
RUN mkdir -p /var/www/html/public \
    && chown -R www-data:www-data /var/www/html

WORKDIR /var/www/html

# ---- fpm: PHP-FPM only, the web server runs in its own container ------------
FROM php AS fpm

# cgi-fcgi is only used by the healthcheck
RUN set -eux; \
    export DEBIAN_FRONTEND=noninteractive; \
    apt-get update; \
    apt-get install -y --no-install-recommends libfcgi-bin; \
    rm -rf /var/lib/apt/lists/*

# port 9000, command and stop signal come from the php base image
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
    CMD SCRIPT_NAME=/fpm-ping SCRIPT_FILENAME=/fpm-ping REQUEST_METHOD=GET cgi-fcgi -bind -connect 127.0.0.1:9000 | grep -q pong || exit 1

# ---- base: PHP-FPM + nginx --------------------------------------------------
FROM php AS base

# nginx: latest stable from nginx.org, Debian ships an older branch
RUN set -eux; \
    export DEBIAN_FRONTEND=noninteractive; \
    . /etc/os-release; \
    curl -fsSL https://nginx.org/keys/nginx_signing.key -o /etc/apt/keyrings/nginx.asc; \
    echo "deb [signed-by=/etc/apt/keyrings/nginx.asc] https://nginx.org/packages/debian $VERSION_CODENAME nginx" \
        > /etc/apt/sources.list.d/nginx.list; \
    printf 'Package: nginx\nPin: origin nginx.org\nPin-Priority: 900\n' > /etc/apt/preferences.d/nginx; \
    apt-get update; \
    apt-get install -y --no-install-recommends nginx supervisor; \
    rm -rf /var/lib/apt/lists/*

COPY rootfs/ /
RUN chmod 755 /usr/local/bin/start-app

EXPOSE 80
# The php base image stops with SIGQUIT; supervisord is PID 1 here
STOPSIGNAL SIGTERM
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
    CMD curl -fsS http://127.0.0.1:8081/fpm-ping || exit 1
CMD ["start-app"]
