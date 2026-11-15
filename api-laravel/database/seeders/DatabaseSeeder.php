<?php

namespace Database\Seeders;

use App\Models\User;
use Illuminate\Database\Console\Seeds\WithoutModelEvents;
use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    use WithoutModelEvents;

    /**
     * Seed the application's database.
     */
    public function run(): void
    {
        // Rôles et autorisations : rejouable après toute évolution de la matrice.
        $this->call(PermissionMatrixSeeder::class);

        // Grille commerciale : options de la plateforme et forfaits.
        $this->call(CatalogueSeeder::class);

        // Opérateur de la plateforme : seul rôle sans tenant_id.
        User::factory()->create([
            'phone' => '0639000000',
            'last_name' => 'Sirel',
            'first_name' => 'Ops',
            'email' => 'ops@karibu-dagoni.test',
        ]);
    }
}
