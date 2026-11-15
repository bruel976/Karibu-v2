<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Bascule des bases déjà migrées avec une adresse e-mail facultative.
     *
     * L'e-mail est devenu le canal principal des codes à usage unique : sans
     * adresse, un compte n'a plus de connexion de secours, et sans unicité la
     * connexion par adresse serait ambiguë.
     *
     * Les comptes sans adresse, ou en doublon, en reçoivent une dans le domaine
     * .invalid, réservé par la RFC 2606 et donc garanti non routable. Le service
     * d'OTP les reconnaît et bascule sur le SMS : une adresse de remplacement ne
     * doit pas faire croire à un envoi qui n'arrivera jamais.
     *
     * Sur une installation neuve, create_users_table pose déjà la bonne colonne
     * et cette migration ne fait rien.
     */
    private const DOMAINE_REMPLACEMENT = 'karibu-dagoni.invalid';

    public function up(): void
    {
        if (! $this->emailIsOptional()) {
            return;
        }

        $this->fillMissingEmails();
        $this->deduplicateEmails();

        Schema::table('users', function (Blueprint $table) {
            $table->string('email', 191)->nullable(false)->change();
            $table->unique('email');
        });
    }

    /**
     * Aucun retour en arrière : une adresse facultative est un état hérité, et
     * le rollback de create_users_table supprime la table de toute façon.
     */
    public function down(): void
    {
        //
    }

    private function emailIsOptional(): bool
    {
        $column = DB::selectOne(
            'SELECT IS_NULLABLE AS nullable
               FROM information_schema.columns
              WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?',
            ['users', 'email'],
        );

        return $column !== null && strtoupper((string) $column->nullable) === 'YES';
    }

    /**
     * Le téléphone est unique : l'adresse qu'on en dérive l'est donc aussi.
     */
    private function fillMissingEmails(): void
    {
        DB::table('users')
            ->where(fn ($q) => $q->whereNull('email')->orWhere('email', ''))
            ->update(['email' => DB::raw(
                "concat('sans-adresse-', phone, '@".self::DOMAINE_REMPLACEMENT."')"
            )]);
    }

    /**
     * En cas de doublon, la ligne la plus ancienne garde l'adresse ; les
     * suivantes basculent sur une adresse de remplacement.
     */
    private function deduplicateEmails(): void
    {
        $doublons = DB::table('users')
            ->select('email')
            ->groupBy('email')
            ->havingRaw('count(*) > 1')
            ->pluck('email');

        foreach ($doublons as $email) {
            DB::table('users')
                ->where('email', $email)
                ->orderBy('created_at')
                ->orderBy('id')
                ->get(['id', 'phone'])
                ->skip(1)
                ->each(fn ($line) => DB::table('users')
                    ->where('id', $line->id)
                    ->update(['email' => "sans-adresse-{$line->phone}@".self::DOMAINE_REMPLACEMENT]));
        }
    }
};
