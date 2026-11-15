<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Tokens de rafraîchissement JWT par appareil.
     */
    public function up(): void
    {
        Schema::create('user_refresh_tokens', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('user_id');
            $table->string('token_hash', 255);
            $table->string('device_id', 191)->nullable();
            $table->string('user_agent', 500)->nullable();
            $table->dateTime('expires_at', 6);
            $table->dateTime('created_at', 6)->useCurrent();

            $table->index('user_id');
            $table->index('token_hash');

            $table->foreign('user_id')->references('id')->on('users')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('user_refresh_tokens');
    }
};
