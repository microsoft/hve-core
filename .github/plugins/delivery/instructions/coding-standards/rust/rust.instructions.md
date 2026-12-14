---
applyTo: '**/*.rs'
description: 'Rust 2021+ coding, error handling, async, observability, clippy, and unit/integration test conventions'
---

# Rust Instructions

High-signal conventions for Rust development and testing (targeting Rust 2021 edition and later).

## Crate Layout and `Cargo.toml`

* Keep `Cargo.toml` and `Cargo.lock` at crate root; commit `Cargo.lock` for binary crates (`src/main.rs`) and omit it for library crates (`src/lib.rs`).
* Keep crate roots thin (module declarations and re-exports). Stay flat when fewer than 10 source files exist; beyond that, organize by domain (`config`, `error`, `handlers`, `models`, `services`).
* Use caret ranges for stable public crates (`"1"`), exact pins (`"=1.1.3"`) for unstable/private SDKs, and minimize compiled features (`default-features = false` where practical). Gate heavy optional backends behind `[features]` with `dep:<crate>`.
* Release profiles should set `strip = true`, `lto = true`, `codegen-units = 1`, and `panic = "abort"` when stack unwinding is unnecessary.

## Naming, Visibility, and Module Order

* `PascalCase`: types, structs, traits, enum variants (`*Error`, `*Config`, `*Builder` suffixes).
* `snake_case`: functions, variables, modules; `SCREAMING_SNAKE_CASE`: constants/statics; `kebab-case`: crate names and feature flags.
* Default to private; use `pub(crate)` for internal cross-module sharing and `pub` only for the external contract.
* Order module items: `use` (std → external → crate) → constants/statics → types → traits → trait impls → inherent impls → free functions → `#[cfg(test)] mod tests`. Within each section: `pub` → `pub(crate)` → private.
* Prefer `&str` over `String` for borrowed parameters, `impl Into<String>` for constructors/builders, `Cow<'_, str>` for conditional allocation, and early returns with `let ... else`.

## Error Handling

* Define structured domain error enums with `thiserror` (`#[from]` for delegating external errors) plus a module alias `pub type Result<T> = std::result::Result<T, ServiceError>;`.
* Reserve `anyhow` for application `main` / CLI entry points where callers do not match on variants.
* Propagate errors with `?`. **Never use `unwrap()` or `expect()` on production request/runtime paths**; reserve `expect("reason")` strictly for compile-time guarantees or one-time startup/initializer setup (`main`, `OnceLock`/`LazyLock`).

```rust
use thiserror::Error;

pub type Result<T> = std::result::Result<T, ServiceError>;

#[derive(Error, Debug)]
pub enum ServiceError {
    #[error("Not found: {message}")]
    NotFound { message: String },
    #[error("IO error: {0}")]
    Io(#[from] std::io::Error),
}
```

## Async, Resilience, and Concurrency

* Use Tokio (`#[tokio::main]` multi-threaded, or `flavor = "current_thread"` for lightweight services).
* Coordinate concurrent work with `tokio::select!`, `tokio::try_join!`, `tokio::spawn`, and graceful cancellation (`CancellationToken`).
* Never run blocking I/O or CPU-heavy work directly on async worker threads; offload with `tokio::task::spawn_blocking`.
* Use `async-trait` on 2021 edition for object-safe async traits (native async traits are available on 2024+).
* Use `OnceLock`/`LazyLock` for one-time global initialization, explicit synchronization (`Mutex`, `RwLock`) for shared mutable state, and `tokio_retry` with bounded exponential backoff for transient remote failures.

## Serialization, Configuration, and Observability

* Derive `serde::{Serialize, Deserialize}` on DTOs; use `#[serde(rename_all = "camelCase")]` for camelCase JSON APIs and `#[serde(default = "...")]` with `Default` for config structs. Validate loaded configs explicitly before use.
* Use `tracing` (`info!`, `warn!`, `error!`, `debug!`) with `EnvFilter::from_default_env()`. **Never use `println!` or `eprintln!` in production code.**
* Enable OpenTelemetry via `tracing-opentelemetry` only when `OTEL_EXPORTER_OTLP_ENDPOINT` is set, falling back to console tracing when absent, with W3C `TraceContextPropagator`.

## Documentation, Safety, and Tooling

* Document public modules (`//!`) and public items (`///`) including `# Errors`, `# Panics`, and `# Examples` where applicable.
* Every `unsafe` block MUST carry a `// SAFETY:` comment explaining why the invariant holds.
* Run `cargo fmt` and `cargo clippy` with zero warnings before committing; avoid crate-wide `#![allow(...)]` and document any item-scoped `#[allow(...)]`.

## Unit and Integration Testing

* Place unit tests inline in `#[cfg(test)] mod tests` at the bottom of the source file; place public-API integration tests under crate-root `tests/*.rs`.
* Name tests behaviorally (`given_context_when_action_then_expected` or descriptive `snake_case`), use `#[tokio::test]` for async tests, prefer fixture/builder helpers over duplicated inline setup, and include intent messages on `assert!`/`expect_err`.
* **Keep unit tests strictly network-isolated:** never perform DNS resolution or connect to non-loopback addresses. Use `mockall` (`#[automock]`) for trait doubles and `wiremock` or `mockito` on loopback for HTTP tests.

```rust
#[cfg(test)]
mod tests {
    use super::*;
    use wiremock::matchers::method;
    use wiremock::{Mock, MockServer, ResponseTemplate};

    #[tokio::test]
    async fn when_endpoint_returns_503_fetch_surfaces_status() {
        let server = MockServer::start().await;
        Mock::given(method("GET"))
            .respond_with(ResponseTemplate::new(503))
            .mount(&server)
            .await;
        let err = fetch_endpoint(&server.uri()).await.expect_err("503 should fail");
        assert!(err.to_string().contains("503"), "error should include HTTP status");
    }
}
```
