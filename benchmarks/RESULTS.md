# Laravel Octane (PHP) vs Laravel Go vs Laravel Rust — Benchmark Results

- **Hardware:** Apple Silicon (macOS)
- **Laravel Rust:** `laravel-rust v0.1.3` (`--release` binary)
- **Laravel Go:** `go.laravel.com v0.1.1` (`go1.27.3`, compiled binary)
- **Laravel PHP:** `laravel/framework v13.45.0` + `laravel/octane v2.26.0` on `FrankenPHP v1.14.0` (PHP `8.6.0`, 8 workers, `config:cache`, `route:cache`)
- **Database / Cache:** PostgreSQL 16 + Redis 8 (50 users, 500 posts, 2,500 comments seeded identically)
- **Load Generator:** `oha -z 5s -c 20` (symmetric HTTP/1.1 keep-alive for all 3)

| Use Case | Octane RPS | Go RPS | Rust RPS | Octane p95 | Go p95 | Rust p95 | OK% (PHP/Go/Rust) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| 1. JSON Ping (Router Baseline) | 9505.0 | 77596.9 | 90011.4 | 2.97 ms | 0.48 ms | 0.32 ms | 100.0% / 100.0% / 100.0% |
| 2. Paginated Feed + Eager Load + with_count | 1386.2 | 6780.1 | 13592.5 | 19.54 ms | 4.25 ms | 1.93 ms | 100.0% / 100.0% / 100.0% |
| 3. Single Post + Nested User & Comments | 2191.2 | 15153.8 | 21320.2 | 12.77 ms | 2.03 ms | 1.16 ms | 100.0% / 100.0% / 100.0% |
| 4. Redis Cache Hit (Cache::remember) | 5703.4 | 32309.2 | 56735.2 | 4.97 ms | 0.95 ms | 0.48 ms | 100.0% / 100.0% / 100.0% |
| 5. Validated DB Write (POST + exists rule) | 3046.7 | 13024.8 | 20577.7 | 8.54 ms | 2.50 ms | 1.33 ms | 100.0% / 100.0% / 100.0% |
| 6. Auth Lookup + Bcrypt (cost=12) Verify | 32.6 | 38.7 | 44.2 | 878.75 ms | 678.04 ms | 598.09 ms | 100.0% / 100.0% / 100.0% |

## Detailed Latency Breakdown (Avg / p50 / p99 in ms)

| Use Case | Octane (avg / p50 / p99) | Go (avg / p50 / p99) | Rust (avg / p50 / p99) |
| --- | --- | --- | --- |
| 1. JSON Ping (Router Baseline) | 2.10 / 1.98 / 3.92 | 0.26 / 0.23 / 0.72 | 0.22 / 0.20 / 0.53 |
| 2. Paginated Feed + Eager Load + with_count | 14.45 / 14.30 / 21.77 | 2.95 / 2.85 / 5.18 | 1.47 / 1.41 / 2.40 |
| 3. Single Post + Nested User & Comments | 9.13 / 8.39 / 38.50 | 1.32 / 1.25 / 2.47 | 0.94 / 0.92 / 1.31 |
| 4. Redis Cache Hit (Cache::remember) | 3.51 / 3.45 / 6.52 | 0.62 / 0.59 / 1.21 | 0.35 / 0.34 / 0.59 |
| 5. Validated DB Write (POST + exists rule) | 6.56 / 6.64 / 10.36 | 1.53 / 1.34 / 5.38 | 0.97 / 0.90 / 2.10 |
| 6. Auth Lookup + Bcrypt (cost=12) Verify | 655.53 / 592.96 / 920.48 | 546.58 / 545.11 / 727.80 | 475.13 / 470.96 / 629.98 |

## Memory & CPU Footprint (`GET /api/posts?page=1&per_page=15`, `c=20`)

| Metric | Octane (FrankenPHP, 8w) | Laravel Go (1 proc) | Laravel Rust (1 proc) |
| --- | ---: | ---: | ---: |
| Idle RSS Memory | 222.20 MB | 25.42 MB | 23.91 MB |
| Under-Load RSS Memory | 269.91 MB | 44.12 MB | 41.78 MB |
| Post-Load RSS Memory | 242.38 MB | 44.58 MB | 44.69 MB |
| Under-Load CPU% | 685.3% | 526.1% | 365.2% |
