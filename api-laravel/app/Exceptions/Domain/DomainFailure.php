<?php

namespace App\Exceptions\Domain;

use RuntimeException;

/**
 * Refus émis par la couche métier.
 *
 * La couche métier ne connaît pas HTTP : elle exprime un refus par une
 * exception portant un code stable et un message destiné à l'utilisateur.
 * C'est ApiExceptionRenderer, dans la couche présentation, qui lui donne son
 * statut et sa forme JSON.
 */
abstract class DomainFailure extends RuntimeException
{
    /**
     * @param  array<string, mixed>  $details
     */
    public function __construct(
        public readonly string $errorCode,
        string $message,
        public readonly array $details = [],
    ) {
        parent::__construct($message);
    }

    /**
     * Statut HTTP correspondant à la nature du refus.
     */
    abstract public function status(): int;
}
