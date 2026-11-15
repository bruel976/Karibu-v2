import { useContext, ReactNode } from "react";
import { createContext } from "react";
import { KaribuApiManager, createKaribuApi } from "./index";

// Create the context
const KaribuApiContext = createContext<KaribuApiManager | undefined>(undefined);

interface KaribuApiProviderProps {
  children: ReactNode;
  baseURL: string;
  timeout?: number;
  getToken?: () => string | null;
  onTokenExpired?: () => void;
}

/**
 * KaribuApiProvider - React Context Provider for the Karibu API client
 *
 * Usage:
 * ```tsx
 * <KaribuApiProvider
 *   baseURL="https://api.example.com/api"
 *   getToken={() => localStorage.getItem('access_token')}
 * >
 *   <App />
 * </KaribuApiProvider>
 * ```
 */
export function KaribuApiProvider({
  children,
  baseURL,
  timeout = 30000,
  getToken,
  onTokenExpired,
}: KaribuApiProviderProps) {
  const karibuApi = createKaribuApi({
    baseURL,
    timeout,
    getToken,
    onTokenExpired,
  });

  return <KaribuApiContext.Provider value={karibuApi}>{children}</KaribuApiContext.Provider>;
}

/**
 * Hook to use the Karibu API client
 *
 * Usage:
 * ```tsx
 * function MyComponent() {
 *   const karibuApi = useKaribuApi();
 *   const [user, setUser] = useState(null);
 *
 *   useEffect(() => {
 *     karibuApi.auth.getCurrentUser().then(setUser);
 *   }, [karibuApi]);
 *
 *   return <div>{user?.name}</div>;
 * }
 * ```
 */
export function useKaribuApi(): KaribuApiManager {
  const context = useContext(KaribuApiContext);

  if (!context) {
    throw new Error(
      "useKaribuApi must be used within KaribuApiProvider. " +
        "Make sure to wrap your component tree with <KaribuApiProvider>.",
    );
  }

  return context;
}

/**
 * Convenience hook for authentication
 *
 * Usage:
 * ```tsx
 * function LoginForm() {
 *   const { login, getCurrentUser } = useKaribuAuth();
 *
 *   const handleLogin = async (email, password) => {
 *     try {
 *       const result = await login({ email, password });
 *       console.log('Logged in as:', result.user.name);
 *     } catch (error) {
 *       console.error('Login failed:', error);
 *     }
 *   };
 * }
 * ```
 */
export function useKaribuAuth() {
  const karibuApi = useKaribuApi();
  return karibuApi.auth;
}

/**
 * Convenience hook for invoice management
 */
export function useKaribuInvoices() {
  const karibuApi = useKaribuApi();
  return karibuApi.invoices;
}

/**
 * Convenience hook for team management
 */
export function useKaribuTeam() {
  const karibuApi = useKaribuApi();
  return karibuApi.team;
}

/**
 * Convenience hook for payroll management
 */
export function useKaribuPayroll() {
  const karibuApi = useKaribuApi();
  return karibuApi.payroll;
}

/**
 * Convenience hook for tenant management
 */
export function useKaribuTenant() {
  const karibuApi = useKaribuApi();
  return karibuApi.tenants;
}

/**
 * Convenience hook for pointage/attendance
 */
export function useKaribuPointages() {
  const karibuApi = useKaribuApi();
  return karibuApi.pointages;
}

/**
 * Convenience hook for plan management
 */
export function useKaribuPlans() {
  const karibuApi = useKaribuApi();
  return karibuApi.plans;
}

/**
 * Convenience hook for webhook management
 */
export function useKaribuWebhooks() {
  const karibuApi = useKaribuApi();
  return karibuApi.webhooks;
}

/**
 * Convenience hook for report generation
 */
export function useKaribuReports() {
  const karibuApi = useKaribuApi();
  return karibuApi.reports;
}

/**
 * Convenience hook for admin operations
 */
export function useKaribuAdmin() {
  const karibuApi = useKaribuApi();
  return karibuApi.admin;
}
