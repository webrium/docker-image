#!/usr/bin/env bash
# Usage: tests/smoke.sh IMAGE PHP_VERSION [base|ffmpeg|fpm]
set -euo pipefail

image=$1
php_version=$2
variant=${3:-base}
name="smoke-$$"
examples=$(cd "$(dirname "$0")/../examples" && pwd)
# the container that answers HTTP; the fpm variant needs a second one for it
web=$name
site=$(mktemp -d)

cleanup() {
    docker rm -f "$name" "$name-web" >/dev/null 2>&1 || true
    docker network rm "$name" >/dev/null 2>&1 || true
    rm -rf "$site"
}
trap cleanup EXIT

fail() {
    echo "FAIL: $1" >&2
    docker logs "$name" 2>&1 | tail -50 >&2 || true
    exit 1
}

mkdir -p "$site/public"
cat > "$site/public/index.php" <<'PHP'
<?php echo 'ok ', PHP_VERSION, ' ', ini_get('upload_max_filesize'), ' ', $_SERVER['HTTPS'] ?? 'off';
PHP
echo '<?php echo "must not run";' > "$site/public/other.php"
echo 'SECRET=1' > "$site/public/.env"
echo 'static' > "$site/public/file.txt"
chmod -R a+rX "$site"

if [ "$variant" = fpm ]; then
    web="$name-web"
    docker network create "$name" >/dev/null
    docker run -d --name "$name" --network "$name" --network-alias php -e PHP_UPLOAD_LIMIT=3M \
        -v "$site:/var/www/html" "$image" >/dev/null
    docker run -d --name "$web" --network "$name" -p 127.0.0.1::80 -v "$site:/var/www/html:ro" \
        -v "$examples/fpm/nginx.conf:/etc/nginx/conf.d/default.conf:ro" nginx:stable-alpine >/dev/null
else
    docker run -d --name "$name" -p 127.0.0.1::80 -e PHP_UPLOAD_LIMIT=3M \
        -v "$site:/var/www/html" "$image" >/dev/null
fi
url="http://$(docker port "$web" 80/tcp | head -1)"

status=""
for _ in $(seq 60); do
    status=$(docker inspect -f '{{.State.Health.Status}}' "$name")
    [ "$status" = healthy ] && break
    sleep 2
done
[ "$status" = healthy ] || fail "container is not healthy ($status)"

code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }

body=$(curl -fsS "$url/")
[[ $body == "ok $php_version."*" 3M off" ]] || fail "front page: $body"
[[ $(curl -fsS "$url/some/route") == ok* ]] || fail "rewrite to index.php"
[[ $(curl -fsS -H 'X-Forwarded-Proto: https' "$url/") == *" on" ]] || fail "HTTPS flag behind proxy"
[ "$(curl -fsS "$url/file.txt")" = static ] || fail "static file"
[ "$(code "$url/.env")" = 404 ] || fail ".env is served"
[ "$(code "$url/other.php")" = 404 ] || fail "other .php is served"

# with a separate web server the body limit is set in its own config
if [ "$variant" != fpm ]; then
    head -c 4000000 /dev/zero > "$site/big"
    [ "$(code --data-binary "@$site/big" "$url/")" = 413 ] || fail "upload limit is not applied to nginx"
fi

modules=$(docker exec "$name" php -m)
for ext in bcmath bz2 curl exif gd gmp intl ldap mbstring mysqli pcntl pdo_mysql \
           pdo_pgsql pdo_sqlite pgsql redis soap xml xsl zip 'Zend OPcache'; do
    grep -qix "$ext" <<<"$modules" || fail "missing extension: $ext"
done

docker exec "$name" composer --version >/dev/null || fail "composer"
docker exec "$web" nginx -v
docker exec "$web" nginx -t -q || fail "nginx config"
docker exec "$name" php-fpm -t || fail "php-fpm config"

if [ "$variant" = ffmpeg ]; then
    docker exec "$name" ffmpeg -version >/dev/null || fail "ffmpeg"
fi

echo "OK: $image"
