import { createFileRoute, Link } from "@tanstack/react-router";
import { useRef } from "react";
import {
  ArrowDown,
  ArrowRight,
  ArrowUpRight,
  ChartColumn,
  History,
  Home as HomeIcon,
  Lock,
  Quote,
  Users,
} from "lucide-react";
import { LOGO_URL } from "@/components/AdminLayout";
import { AnimatedGridBackground } from "@/components/AnimatedGridBackground";
import { ThemeToggle } from "@/components/ThemeToggle";
import { useSafePublicPlans } from "@/api/hooks/safe-hooks";

export const Route = createFileRoute("/")({
  component: Home,
  head: () => ({
    meta: [
      { title: "Karibu Dagoni | Aide à domicile à Mayotte" },
      {
        name: "description",
        content:
          "Karibu Dagoni simplifie la gestion de l'aide à domicile à Mayotte : suivi des heures, équipes et portail famille.",
      },
      { property: "og:title", content: "Karibu Dagoni | Aide à domicile à Mayotte" },
      {
        property: "og:description",
        content:
          "Karibu Dagoni simplifie la gestion de l'aide à domicile à Mayotte : suivi des heures, équipes et portail famille.",
      },
      { property: "og:url", content: "/" },
    ],
    links: [{ rel: "canonical", href: "/" }],
  }),
});

/**
 * Grille publique des forfaits, servie par l'API (sans authentification) et
 * repliée sur les forfaits de démonstration si l'API est injoignable.
 */
