<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;
use Illuminate\Queue\SerializesModels;

/**
 * Code de connexion à usage unique.
 *
 * Message en texte brut volontairement : un code de connexion doit arriver,
 * pas impressionner. Le texte seul traverse les filtres anti-spam sans
 * difficulté et n'introduit pas de gabarit à maintenir.
 */
class OtpCode extends Mailable
{
    use Queueable, SerializesModels;

    public function __construct(
        public readonly string $code,
        public readonly int $validityMinutes,
        public readonly string $firstName,
    ) {}

    public function envelope(): Envelope
    {
        return new Envelope(subject: "Votre code de connexion Karibu Dagoni : {$this->code}");
    }

    public function content(): Content
    {
        return new Content(text: 'emails.code-otp');
    }
}
