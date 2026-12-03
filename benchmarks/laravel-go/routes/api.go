package routes

import (
	laravel "go.laravel.com"
	"go.laravel.com/config"
	"go.laravel.com/routing"
	"go.laravel.com/web"

	"app/handlers/bench"
	"app/handlers/posts"
)

func API(route *routing.Router, cfg *config.Config) {
	route.Get("/version", version)
	route.Get("/ping", bench.Ping)
	route.Get("/posts/cached", bench.CachedPosts)
	route.Get("/posts", posts.Index)
	route.Post("/posts", posts.Store)
	route.Get("/posts/{id}", posts.Show)
	route.Post("/auth/verify", bench.VerifyAuth)
}

func version(*web.Request) *web.Response {
	return web.JSON(map[string]string{"laravel": laravel.Version})
}
