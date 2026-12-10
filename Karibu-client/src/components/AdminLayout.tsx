import { Link, Navigate } from "@tanstack/react-router";
import { type ReactNode } from "react";
import {
  Badge,
  Bell,
  Banknote,
  Building2,
  CreditCard,
  HeartHandshake,
  LayoutDashboard,
  Lock,
  LogOut,
  Mail,
  MessageCircle,
  Package,
  Receipt,
  Search,
  ScrollText,
  Settings,
  ShieldCheck,
  Timer,
  UserCircle,
  Users,
  Webhook,
  type LucideIcon,
} from "lucide-react";
import { useAuth, type UserRole } from "@/lib/auth";
import { useIsFallbackMode } from "@/api/hooks/safe-hooks";
import { FallbackBadge } from "@/components/FallbackBanner";
import { ThemeToggle } from "@/components/ThemeToggle";

export const LOGO_URL = "/logo-removebg-preview.png";

const NAV = [
  {
    to: "/dashboard",
    icon: "dashboard",
    label: "Tableau de Bord",
    roles: ["super_admin", "tenant_admin"],
  },
  { to: "/entreprises", icon: "corporate_fare", label: "Entreprises", roles: ["super_admin"] },
  { to: "/utilisateurs", icon: "group", label: "Utilisateurs", roles: ["super_admin"] },
  { to: "/forfaits", icon: "inventory_2", label: "Forfaits", roles: ["super_admin"] },
  { to: "/abonnements", icon: "subscriptions", label: "Abonnements", roles: ["super_admin"] },
  {
    to: "/journal",
    icon: "scroll_text",
    label: "Journal d'audit",
    roles: ["super_admin"],
  },
  { to: "/plateforme", icon: "mail", label: "Serveur email", roles: ["super_admin"] },
  {
    to: "/equipe",
    icon: "admin_panel_settings",
    label: "Équipe de gestion",
    roles: ["tenant_admin"],
  },
  { to: "/employes", icon: "badge", label: "Employés", roles: ["tenant_admin"] },
  {
    to: "/beneficiaires",
    icon: "volunteer_activism",
    label: "Bénéficiaires",
    roles: ["tenant_admin"],
  },
  { to: "/pointages", icon: "timer", label: "Pointages", roles: ["tenant_admin"] },
  { to: "/paie", icon: "banknote", label: "Paie", roles: ["tenant_admin"] },
  { to: "/factures", icon: "receipt", label: "Factures", roles: ["tenant_admin"] },
  { to: "/webhooks", icon: "webhook", label: "Webhooks", roles: ["tenant_admin"] },
  {
    to: "/parametres",
    icon: "settings",
    label: "Paramètres",
    roles: ["super_admin", "tenant_admin"],
  },
] as const;

const NAV_ICONS: Record<(typeof NAV)[number]["icon"], LucideIcon> = {
  dashboard: LayoutDashboard,
  corporate_fare: Building2,
  group: Users,
  inventory_2: Package,
  subscriptions: CreditCard,
  admin_panel_settings: ShieldCheck,
  badge: Badge,
  volunteer_activism: HeartHandshake,
  timer: Timer,
  banknote: Banknote,
  scroll_text: ScrollText,
  receipt: Receipt,
  webhook: Webhook,
  settings: Settings,
  mail: Mail,
};

const ROLE_LABELS: Record<UserRole, string> = {
  super_admin: "Super administrateur",
  tenant_admin: "Administrateur",
  employee: "Employé",
};

