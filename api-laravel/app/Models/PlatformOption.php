<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

/**
 * Option activable de la plateforme (api_access, etc.).
 */
class PlatformOption extends Model
{
    use HasUuids;

    protected $table = 'platform_options';

    public $timestamps = false;

    protected $fillable = ['slug', 'name', 'description', 'is_active'];

    protected function casts(): array
    {
        return [
            'is_active' => 'boolean',
        ];
    }
}
