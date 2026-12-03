package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createPostsAndCommentsTables(ctx context.Context) error {
	err := schema.Create(ctx, "posts", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("user_id").Constrained().CascadeOnDelete()
		table.String("title")
		table.String("slug").Unique()
		table.Text("body")
		table.BigInteger("views").Default(0)
		table.Timestamp("published_at").Nullable()
		table.Timestamps()

		table.Index("user_id", "published_at")
	})
	if err != nil {
		return err
	}

	return schema.Create(ctx, "comments", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("post_id").Constrained().CascadeOnDelete()
		table.ForeignID("user_id").Constrained().CascadeOnDelete()
		table.Text("body")
		table.Boolean("approved").Default(true)
		table.Timestamps()

		table.Index("post_id", "approved")
	})
}
