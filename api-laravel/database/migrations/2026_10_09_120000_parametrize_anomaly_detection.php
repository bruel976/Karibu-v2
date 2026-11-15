<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Paramétrage fin de la détection d'anomalies.
     *
     * - tenants.min_duration_minutes : seuil de durée de mission, jusqu'ici figé
     *   à 60 minutes dans le détecteur ;
     * - users.standard_start_time : heure de début propre à un employé, qui
     *   prime sur celle du tenant pour mesurer le retard ;
     * - pointage_sessions.arrival_captured_* : heure et date affichées sur le
     *   téléphone au moment du pointage — non certifiées, elles ne servent qu'à
     *   décider d'appliquer la règle de retard. L'heure officielle reste celle
     *   du serveur à la réception.
     */
    public function up(): void
    {
        Schema::table('tenants', function (Blueprint $table) {
            $table->unsignedSmallInteger('min_duration_minutes')->default(60)->after('late_threshold_minutes');
        });

        Schema::table('users', function (Blueprint $table) {
            $table->time('standard_start_time')->nullable()->after('payroll_establishment');
        });

        Schema::table('pointage_sessions', function (Blueprint $table) {
            $table->time('arrival_captured_time')->nullable()->after('arrival_device_id');
            $table->date('arrival_captured_date')->nullable()->after('arrival_captured_time');
        });
    }

    public function down(): void
    {
        Schema::table('pointage_sessions', function (Blueprint $table) {
            $table->dropColumn(['arrival_captured_time', 'arrival_captured_date']);
        });

        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn('standard_start_time');
        });

        Schema::table('tenants', function (Blueprint $table) {
            $table->dropColumn('min_duration_minutes');
        });
    }
};
