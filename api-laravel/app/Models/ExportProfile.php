<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

/**
 * Profil d'export de paie : format, encodage, séparateurs, mapping de colonnes.
 */
class ExportProfile extends Model
{
    use BelongsToTenant, HasUuids;

    public const FORMATS = ['csv', 'fixed_width', 'xlsx'];

    public const UPDATED_AT = null;

    protected $table = 'export_profiles';

    protected $fillable = [
        'tenant_id',
        'name',
        'format',
        'encoding',
        'separator',
        'decimal_separator',
        'decimal_places',
        'include_header',
        'column_mapping',
    ];

    protected function casts(): array
    {
        return [
            'decimal_places' => 'integer',
            'include_header' => 'boolean',
            'column_mapping' => 'array',
            'created_at' => 'datetime',
        ];
    }
}
