<?php

namespace Database\Factories;

use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;
use Illuminate\Support\Facades\Hash;

/**
 * @extends Factory<User>
 */
class UserFactory extends Factory
{
    /**
     * The current password being used by the factory.
     */
    protected static ?string $password;

    /**
     * Define the model's default state.
     *
     * Par défaut un super_admin : c'est le seul rôle autorisé à ne pas avoir de
     * tenant_id (contrainte chk_tenant_required).
     *
     * @return array<string, mixed>
     */
    public function definition(): array
    {
        return [
            'phone' => fake()->unique()->numerify('0639######'),
            'role' => 'super_admin',
            'tenant_id' => null,
            'status' => 'active',
            'last_name' => fake()->lastName(),
            'first_name' => fake()->firstName(),
            'email' => fake()->unique()->safeEmail(),
            'password_hash' => static::$password ??= Hash::make('password'),
            'password_reset_required' => false,
        ];
    }

    /**
     * Utilisateur rattaché à un tenant.
     */
    public function forTenant(string $tenantId, string $role = 'employee'): static
    {
        return $this->state(fn (array $attributes) => [
            'tenant_id' => $tenantId,
            'role' => $role,
        ]);
    }

    /**
     * Employé de terrain d'un tenant, avec ses paramètres de paie.
     */
    public function employee(string $tenantId): static
    {
        return $this->forTenant($tenantId, 'employee')->state(fn (array $attributes) => [
            'payroll_number' => fake()->unique()->numerify('MAT###'),
            'payroll_contract_type' => 'CDI',
            'payroll_quota_minutes' => 9100,
            'payroll_quota_period' => 'monthly',
        ]);
    }

    /**
     * Utilisateur invité qui n'a pas encore finalisé son onboarding.
     */
    public function invitation(): static
    {
        return $this->state(fn (array $attributes) => [
            'status' => 'invited',
            'password_hash' => null,
            'password_reset_required' => true,
        ]);
    }
}
