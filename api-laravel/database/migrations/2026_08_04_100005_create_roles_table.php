<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Rôles de la plateforme. Référencés par users.role.
     *
     * Le contenu est chargé par PermissionMatrixSeeder, appelé depuis la
     * migration create_permission_role_table.
     */
    public function up(): void
    {
        Schema::create('roles', function (Blueprint $table) {
            $table->string('id', 30)->primary();
            $table->string('label', 100);
            // Portée fonctionnelle du rôle, telle que décrite dans la matrice.
            $table->string('scope', 191);
            // 1 = plateforme, 2 = tenant, 3 = terrain. Sert au tri et à l'affichage.
            $table->unsignedTinyInteger('level');
            $table->dateTime('created_at', 6)->useCurrent();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('roles');
    }
};
