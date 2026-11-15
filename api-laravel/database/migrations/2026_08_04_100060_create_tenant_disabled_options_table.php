<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Options désactivées au niveau d'un tenant.
     */
    public function up(): void
    {
        Schema::create('tenant_disabled_options', function (Blueprint $table) {
            $table->uuid('tenant_id');
            $table->string('option_slug', 60);

            $table->primary(['tenant_id', 'option_slug']);

            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('tenant_disabled_options');
    }
};
