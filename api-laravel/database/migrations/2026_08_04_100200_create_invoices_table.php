<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Factures émises aux tenants.
     */
    public function up(): void
    {
        Schema::create('invoices', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('tenant_id');
            $table->string('number', 50)->unique();
            $table->date('issued_on');
            $table->date('due_on');
            $table->decimal('amount_excl_tax', 12, 2);
            $table->decimal('amount_incl_tax', 12, 2);
            $table->string('status', 30)->default('pending');
            $table->dateTime('created_at', 6)->useCurrent();

            $table->foreign('tenant_id')->references('id')->on('tenants')->restrictOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('invoices');
    }
};
