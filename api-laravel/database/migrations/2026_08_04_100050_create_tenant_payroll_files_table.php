<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Entités juridiques du tenant pour la paie.
     */
    public function up(): void
    {
        Schema::create('tenant_payroll_files', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('tenant_id');
            $table->string('number', 50);
            // MySQL n'a pas de type tableau : liste des établissements en JSON.
            $table->json('establishments')->default(DB::raw("('[]')"));

            $table->unique(['tenant_id', 'number']);

            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('tenant_payroll_files');
    }
};
