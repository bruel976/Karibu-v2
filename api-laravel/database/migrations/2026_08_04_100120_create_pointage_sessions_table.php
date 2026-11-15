<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Intervention = une arrivée et un départ.
     */
    public function up(): void
    {
        Schema::create('pointage_sessions', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('tenant_id');
            $table->uuid('employee_id');
            $table->uuid('beneficiary_id')->nullable();
            $table->string('employee_name', 191);
            $table->date('date');
            $table->string('location', 255)->nullable();

            $table->time('arrival_time');
            $table->dateTime('arrival_timestamp', 6);
            $table->decimal('arrival_lat', 10, 8)->nullable();
            $table->decimal('arrival_lng', 11, 8)->nullable();
            $table->string('arrival_address', 255)->nullable();
            $table->decimal('arrival_gps_accuracy', 10, 2)->nullable();
            $table->longText('arrival_employee_signature')->nullable();
            $table->longText('arrival_beneficiary_signature')->nullable();
            $table->string('arrival_beneficiary_name', 191)->nullable();
            $table->longText('arrival_photo')->nullable();
            $table->string('arrival_device_id', 191)->nullable();

            $table->time('departure_time')->nullable();
            $table->dateTime('departure_timestamp', 6)->nullable();
            $table->decimal('departure_lat', 10, 8)->nullable();
            $table->decimal('departure_lng', 11, 8)->nullable();
            $table->string('departure_address', 255)->nullable();
            $table->decimal('departure_gps_accuracy', 10, 2)->nullable();
            $table->longText('departure_employee_signature')->nullable();
            $table->longText('departure_beneficiary_signature')->nullable();
            $table->string('departure_beneficiary_name', 191)->nullable();
            $table->longText('departure_photo')->nullable();
            $table->string('departure_device_id', 191)->nullable();

            $table->enum('status', ['not_started', 'in_progress', 'completed', 'anomaly'])->default('in_progress');
            $table->dateTime('created_at', 6)->useCurrent();
            $table->dateTime('updated_at', 6)->useCurrent();

            // Durée calculée par MySQL, NULL tant que le départ n'est pas pointé.
            $table->integer('duration_minutes')
                ->nullable()
                ->storedAs('greatest(0, timestampdiff(MINUTE, arrival_timestamp, departure_timestamp))');

            // MySQL/MariaDB n'ont pas d'index unique partiel : cette clé ne vaut
            // quelque chose que pour une mission ouverte, et NULL sinon (les NULL
            // ne comptent pas dans un index unique). Une seule mission en cours
            // par employé et par jour.
            // Colonne maintenue par trigger, pas colonne générée : MariaDB refuse
            // CONCAT et le contrôle de flux (IF/CASE/ELT) dans les colonnes
            // générées (erreur 1901). Voir les triggers créés plus bas.
            $table->string('open_mission_key', 100)->nullable();

            $table->index('status');
            $table->unique('open_mission_key', 'pointage_sessions_open_mission_unique');
        });

        DB::statement('CREATE INDEX pointage_sessions_tenant_id_date_index ON pointage_sessions (tenant_id, `date` DESC)');
        DB::statement('CREATE INDEX pointage_sessions_employee_id_date_index ON pointage_sessions (employee_id, `date` DESC)');
        DB::statement('CREATE INDEX pointage_sessions_beneficiary_id_date_index ON pointage_sessions (beneficiary_id, `date` DESC)');

        DB::statement(<<<'SQL'
            ALTER TABLE pointage_sessions ADD CONSTRAINT chk_departure_after_arrival CHECK (
                departure_timestamp IS NULL OR departure_timestamp >= arrival_timestamp
            )
        SQL);

        // Calcul de open_mission_key par trigger : MariaDB interdit CONCAT et
        // IF/CASE dans les colonnes générées. Même formule que la colonne
        // générée d'origine, identique sous MySQL 8 et MariaDB.
        DB::statement(<<<'SQL'
            CREATE TRIGGER pointage_sessions_set_open_key_insert
            BEFORE INSERT ON pointage_sessions
            FOR EACH ROW
            SET NEW.open_mission_key = IF(
                NEW.departure_time IS NULL,
                CONCAT(NEW.tenant_id, '|', NEW.employee_id, '|', NEW.`date`),
                NULL
            )
        SQL);

        DB::statement(<<<'SQL'
            CREATE TRIGGER pointage_sessions_set_open_key_update
            BEFORE UPDATE ON pointage_sessions
            FOR EACH ROW
            SET NEW.open_mission_key = IF(
                NEW.departure_time IS NULL,
                CONCAT(NEW.tenant_id, '|', NEW.employee_id, '|', NEW.`date`),
                NULL
            )
        SQL);

        // Clés étrangères posées après les index ci-dessus pour qu'InnoDB les
        // réutilise au lieu de créer ses propres index redondants.
        Schema::table('pointage_sessions', function (Blueprint $table) {
            $table->foreign('tenant_id')->references('id')->on('tenants')->restrictOnDelete();
            $table->foreign('employee_id')->references('id')->on('users')->restrictOnDelete();
            $table->foreign('beneficiary_id')->references('id')->on('beneficiaries')->nullOnDelete();
        });
    }

    public function down(): void
    {
        DB::statement('DROP TRIGGER IF EXISTS pointage_sessions_set_open_key_insert');
        DB::statement('DROP TRIGGER IF EXISTS pointage_sessions_set_open_key_update');

        Schema::dropIfExists('pointage_sessions');
    }
};
