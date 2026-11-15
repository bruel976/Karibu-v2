<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Tous les utilisateurs : super_admin, tenant_admin, tenant_manager, employee.
     */
    public function up(): void
    {
        Schema::create('users', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->string('phone', 30)->unique();
            // Référence roles.id : la matrice des autorisations est la source de vérité.
            $table->string('role', 30);
            $table->uuid('tenant_id')->nullable();
            $table->enum('status', ['active', 'inactive', 'invited'])->default('active');
            $table->string('last_name', 120);
            $table->string('first_name', 120);
            // Canal principal des codes à usage unique : obligatoire et unique.
            $table->string('email', 191);
            $table->longText('digitised_signature')->nullable();
            $table->string('payroll_number', 50)->nullable();
            $table->string('payroll_contract_type', 50)->nullable();
            $table->integer('payroll_quota_minutes')->nullable();
            $table->string('payroll_quota_period', 30)->nullable();
            $table->string('payroll_establishment', 120)->nullable();
            $table->string('password_hash', 255)->nullable();
            $table->boolean('password_reset_required')->default(false);
            $table->dateTime('last_login_at', 6)->nullable();
            $table->string('fcm_token', 255)->nullable();
            $table->dateTime('created_at', 6)->useCurrent();
            $table->dateTime('updated_at', 6)->useCurrent();

            $table->unique('email');
            $table->index('role');
            $table->index('tenant_id');
            $table->index(['role', 'tenant_id']);
            $table->unique(['tenant_id', 'payroll_number']);

            $table->foreign('role')->references('id')->on('roles')->restrictOnDelete();
            $table->foreign('tenant_id')->references('id')->on('tenants')->restrictOnDelete();
        });

        // Un super_admin n'appartient à aucun tenant ; tous les autres rôles en ont un.
        DB::statement(<<<'SQL'
            ALTER TABLE users ADD CONSTRAINT chk_tenant_required CHECK (
                (role = 'super_admin' AND tenant_id IS NULL)
                OR (role <> 'super_admin' AND tenant_id IS NOT NULL)
            )
        SQL);
    }

    public function down(): void
    {
        Schema::dropIfExists('users');
    }
};
