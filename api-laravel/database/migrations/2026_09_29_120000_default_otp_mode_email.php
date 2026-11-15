<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Canal d'acheminement des codes OTP : l'e-mail devient la configuration de
 * base. Seul le défaut de colonne change — les valeurs déjà stockées sont
 * conservées, et une première écriture partielle du backoffice ne recrée plus
 * silencieusement le mode « stub ».
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('platform_settings', function (Blueprint $table) {
            $table->enum('otp_mode', ['stub', 'twilio', 'email'])->default('email')->change();
        });
    }

    public function down(): void
    {
        Schema::table('platform_settings', function (Blueprint $table) {
            $table->enum('otp_mode', ['stub', 'twilio', 'email'])->default('stub')->change();
        });
    }
};
