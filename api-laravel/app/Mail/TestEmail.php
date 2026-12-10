<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;
use Illuminate\Queue\SerializesModels;

/**
 * Message de vérification du compte d'envoi, déclenché depuis les réglages de
 * la plateforme. Il rappelle l'expéditeur configuré : c'est précisément ce
 * qu'on cherche à constater.
 */
class TestEmail extends Mailable
{
    use Queueable, SerializesModels;

    public function __construct(public readonly string $sender) {}

    public function envelope(): Envelope
    {
        return new Envelope(subject: 'Test de configuration e-mail — Karibu Dagoni');
    }

    public function content(): Content
    {
        return new Content(markdown: 'emails.test');
    }
}
