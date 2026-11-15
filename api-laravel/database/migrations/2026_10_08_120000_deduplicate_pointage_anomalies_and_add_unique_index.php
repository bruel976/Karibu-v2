<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Une anomalie n'existe qu'une seule fois par pointage et par type.
     *
     * Jusqu'ici cette garantie ne tenait qu'au firstOrCreate du service, sans
     * effet en concurrence ; l'index unique la porte désormais en base. Le
     * dédoublonnage préalable garde, de chaque couple (pointage, type), la
     * détection la plus récente.
     */
    public function up(): void
    {
        DB::statement(
            'DELETE FROM pointage_anomalies WHERE id IN (
                SELECT id FROM (
                    SELECT id,
                           ROW_NUMBER() OVER (
                               PARTITION BY pointage_session_id, type
                               ORDER BY detected_at DESC
                           ) AS rang
                    FROM pointage_anomalies
                ) classement
                WHERE classement.rang > 1
            )'
        );

        // L'unicité d'abord : une fois la clé unique posée, son préfixe gauche
        // peut servir la clé étrangère, et l'index simple devient supprimable.
        Schema::table('pointage_anomalies', function (Blueprint $table) {
            $table->unique(['pointage_session_id', 'type']);
        });

        Schema::table('pointage_anomalies', function (Blueprint $table) {
            $table->dropIndex(['pointage_session_id']);
        });
    }

    public function down(): void
    {
        Schema::table('pointage_anomalies', function (Blueprint $table) {
            $table->index('pointage_session_id');
        });

        Schema::table('pointage_anomalies', function (Blueprint $table) {
            $table->dropUnique(['pointage_session_id', 'type']);
        });
    }
};
