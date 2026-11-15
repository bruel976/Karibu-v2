<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Sortie de portefeuille : la suppression d'un client est un soft-delete,
     * la fiche disparaît des listes sans que les clés étrangères RESTRICT
     * (utilisateurs, pointages, factures) ne soient touchées. La purge
     * définitive passe par l'anonymisation, jamais par un DELETE physique.
     */
    public function up(): void
    {
        Schema::table('tenants', function (Blueprint $table) {
            $table->dateTime('deleted_at', 6)->nullable()->after('updated_at');
        });
    }

    public function down(): void
    {
        Schema::table('tenants', function (Blueprint $table) {
            $table->dropColumn('deleted_at');
        });
    }
};
