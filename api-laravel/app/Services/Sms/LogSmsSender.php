<?php

namespace App\Services\Sms;

use App\Contracts\SmsSender;
use Illuminate\Support\Facades\Log;

/**
 * Implémentation de développement : le SMS est journalisé au lieu d'être envoyé.
 *
 * Le contenu du message est journalisé tel quel, code OTP compris : ce canal
 * n'est donc utilisable qu'en local. En production, lier une implémentation
 * opérateur dans AppServiceProvider.
 */
class LogSmsSender implements SmsSender
{
    public function send(string $phone, string $message): void
    {
        Log::info('SMS simulé', ['phone' => $phone, 'message' => $message]);
    }
}
