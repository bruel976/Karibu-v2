{{--
    Gabarit du rapport de pointages.

    Le rapport de l'API Express était dessiné en coordonnées absolues avec
    pdfkit. Il est ici écrit en HTML : la mise en page se relit, les colonnes se
    déplacent sans recalculer d'abscisses, et dompdf gère les sauts de page et la
    répétition de l'en-tête du tableau — ce que la version en coordonnées faisait
    à la main.

    Les images de signature sont des data URL déjà en base : dompdf les rend sans
    accès réseau, ce qui est indispensable ici (aucun hôte distant n'est joignable
    depuis la génération).
--}}
<style>
    @page { margin: 18mm 12mm 16mm 12mm; }

    body { font-family: DejaVu Sans, sans-serif; font-size: 8pt; color: #1E293B; }

    .band { background: #6C3FA0; color: #FFFFFF; padding: 10px 12px; }
    .band h1 { font-size: 15pt; margin: 0 0 2px 0; }
    .band .sub { font-size: 8pt; color: #E0D4F5; }

    .meta { color: #94A3B8; font-size: 7pt; margin: 6px 0 10px 0; }

    h2 { font-size: 10pt; color: #6C3FA0; margin: 14px 0 5px 0; }

    table { width: 100%; border-collapse: collapse; }
    th { background: #6C3FA0; color: #FFFFFF; font-size: 7.5pt; text-align: left; padding: 4px 5px; }
    td { border-bottom: 1px solid #E2E8F0; padding: 4px 5px; vertical-align: middle; }
    tr.striped td { background: #F8FAFC; }

    .cards td { border: none; padding: 0 4px 0 0; }
    .card { background: #EDE5F5; padding: 8px; }
    .card .value { font-size: 14pt; font-weight: bold; }
    .card .label { font-size: 7pt; color: #475569; }

    .status-completed { color: #16A34A; }
    .status-anomaly { color: #DC2626; }
    .status-in_progress { color: #D97706; }

    .signature { height: 22px; }
    .empty { color: #94A3B8; }

    .footer { color: #94A3B8; font-size: 6.5pt; margin-top: 12px; }
</style>

<div class="band">
    <h1>{{ $tenant['name'] }}</h1>
    <div class="sub">Rapport de pointages — du {{ $period['start'] }} au {{ $period['end'] }}</div>
    @if ($tenant['code'] !== null)
        <div class="sub">Tenant {{ $tenant['code'] }}</div>
    @endif
</div>

<div class="meta">Édité le {{ $generatedAt }}</div>

@if ($options['include_statistics'])
    <table class="cards">
        <tr>
            @foreach ([
                ['value' => $stats['pointages'], 'label' => 'pointages'],
                ['value' => $stats['total_hours'], 'label' => 'heures pointées'],
                ['value' => $stats['late'], 'label' => 'arrivées en retard'],
                ['value' => $stats['anomalies'], 'label' => 'anomalies'],
            ] as $card)
                <td width="25%">
                    <div class="card">
                        <div class="value">{{ $card['value'] }}</div>
                        <div class="label">{{ $card['label'] }}</div>
                    </div>
                </td>
            @endforeach
        </tr>
    </table>

    @if ($stats['open'] > 0)
        <div class="meta">
            {{ $stats['open'] }} mission(s) sans départ pointé : leur durée n'entre pas dans le total.
        </div>
    @endif

    @if ($perEmployee !== [])
        <h2>Par employé</h2>
        <table>
            <thead>
                <tr><th>Employé</th><th>Pointages</th><th>Heures</th></tr>
            </thead>
            <tbody>
                @foreach ($perEmployee as $line)
                    <tr class="{{ $loop->even ? 'striped' : '' }}">
                        <td>{{ $line['employee_name'] !== '' ? $line['employee_name'] : '—' }}</td>
                        <td>{{ $line['pointages'] }}</td>
                        <td>{{ $line['hours'] }}</td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    @endif
@endif

<h2>Détail des pointages</h2>

@if ($rows === [])
    <p class="empty">Aucun pointage sur la période.</p>
@else
    <table>
        <thead>
            <tr>
                <th>Date</th>
                <th>Employé</th>
                <th>Bénéficiaire</th>
                <th>Arrivée</th>
                <th>Départ</th>
                <th>Durée</th>
                <th>Statut</th>
                @if ($options['include_signatures'])
                    <th>Sig. arrivée</th>
                    <th>Sig. départ</th>
                @endif
            </tr>
        </thead>
        <tbody>
            @foreach ($rows as $row)
                <tr class="{{ $loop->even ? 'striped' : '' }}">
                    <td>{{ $row['date'] }}</td>
                    <td>{{ $row['employee_name'] }}</td>
                    <td>{{ $row['beneficiary_name'] ?? '—' }}</td>
                    <td>{{ $row['arrival_time'] ?? '—' }}</td>
                    <td>{{ $row['departure_time'] ?? '—' }}</td>
                    <td>{{ $row['duration'] ?? '—' }}</td>
                    <td class="status-{{ $row['status'] }}">{{ $row['status_label'] }}</td>
                    @if ($options['include_signatures'])
                        <td>
                            @if ($row['arrival_signature'] !== null)
                                <img class="signature" src="{{ $row['arrival_signature'] }}" alt="">
                            @else
                                <span class="empty">—</span>
                            @endif
                        </td>
                        <td>
                            @if ($row['departure_signature'] !== null)
                                <img class="signature" src="{{ $row['departure_signature'] }}" alt="">
                            @else
                                <span class="empty">—</span>
                            @endif
                        </td>
                    @endif
                </tr>
            @endforeach
        </tbody>
    </table>
@endif

<div class="footer">
    Document généré par Karibu Dagoni. Les signatures reproduites sont celles
    recueillies sur le terrain au moment du pointage.
</div>
