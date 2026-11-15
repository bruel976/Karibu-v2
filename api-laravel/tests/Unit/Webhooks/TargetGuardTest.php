<?php

namespace Tests\Unit\Webhooks;

use App\Exceptions\Domain\WebhookTargetRefused;
use App\Services\Webhooks\TargetGuard;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

/**
 * Garde-fou SSRF. Ces cas ne visent pas le réseau : ils vérifient la
 * classification des adresses et la forme des URL, plage par plage.
 *
 * L'environnement de test tolère http et la boucle locale ; les cas de
 * production forcent l'environnement pour vérifier que la dérogation disparaît.
 */
class TargetGuardTest extends TestCase
{
    private TargetGuard $guard;

    protected function setUp(): void
    {
        parent::setUp();

        $this->guard = new TargetGuard;
    }

    /**
     * @return list<array{string}>
     */
    public static function forbiddenAddresses(): array
    {
        return [
            ['169.254.169.254'],        // métadonnées cloud
            ['10.1.2.3'],              // privé
            ['172.16.0.1'],
            ['172.31.255.255'],
            ['192.168.1.1'],
            ['100.64.0.1'],            // CGNAT
            ['0.0.0.0'],
            ['224.0.0.1'],             // multicast
            ['255.255.255.255'],
            ['fc00::1'],               // locales uniques
            ['fe80::1'],               // lien-local
            ['ff02::1'],               // multicast
            ['::'],                    // non spécifiée
            ['::ffff:169.254.169.254'], // IPv4 mappée : le filtrage v4 s'applique
            ['64:ff9b::a00:1'],        // NAT64 encapsulant 10.0.0.1
            ['2002:c0a8:101::1'],      // 6to4
        ];
    }

    #[DataProvider('forbiddenAddresses')]
    public function test_les_adresses_internes_sont_refusees(string $address): void
    {
        $this->assertSame(TargetGuard::FORBIDDEN, $this->guard->classify($address));
    }

    public function test_la_boucle_locale_est_distinguee_du_reste(): void
    {
        $this->assertSame(TargetGuard::LOOPBACK, $this->guard->classify('127.0.0.1'));
        $this->assertSame(TargetGuard::LOOPBACK, $this->guard->classify('127.1.2.3'));
        $this->assertSame(TargetGuard::LOOPBACK, $this->guard->classify('::1'));
        // Une IPv4 mappée sur la boucle locale reste de la boucle locale.
        $this->assertSame(TargetGuard::LOOPBACK, $this->guard->classify('::ffff:127.0.0.1'));
    }

    public function test_les_adresses_publiques_sont_acceptees(): void
    {
        $this->assertSame(TargetGuard::PUBLIC_ADDRESS, $this->guard->classify('91.121.1.1'));
        $this->assertSame(TargetGuard::PUBLIC_ADDRESS, $this->guard->classify('2a01:e0a::1'));
    }

    public function test_une_adresse_illisible_est_refusee(): void
    {
        $this->assertSame(TargetGuard::FORBIDDEN, $this->guard->classify('pas-une-adresse'));
        $this->assertSame(TargetGuard::FORBIDDEN, $this->guard->classify(''));
    }

    public function test_le_schema_https_est_impose_en_production(): void
    {
        $this->app->detectEnvironment(fn () => 'production');

        $this->expectException(WebhookTargetRefused::class);
        $this->guard->assertUrlShape('http://exemple.yt/hooks');
    }

    public function test_http_n_est_tolere_que_si_la_configuration_l_autorise(): void
    {
        config(['api.webhooks.allow_http' => false]);

        try {
            $this->guard->assertUrlShape('http://127.0.0.1:9000/hooks');
            $this->fail('http devrait être refusé sans autorisation explicite');
        } catch (WebhookTargetRefused $refused) {
            $this->assertSame('WEBHOOK_URL_NOT_HTTPS', $refused->errorCode);
        }

        config(['api.webhooks.allow_http' => true]);

        $this->assertSame(
            'http://127.0.0.1:9000/hooks',
            $this->guard->assertUrlShape('http://127.0.0.1:9000/hooks'),
        );
    }

    public function test_la_configuration_ne_peut_pas_autoriser_http_en_production(): void
    {
        // Le drapeau ne resserre que : aucune valeur ne rend http acceptable
        // en production.
        config(['api.webhooks.allow_http' => true]);
        $this->app->detectEnvironment(fn () => 'production');

        $this->expectException(WebhookTargetRefused::class);
        $this->guard->assertUrlShape('http://exemple.yt/hooks');
    }

    public function test_les_identifiants_dans_l_url_sont_refuses(): void
    {
        $this->expectExceptionMessage("ne doit pas contenir d'identifiants");
        $this->guard->assertUrlShape('https://user:secret@exemple.yt/hooks');
    }

    public function test_un_fragment_est_refuse(): void
    {
        $this->expectExceptionMessage('ne doit pas contenir de fragment');
        $this->guard->assertUrlShape('https://exemple.yt/hooks#ancre');
    }

    public function test_une_url_sans_hote_est_refusee(): void
    {
        $this->expectException(WebhookTargetRefused::class);
        $this->guard->assertUrlShape('https:///hooks');
    }

    public function test_un_litteral_interne_est_refuse_meme_hors_production(): void
    {
        // La dérogation de développement porte sur la boucle locale seule : le
        // service de métadonnées du cloud reste inatteignable partout.
        try {
            $this->guard->assertSafe('https://169.254.169.254/latest/meta-data/');
            $this->fail('une cible de métadonnées cloud aurait dû être refusée');
        } catch (WebhookTargetRefused $refused) {
            $this->assertSame('WEBHOOK_URL_INTERNAL', $refused->errorCode);
            $this->assertFalse($refused->isTransient());
        }
    }

    public function test_la_boucle_locale_est_refusee_en_production(): void
    {
        $this->app->detectEnvironment(fn () => 'production');

        $this->expectException(WebhookTargetRefused::class);
        $this->guard->assertSafe('https://127.0.0.1/hooks');
    }

    public function test_un_nom_introuvable_est_refuse_et_reprenable(): void
    {
        try {
            $this->guard->assertSafe('https://nom-qui-nexiste-pas.karibu-dagoni-invalide/hooks');
            $this->fail("un nom d'hôte introuvable aurait dû être refusé");
        } catch (WebhookTargetRefused $refused) {
            $this->assertSame('WEBHOOK_URL_UNRESOLVED', $refused->errorCode);
            // Un incident DNS peut être passager : la livraison est reprise.
            $this->assertTrue($refused->isTransient());
        }
    }
}
