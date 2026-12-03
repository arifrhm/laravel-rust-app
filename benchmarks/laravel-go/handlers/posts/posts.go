package posts

import (
	"net/http"

	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/models"
)

type PostFilters struct {
	Search  string `query:"search"`
	PerPage int    `query:"per_page"`
}

type StorePost struct {
	UserID int64  `json:"user_id"`
	Title  string `json:"title"`
	Slug   string `json:"slug"`
	Body   string `json:"body"`
}

func (f *StorePost) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.UserID, rule.Required, model.Exists[models.User]()),
		rule.Field(&f.Title, rule.Required, rule.Max(255)),
		rule.Field(&f.Slug, rule.Required, rule.Max(255)),
		rule.Field(&f.Body, rule.Required),
	)
}

func Index(r *web.Request) *web.Response {
	filters, err := r.Query[PostFilters]()
	if err != nil {
		return web.Fail(err)
	}

	perPage := filters.PerPage
	if perPage < 1 || perPage > 100 {
		perPage = 15
	}

	query := model.Query[models.Post]().
		With("user").
		WithCount("comments").
		OrderByDesc("id")

	if filters.Search != "" {
		query = query.WhereLike("title", "%"+filters.Search+"%", false)
	}

	posts, err := query.Paginate(r, r.Page(perPage))
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(posts)
}

func Show(r *web.Request) *web.Response {
	post, err := model.Query[models.Post]().
		With("user", "comments").
		Where("id", "=", r.PathValue("id")).
		First(r)
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(post)
}

func Store(r *web.Request) *web.Response {
	form, err := r.Validate[StorePost]()
	if err != nil {
		return web.Fail(err)
	}

	post := models.Post{
		UserID: form.UserID,
		Title:  form.Title,
		Slug:   form.Slug,
		Body:   form.Body,
	}
	if err := model.Create(r, &post); err != nil {
		return web.Fail(err)
	}

	return web.JSON(post).WithStatus(http.StatusCreated)
}