export function AdminLayout({
  children,
  allowedRoles,
}: {
  children: ReactNode;
  allowedRoles?: readonly UserRole[] | undefined;
}) {
  const { user, isLoading, logout } = useAuth();
  const isFallback = useIsFallbackMode();
  const role = user?.role;
  const hasAccess = !!user && (!allowedRoles || allowedRoles.includes(user.role));
  const visibleNav = user
    ? NAV.filter((item) => (item.roles as readonly UserRole[]).includes(user.role))
    : [];

  return (
    <>
      <aside className="fixed left-4 top-1/2 z-50 flex max-h-[calc(100vh-2rem)] w-20 -translate-y-1/2 flex-col items-center rounded-3xl border border-glass bg-surface/65 py-md shadow-2xl backdrop-blur-xl">
        <nav className="mt-md flex max-h-[calc(100vh-2rem)] flex-col items-center gap-md overflow-y-auto">
          {visibleNav.map((item) => (
            <Link
              key={item.to}
              to={item.to}
              aria-label={item.label}
              title={item.label}
              activeProps={{
                className:
                  "flex h-11 w-11 items-center justify-center rounded-2xl bg-primary/20 text-primary shadow-[0_0_24px_var(--glow-primary-soft)]",
              }}
              inactiveProps={{
                className:
                  "flex h-11 w-11 items-center justify-center rounded-2xl text-on-surface-variant hover:bg-glass-hover-strong hover:text-on-surface",
              }}
            >
              {(() => {
                const Icon = NAV_ICONS[item.icon];
                return <Icon size={21} strokeWidth={1.8} />;
              })()}
            </Link>
          ))}
          {user && (
            <button
              aria-label="Déconnexion"
              className="flex h-11 w-11 items-center justify-center rounded-2xl bg-error/10 text-error hover:bg-error/20"
              onClick={logout}
              title="Déconnexion"
              type="button"
            >
              <LogOut size={21} strokeWidth={1.8} />
            </button>
          )}
        </nav>
      </aside>
      <div className="pl-28">
        <header className="fixed left-28 right-6 top-4 z-40 mx-auto flex h-14 max-w-container-max items-center gap-md rounded-full border border-glass bg-surface/65 px-md shadow-2xl backdrop-blur-xl">
          <Link to="/" aria-label="Accueil Karibu Dagoni" className="flex shrink-0 items-center">
            <img
              alt="Karibu Dagoni"
              className="h-9 w-auto max-w-[180px] rounded-xl object-contain"
              src={LOGO_URL}
            />
          </Link>
          <label className="hidden min-w-56 flex-1 items-center gap-xs rounded-full bg-glass-faint px-md py-sm text-on-surface-variant md:flex">
            <Search size={19} strokeWidth={1.8} />
            <input
              className="w-full border-0 bg-transparent p-0 text-label-md outline-none"
              placeholder="Rechercher..."
              aria-label="Recherche globale"
            />
            <kbd className="rounded bg-glass-strong px-xs py-[2px] text-[10px] text-outline">
              ⌘K
            </kbd>
          </label>
          <ThemeToggle className="hidden md:flex" />
          <button
            className="hidden rounded-full p-sm text-on-surface-variant hover:bg-glass-hover-strong md:block"
            type="button"
            aria-label="Notifications"
          >
            <Bell size={19} strokeWidth={1.8} />
          </button>
          <span className="hidden text-caption text-on-surface-variant lg:block">
            {new Date().toLocaleDateString("fr-FR", {
              day: "numeric",
              month: "long",
              year: "numeric",
            })}
          </span>
          {isFallback && <FallbackBadge />}
          <button
            aria-label={`Profil de ${user?.name ?? "l'utilisateur"}`}
            className="flex h-10 w-10 items-center justify-center rounded-full bg-primary/15 text-primary hover:bg-primary/25"
            title={user?.name ?? "Profil"}
            type="button"
          >
            <UserCircle size={21} strokeWidth={1.8} />
          </button>
        </header>
        <main className="relative min-h-screen bg-transparent pt-24">
          {isLoading ? (
            <div className="flex min-h-[calc(100vh-4rem)] items-center justify-center text-on-surface-variant">
              Vérification de la session...
            </div>
          ) : !user ? (
            <Navigate to="/connexion" replace />
          ) : hasAccess ? (
            children
          ) : (
            <div className="flex min-h-[calc(100vh-4rem)] items-center justify-center px-lg py-xl">
              <div className="max-w-lg rounded-xl bg-surface-container-lowest p-xl text-center shadow-md">
                <Lock className="size-12 text-error" />
                <h1 className="mt-md font-headline-lg text-headline-lg text-on-surface">
                  Accès non autorisé
                </h1>
                <p className="mt-xs font-body-lg text-body-lg text-on-surface-variant">
                  {ROLE_LABELS[role ?? "employee"]} ne peut pas accéder à cet espace.
                </p>
                <Link
                  className="mt-lg inline-flex rounded-full bg-primary px-lg py-sm font-label-md text-on-primary"
                  to={visibleNav[0]?.to ?? "/dashboard"}
                >
                  Retour à mon espace
                </Link>
              </div>
            </div>
          )}
        </main>
      </div>
      {user && (
        <button
          aria-label="Ouvrir le chatbot"
          className="fixed bottom-6 right-6 z-50 flex h-14 w-14 items-center justify-center rounded-full border border-glass-border-strong bg-glass text-primary shadow-2xl shadow-primary/20 backdrop-blur-xl hover:scale-105 hover:border-primary/50 hover:bg-primary/20"
          title="Chatbot Karibu Dagoni"
          type="button"
        >
          <MessageCircle size={24} strokeWidth={1.8} />
        </button>
      )}
    </>
  );
}
