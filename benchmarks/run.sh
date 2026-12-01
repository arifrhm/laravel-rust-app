#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PHP_DIR="$ROOT_DIR/benchmarks/laravel-php"
RESULTS_FILE="$ROOT_DIR/benchmarks/RESULTS.md"

RUST_PORT=18001
PHP_PORT=18002
DURATION="${BENCH_DURATION:-5s}"
CONCURRENCY="${BENCH_CONCURRENCY:-20}"
AUTH_CONCURRENCY="${BENCH_AUTH_CONCURRENCY:-20}"

SERVER_PID=""

cleanup() {
    if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
        SERVER_PID=""
    fi
}
trap cleanup EXIT

wait_for_server() {
    local url="$1"
    local name="$2"
    for _ in $(seq 1 40); do
        if curl -sf "$url" >/dev/null 2>&1; then
            echo "    $name is ready ($url)"
            return 0
        fi
        sleep 0.25
    done
    echo "ERROR: $name failed to start at $url"
    exit 1
}

echo "==> Generating shared bcrypt hash for seed data..."
BENCH_SECRET="bench-secret-123"
BCRYPT_HASH="$(php -r "echo password_hash('$BENCH_SECRET', PASSWORD_BCRYPT, ['cost' => 12]);")"

echo "==> Seeding PostgreSQL databases (laravel_rust_bench & laravel_php_bench)..."
psql -U postgres -h 127.0.0.1 -d laravel_rust_bench -v bcrypt_hash="$BCRYPT_HASH" -f "$ROOT_DIR/benchmarks/seed.sql" >/dev/null
psql -U postgres -h 127.0.0.1 -d laravel_php_bench -v bcrypt_hash="$BCRYPT_HASH" -f "$ROOT_DIR/benchmarks/seed.sql" >/dev/null

# Ensure posts.slug allows repeated benchmark inserts without unique-violation 500s
psql -U postgres -h 127.0.0.1 -d laravel_rust_bench -c "ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_slug_unique; ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_slug_key;" >/dev/null
psql -U postgres -h 127.0.0.1 -d laravel_php_bench -c "ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_slug_unique; ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_slug_key;" >/dev/null

RUST_JSON="/tmp/oha-rust-results.json"
PHP_JSON="/tmp/oha-php-results.json"
echo "[]" > "$RUST_JSON"
echo "[]" > "$PHP_JSON"

bench_target() {
    local target_name="$1"
    local port="$2"
    local out_file="$3"
    local label="$4"
    local method="$5"
    local path="$6"
    local conc="$7"
    local body="${8:-}"

    local load_args=(-z "$DURATION" -c "$conc")
    if [ "$target_name" = "Laravel PHP" ]; then
        if [ "$path" = "/api/auth/verify" ]; then
            load_args=(-n 50 -c "$conc" --disable-keepalive)
        else
            load_args=(-n 1000 -c "$conc" --disable-keepalive)
        fi
    fi

    echo "==> [$target_name] $label ($method $path, ${load_args[*]})..."
    local raw
    if [ -n "$body" ]; then
        raw="$(oha "${load_args[@]}" --no-tui --output-format json -m "$method" -H "Content-Type: application/json" -H "Accept: application/json" -d "$body" "http://127.0.0.1:$port$path")"
    else
        raw="$(oha "${load_args[@]}" --no-tui --output-format json -m "$method" -H "Accept: application/json" "http://127.0.0.1:$port$path")"
    fi

    node -e '
        const fs = require("fs");
        const label = process.argv[1];
        const method = process.argv[2];
        const path = process.argv[3];
        const d = JSON.parse(process.argv[4]);
        const file = process.argv[5];
        const arr = JSON.parse(fs.readFileSync(file, "utf8"));
        arr.push({
            label,
            method,
            path,
            rps: d.summary.requestsPerSec,
            avgMs: d.summary.average * 1000,
            p50Ms: (d.latencyPercentiles.p50 || 0) * 1000,
            p95Ms: (d.latencyPercentiles.p95 || 0) * 1000,
            p99Ms: (d.latencyPercentiles.p99 || 0) * 1000,
            successRate: d.summary.successRate,
        });
        fs.writeFileSync(file, JSON.stringify(arr, null, 2));
    ' "$label" "$method" "$path" "$raw" "$out_file"
    sleep 0.5
}

run_suite() {
    local target_name="$1"
    local port="$2"
    local out_file="$3"
    local conc="$4"

    curl -sf "http://127.0.0.1:$port/api/posts/cached" >/dev/null
    bench_target "$target_name" "$port" "$out_file" "1. JSON Ping (Router Baseline)" "GET" "/api/ping" "$conc"
    bench_target "$target_name" "$port" "$out_file" "2. Paginated Feed + Eager Load + with_count" "GET" "/api/posts?page=1&per_page=15" "$conc"
    bench_target "$target_name" "$port" "$out_file" "3. Single Post + Nested User & Comments" "GET" "/api/posts/500" "$conc"
    bench_target "$target_name" "$port" "$out_file" "4. Redis Cache Hit (Cache::remember)" "GET" "/api/posts/cached" "$conc"
    bench_target "$target_name" "$port" "$out_file" "5. Validated DB Write (POST + exists rule)" "POST" "/api/posts" "$conc" '{"user_id":1,"title":"Benchmark Created Post","slug":"bench-created-post","body":"Benchmark payload body."}'
    bench_target "$target_name" "$port" "$out_file" "6. Auth Lookup + Bcrypt (cost=12) Verify" "POST" "/api/auth/verify" "$conc" '{"email":"user1@example.com","secret":"bench-secret-123"}'
}

