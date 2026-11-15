<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/**
 * Réglages de la plateforme. Une seule ligne, de clé PlatformSetting::KEY.
 *
 * Les deux secrets sont chiffrés par le cast : ils ne sont donc lisibles que
 * par une application détenant APP_KEY, et ne peuvent plus servir de critère
 * de requête — ce qui n'a aucun intérêt pour un mot de passe.
 */
class PlatformSetting extends Model
{
    public const KEY = 'platform';

    public const OTP_MODES = ['stub', 'twilio', 'email'];

    protected $table = 'platform_settings';

    protected $primaryKey = 'key';

    protected $keyType = 'string';

    public $incrementing = false;

    protected $fillable = [
        'key',
        'otp_mode',
        'smtp_host',
        'smtp_port',
        'smtp_secure',
        'smtp_user',
        'smtp_password',
        'smtp_from',
        'twilio_sid',
        'twilio_auth_token',
        'twilio_from',
        'contact_email',
        'contact_phone',
        'contact_location',
    ];

    protected function casts(): array
    {
        return [
            'smtp_port' => 'integer',
            'smtp_secure' => 'boolean',
            'smtp_password' => 'encrypted',
            'twilio_auth_token' => 'encrypted',
        ];
    }
}
