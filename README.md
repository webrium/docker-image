# Webrium Docker images

PHP-FPM + nginx + Composer in one container (or PHP-FPM without nginx), based on the official `php` image
(Debian trixie). nginx is the current stable release from nginx.org. Rebuilt, tested and published every week by GitHub Actions.

## Tags

| Tag | Content |
|---|---|
| `ghcr.io/webrium/php:8.6-fpm` | PHP 8.6, no nginx (there is no 8.6 image with nginx) |
| `ghcr.io/webrium/php:8.5` (`latest`) | PHP 8.5 |
| `ghcr.io/webrium/php:8.5-fpm` | PHP 8.5, no nginx |
| `ghcr.io/webrium/php:8.4` | PHP 8.4 |
| `ghcr.io/webrium/php:8.4-fpm` | PHP 8.4, no nginx |

Every publish also gets a dated tag such as `8.5-20261228.12`. Use one to go back
to an earlier build.

The platform is `linux/amd64`.

## Use

See [`examples/webrium/docker-compose.yml`](examples/webrium/docker-compose.yml).

- Site root: `/var/www/html`, web root: `/var/www/html/public`
- Only `public/index.php` runs PHP. Other `.php` files and hidden files return 404.
- PHP runs as `www-data`, so writable folders (such as `storage/`) must be writable by it.

| Variable | Default |
|---|---|
| `PHP_MEMORY_LIMIT` | `256M` |
| `PHP_UPLOAD_LIMIT` (PHP and nginx) | `32M` |
| `PHP_FPM_MAX_CHILDREN` (3 or more) | `10` |
| `TZ` | `UTC` |

Extensions: bcmath, bz2, curl, exif, gd, gmp, intl, ldap, mbstring, mysqli,
opcache, pcntl, pdo_mysql, pdo_pgsql, pdo_sqlite, pgsql, redis, soap, xml, xsl, zip.

`imap` is not included: its C library is no longer part of Debian.

### Without nginx (`-fpm` tags)

PHP-FPM listens on port 9000 and the web server runs in its own container. See
[`examples/fpm`](examples/fpm): both containers mount the site at `/var/www/html`.
Never publish port 9000 outside the Docker network. The notes above about
`index.php` and the nginx upload limit depend on your web server config here.

### Customise in your own project

```dockerfile
FROM ghcr.io/webrium/php:8.5
COPY nginx-site.conf /etc/nginx/conf.d/default.conf
COPY php.ini /usr/local/etc/php/conf.d/zzz-site.ini
# system packages, e.g. ffmpeg
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg && rm -rf /var/lib/apt/lists/*
# extra extension
RUN install-php-extensions imagick
# Bun, only if the project needs it
COPY --from=oven/bun:1 /usr/local/bin/bun /usr/local/bin/bun
```

Extra long-running processes go in `/etc/supervisor/conf.d/*.conf`.

## Updating servers

A new image does not change running containers. On each server:

```bash
docker compose pull && docker compose up -d
```

A project that builds its own image on top of this one needs
`docker compose build --pull --no-cache && docker compose up -d`.

## Maintenance

- GitHub disables scheduled workflows in a public repository after 60 days without
  repository activity. Re-enable it in the Actions tab.
- Add a new PHP version to the matrix in `.github/workflows/build.yml`.
- Build and test locally:
  ```bash
  docker build --build-arg PHP_VERSION=8.5 --target base -t candidate image/
  tests/smoke.sh candidate 8.5 base
  ```

## Old images

The `nitrocc/webrium` tags on Docker Hub are deprecated and no longer updated.
