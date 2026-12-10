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
 * Gabarit Markdown : le HTML aux couleurs de la marque est généré avec une
 * version texte brut automatique, qui préserve la délivrabilité du code.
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
        return new Content(markdown: 'emails.code-otp');
    }
}
