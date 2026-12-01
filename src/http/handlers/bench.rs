use laravel::cache;
use laravel::hash;
use laravel::prelude::*;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::models::{Post, User};

#[derive(Serialize, Deserialize)]
pub struct CachedPostSummary {
    pub id: i64,
    pub title: String,
    pub slug: String,
    pub views: i64,
    pub author_name: String,
    pub comments_count: u64,
}

#[laravel::input]
#[validate(anyone)]
pub struct VerifyAuthInput {
    #[validate(required, email)]
    pub email: String,
    #[validate(required)]
    pub secret: String,
}

pub async fn ping() -> Json<Value> {
    Json(json!({
        "status": "ok",
        "framework": "laravel-rust",
    }))
}

pub async fn cached_posts() -> laravel::Result<Json<Vec<CachedPostSummary>>> {
    let posts = cache::remember("bench:posts:top", 60.seconds(), async || {
        let rows = Post::query()
            .with(Post::user)
            .with_count(Post::comments)
            .order_by(Post::id.desc())
            .limit(15)
            .get()
            .await?;

        Ok::<_, laravel::Error>(
            rows.into_iter()
                .map(|post| CachedPostSummary {
                    id: post.id,
                    title: post.title,
                    slug: post.slug,
                    views: post.views,
                    author_name: post.user.name.clone(),
                    comments_count: post.comments.count(),
                })
                .collect(),
        )
    })
    .await?;

    Ok(Json(posts))
}

pub async fn verify_auth(Valid(input): Valid<VerifyAuthInput>) -> laravel::Result<Json<Value>> {
    let user = User::query()
        .filter(User::email.eq(&input.email))
        .first()
        .await?
        .or_abort(401)?;

    let valid = hash::check(&input.secret, &user.password).await;

    Ok(Json(json!({
        "valid": valid,
        "user_id": user.id,
    })))
}
