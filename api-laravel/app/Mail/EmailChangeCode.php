<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;
use Illuminate\Queue\SerializesModels;

/**
 * Code de confirmation, envoyé à la NOUVELLE adresse et à elle seule.
 *
 * C'est tout l'objet du cycle : seul quelqu'un qui relève cette boîte peut
 * rendre l'adresse effective.
 */
class EmailChangeCode extends Mailable
{
    use Queueable, SerializesModels;

    public function __construct(
        public readonly string $code,
        public readonly int $validityMinutes,
        public readonly string $firstName,
    ) {}

    public function envelope(): Envelope
    {
        return new Envelope(subject: 'Confirmez votre nouvelle adresse Karibu Dagoni');
    }

    public function content(): Content
    {
        return new Content(markdown: 'emails.code-changement-email');
    }
}
