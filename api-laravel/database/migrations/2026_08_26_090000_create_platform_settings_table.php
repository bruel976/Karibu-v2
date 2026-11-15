<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Réglages de la plateforme : une seule ligne, celle de clé « platform ».
 *
 * Le choix d'une table à colonnes typées plutôt qu'un magasin clé/valeur est
 * délibéré : la surface des réglages est fixe et validée champ par champ. Un
 * clé/valeur générique perdrait les types (le port SMTP est un entier, TLS un
 * booléen) et déplacerait la validation dans le code sans que la base ne
 * garantisse plus rien.
 *
 * La clé est la clé primaire : elle interdit par construction qu'une seconde
 * ligne de réglages apparaisse, ce qui ferait dépendre le comportement de la
 * plateforme de l'ordre de lecture.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('platform_settings', function (Blueprint $table) {
            $table->string('key', 20)->primary();

            // Canal d'acheminement des codes à usage unique. Les valeurs sont
            // celles attendues par le backoffice.
            $table->enum('otp_mode', ['stub', 'twilio', 'email'])->default('stub');

            $table->string('smtp_host', 255)->default('');
            $table->unsignedSmallInteger('smtp_port')->default(587);
            $table->boolean('smtp_secure')->default(false);
            $table->string('smtp_user', 255)->default('');
            // Chiffré au repos par le cast du modèle : une sauvegarde de base
            // qui fuite ne doit pas livrer le compte d'envoi de la plateforme.
            $table->text('smtp_password')->nullable();
            $table->string('smtp_from', 255)->default('Karibu Dagoni <noreply@karibu-mayotte.fr>');

            $table->string('twilio_sid', 255)->default('');
            $table->text('twilio_auth_token')->nullable();
            $table->string('twilio_from', 30)->default('');

            // Coordonnées publiées sur la page d'accueil. Rien de secret ici :
            // ces champs sont écrits pour être lus par des visiteurs anonymes.
            $table->string('contact_email', 255)->default('');
            $table->string('contact_phone', 30)->default('');
            $table->string('contact_location', 120)->default('');

            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('platform_settings');
    }
};
