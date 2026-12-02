<p align="center"><a href="https://laravel.com" target="_blank"><img src="https://raw.githubusercontent.com/laravel/art/master/logo-lockup/5%20SVG/2%20CMYK/1%20Full%20Color/laravel-logolockup-cmyk-red.svg" width="400" alt="Laravel Logo"></a></p>

## About Laravel

Laravel for Rust is a full-stack web framework built for ambitious applications. We believe building software should be a productive, rewarding experience from day one. Laravel gives you everything you need out of the box by handling the foundational pieces of modern web development, such as:

- [Simple, fast routing engine](https://laravel.com/rust/docs/routing).
- Modern frontends in React or Vue with [Inertia](https://laravel.com/rust/docs/inertia).
- Expressive [request validation](https://laravel.com/rust/docs/validation).
- Multiple back-ends for [session](https://laravel.com/rust/docs/session) and [cache](https://laravel.com/rust/docs/cache) storage.
- Expressive, intuitive [database ORM](https://laravel.com/rust/docs/models).
- Database agnostic [schema migrations](https://laravel.com/rust/docs/migrations).
- [Robust background job processing](https://laravel.com/rust/docs/queues).
- [Concurrent task management](https://laravel.com/rust/docs/tasks).
- [Durable, fault-tolerant workflows](https://laravel.com/rust/docs/workflows).
- [Real-time event broadcasting](https://laravel.com/rust/docs/broadcasting).

Laravel is accessible, powerful, and provides tools required for large, robust applications.

## Laravel Octane (PHP) vs Laravel Rust Benchmark

This repository includes a side-by-side implementation of the most common real-world Laravel API workloads in both **Laravel Rust** (`src/`) and **Laravel Octane (`FrankenPHP v1.14.0`, 8 workers)** (`benchmarks/laravel-php/`), backed by PostgreSQL 16 and Redis 8 (`oha -z 5s -c 20` symmetric keep-alive):

1. **JSON Ping (Router Baseline)** — `GET /api/ping`
2. **Paginated Feed + Eager Loading + `with_count`** — `GET /api/posts?page=1&per_page=15`
3. **Single Post + Nested `user` & `comments`** — `GET /api/posts/500`
4. **Redis Cache Hit (`Cache::remember`)** — `GET /api/posts/cached`
5. **Validated DB Write (`exists` rule + `INSERT`)** — `POST /api/posts`
6. **Auth Lookup + Bcrypt (`cost=12`) Verification** — `POST /api/auth/verify`

| Use Case | Laravel Octane RPS | Laravel Rust RPS | Speedup |
| --- | ---: | ---: | ---: |
| 1. JSON Ping (Router Baseline) | 10,945.1 | 93,396.4 | **8.53x** |
| 2. Paginated Feed + Eager Load + `with_count` | 1,777.0 | 13,331.2 | **7.50x** |
| 3. Single Post + Nested User & Comments | 3,270.5 | 20,230.8 | **6.19x** |
| 4. Redis Cache Hit (`Cache::remember`) | 8,028.2 | 57,223.5 | **7.13x** |
| 5. Validated DB Write (`POST /api/posts`) | 4,204.9 | 19,261.5 | **4.58x** |
| 6. Auth Lookup + Bcrypt (`cost=12`) Verify | 37.6 | 43.0 | **1.14x** |

See [benchmarks/RESULTS.md](benchmarks/RESULTS.md) for full latency percentiles (`avg`, `p50`, `p95`, `p99`), memory/CPU footprint, and run `./benchmarks/run.sh` to reproduce.

## Learning Laravel

Laravel for Rust has extensive and thorough [documentation](https://laravel.com/rust/docs), making it a breeze to get started with the framework. If you're new to Laravel for Rust, start with the [installation guide](https://laravel.com/rust/docs/installation).

## Code of Conduct

In order to ensure that the Laravel community is welcoming to all, please review and abide by the [Code of Conduct](https://laravel.com/docs/contributions#code-of-conduct).

## Security Vulnerabilities

If you discover a security vulnerability within Laravel, please send an e-mail to Taylor Otwell via [taylor@laravel.com](mailto:taylor@laravel.com). All security vulnerabilities will be promptly addressed.

## License

Laravel for Rust is open-sourced software licensed under the [MIT license](https://opensource.org/licenses/MIT).
