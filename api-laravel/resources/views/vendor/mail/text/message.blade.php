<x-mail::layout>
    {{-- Header --}}
    <x-slot:header>
        <x-mail::header :url="config('app.url')">
            Karibu Dagoni
        </x-mail::header>
    </x-slot:header>

    {{-- Body --}}
    {{ $slot }}

    {{-- Subcopy --}}
    @isset($subcopy)
        <x-slot:subcopy>
            <x-mail::subcopy>
                {{ $subcopy }}
            </x-mail::subcopy>
        </x-slot:subcopy>
    @endisset

    {{-- Footer --}}
    <x-slot:footer>
        <x-mail::footer>
Karibu Dagoni — Gestion de l'aide à domicile à Mayotte
© {{ date('Y') }} Karibu Dagoni. Tous droits réservés.
        </x-mail::footer>
    </x-slot:footer>
</x-mail::layout>
