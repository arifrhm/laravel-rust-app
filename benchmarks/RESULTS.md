# Laravel Octane (PHP) vs Laravel Rust — Benchmark Results

- **Hardware:** Apple Silicon (macOS)
- **Laravel Rust:** `laravel-rust v0.1.3` (`--release` binary)
- **Laravel PHP:** `laravel/framework v13.45.0` + `laravel/octane v2.26.0` on `FrankenPHP v1.14.0` (PHP `8.6.0`, 8 workers, `config:cache`, `route:cache`)
- **Database / Cache:** PostgreSQL 16 + Redis 8 (50 users, 500 posts, 2,500 comments seeded identically)
- **Load Generator:** `oha -z 5s -c 20` (symmetric HTTP/1.1 keep-alive for both)

| Use Case | Endpoint | Laravel Octane RPS | Laravel Rust RPS | Speedup | Octane p95 (ms) | Rust p95 (ms) | Octane OK% | Rust OK% |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1. JSON Ping (Router Baseline) | `GET /api/ping` | 10945.1 | 93396.4 | **8.53x** | 2.63 | 0.31 | 100.0% | 100.0% |
| 2. Paginated Feed + Eager Load + with_count | `GET /api/posts?page=1&per_page=15` | 1777.0 | 13331.2 | **7.50x** | 14.43 | 1.91 | 100.0% | 100.0% |
| 3. Single Post + Nested User & Comments | `GET /api/posts/500` | 3270.5 | 20230.8 | **6.19x** | 7.70 | 1.29 | 100.0% | 100.0% |
| 4. Redis Cache Hit (Cache::remember) | `GET /api/posts/cached` | 8028.2 | 57223.5 | **7.13x** | 3.40 | 0.49 | 100.0% | 100.0% |
| 5. Validated DB Write (POST + exists rule) | `POST /api/posts` | 4204.9 | 19261.5 | **4.58x** | 5.85 | 1.43 | 100.0% | 100.0% |
| 6. Auth Lookup + Bcrypt (cost=12) Verify | `POST /api/auth/verify` | 37.6 | 43.0 | **1.14x** | 692.98 | 581.00 | 100.0% | 100.0% |

## Detailed Latency Breakdown

| Use Case | Octane Avg (ms) | Octane p50 (ms) | Octane p99 (ms) | Rust Avg (ms) | Rust p50 (ms) | Rust p99 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1. JSON Ping (Router Baseline) | 1.83 | 1.73 | 3.39 | 0.21 | 0.20 | 0.41 |
| 2. Paginated Feed + Eager Load + with_count | 11.26 | 10.86 | 16.14 | 1.50 | 1.45 | 2.25 |
| 3. Single Post + Nested User & Comments | 6.12 | 5.97 | 8.84 | 0.99 | 0.96 | 1.57 |
| 4. Redis Cache Hit (Cache::remember) | 2.49 | 2.24 | 4.85 | 0.35 | 0.34 | 0.60 |
| 5. Validated DB Write (POST + exists rule) | 4.76 | 4.67 | 6.76 | 1.04 | 0.93 | 2.50 |
| 6. Auth Lookup + Bcrypt (cost=12) Verify | 559.87 | 498.88 | 714.60 | 484.45 | 479.80 | 640.61 |

## Memory & CPU Footprint (`GET /api/posts?page=1&per_page=15`, `c=20`)

| Metric | Laravel Octane (FrankenPHP) | Laravel Rust | Difference |
| --- | ---: | ---: | ---: |
| Idle RSS Memory | 222.59 MB | 23.98 MB | **9.28x** |
| Under-Load RSS Memory | 278.92 MB | 44.31 MB | **6.29x** |
| Post-Load RSS Memory | 249.44 MB | 45.42 MB | **5.49x** |
| Under-Load CPU% | 672.2% | 356.6% | **1.89x** |
