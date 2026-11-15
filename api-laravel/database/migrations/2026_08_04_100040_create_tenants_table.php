<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Client SaaS (structure de soins, aide à domicile, etc.).
     *
     * Les clés étrangères contact_user_id -> users.id et
     * paie_profil_export_id -> export_profils.id sont ajoutées par la migration
     * add_tenant_deferred_foreign_keys : ces tables référencent tenants en retour.
     */
    public function up(): void
    {
        Schema::create('tenants', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->string('code', 50)->unique();
            $table->string('name', 191);
            $table->string('siret', 20)->nullable();
            $table->string('address', 255);
            // Admin principal du tenant, source de vérité pour le contact.
            $table->uuid('contact_user_id')->nullable();
            $table->string('plan_id', 50);
            $table->enum('status', ['trial', 'active', 'suspended', 'cancelled'])->default('trial');
            $table->date('expires_on');
            $table->boolean('signature_required')->default(true);
            $table->boolean('geolocation_required')->default(true);
            $table->boolean('sms_notifications')->default(false);
            $table->time('standard_start_time')->default('08:00:00');
            $table->integer('late_threshold_minutes')->default(15);
            $table->string('payroll_target_software', 50)->default('generic');
            $table->string('payroll_management_mode', 50)->nullable();
            $table->time('payroll_night_start')->default('21:00:00');
            $table->time('payroll_night_end')->default('06:00:00');
            $table->uuid('payroll_export_profile_id')->nullable();
            // Data URL base64 ou URL de stockage objet.
            $table->longText('logo')->nullable();
            $table->string('api_key_hash', 255)->nullable();
            $table->dateTime('api_key_created_at', 6)->nullable();
            $table->decimal('mrr', 12, 2)->default(0);
            $table->dateTime('created_at', 6)->useCurrent();
            $table->dateTime('updated_at', 6)->useCurrent();

            $table->index('status');
            $table->index('plan_id');

            $table->foreign('plan_id')->references('id')->on('plans')->restrictOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('tenants');
    }
};