# --- Phase 1: Laravel Rust ---
echo "==> Flushing Redis cache..."
redis-cli FLUSHALL >/dev/null
echo "==> Starting Laravel Rust (release) on 127.0.0.1:$RUST_PORT..."
(
    cd "$ROOT_DIR"
    APP_ENV=production APP_DEBUG=false LOG_LEVEL=warn APP_URL="http://127.0.0.1:$RUST_PORT" \
        exec ./target/release/laravel-rust-app serve --host 127.0.0.1 --port "$RUST_PORT"
) >/tmp/laravel-rust-bench.log 2>&1 &
SERVER_PID=$!
wait_for_server "http://127.0.0.1:$RUST_PORT/api/ping" "Laravel Rust"
run_suite "Laravel Rust" "$RUST_PORT" "$RUST_JSON" "$CONCURRENCY"
cleanup

# --- Phase 2: Laravel PHP ---
echo "==> Flushing Redis cache..."
redis-cli FLUSHALL >/dev/null
echo "==> Optimizing and starting Laravel PHP (8 workers) on 127.0.0.1:$PHP_PORT..."
(
    cd "$PHP_DIR"
    APP_ENV=production APP_DEBUG=false LOG_LEVEL=warning APP_URL="http://127.0.0.1:$PHP_PORT" php artisan config:cache >/dev/null
    APP_ENV=production APP_DEBUG=false LOG_LEVEL=warning APP_URL="http://127.0.0.1:$PHP_PORT" php artisan route:cache >/dev/null
    PHP_CLI_SERVER_WORKERS=8 APP_ENV=production APP_DEBUG=false LOG_LEVEL=warning APP_URL="http://127.0.0.1:$PHP_PORT" \
        exec php -S 127.0.0.1:"$PHP_PORT" -t public
) >/tmp/laravel-php-bench.log 2>&1 &
SERVER_PID=$!
wait_for_server "http://127.0.0.1:$PHP_PORT/api/ping" "Laravel PHP"
run_suite "Laravel PHP" "$PHP_PORT" "$PHP_JSON" 8
cleanup

echo "==> Writing $RESULTS_FILE..."
node -e '
    const fs = require("fs");
    const rustRows = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    const phpRows = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
    const outFile = process.argv[3];
    const fmt = (n, d = 1) => Number(n).toFixed(d);

    let md = `# Laravel PHP vs Laravel Rust — Benchmark Results\n\n`;
    md += `- **Hardware:** Apple Silicon (macOS)\n`;
    md += `- **Laravel Rust:** \`laravel-rust v0.1.3\` (\`--release\` binary)\n`;
    md += `- **Laravel PHP:** \`laravel/framework v13.45.0\` on PHP \`'$(php -r "echo PHP_VERSION;")'\` (\`PHP_CLI_SERVER_WORKERS=8\`, \`config:cache\`, \`route:cache\`)\n`;
    md += `- **Database / Cache:** PostgreSQL 16 + Redis 8 (50 users, 500 posts, 2,500 comments seeded identically)\n`;
    md += `- **Load Generator:** \`oha\` (\`z='${DURATION}'\`, \`c='${CONCURRENCY}'\` / \`c='${AUTH_CONCURRENCY}'\` for bcrypt)\n\n`;
    md += `| Use Case | Endpoint | Laravel PHP RPS | Laravel Rust RPS | Speedup | PHP p95 (ms) | Rust p95 (ms) | PHP OK% | Rust OK% |\n`;
    md += `| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n`;

    for (let i = 0; i < rustRows.length; i++) {
        const rust = rustRows[i];
        const php = phpRows[i];
        const speedup = php.rps > 0 ? (rust.rps / php.rps) : 0;
        md += `| ${rust.label} | \`${rust.method} ${rust.path}\` | ${fmt(php.rps)} | ${fmt(rust.rps)} | **${fmt(speedup, 2)}x** | ${fmt(php.p95Ms, 2)} | ${fmt(rust.p95Ms, 2)} | ${fmt(php.successRate * 100, 1)}% | ${fmt(rust.successRate * 100, 1)}% |\n`;
    }

    md += `\n## Detailed Latency Breakdown\n\n`;
    md += `| Use Case | PHP Avg (ms) | PHP p50 (ms) | PHP p99 (ms) | Rust Avg (ms) | Rust p50 (ms) | Rust p99 (ms) |\n`;
    md += `| --- | ---: | ---: | ---: | ---: | ---: | ---: |\n`;

    for (let i = 0; i < rustRows.length; i++) {
        const rust = rustRows[i];
        const php = phpRows[i];
        md += `| ${rust.label} | ${fmt(php.avgMs, 2)} | ${fmt(php.p50Ms, 2)} | ${fmt(php.p99Ms, 2)} | ${fmt(rust.avgMs, 2)} | ${fmt(rust.p50Ms, 2)} | ${fmt(rust.p99Ms, 2)} |\n`;
    }

    fs.writeFileSync(outFile, md);
    console.log(md);
' "$RUST_JSON" "$PHP_JSON" "$RESULTS_FILE"
