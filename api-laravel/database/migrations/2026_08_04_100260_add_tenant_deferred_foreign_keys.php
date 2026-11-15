<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Clés étrangères circulaires de tenants : users et export_profils référencent
     * tenants, elles ne peuvent donc pas être posées à la création de la table.
     */
    public function up(): void
    {
        Schema::table('tenants', function (Blueprint $table) {
            $table->foreign('contact_user_id')->references('id')->on('users')->nullOnDelete();
            $table->foreign('payroll_export_profile_id')->references('id')->on('export_profiles')->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('tenants', function (Blueprint $table) {
            $table->dropForeign(['contact_user_id']);
            $table->dropForeign(['payroll_export_profile_id']);
        });
    }
};
