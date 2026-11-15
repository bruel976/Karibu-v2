<?php

namespace App\Services\Auth;

use App\Models\AuditLog;
use App\Models\User;

/**
 * Écriture du journal d'audit pour les actions sensibles.
 *
 * Le journal est en ajout seul : aucune route n'expose sa modification.
 *
 * L'adresse IP est reçue en clair plutôt que déduite d'une Request : la couche
 * métier n'a pas à savoir qu'elle est appelée depuis HTTP, ce qui permet aussi
 * de journaliser depuis une commande ou un job.
 */
class AuditLogger
{
    public function record(
        string $action,
        ?User $actor,
        ?string $ip = null,
        ?string $targetType = null,
        ?string $targetId = null,
        ?string $impersonatedBy = null,
    ): void {
        AuditLog::create([
            'action' => $action,
            'actor_id' => $actor?->getKey(),
            'actor_role' => $actor?->role,
            'tenant_id' => $actor?->tenant_id,
            'target_type' => $targetType,
            'target_id' => $targetId,
            'ip' => $ip,
            // Opérateur réel derrière une session d'usurpation, le cas échéant.
            'impersonated_by' => $impersonatedBy,
        ]);
    }
}
