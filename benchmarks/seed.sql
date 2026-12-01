TRUNCATE TABLE comments, posts, users RESTART IDENTITY CASCADE;

INSERT INTO users (name, email, password, created_at, updated_at)
SELECT
    'User ' || i,
    'user' || i || '@example.com',
    :'bcrypt_hash',
    NOW(),
    NOW()
FROM generate_series(1, 50) AS s(i);

INSERT INTO posts (user_id, title, slug, body, views, published_at, created_at, updated_at)
SELECT
    ((i - 1) % 50) + 1,
    'Benchmark Post Title #' || i,
    'benchmark-post-' || i,
    'This is the body content for benchmark post #' || i || '. It simulates a realistic blog or CMS article payload stored in PostgreSQL and serialized to JSON.',
    (i * 17) % 10000,
    NOW(),
    NOW(),
    NOW()
FROM generate_series(1, 500) AS s(i);

INSERT INTO comments (post_id, user_id, body, approved, created_at, updated_at)
SELECT
    ((i - 1) % 500) + 1,
    ((i - 1) % 50) + 1,
    'Realistic comment #' || i || ' on post.',
    true,
    NOW(),
    NOW()
FROM generate_series(1, 2500) AS s(i);
