<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Résultat figé de la ventilation par employé/période/rubrique.
     */
    public function up(): void
    {
        Schema::create('payroll_lines', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('tenant_id');
            $table->uuid('employee_id');
            $table->string('period', 7);
            $table->string('canonical_code', 50);
            $table->integer('quantity_minutes');
            $table->string('unit', 30);
            $table->string('payroll_number', 50)->nullable();
            $table->string('payroll_file', 50)->nullable();
            $table->string('establishment', 120)->nullable();
            $table->dateTime('generated_at', 6)->useCurrent();

            $table->index(['tenant_id', 'period']);
            $table->index(['employee_id', 'period']);

            // Idempotence de la régénération.
            $table->unique(
                ['tenant_id', 'employee_id', 'period', 'canonical_code'],
                'payroll_lines_allocation_unique'
            );

            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
            $table->foreign('employee_id')->references('id')->on('users')->restrictOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('payroll_lines');
    }
};
