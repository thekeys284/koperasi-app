#!/bin/sh
set -e

cd /var/www/html

# Pastikan direktori storage & cache tersedia
mkdir -p storage/framework/sessions \
         storage/framework/views \
         storage/framework/cache/data \
         storage/logs \
         storage/app/public \
         bootstrap/cache

# Di mode dev, pastikan .env ada dan vendor ter-install jika belum ada
if [ "${APP_ENV:-local}" != "production" ]; then
    if [ ! -f .env ] && [ -f .env.example ]; then
        cp .env.example .env
    fi

    if [ ! -f vendor/autoload.php ]; then
        echo "[backend] vendor/autoload.php tidak ditemukan, menjalankan composer install..."
        composer install --no-interaction --prefer-dist
    fi

    # Bersihkan cache lama agar env dari docker-compose selalu terbaca
    php artisan config:clear >/dev/null 2>&1 || true
fi

# Perbaiki symlink public/storage dengan relative path agar valid di container & host
if [ ! -d public/storage ]; then
    rm -f public/storage
    ln -s ../storage/app/public public/storage
fi

# Tunggu database MySQL siap menerima koneksi
if [ -n "${DB_HOST:-}" ] && [ "${DB_CONNECTION:-mysql}" = "mysql" ]; then
    echo "[backend] Menunggu MySQL di ${DB_HOST}:${DB_PORT:-3306}..."
    MAX_RETRIES=60
    COUNT=0
    until php -r "
        try {
            new PDO(
                'mysql:host=' . getenv('DB_HOST') . ';port=' . (getenv('DB_PORT') ?: '3306') . ';dbname=' . getenv('DB_DATABASE'),
                getenv('DB_USERNAME'),
                getenv('DB_PASSWORD') ?: ''
            );
            exit(0);
        } catch (Throwable \$e) {
            exit(1);
        }
    " >/dev/null 2>&1; do
        COUNT=$((COUNT + 1))
        if [ "$COUNT" -ge "$MAX_RETRIES" ]; then
            echo "[backend] Gagal terkoneksi ke MySQL setelah ${MAX_RETRIES} detik."
            exit 1
        fi
        sleep 1
    done
    echo "[backend] MySQL siap!"
fi

# Jalankan migrasi otomatis (aman & idempoten)
if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
    echo "[backend] Menjalankan php artisan migrate..."
    php artisan migrate --force
fi

# Jalankan seeder HANYA jika tabel users masih kosong (karena seed.sql melakukan TRUNCATE)
if [ "${AUTO_SEED:-true}" = "true" ]; then
    USER_COUNT=$(php -r "
        try {
            \$pdo = new PDO(
                'mysql:host=' . getenv('DB_HOST') . ';port=' . (getenv('DB_PORT') ?: '3306') . ';dbname=' . getenv('DB_DATABASE'),
                getenv('DB_USERNAME'),
                getenv('DB_PASSWORD') ?: ''
            );
            \$stmt = \$pdo->query('SELECT COUNT(*) FROM users');
            echo (int) \$stmt->fetchColumn();
        } catch (Throwable \$e) {
            echo '-1';
        }
    ")
    if [ "$USER_COUNT" = "0" ]; then
        echo "[backend] Tabel users kosong, menjalankan initial seeder..."
        php artisan db:seed --force
    else
        echo "[backend] Database sudah memiliki data (users=${USER_COUNT}), melewati seeder."
    fi
fi

# Optimasi cache & permission untuk mode production
if [ "${APP_ENV:-local}" = "production" ]; then
    echo "[backend] Menjalankan optimasi cache production..."
    php artisan config:cache
    php artisan route:cache || true
    php artisan view:cache
    chown -R www-data:www-data storage bootstrap/cache
fi

echo "[backend] Memulai server: $*"
exec "$@"
