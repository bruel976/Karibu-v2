<?php

namespace App\Contracts;

/**
 * Envoi de SMS. L'implémentation par défaut écrit dans les logs ; brancher un
 * opérateur mahorais consiste à lier une autre implémentation dans
 * AppServiceProvider.
 */
interface SmsSender
{
    public function send(string $phone, string $message): void;
}
