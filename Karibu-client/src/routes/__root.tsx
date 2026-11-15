import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import {
  Outlet,
  Link,
  createRootRouteWithContext,
  useRouter,
  HeadContent,
  Scripts,
} from "@tanstack/react-router";
import { useEffect, type ReactNode } from "react";

import appCss from "../styles.css?url";
import { reportLovableError } from "../lib/lovable-error-reporting";
import { AuthProvider } from "../lib/auth";
import { ThemeProvider } from "../lib/theme";
import { themeInitScript } from "../lib/theme-script";
import { KaribuApiProvider } from "@/api/react-provider";
import { FallbackBanner } from "@/components/FallbackBanner";
import { AnimatedGridBackground } from "@/components/AnimatedGridBackground";
import { getConfigForEnvironment } from "@/api/config";

function NotFoundComponent() {
  return (
    <div className="relative flex min-h-screen items-center justify-center bg-background px-4">
      {/* Opaque bg-background hides the global grid layer: local instance. */}
      <AnimatedGridBackground className="absolute inset-0 h-full w-full" />
      <div className="relative z-10 max-w-md text-center">
        <h1 className="text-7xl font-bold text-foreground">404</h1>
        <h2 className="mt-4 text-xl font-semibold text-foreground">Page not found</h2>
        <p className="mt-2 text-sm text-muted-foreground">
          The page you're looking for doesn't exist or has been moved.
        </p>
        <div className="mt-6">
          <Link
            to="/"
            className="inline-flex items-center justify-center rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground transition-colors hover:bg-primary/90"
          >
            Go home
          </Link>
        </div>
      </div>
    </div>
  );
}

function ErrorComponent({ error, reset }: { error: Error; reset: () => void }) {
  console.error(error);
  const router = useRouter();
  useEffect(() => {
    reportLovableError(error, { boundary: "tanstack_root_error_component" });
  }, [error]);

  return (
    <div className="relative flex min-h-screen items-center justify-center bg-background px-4">
      {/* Opaque bg-background hides the global grid layer: local instance. */}
      <AnimatedGridBackground className="absolute inset-0 h-full w-full" />
      <div className="relative z-10 max-w-md text-center">
        <h1 className="text-xl font-semibold tracking-tight text-foreground">
          This page didn't load
        </h1>
        <p className="mt-2 text-sm text-muted-foreground">
          Something went wrong on our end. You can try refreshing or head back home.
        </p>
        <div className="mt-6 flex flex-wrap justify-center gap-2">
          <button
            onClick={() => {
              router.invalidate();
              reset();
            }}
            className="inline-flex items-center justify-center rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground transition-colors hover:bg-primary/90"
          >
            Try again
          </button>
          <a
            href="/"
            className="inline-flex items-center justify-center rounded-md border border-input bg-background px-4 py-2 text-sm font-medium text-foreground transition-colors hover:bg-accent"
          >
            Go home
          </a>
        </div>
      </div>
    </div>
  );
}

export const Route = createRootRouteWithContext<{ queryClient: QueryClient }>()({
  head: () => ({
    meta: [
      { charSet: "utf-8" },
      { name: "viewport", content: "width=device-width, initial-scale=1" },
      { title: "Karibu Dagoni — Gestion de l'aide à domicile à Mayotte" },
      {
        name: "description",
        content:
          "Karibu Dagoni coordonne les équipes d'aide à domicile à Mayotte : pointages, bénéficiaires, forfaits et entreprises dans une seule plateforme.",
      },
      { property: "og:site_name", content: "Karibu Dagoni" },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
    links: [
      { rel: "stylesheet", href: appCss },
      { rel: "icon", href: "/logo-removebg-preview.png", type: "image/png" },
      { rel: "preconnect", href: "https://fonts.googleapis.com" },
      { rel: "preconnect", href: "https://fonts.gstatic.com", crossOrigin: "anonymous" },
      {
        rel: "stylesheet",
        href: "https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap",
      },
    ],
  }),

  shellComponent: RootShell,
  component: RootComponent,
  notFoundComponent: NotFoundComponent,
  errorComponent: ErrorComponent,
});

function RootShell({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <head>
        {/* Resolve the theme (stored choice or OS preference) before the first
            paint so the app never flashes in the wrong color scheme. */}
        <script dangerouslySetInnerHTML={{ __html: themeInitScript }} />
        <HeadContent />
      </head>
      <body>
        {children}
        <Scripts />
      </body>
    </html>
  );
}

function RootComponent() {
  const { queryClient } = Route.useRouteContext();
  const apiConfig = getConfigForEnvironment();

  return (
    <QueryClientProvider client={queryClient}>
      <KaribuApiProvider
        baseURL={apiConfig.baseURL}
        timeout={apiConfig.timeout}
        getToken={apiConfig.getToken}
        onTokenExpired={apiConfig.onTokenExpired}
      >
        <ThemeProvider>
          <AuthProvider>
            {/* Global animated grid layer: fixed behind every page's content,
                above the body glow blobs, never intercepting pointer events. */}
            <AnimatedGridBackground />
            <FallbackBanner />
            <Outlet />
          </AuthProvider>
        </ThemeProvider>
      </KaribuApiProvider>
    </QueryClientProvider>
  );
}
