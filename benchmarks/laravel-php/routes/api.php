<?php

use App\Http\Controllers\BenchController;
use App\Http\Controllers\PostController;
use Illuminate\Support\Facades\Route;

Route::get('/ping', [BenchController::class, 'ping']);
Route::get('/posts/cached', [BenchController::class, 'cachedPosts']);
Route::get('/posts', [PostController::class, 'index']);
Route::post('/posts', [PostController::class, 'store']);
Route::get('/posts/{id}', [PostController::class, 'show']);
Route::patch('/posts/{post}', [PostController::class, 'update']);
Route::delete('/posts/{post}', [PostController::class, 'destroy']);
Route::post('/auth/verify', [BenchController::class, 'verifyAuth']);
