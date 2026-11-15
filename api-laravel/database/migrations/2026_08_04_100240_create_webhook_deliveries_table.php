<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Tentatives de livraison des webhooks.
     */
    public function up(): void
    {
        Schema::create('webhook_deliveries', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('webhook_subscription_id');
            $table->string('event', 100);
            $table->json('payload');
            $table->integer('status_http')->nullable();
            $table->text('response')->nullable();
            $table->boolean('succeeded')->nullable();
            $table->dateTime('tried_at', 6)->useCurrent();

            $table->foreign('webhook_subscription_id')
                ->references('id')
                ->on('webhook_subscriptions')
                ->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('webhook_deliveries');
    }
};
