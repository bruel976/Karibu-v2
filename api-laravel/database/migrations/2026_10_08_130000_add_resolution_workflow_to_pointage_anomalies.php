<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Traçabilité du cycle de vie d'une anomalie.
     *
     * Une anomalie naît « ouverte », puis est résolue (le fait est corrigé) ou
     * justifiée (le gestionnaire tranche qu'elle ne vaut pas). Le source distingue
     * la détection automatique, le balayage planifié et l'ajout manuel — c'est ce
     * qui permet à la re-détection après correction de ne jamais écraser une
     * décision humaine.
     */
    public function up(): void
    {
        Schema::table('pointage_anomalies', function (Blueprint $table) {
            $table->enum('status', ['open', 'resolved', 'dismissed'])->default('open')->after('message');
            $table->dateTime('resolved_at', 6)->nullable()->after('status');
            $table->uuid('resolved_by')->nullable()->after('resolved_at');
            $table->text('resolution_note')->nullable()->after('resolved_by');
            $table->string('source', 20)->default('auto')->after('resolution_note');
            $table->dateTime('updated_at', 6)->nullable()->after('detected_at');

            $table->index('status');
            $table->index('resolved_by');
            $table->foreign('resolved_by')->references('id')->on('users')->nullOnDelete();
        });

        // Les anomalies posées avant l'existence du source : seul le balayage
        // crée des « départs non pointés », tout le reste vient de la détection
        // d'arrivée et de départ.
        DB::table('pointage_anomalies')
            ->where('type', 'missing_departure')
            ->update(['source' => 'scanner']);
    }

    public function down(): void
    {
        Schema::table('pointage_anomalies', function (Blueprint $table) {
            $table->dropForeign(['resolved_by']);
            $table->dropIndex(['resolved_by']);
            $table->dropIndex(['status']);
            $table->dropColumn(['status', 'resolved_at', 'resolved_by', 'resolution_note', 'source', 'updated_at']);
        });
    }
};
