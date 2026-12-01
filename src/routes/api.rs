use laravel::prelude::*;
use serde_json::json;

use crate::http::handlers::{bench, posts};

pub fn routes(route: &mut Router) {
    route.get("/version", async || Json(json!({ "laravel": laravel::VERSION })));
    route.get("/ping", bench::ping);
    route.get("/posts/cached", bench::cached_posts);
    route.get("/posts", posts::index);
    route.post("/posts", posts::store);
    route.get("/posts/{id}", posts::show);
    route.patch("/posts/{id}", posts::update);
    route.delete("/posts/{id}", posts::destroy);
    route.post("/auth/verify", bench::verify_auth);
}
