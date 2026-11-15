<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Journal d'audit des actions sensibles.
     */
    public function up(): void
    {
        Schema::create('audit_logs', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->string('action', 100);
            $table->uuid('actor_id')->nullable();
            $table->string('actor_role', 30)->nullable();
            $table->uuid('tenant_id')->nullable();
            $table->string('target_type', 50)->nullable();
            $table->string('target_id', 100)->nullable();
            $table->ipAddress('ip')->nullable();
            $table->uuid('impersonated_by')->nullable();
            $table->dateTime('created_at', 6)->useCurrent();
        });

        DB::statement('CREATE INDEX audit_logs_tenant_id_created_at_index ON audit_logs (tenant_id, created_at DESC)');
        DB::statement('CREATE INDEX audit_logs_actor_id_created_at_index ON audit_logs (actor_id, created_at DESC)');

        // Clés étrangères posées après les index ci-dessus pour qu'InnoDB les
        // réutilise au lieu de créer ses propres index redondants.
        Schema::table('audit_logs', function (Blueprint $table) {
            $table->foreign('actor_id')->references('id')->on('users')->nullOnDelete();
            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
            $table->foreign('impersonated_by')->references('id')->on('users')->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('audit_logs');
    }
};
