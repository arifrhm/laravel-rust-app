package bench

import (
	"context"
	"net/http"
	"time"

	"go.laravel.com/cache"
	"go.laravel.com/hash"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/models"
)

type CachedPostSummary struct {
	ID            int64  `json:"id"`
	Title         string `json:"title"`
	Slug          string `json:"slug"`
	Views         int64  `json:"views"`
	AuthorName    string `json:"author_name"`
	CommentsCount int    `json:"comments_count"`
}

type VerifyAuthInput struct {
	Email  string `json:"email"`
	Secret string `json:"secret"`
}

func (f *VerifyAuthInput) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Email, rule.Required, rule.Email),
		rule.Field(&f.Secret, rule.Required),
	)
}

func Ping(*web.Request) *web.Response {
	return web.JSON(map[string]string{
		"status":    "ok",
		"framework": "laravel-go",
	})
}

func CachedPosts(r *web.Request) *web.Response {
	posts, err := cache.Remember(r, "bench:posts:top", 60*time.Second, func(ctx context.Context) ([]CachedPostSummary, error) {
		rows, err := model.Query[models.Post]().
			With("user").
			WithCount("comments").
			OrderByDesc("id").
			Limit(15).
			Get(ctx)
		if err != nil {
			return nil, err
		}

		out := make([]CachedPostSummary, 0, len(rows))
		for _, post := range rows {
			authorName := ""
			if post.User != nil {
				authorName = post.User.Name
			}
			commentsCount := 0
			if post.CommentsCount != nil {
				commentsCount = *post.CommentsCount
			}
			out = append(out, CachedPostSummary{
				ID:            post.ID,
				Title:         post.Title,
				Slug:          post.Slug,
				Views:         post.Views,
				AuthorName:    authorName,
				CommentsCount: commentsCount,
			})
		}
		return out, nil
	})
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(posts)
}

func VerifyAuth(r *web.Request) *web.Response {
	form, err := r.Validate[VerifyAuthInput]()
	if err != nil {
		return web.Fail(err)
	}

	user, err := model.Query[models.User]().
		Where("email", "=", form.Email).
		First(r)
	if err != nil {
		return web.Abort(http.StatusUnauthorized)
	}

	valid := hash.Check(form.Secret, user.Password)

	return web.JSON(map[string]any{
		"valid":   valid,
		"user_id": user.ID,
	})
}
