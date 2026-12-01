<?php

namespace App\Http\Controllers;

use App\Models\Post;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;

class BenchController extends Controller
{
    public function ping(): JsonResponse
    {
        return response()->json([
            'status' => 'ok',
            'framework' => 'laravel-php',
        ]);
    }

    public function cachedPosts(): JsonResponse
    {
        $posts = Cache::remember('bench:posts:top', 60, function () {
            return Post::query()
                ->with('user')
                ->withCount('comments')
                ->orderByDesc('id')
                ->limit(15)
                ->get()
                ->map(fn (Post $post) => [
                    'id' => $post->id,
                    'title' => $post->title,
                    'slug' => $post->slug,
                    'views' => $post->views,
                    'author_name' => $post->user->name,
                    'comments_count' => $post->comments_count,
                ])
                ->all();
        });

        return response()->json($posts);
    }

    public function verifyAuth(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'email'],
            'secret' => ['required', 'string'],
        ]);

        $user = User::query()
            ->where('email', $validated['email'])
            ->firstOrFail();

        $valid = Hash::check($validated['secret'], $user->password);

        return response()->json([
            'valid' => $valid,
            'user_id' => $user->id,
        ]);
    }
}
