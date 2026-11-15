<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Anomalies détectées sur un pointage.
     */
    public function up(): void
    {
        Schema::create('pointage_anomalies', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('pointage_session_id');
            $table->string('type', 50);
            $table->text('message');
            $table->dateTime('detected_at', 6)->useCurrent();

            $table->index('pointage_session_id');
            $table->index('type');

            $table->foreign('pointage_session_id')->references('id')->on('pointage_sessions')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('pointage_anomalies');
    }
};
