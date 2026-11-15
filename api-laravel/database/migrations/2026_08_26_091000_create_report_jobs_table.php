<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Demandes de rapport et leur avancement.
 *
 * Le fichier produit n'est pas stocké dans la ligne : seul son chemin l'est. Un
 * PDF de plusieurs mégaoctets rangé dans une colonne alourdirait chaque lecture
 * de statut — que le client interroge en boucle pendant la génération — et
 * chaque sauvegarde de la base. Le disque garde le fichier, la table garde
 * l'état.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('report_jobs', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->uuid('tenant_id');
            // La demande survit à la suppression de son demandeur : le rapport
            // reste une pièce du tenant, et une suppression RGPD ne doit pas
            // faire disparaître la trace de sa génération.
            $table->uuid('requested_by')->nullable();

            $table->enum('type', ['monthly', 'custom'])->default('custom');
            $table->date('start_date');
            $table->date('end_date');
            // Liste vide ou absente : tous les employés du tenant.
            $table->json('employee_ids')->nullable();
            $table->enum('format', ['pdf', 'xlsx'])->default('pdf');
            $table->json('options')->nullable();

            $table->enum('status', ['pending', 'running', 'done', 'failed'])->default('pending');
            $table->unsignedTinyInteger('progress')->default(0);
            $table->text('error')->nullable();

            $table->string('file_path', 255)->nullable();
            $table->unsignedInteger('size_bytes')->nullable();
            $table->dateTime('expires_at', 6)->nullable();
            $table->dateTime('finished_at', 6)->nullable();

            $table->dateTime('created_at', 6)->useCurrent();
            $table->dateTime('updated_at', 6)->useCurrent();

            $table->index(['tenant_id', 'status']);
            // Balayage de la purge : les fichiers échus sont retirés du disque.
            $table->index('expires_at');

            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
            $table->foreign('requested_by')->references('id')->on('users')->nullOnDelete();
        });

        // Une progression est un pourcentage. La borne haute est déjà donnée par
        // le type, la borne basse aussi ; la contrainte interdit les valeurs
        // intermédiaires impossibles écrites par erreur.
        DB::statement('ALTER TABLE `report_jobs` ADD CONSTRAINT `chk_report_progress` CHECK (`progress` <= 100)');
        DB::statement('ALTER TABLE `report_jobs` ADD CONSTRAINT `chk_report_period` CHECK (`end_date` >= `start_date`)');
    }

    public function down(): void
    {
        Schema::dropIfExists('report_jobs');
    }
};
