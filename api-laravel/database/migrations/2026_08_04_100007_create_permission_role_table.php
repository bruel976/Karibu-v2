<?php

use Database\Seeders\PermissionMatrixSeeder;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Attribution des autorisations aux rôles.
     *
     * portee reprend la nuance de la matrice pour une case donnée :
     * complet (accès plein), propre_compte (limité à ses propres données),
     * public (ressource ouverte sans authentification).
     */
    public function up(): void
    {
        Schema::create('permission_role', function (Blueprint $table) {
            $table->string('role_id', 30);
            $table->string('permission_id', 80);
            $table->string('scope', 20)->default('full');

            $table->primary(['role_id', 'permission_id']);

            $table->foreign('role_id')->references('id')->on('roles')->cascadeOnDelete();
            $table->foreign('permission_id')->references('id')->on('permissions')->cascadeOnDelete();
        });

        // Les rôles doivent exister avant users.role, qui les référence.
        (new PermissionMatrixSeeder)->run();
    }

    public function down(): void
    {
        Schema::dropIfExists('permission_role');
    }
};
