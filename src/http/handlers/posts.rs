use laravel::model::{create, update};
use laravel::pagination::Paginator;
use laravel::prelude::*;
use laravel::validation::Sometimes;

use crate::models::{Post, User};

#[laravel::query]
pub struct PostFilters {
    pub search: Option<String>,
    #[default = 15]
    #[validate(min_value(1), max_value(100))]
    pub per_page: u64,
}

#[laravel::input(fills = Post)]
#[validate(anyone)]
pub struct StorePost {
    #[validate(required, exists(User::id))]
    pub user_id: i64,
    #[validate(required, max_length(255))]
    pub title: String,
    #[validate(required, max_length(255))]
    pub slug: String,
    #[validate(required)]
    pub body: String,
}

#[laravel::input(fills = Post)]
#[validate(anyone)]
pub struct UpdatePost {
    #[validate(required, max_length(255))]
    pub title: Sometimes<String>,
    #[validate(required)]
    pub body: Sometimes<String>,
}

pub async fn index(Query(filters): Query<PostFilters>) -> laravel::Result<Json<Paginator<Post>>> {
    let mut query = Post::query()
        .with(Post::user)
        .with_count(Post::comments)
        .order_by(Post::id.desc());

    if let Some(search) = &filters.search {
        if !search.is_empty() {
            let pattern = format!("%{search}%");
            query = query.filter(Post::title.like(&pattern));
        }
    }

    let posts = query.paginate(filters.per_page).await?;

    Ok(Json(posts))
}

pub async fn show(Params(id): Params<i64>) -> laravel::Result<Json<Post>> {
    let post = Post::query()
        .with((Post::user, Post::comments))
        .find(id)
        .await?
        .or_abort(404)?;

    Ok(Json(post))
}

pub async fn store(Valid(input): Valid<StorePost>) -> laravel::Result<(StatusCode, Json<Post>)> {
    let post = create!(Post { ..input }).await?;

    Ok((StatusCode::CREATED, Json(post)))
}

pub async fn update(
    mut post: Post,
    Valid(input): Valid<UpdatePost>,
) -> laravel::Result<Json<Post>> {
    update!(post { ..input }).await?;

    Ok(Json(post))
}

pub async fn destroy(post: Post) -> laravel::Result<StatusCode> {
    post.delete().await?;

    Ok(StatusCode::NO_CONTENT)
}
