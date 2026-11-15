<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Consentement RGPD des utilisateurs.
     */
    public function up(): void
    {
        Schema::create('user_gdpr_consents', function (Blueprint $table) {
            $table->uuid('user_id')->primary();
            $table->boolean('accepted')->default(false);
            $table->dateTime('accepted_at', 6)->nullable();
            $table->string('ip', 45)->nullable();
            $table->dateTime('revoked_at', 6)->nullable();

            $table->foreign('user_id')->references('id')->on('users')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('user_gdpr_consents');
    }
};
