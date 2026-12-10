<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;
use Illuminate\Queue\SerializesModels;

/**
 * Avertissement envoyé à l'ANCIENNE adresse quand un changement est demandé.
 *
 * Elle reste le canal actif tant que la nouvelle n'est pas confirmée : c'est le
 * seul endroit où son titulaire peut apprendre qu'on tente de la remplacer, et
 * réagir si ce n'est pas lui.
 */
class EmailChangeAlert extends Mailable
{
    use Queueable, SerializesModels;

    public function __construct(
        public readonly string $newEmail,
        public readonly string $firstName,
    ) {}

    public function envelope(): Envelope
    {
        return new Envelope(subject: 'Demande de changement d\'adresse sur votre compte Karibu Dagoni');
    }

    public function content(): Content
    {
        return new Content(markdown: 'emails.alerte-changement-email');
    }
}
