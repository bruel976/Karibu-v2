<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Rend les webhooks émettables.
 *
 * Deux corrections de schéma, toutes deux imposées par la signature :
 *
 * 1. webhook_subscriptions.secret_hash devient secret. Un HMAC se calcule avec
 *    le secret lui-même ; signer avec son empreinte donnerait une signature que
 *    l'intégrateur, qui ne connaît que le secret, ne pourrait pas vérifier. Le
 *    secret est donc conservé, chiffré au repos par le cast du modèle. Les
 *    abonnements existants repartent sans secret : leur empreinte ne permettait
 *    rien, et une rotation par POST /tenant/webhooks/{id}/secret leur en donne
 *    un.
 *
 * 2. webhook_deliveries reçoit de quoi rejouer une tentative à l'identique :
 *    les octets exacts du corps signé, la signature, l'état de la reprise. Sans
 *    le corps, une nouvelle tentative devrait re-sérialiser la charge utile, ce
 *    qui changerait les octets et invaliderait la signature déjà calculée.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('webhook_subscriptions', function (Blueprint $table) {
            $table->dropColumn('secret_hash');
        });

        Schema::table('webhook_subscriptions', function (Blueprint $table) {
            $table->text('secret')->nullable()->after('url');
        });

        Schema::table('webhook_deliveries', function (Blueprint $table) {
            // Cloisonnement direct : le journal se lit et se purge par tenant,
            // sans passer par une jointure sur l'abonnement.
            $table->uuid('tenant_id')->after('id');
            $table->string('url', 500)->after('event');
            // Octets exacts couverts par la signature.
            $table->longText('body')->after('payload');
            $table->string('signature', 100)->after('body');

            $table->enum('status', ['pending', 'success', 'failed'])->default('pending')->after('signature');
            $table->unsignedTinyInteger('attempts')->default(0)->after('status');
            $table->text('error')->nullable()->after('response');
            $table->dateTime('next_attempt_at', 6)->nullable()->after('error');
            $table->dateTime('last_attempt_at', 6)->nullable()->after('next_attempt_at');

            // succeeded devient redondant avec status, qui distingue en plus
            // « en attente d'une nouvelle tentative » de « définitivement en
            // échec ». Deux colonnes pour un même état finissent par diverger.
            $table->dropColumn('succeeded');

            $table->index(['tenant_id', 'event']);
            $table->index(['status', 'next_attempt_at']);
        });

        // tried_at devient la date de création de la livraison ; la date de la
        // dernière tentative a désormais sa propre colonne.
        Schema::table('webhook_deliveries', function (Blueprint $table) {
            $table->renameColumn('tried_at', 'created_at');
        });

        Schema::table('webhook_deliveries', function (Blueprint $table) {
            $table->foreign('tenant_id')->references('id')->on('tenants')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('webhook_deliveries', function (Blueprint $table) {
            $table->dropForeign(['tenant_id']);
            $table->dropIndex(['tenant_id', 'event']);
            $table->dropIndex(['status', 'next_attempt_at']);
            $table->renameColumn('created_at', 'tried_at');
            $table->dropColumn([
                'tenant_id', 'url', 'body', 'signature', 'status',
                'attempts', 'error', 'next_attempt_at', 'last_attempt_at',
            ]);
            $table->boolean('succeeded')->nullable();
        });

        Schema::table('webhook_subscriptions', function (Blueprint $table) {
            $table->dropColumn('secret');
            $table->string('secret_hash', 255);
        });
    }
};
