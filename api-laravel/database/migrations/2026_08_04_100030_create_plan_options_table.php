<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Options incluses dans chaque forfait.
     */
    public function up(): void
    {
        Schema::create('plan_options', function (Blueprint $table) {
            $table->string('plan_id', 50);
            $table->string('option_slug', 60);

            $table->primary(['plan_id', 'option_slug']);

            $table->foreign('plan_id')->references('id')->on('plans')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('plan_options');
    }
};
