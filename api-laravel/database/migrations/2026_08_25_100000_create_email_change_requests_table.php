<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Changement d'adresse e-mail en attente de confirmation : une demande par
     * utilisateur au maximum, la nouvelle demande remplaçant la précédente.
     *
     * L'adresse porte les codes de connexion : l'écrire sans preuve que son
     * titulaire y a accès reviendrait à laisser une faute de frappe couper un
     * compte de son canal — ou, si l'adresse fautive appartient à quelqu'un
     * d'autre, à lui offrir le compte. La demande reste donc ici tant qu'elle
     * n'est pas confirmée, et users.email continue de servir entre-temps.
     *
     * Le code n'est stocké que haché, comme les jetons de rafraîchissement et
     * les codes d'invitation.
     */
    public function up(): void
    {
        Schema::create('email_change_requests', function (Blueprint $table) {
            $table->uuid('user_id')->primary();
            $table->string('email', 191);
            $table->char('code_hash', 64);
            $table->unsignedTinyInteger('attempts')->default(0);
            $table->dateTime('expires_at', 6);
            $table->dateTime('created_at', 6)->useCurrent();

            // Pas d'unicité sur l'adresse : deux personnes peuvent viser la même
            // par erreur. C'est la confirmation qui tranche, et elle revérifie
            // l'unicité au moment d'écrire.
            $table->index('email');

            $table->foreign('user_id')->references('id')->on('users')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('email_change_requests');
    }
};
