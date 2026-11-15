<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Autorisations élémentaires de l'application.
     *
     * La clé primaire est le slug utilisé comme "ability" dans les Gates et dans
     * le middleware permission (ex. pointages.record).
     */
    public function up(): void
    {
        Schema::create('permissions', function (Blueprint $table) {
            $table->string('id', 80)->primary();
            $table->string('module', 50);
            $table->string('resource', 191);
            // Vrai pour les ressources ouvertes sans authentification.
            $table->boolean('is_public')->default(false);
            $table->text('notes')->nullable();
            $table->dateTime('created_at', 6)->useCurrent();

            $table->index('module');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('permissions');
    }
};
