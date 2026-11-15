<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Profils d'export de paie (CSV, largeur fixe, xlsx).
     */
    public function up(): void
    {
        Schema::create('export_profiles', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('tenant_id');
            $table->string('name', 191);
            $table->string('format', 30);
            $table->string('encoding', 30)->nullable();
            $table->string('separator', 5)->nullable();
            $table->string('decimal_separator', 5)->nullable();
            $table->integer('decimal_places')->nullable();
            $table->boolean('include_header')->default(true);
            $table->json('column_mapping')->nullable();
            $table->dateTime('created_at', 6)->useCurrent();

            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('export_profiles');
    }
};
