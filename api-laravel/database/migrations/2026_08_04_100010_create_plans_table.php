<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Grille tarifaire des abonnements.
     */
    public function up(): void
    {
        Schema::create('plans', function (Blueprint $table) {
            // Identifiant lisible ("essentiel", "pro") : VARCHAR car MySQL
            // n'indexe pas une colonne TEXT sans longueur de préfixe.
            $table->string('id', 50)->primary();
            $table->string('name', 120);
            $table->decimal('monthly_price', 12, 2);
            $table->text('description')->nullable();
            $table->boolean('is_active')->default(true);
            $table->dateTime('created_at', 6)->useCurrent();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('plans');
    }
};