function PublicPlansSection() {
  const { data: plans } = useSafePublicPlans();
  const entries =
    (plans as
      | Array<{ id: string; name: string; monthly_price: string; description?: string | null }>
      | undefined) ?? [];

  if (entries.length === 0) return null;

  return (
    <section className="w-full bg-surface py-xl lg:py-32">
      <div className="mx-auto max-w-container-max px-sm lg:px-lg">
        <div className="mx-auto mb-xl max-w-2xl text-center">
          <p className="mb-xs text-label-md uppercase tracking-[0.14em] text-primary">
            Nos forfaits
          </p>
          <h2 className="font-display-lg text-display-lg text-on-background">
            Une offre pour chaque structure
          </h2>
          <p className="mt-sm font-body-lg text-body-lg text-on-surface-variant">
            Des tarifs clairs, sans engagement, adaptés à la taille de votre équipe à Mayotte.
          </p>
        </div>
        <div className="grid grid-cols-1 gap-md md:grid-cols-2 lg:grid-cols-4">
          {entries.map((plan) => {
            const price = Number(plan.monthly_price);
            const isCustom = !Number.isFinite(price) || price === 0;
            return (
              <div
                className="flex flex-col rounded-2xl border border-outline-variant/20 bg-surface-container-lowest p-md shadow-lg"
                key={plan.id}
              >
                <h3 className="font-headline-md text-headline-md text-on-surface">{plan.name}</h3>
                <p className="mt-xs font-display-lg text-display-lg text-primary">
                  {isCustom ? "Sur devis" : `${price.toLocaleString("fr-FR")} €`}
                  {!isCustom && (
                    <span className="ml-xs font-body-sm text-body-sm text-on-surface-variant">
                      / mois
                    </span>
                  )}
                </p>
                <p className="mt-sm min-h-[3rem] font-body-md text-body-md text-on-surface-variant">
                  {plan.description ?? "Forfait Karibu Dagoni."}
                </p>
                <Link
                  className="mt-auto inline-flex items-center justify-center rounded-full border border-primary/40 px-md py-sm text-label-md text-primary transition-colors hover:bg-primary hover:text-on-primary"
                  to="/connexion"
                >
                  {isCustom ? "Nous contacter" : "Démarrer"}
                </Link>
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}

function Home() {
  const heroRef = useRef<HTMLElement>(null);

  return (
    <>
      <header className="fixed top-0 z-50 w-full border-b border-glass bg-background/60 backdrop-blur-xl">
        <div className="mx-auto flex h-20 w-full max-w-container-max items-center justify-between px-md lg:px-xl">
          <div className="flex items-center gap-base">
            <img
              alt="Karibu Dagoni Logo"
              className="h-9 w-auto rounded-xl object-contain"
              src={LOGO_URL}
            />
            <span className="text-sm font-semibold tracking-[0.18em] text-foreground">
              KARIBU DAGONI
            </span>
          </div>
          <nav className="hidden items-center gap-xl md:flex">
            <a aria-current="page" className="text-sm text-foreground transition-colors" href="#">
              Accueil
            </a>
            <a
              className="text-sm text-foreground/60 transition-colors hover:text-foreground"
              href="#"
            >
              Services
            </a>
            <a
              className="text-sm text-foreground/60 transition-colors hover:text-foreground"
              href="#"
            >
              Contact
            </a>
          </nav>
          <div className="flex items-center gap-sm">
            <ThemeToggle className="size-9" />
            <Link
              className="rounded-full border border-glass-border-strong bg-glass px-md py-xs text-sm font-medium text-foreground transition-colors hover:bg-glass-hover-strong"
              to="/connexion"
            >
              Connexion
            </Link>
          </div>
        </div>
      </header>

      <main className="w-full pt-20">
        <div className="flex flex-col w-full overflow-hidden">
          {/* Hero Section */}
          <section
            ref={heroRef}
            className="relative flex min-h-[calc(100vh-5rem)] w-full overflow-hidden bg-background"
          >
            <div className="hero-aurora pointer-events-none absolute inset-0" />
            <AnimatedGridBackground
              containerRef={heroRef}
              className="absolute inset-0 z-0 h-full w-full opacity-80"
            />
            <div className="hero-fine-grid pointer-events-none absolute inset-0 opacity-60 [mask-image:linear-gradient(to_bottom,transparent,black_20%,black_80%,transparent)]" />
            <div className="pointer-events-none absolute left-[13%] top-[34%] h-32 w-32 rounded-full bg-secondary/20 blur-[90px]" />
            <div className="pointer-events-none absolute right-[12%] top-[24%] h-48 w-48 rounded-full bg-primary/20 blur-[110px]" />
            <div className="relative z-10 mx-auto flex min-h-[calc(100vh-5rem)] w-full max-w-container-max flex-col items-center justify-center px-md pb-24 pt-24 text-center lg:px-xl">
              <div className="flex w-full max-w-none flex-col items-center animate-[hero-rise_900ms_ease-out_both]">
                <div className="mb-md inline-flex items-center gap-xs rounded-full border border-glass bg-glass px-sm py-xs text-[11px] font-medium uppercase tracking-[0.2em] text-foreground/65 backdrop-blur-md">
                  <span className="h-1.5 w-1.5 rounded-full bg-secondary shadow-[0_0_12px_var(--color-secondary)]" />
                  Le temps, autrement
                </div>
                <h1 className="w-full max-w-full whitespace-nowrap text-[clamp(1.1rem,6.5vw,6rem)] font-semibold leading-[0.98] tracking-[-0.055em] text-foreground">
                  <span className="block">Le temps c’est</span>
                  <span className="block bg-gradient-to-r from-foreground via-foreground to-foreground/45 bg-clip-text text-transparent">
                    de l’argent.
                  </span>
                </h1>
                <p className="mx-auto mt-lg max-w-lg text-base leading-7 text-foreground/60 sm:text-lg">
                  La plateforme qui donne du rythme à votre aide à domicile. Coordonnez vos équipes,
                  suivez l'essentiel et gardez le lien avec ceux qui comptent.
                </p>
                <div className="mt-xl flex flex-wrap items-center justify-center gap-md">
                  <Link
                    className="group inline-flex items-center gap-sm rounded-full bg-foreground px-lg py-sm text-sm font-semibold text-background shadow-[0_0_34px_var(--glow-cta)] transition-transform hover:-translate-y-0.5"
                    to="/connexion"
                  >
                    Découvrir Karibu Dagoni
                    <ArrowUpRight className="size-[18px] transition-transform group-hover:translate-x-1" />
                  </Link>
                  <span className="text-xs uppercase tracking-[0.16em] text-foreground/40">
                    Gestion • Coordination • Sérénité
                  </span>
                </div>
              </div>
              <div className="absolute inset-x-md bottom-6 flex items-center justify-between border-t border-glass pt-md text-[11px] uppercase tracking-[0.18em] text-foreground/40 lg:inset-x-xl lg:bottom-8">
                <span>Mayotte · 976</span>
                <span className="hidden sm:inline-flex items-center gap-xs">
                  <span className="h-px w-8 bg-foreground/30" />
                  Faites place au mouvement
                </span>
                <span className="inline-flex items-center gap-1">
                  Scroll pour explorer <ArrowDown className="size-5" />
                </span>
              </div>
            </div>
          </section>

          {/* Value Proposition / Features Section */}
          <section className="w-full bg-surface py-xl lg:py-32 relative">
            <div className="max-w-container-max mx-auto px-sm lg:px-lg">
              <div className="text-center max-w-2xl mx-auto mb-xl lg:mb-32">
                <h2 className="font-headline-lg text-headline-lg text-on-background mb-sm">
                  Une plateforme pensée pour les{" "}
                  <span className="text-secondary">acteurs du soin</span>
                </h2>
                <p className="font-body-lg text-body-lg text-on-surface-variant">
                  Nous avons conçu Karibu Dagoni pour répondre aux défis spécifiques de l'aide à
                  domicile à Mayotte, en combinant technologie moderne et respect des pratiques
                  locales.
                </p>
              </div>
              {/* Feature Bento Grid */}
              <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-md">
                {/* Feature 1: Time Tracking (Large) */}
                <div className="lg:col-span-2 bg-surface-container-lowest rounded-2xl p-lg shadow-md hover:shadow-xl transition-shadow relative overflow-hidden group flex flex-col justify-between">
                  <div className="absolute top-0 right-0 w-64 h-64 bg-primary-fixed opacity-50 rounded-bl-full -z-10 transition-transform group-hover:scale-110 duration-500"></div>
                  <div className="flex flex-col gap-sm relative z-10 max-w-md mb-xl">
                    <div className="w-12 h-12 rounded-lg bg-primary-container flex items-center justify-center mb-sm">
                      <History className="size-5 text-on-primary-container" />
                    </div>
                    <h3 className="font-headline-md text-headline-md text-on-background">
                      Suivi d'heures précis &amp; sans friction
                    </h3>
                    <p className="font-body-md text-body-md text-on-surface-variant">
                      Fini les feuilles volantes. Les intervenants pointent leurs interventions
                      directement depuis leur smartphone, avec géolocalisation optionnelle pour
                      garantir la fiabilité des données.
                    </p>
                  </div>
                  {/* Mockup visual */}
                  <div className="relative w-full h-48 bg-surface-container rounded-t-xl overflow-hidden mt-auto shadow-inner translate-y-4 group-hover:translate-y-0 transition-transform duration-300">
                    <div className="absolute inset-0 p-sm grid grid-rows-3 gap-xs">
                      <div className="bg-surface rounded-lg p-sm flex justify-between items-center shadow-sm">
                        <div className="flex items-center gap-sm">
                          <div className="w-8 h-8 rounded-full bg-secondary-fixed flex items-center justify-center font-label-md text-label-md text-on-secondary-fixed">
                            M
                          </div>
                          <span className="font-label-md text-label-md text-on-surface">
                            Matinée - Toilette
                          </span>
                        </div>
                        <span className="font-body-md text-body-md text-secondary font-bold tabular-nums">
                          02:30
                        </span>
                      </div>
                      <div className="bg-surface rounded-lg p-sm flex justify-between items-center shadow-sm">
                        <div className="flex items-center gap-sm">
                          <div className="w-8 h-8 rounded-full bg-tertiary-fixed flex items-center justify-center font-label-md text-label-md text-on-tertiary-fixed">
                            R
                          </div>
                          <span className="font-label-md text-label-md text-on-surface">
                            Repas &amp; Aide
                          </span>
                        </div>
                        <span className="font-body-md text-body-md text-on-surface tabular-nums">
                          01:15
                        </span>
                      </div>
                    </div>
                  </div>
                </div>
                {/* Feature 2: Team Management */}
                <div className="bg-surface-container-low rounded-2xl p-lg shadow-sm hover:shadow-md transition-shadow flex flex-col gap-sm">
                  <div className="w-12 h-12 rounded-lg bg-secondary-container flex items-center justify-center mb-sm">
                    <Users className="size-5 text-on-secondary-container" />
                  </div>
                  <h3 className="font-headline-md text-headline-md text-on-surface">
                    Gestion d'équipe simplifiée
                  </h3>
                  <p className="font-body-md text-body-md text-on-surface-variant flex-grow">
                    Coordonnez vos plannings, gérez les remplacements d'urgence et communiquez
                    instantanément avec vos intervenants sur le terrain.
                  </p>
                  <div className="mt-md p-md bg-surface rounded-xl shadow-sm border border-outline-variant/30 relative">
                    <div className="flex justify-between items-center mb-xs">
                      <span className="font-label-md text-label-md text-on-surface">
                        Disponibilité équipe
                      </span>
                      <span className="font-label-md text-label-md text-secondary">85%</span>
                    </div>
                    <div className="w-full h-2 bg-surface-container-highest rounded-full overflow-hidden">
                      <div className="h-full bg-secondary w-[85%] rounded-full"></div>
                    </div>
                  </div>
                </div>
                {/* Feature 3: Beneficiary Portal */}
                <div className="bg-inverse-surface rounded-2xl p-lg shadow-xl text-inverse-on-surface flex flex-col gap-sm relative overflow-hidden">
                  {/* Subtle texture overlay */}
                  <svg
                    className="absolute inset-0 w-full h-full opacity-10 pointer-events-none"
                    preserveAspectRatio="none"
                    viewBox="0 0 100 100"
                  >
                    <pattern height="10%" id="noise" patternUnits="userSpaceOnUse" width="10%">
                      <rect fill="currentColor" height="100%" width="100%"></rect>
                      <circle
                        cx="5%"
                        cy="5%"
                        fill="transparent"
                        r="2%"
                        stroke="var(--color-inverse-primary)"
                      ></circle>
                    </pattern>
                    <rect fill="url(#noise)" height="100%" width="100%"></rect>
                  </svg>
                  <div className="w-12 h-12 rounded-lg bg-inverse-primary flex items-center justify-center mb-sm relative z-10">
                    <HomeIcon className="size-5 text-inverse-surface" />
                  </div>
                  <h3 className="font-headline-md text-headline-md text-inverse-on-surface relative z-10">
                    Portail Famille Transparent
                  </h3>
                  <p className="font-body-md text-body-md text-surface-dim relative z-10">
                    Offrez une visibilité totale aux proches aidants. Consulter le planning, les
                    rapports d'intervention et les factures depuis un espace sécurisé.
                  </p>
                  <a
                    className="mt-auto inline-flex items-center gap-xs font-label-md text-label-md text-inverse-primary hover:text-primary-fixed-dim transition-colors relative z-10 pt-md"
                    href="#"
                  >
                    Voir la démo du portail
                    <ArrowRight className="size-4" />
                  </a>
                </div>
                {/* Feature 4: Analytics */}
                <div className="lg:col-span-2 bg-surface-container-highest rounded-2xl p-0 shadow-sm overflow-hidden flex flex-col md:flex-row">
                  <div className="p-lg md:w-1/2 flex flex-col justify-center">
                    <div className="w-12 h-12 rounded-lg bg-tertiary-container flex items-center justify-center mb-sm">
                      <ChartColumn className="size-5 text-on-tertiary-container" />
                    </div>
                    <h3 className="font-headline-md text-headline-md text-on-surface mb-xs">
                      Indicateurs &amp; Facturation
                    </h3>
                    <p className="font-body-md text-body-md text-on-surface-variant">
                      Générez automatiquement vos rapports d'activité et exportez les données vers
                      vos logiciels comptables. Prenez des décisions basées sur des données réelles.
                    </p>
                  </div>
                  <div className="md:w-1/2 bg-surface p-md flex items-center justify-center border-l border-outline-variant/20">
                    {/* Abstract Chart SVG */}
                    <svg
                      className="w-full max-w-[240px] h-auto drop-shadow-md"
                      viewBox="0 0 200 120"
                    >
                      {/* Grid lines */}
                      <line
                        stroke="var(--color-surface-container)"
                        strokeWidth="1"
                        x1="10"
                        x2="190"
                        y1="20"
                        y2="20"
                      ></line>
                      <line
                        stroke="var(--color-surface-container)"
                        strokeWidth="1"
                        x1="10"
                        x2="190"
                        y1="50"
                        y2="50"
                      ></line>
                      <line
                        stroke="var(--color-surface-container)"
                        strokeWidth="1"
                        x1="10"
                        x2="190"
                        y1="80"
                        y2="80"
                      ></line>
                      <line
                        stroke="var(--color-surface-container)"
                        strokeWidth="1"
                        x1="10"
                        x2="190"
                        y1="110"
                        y2="110"
                      ></line>
                      {/* Bar 1 */}
                      <rect
                        fill="var(--color-primary-fixed-dim)"
                        height="50"
                        rx="4"
                        width="20"
                        x="30"
                        y="60"
                      ></rect>
                      {/* Bar 2 */}
                      <rect
                        fill="var(--color-secondary-fixed-dim)"
                        height="80"
                        rx="4"
                        width="20"
                        x="70"
                        y="30"
                      ></rect>
                      {/* Bar 3 */}
                      <rect
                        fill="var(--color-primary)"
                        height="65"
                        rx="4"
                        width="20"
                        x="110"
                        y="45"
                      ></rect>
                      {/* Bar 4 */}
                      <rect
                        fill="var(--color-tertiary-container)"
                        height="90"
                        rx="4"
                        width="20"
                        x="150"
                        y="20"
                      ></rect>
                    </svg>
                  </div>
                </div>
              </div>
            </div>
          </section>

          <PublicPlansSection />

          {/* Split Panel CTA & Testimonial */}
          <section className="w-full bg-surface-container-low py-xl lg:py-32">
            <div className="max-w-container-max mx-auto px-sm lg:px-lg">
              <div className="bg-surface-container-lowest rounded-3xl overflow-hidden shadow-2xl flex flex-col lg:flex-row">
                {/* Left: Image & Testimonial */}
                <div className="lg:w-5/12 relative h-80 lg:h-auto">
                  <img
                    className="absolute inset-0 w-full h-full object-cover"
                    alt="Portrait d'une responsable de structure d'aide à domicile à Mayotte"
                    src="https://lh3.googleusercontent.com/aida-public/AB6AXuDBlxr4jgXuXoZNYgZTBdiTmOuxvzjkKxlRcVm_waUJEnkOuXWgBFVpZ4Krh7GVFZuLDcmt1y4VxpCea1UZ2q5LAk2ovltvhPq0kYlXtSiTrcR7FEo8OZVoUPmJu2uk8rirnhUxMsEkZqmhIZvzmxUL5yyTSP0cIh04jt7qC30Tk44ebqAINaCZY5RT-LOzE3deypECTBvf45tqZ_txlCL_WZQtY2oBQ0bGMnTUTSqcd97UQYkJH1Xc"
                  />
                  <div className="absolute inset-0 bg-gradient-to-t from-inverse-surface/90 via-inverse-surface/40 to-transparent"></div>
                  <div className="absolute bottom-0 left-0 w-full p-lg">
                    <Quote className="size-12 text-secondary-fixed mb-sm block opacity-80" />
                    <p className="font-body-lg text-body-lg text-inverse-on-surface mb-sm italic">
                      "Karibu Dagoni a transformé notre gestion quotidienne. Nos intervenants
                      perdent moins de temps sur l'administratif et se concentrent sur l'essentiel :
                      le lien humain."
                    </p>
                    <div>
                      <p className="font-label-md text-label-md text-inverse-primary">Aminata D.</p>
                      <p className="font-caption text-caption text-surface-dim">
                        Directrice d'agence d'aide à domicile
                      </p>
                    </div>
                  </div>
                </div>
                {/* Right: Action Area */}
                <div className="lg:w-7/12 p-xl lg:p-24 flex flex-col justify-center bg-primary">
                  <h2 className="font-display-lg text-display-lg text-on-primary mb-md">
                    Prêt à moderniser votre structure ?
                  </h2>
                  <p className="font-body-lg text-body-lg text-on-primary/80 mb-xl max-w-lg">
                    Demandez une démonstration personnalisée et découvrez comment Karibu Dagoni peut
                    s'adapter aux besoins spécifiques de votre équipe.
                  </p>
                  <form className="flex flex-col sm:flex-row gap-sm w-full max-w-md">
                    <input
                      className="flex-grow px-md py-sm rounded-lg bg-surface text-on-surface font-body-md focus:outline-none focus:ring-2 focus:ring-secondary transition-all"
                      placeholder="Votre adresse email professionnelle"
                      type="email"
                    />
                    <button
                      className="px-lg py-sm bg-secondary hover:bg-secondary-container text-on-secondary hover:text-on-secondary-container font-label-md text-label-md rounded-lg shadow-md transition-colors whitespace-nowrap"
                      type="button"
                    >
                      Demander une démo
                    </button>
                  </form>
                  <div className="mt-lg flex items-center gap-sm text-on-primary/75 font-caption text-caption">
                    <Lock className="size-4" />
                    Données hébergées en France, certifié HDS.
                  </div>
                </div>
              </div>
            </div>
          </section>
        </div>
      </main>
      <footer className="w-full bg-surface-container py-xl">
        <div className="max-w-container-max mx-auto px-sm text-center text-on-surface-variant font-caption text-caption">
          © 2024 Karibu Dagoni. Tous droits réservés.
        </div>
      </footer>
    </>
  );
}
