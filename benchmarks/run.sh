#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:$PATH"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PHP_DIR="$ROOT_DIR/benchmarks/laravel-php"
GO_DIR="$ROOT_DIR/benchmarks/laravel-go"
RESULTS_FILE="$ROOT_DIR/benchmarks/RESULTS.md"

RUST_PORT=18001
PHP_PORT=18002
GO_PORT=18003
DURATION="${BENCH_DURATION:-5s}"
CONCURRENCY="${BENCH_CONCURRENCY:-20}"

SERVER_PID=""

cleanup() {
    if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
        SERVER_PID=""
    fi
    pkill -f "127.0.0.1:$PHP_PORT" 2>/dev/null || true
    pkill -f "127.0.0.1:$RUST_PORT" 2>/dev/null || true
    pkill -f "127.0.0.1:$GO_PORT" 2>/dev/null || true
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

echo "==> Seeding PostgreSQL databases (laravel_rust_bench, laravel_go_bench, laravel_php_bench)..."
for db in laravel_rust_bench laravel_go_bench laravel_php_bench; do
    psql -U postgres -h 127.0.0.1 -d "$db" -v bcrypt_hash="$BCRYPT_HASH" -f "$ROOT_DIR/benchmarks/seed.sql" >/dev/null
    psql -U postgres -h 127.0.0.1 -d "$db" -c "ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_slug_unique; ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_slug_key;" >/dev/null
done

RUST_JSON="/tmp/oha-rust-results.json"
GO_JSON="/tmp/oha-go-results.json"
PHP_JSON="/tmp/oha-php-results.json"
RES_JSON="/tmp/resource-usage.json"
echo "[]" > "$RUST_JSON"
echo "[]" > "$GO_JSON"
echo "[]" > "$PHP_JSON"
echo "{}" > "$RES_JSON"

sample_resources() {
    local pattern="$1"
    local pids
    pids=$(pgrep -f "$pattern" | tr "\n" "," | sed "s/,$//" || true)
    if [ -z "$pids" ]; then
        echo "0 0.00 0.0"
        return
    fi
    ps -o pid=,rss=,%cpu= -p "$pids" | awk '{rss+=$2; cpu+=$3; n++} END {printf "%d %.2f %.1f", n, rss/1024, cpu}'
}

bench_target() {
    local target_name="$1"
    local port="$2"
    local out_file="$3"
    local label="$4"
    local method="$5"
    local path="$6"
    local conc="$7"
    local body="${8:-}"

    echo "==> [$target_name] $label ($method $path, -z $DURATION -c $conc)..."
    local raw
    if [ -n "$body" ]; then
        raw="$(oha -z "$DURATION" -c "$conc" --no-tui --output-format json -m "$method" -H "Content-Type: application/json" -H "Accept: application/json" -d "$body" "http://127.0.0.1:$port$path")"
    else
        raw="$(oha -z "$DURATION" -c "$conc" --no-tui --output-format json -m "$method" -H "Accept: application/json" "http://127.0.0.1:$port$path")"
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

measure_footprint() {
    local key="$1"
    local port="$2"
    local pattern="$3"

    sleep 0.5
    local idle under post
    idle="$(sample_resources "$pattern")"
    oha -z 4s -c "$CONCURRENCY" --no-tui -H "Accept: application/json" "http://127.0.0.1:$port/api/posts?page=1&per_page=15" >/dev/null 2>&1 &
    local opid=$!
    sleep 2
    under="$(sample_resources "$pattern")"
    wait "$opid" || true
    post="$(sample_resources "$pattern")"

    node -e '
        const fs = require("fs");
        const file = process.argv[1];
        const key = process.argv[2];
        const parse = (s) => { const [procs, rss, cpu] = s.split(" "); return { procs: +procs, rssMb: +rss, cpuPct: +cpu }; };
        const obj = JSON.parse(fs.readFileSync(file, "utf8"));
        obj[key] = { idle: parse(process.argv[3]), underLoad: parse(process.argv[4]), postLoad: parse(process.argv[5]) };
        fs.writeFileSync(file, JSON.stringify(obj, null, 2));
    ' "$RES_JSON" "$key" "$idle" "$under" "$post"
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
measure_footprint "rust" "$RUST_PORT" "laravel-rust-app serve.*$RUST_PORT"
run_suite "Laravel Rust" "$RUST_PORT" "$RUST_JSON" "$CONCURRENCY"
cleanup

# --- Phase 2: Laravel Go ---
echo "==> Flushing Redis cache..."
redis-cli FLUSHALL >/dev/null
echo "==> Starting Laravel Go on 127.0.0.1:$GO_PORT..."
(
    cd "$GO_DIR"
    APP_ENV=production APP_DEBUG=false LOG_LEVEL=warn APP_URL="http://127.0.0.1:$GO_PORT" \
        exec ./bin/laravel-go serve --host 127.0.0.1 --port "$GO_PORT"
) >/tmp/laravel-go-bench.log 2>&1 &
SERVER_PID=$!
wait_for_server "http://127.0.0.1:$GO_PORT/api/ping" "Laravel Go"
measure_footprint "go" "$GO_PORT" "laravel-go serve.*$GO_PORT"
run_suite "Laravel Go" "$GO_PORT" "$GO_JSON" "$CONCURRENCY"
cleanup

# --- Phase 3: Laravel PHP (Octane + FrankenPHP) ---
echo "==> Flushing Redis cache..."
redis-cli FLUSHALL >/dev/null
echo "==> Optimizing and starting Laravel Octane (FrankenPHP, 8 workers) on 127.0.0.1:$PHP_PORT..."
(
    cd "$PHP_DIR"
    APP_ENV=production APP_DEBUG=false LOG_LEVEL=warn APP_URL="http://127.0.0.1:$PHP_PORT" php artisan config:cache >/dev/null
    APP_ENV=production APP_DEBUG=false LOG_LEVEL=warn APP_URL="http://127.0.0.1:$PHP_PORT" php artisan route:cache >/dev/null
    APP_ENV=production APP_DEBUG=false LOG_LEVEL=warn APP_URL="http://127.0.0.1:$PHP_PORT" \
        exec php artisan octane:frankenphp --host=127.0.0.1 --port="$PHP_PORT" --workers=8
) >/tmp/laravel-php-bench.log 2>&1 &
SERVER_PID=$!
wait_for_server "http://127.0.0.1:$PHP_PORT/api/ping" "Laravel Octane (FrankenPHP)"
measure_footprint "php" "$PHP_PORT" "frankenphp"
run_suite "Laravel Octane (FrankenPHP)" "$PHP_PORT" "$PHP_JSON" "$CONCURRENCY"
cleanup

echo "==> Writing $RESULTS_FILE..."
node -e '
    const fs = require("fs");
    const rustRows = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    const goRows = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
    const phpRows = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
    const res = JSON.parse(fs.readFileSync(process.argv[4], "utf8"));
    const outFile = process.argv[5];
    const fmt = (n, d = 1) => Number(n).toFixed(d);

    let md = `# Laravel Octane (PHP) vs Laravel Go vs Laravel Rust — Benchmark Results\n\n`;
    md += `- **Hardware:** Apple Silicon (macOS)\n`;
    md += `- **Laravel Rust:** \`laravel-rust v0.1.3\` (\`--release\` binary)\n`;
    md += `- **Laravel Go:** \`go.laravel.com v0.1.1\` (\`go1.27.3\`, compiled binary)\n`;
    md += `- **Laravel PHP:** \`laravel/framework v13.45.0\` + \`laravel/octane v2.26.0\` on \`FrankenPHP v1.14.0\` (PHP \`'$(php -r "echo PHP_VERSION;")'\`, 8 workers, \`config:cache\`, \`route:cache\`)\n`;
    md += `- **Database / Cache:** PostgreSQL 16 + Redis 8 (50 users, 500 posts, 2,500 comments seeded identically)\n`;
    md += `- **Load Generator:** \`oha -z '${DURATION}' -c '${CONCURRENCY}'\` (symmetric HTTP/1.1 keep-alive for all 3)\n\n`;
    md += `| Use Case | Octane RPS | Go RPS | Rust RPS | Octane p95 | Go p95 | Rust p95 | OK% (PHP/Go/Rust) |\n`;
    md += `| --- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |\n`;

    for (let i = 0; i < rustRows.length; i++) {
        const rust = rustRows[i];
        const go = goRows[i];
        const php = phpRows[i];
        md += `| ${rust.label} | ${fmt(php.rps)} | ${fmt(go.rps)} | ${fmt(rust.rps)} | ${fmt(php.p95Ms, 2)} ms | ${fmt(go.p95Ms, 2)} ms | ${fmt(rust.p95Ms, 2)} ms | ${fmt(php.successRate * 100, 1)}% / ${fmt(go.successRate * 100, 1)}% / ${fmt(rust.successRate * 100, 1)}% |\n`;
    }

    md += `\n## Detailed Latency Breakdown (Avg / p50 / p99 in ms)\n\n`;
    md += `| Use Case | Octane (avg / p50 / p99) | Go (avg / p50 / p99) | Rust (avg / p50 / p99) |\n`;
    md += `| --- | --- | --- | --- |\n`;

    for (let i = 0; i < rustRows.length; i++) {
        const rust = rustRows[i];
        const go = goRows[i];
        const php = phpRows[i];
        md += `| ${rust.label} | ${fmt(php.avgMs, 2)} / ${fmt(php.p50Ms, 2)} / ${fmt(php.p99Ms, 2)} | ${fmt(go.avgMs, 2)} / ${fmt(go.p50Ms, 2)} / ${fmt(go.p99Ms, 2)} | ${fmt(rust.avgMs, 2)} / ${fmt(rust.p50Ms, 2)} / ${fmt(rust.p99Ms, 2)} |\n`;
    }

    md += `\n## Memory & CPU Footprint (\`GET /api/posts?page=1&per_page=15\`, \`c=${process.argv[6]}\`)\n\n`;
    md += `| Metric | Octane (FrankenPHP, 8w) | Laravel Go (1 proc) | Laravel Rust (1 proc) |\n`;
    md += `| --- | ---: | ---: | ---: |\n`;
    md += `| Idle RSS Memory | ${fmt(res.php.idle.rssMb, 2)} MB | ${fmt(res.go.idle.rssMb, 2)} MB | ${fmt(res.rust.idle.rssMb, 2)} MB |\n`;
    md += `| Under-Load RSS Memory | ${fmt(res.php.underLoad.rssMb, 2)} MB | ${fmt(res.go.underLoad.rssMb, 2)} MB | ${fmt(res.rust.underLoad.rssMb, 2)} MB |\n`;
    md += `| Post-Load RSS Memory | ${fmt(res.php.postLoad.rssMb, 2)} MB | ${fmt(res.go.postLoad.rssMb, 2)} MB | ${fmt(res.rust.postLoad.rssMb, 2)} MB |\n`;
    md += `| Under-Load CPU% | ${fmt(res.php.underLoad.cpuPct, 1)}% | ${fmt(res.go.underLoad.cpuPct, 1)}% | ${fmt(res.rust.underLoad.cpuPct, 1)}% |\n`;

    fs.writeFileSync(outFile, md);
    console.log(md);
' "$RUST_JSON" "$GO_JSON" "$PHP_JSON" "$RES_JSON" "$RESULTS_FILE" "$CONCURRENCY"
