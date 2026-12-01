# Laravel PHP vs Laravel Rust — Benchmark Results

- **Hardware:** Apple Silicon (macOS)
- **Laravel Rust:** `laravel-rust v0.1.3` (`--release` binary)
- **Laravel PHP:** `laravel/framework v13.45.0` on PHP `8.6.0` (`PHP_CLI_SERVER_WORKERS=8`, `config:cache`, `route:cache`)
- **Database / Cache:** PostgreSQL 16 + Redis 8 (50 users, 500 posts, 2,500 comments seeded identically)
- **Load Generator:** `oha` (`z=5s`, `c=20` / `c=20` for bcrypt)

| Use Case | Endpoint | Laravel PHP RPS | Laravel Rust RPS | Speedup | PHP p95 (ms) | Rust p95 (ms) | PHP OK% | Rust OK% |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1. JSON Ping (Router Baseline) | `GET /api/ping` | 3794.9 | 79425.2 | **20.93x** | 3.46 | 0.37 | 100.0% | 100.0% |
| 2. Paginated Feed + Eager Load + with_count | `GET /api/posts?page=1&per_page=15` | 588.5 | 11300.5 | **19.20x** | 21.29 | 2.33 | 100.0% | 100.0% |
| 3. Single Post + Nested User & Comments | `GET /api/posts/500` | 622.0 | 16501.5 | **26.53x** | 17.40 | 1.59 | 100.0% | 100.0% |
| 4. Redis Cache Hit (Cache::remember) | `GET /api/posts/cached` | 3215.3 | 45439.9 | **14.13x** | 3.51 | 0.61 | 100.0% | 100.0% |
| 5. Validated DB Write (POST + exists rule) | `POST /api/posts` | 862.5 | 17778.4 | **20.61x** | 12.24 | 1.60 | 100.0% | 100.0% |
| 6. Auth Lookup + Bcrypt (cost=12) Verify | `POST /api/auth/verify` | 28.4 | 40.2 | **1.42x** | 261.66 | 622.52 | 100.0% | 100.0% |

## Detailed Latency Breakdown

| Use Case | PHP Avg (ms) | PHP p50 (ms) | PHP p99 (ms) | Rust Avg (ms) | Rust p50 (ms) | Rust p99 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1. JSON Ping (Router Baseline) | 2.10 | 1.97 | 4.70 | 0.25 | 0.24 | 0.48 |
| 2. Paginated Feed + Eager Load + with_count | 13.52 | 12.56 | 24.94 | 1.77 | 1.73 | 2.70 |
| 3. Single Post + Nested User & Comments | 12.82 | 12.35 | 23.78 | 1.21 | 1.18 | 1.93 |
| 4. Redis Cache Hit (Cache::remember) | 2.48 | 2.32 | 4.95 | 0.44 | 0.41 | 0.75 |
| 5. Validated DB Write (POST + exists rule) | 9.23 | 8.90 | 18.33 | 1.12 | 1.06 | 2.21 |
| 6. Auth Lookup + Bcrypt (cost=12) Verify | 262.10 | 256.66 | 515.17 | 525.67 | 526.97 | 659.80 |
