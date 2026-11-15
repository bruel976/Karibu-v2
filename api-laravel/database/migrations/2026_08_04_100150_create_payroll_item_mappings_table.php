<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Correspondance rubrique canonique -> code logiciel de paie cible.
     */
    public function up(): void
    {
        Schema::create('payroll_item_mappings', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('tenant_id');
            $table->uuid('payroll_item_id');
            $table->string('target_software', 50);
            $table->string('target_code', 50);

            $table->unique(
                ['tenant_id', 'payroll_item_id', 'target_software'],
                'payroll_item_mappings_tenant_item_target_unique'
            );

            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
            $table->foreign('payroll_item_id')->references('id')->on('payroll_items')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('payroll_item_mappings');
    }
};
