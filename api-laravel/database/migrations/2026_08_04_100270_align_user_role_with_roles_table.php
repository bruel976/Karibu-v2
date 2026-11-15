<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Bascule des bases déjà migrées avec l'ancien enum à quatre rôles.
     *
     * La matrice des autorisations ne connaît que super_admin, tenant_admin et
     * employee : les tenant_manager existants deviennent tenant_admin, puis la
     * colonne devient une clé étrangère vers roles.
     *
     * Sur une installation neuve, create_users_table crée déjà la bonne colonne
     * et cette migration ne fait rien.
     */
    public function up(): void
    {
        if (! $this->roleIsEnum()) {
            return;
        }

        DB::table('users')->where('role', 'tenant_manager')->update(['role' => 'tenant_admin']);

        DB::statement('ALTER TABLE users MODIFY role VARCHAR(30) NOT NULL');

        Schema::table('users', function (Blueprint $table) {
            $table->foreign('role')->references('id')->on('roles')->restrictOnDelete();
        });
    }

    /**
     * Aucun retour en arrière : l'enum à quatre rôles est un état hérité, et le
     * rollback de create_users_table supprime la table de toute façon.
     */
    public function down(): void
    {
        //
    }

    private function roleIsEnum(): bool
    {
        $column = DB::selectOne(
            'SELECT COLUMN_TYPE AS type
               FROM information_schema.columns
              WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?',
            ['users', 'role'],
        );

        return $column !== null && str_starts_with(strtolower((string) $column->type), 'enum');
    }
};
