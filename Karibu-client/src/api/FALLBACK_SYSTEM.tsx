/**
 * FALLBACK SYSTEM QUICK REFERENCE
 * ================================
 *
 * This file provides a quick reference for the fallback system.
 */

// ============================================================================
// TLDR: How to Use (Copy-Paste Ready)
// ============================================================================

/**
 * 1. Wrap your app with the API provider:
 */
import { KaribuApiProvider } from "@/api/react-provider";
import { FallbackBanner } from "@/components/FallbackBanner";

export function App() {
  return (
    <KaribuApiProvider
      baseURL={process.env["REACT_APP_API_URL"] || "http://localhost:3000"}
      getToken={() => localStorage.getItem("auth_token")}
    >
      <FallbackBanner /> {/* Shows yellow banner when using mock data */}
      {/* Your app components */}
    </KaribuApiProvider>
  );
}

// ============================================================================

/**
 * 2. In your components, use safe hooks instead of regular hooks:
 */
import { useSafeInvoices, useSafeCurrentUser } from "@/api/hooks/safe-hooks";

export function MyComponent() {
  // Regular hook (no fallback):
  // const { data, error, status } = useInvoices()

  // Safe hook (with automatic fallback):
  const { data, error, status, isUsingFallback } = useSafeInvoices();

  if (status === "pending") return <div>Loading...</div>;

  return (
    <div>
      {isUsingFallback && <p>📍 Using demo data</p>}
      <ul>
        {data?.data.map((item) => (
          <li key={item.id}>{item.number}</li>
        ))}
      </ul>
    </div>
  );
}

// ============================================================================

/**
 * 3. That's it! The system will:
 *
 * ✅ Try to fetch from API
 * ✅ Fall back to mock data if API fails
 * ✅ Show a yellow banner when using demo data
 * ✅ Let user retry the API connection
 * ✅ Work completely offline with mock data
 */

// ============================================================================
// ALL SAFE HOOKS AVAILABLE
// ============================================================================

export const SAFE_HOOKS = {
  // User & Auth
  useSafeCurrentUser: "Get current user profile",
  useSafePermissions: "Get user permissions",

  // Invoices
  useSafeInvoices: "List all invoices",
  useSafeInvoice: "Get single invoice (id)",
  useSafeInvoiceLines: "Get invoice line items",

  // Attendance
  useSafePointages: "List attendance records",
  useSafeMyPointages: "Get my attendance records",

  // Plans
  useSafePlans: "List subscription plans",

  // Team
  useSafeTeamMembers: "List team members",
  useSafeBeneficiaries: "List beneficiaries",
  useSafeInvitations: "List invitations",

  // Payroll
  useSafePayrollItems: "List payroll items",
  useSafePayrollPeriods: "List payroll periods",

  // Admin
  useSafeWebhooks: "List webhooks",
  useSafeReports: "List reports",
  useSafeTenantDashboard: "Get tenant dashboard",
  useSafeTenantSettings: "Get tenant settings",

  // Status
  useFallbackStatus: "Get fallback status message",
  useIsFallbackMode: "Check if in fallback mode",
};

// ============================================================================
// HOOK RETURN TYPE
// ============================================================================

export type SafeAsyncState<T> = {
  data: T | null; // The data (API or mock)
  status: "idle" | "pending" | "success" | "error";
  error: Error | null; // Error that triggered fallback
  isUsingFallback: boolean; // TRUE if using mock data
  execute: () => Promise<T | null>; // Retry function
};

// ============================================================================
// COMPARISON: Regular vs Safe Hooks
// ============================================================================

export const COMPARISON = {
  regular_hook: {
    code: `
      const { data, error, status } = useInvoices()
      
      if (error) {
        // API failed - blank screen or error message
        return <ErrorPage error={error} />
      }
      return <InvoiceTable data={data} />
    `,
    behavior: "Fails gracefully but shows no data",
  },

  safe_hook: {
    code: `
      const { data, error, isUsingFallback } = useSafeInvoices()
      
      return (
        <>
          {isUsingFallback && <p>Demo data</p>}
          <InvoiceTable data={data} />  {/* Always has data */}
        </>
      )
    `,
    behavior: "Always shows data (real or demo)",
  },
};

// ============================================================================
// CONFIGURATION & MONITORING
// ============================================================================

import { fallbackManager } from "@/api/utils/fallback";

// Listen to fallback events
fallbackManager.setOnFallback((notification) => {
  console.log(`Fallback triggered: ${notification.endpoint}`);
  // Send to analytics, show toast, etc.
});

// Check if currently in fallback mode
if (fallbackManager.isUsingFallback()) {
  console.log("Using demo data");
  console.log(fallbackManager.getFallbacks()); // Array of failed endpoints
}

// Disable console warnings (for production)
fallbackManager.setLogging(false);

// ============================================================================
// FILE STRUCTURE
// ============================================================================

export const FILES = {
  "src/api/mock/index.ts": "Mock data for all entities",
  "src/api/utils/fallback.ts": "FallbackManager class",
  "src/api/hooks/safe-hooks.ts": "All safe hooks (useSafe*)",
  "src/components/FallbackBanner.tsx": "UI components (Banner, Badge)",
  "src/api/FALLBACK_GUIDE.md": "Full documentation",
  "src/api/COMPLETE_EXAMPLE.tsx": "Complete working example",
};

// ============================================================================
// WHAT HAPPENS WHEN API FAILS?
// ============================================================================

export const FALLBACK_FLOW = `
User Action
    ↓
useSafeInvoices() Hook
    ↓
[Try API]
    ├─ Success (200) → Return data, isUsingFallback = false
    │
    └─ Fail (any error)
        ├─ Log fallback
        ├─ Trigger onFallback callback
        ├─ Return mock data
        └─ Set isUsingFallback = true
            ↓
        Show FallbackBanner with message
            ↓
        Component renders normally with mock data
            ↓
        User can click "Retry API" to try again
`;

// ============================================================================
// WHEN TO USE SAFE HOOKS
// ============================================================================

export const WHEN_TO_USE = {
  ALWAYS_USE_SAFE_HOOKS: [
    "✅ Loading important data (invoices, users, teams)",
    "✅ Components that need to work offline",
    "✅ Demo/dev environments without backend",
    "✅ Any feature that should survive API downtime",
  ],

  REGULAR_HOOKS_OK: [
    "⚠️  Actions/mutations (POST, PUT, DELETE)",
    "⚠️  Advanced filtering/search",
    "⚠️  Real-time data (WebSockets)",
    "⚠️  Special/custom API endpoints",
  ],
};

// ============================================================================
// EXAMPLE: Before & After
// ============================================================================

// BEFORE (no fallback) — hooks classiques, sans secours automatique :
// const { data, error, status } = useInvoices();
// if (status === "pending") return <Spinner />;
// if (error) return <ErrorPage error={error} />;
// if (!data) return null;
// return <Table data={data} />;

// Composants illustratifs uniquement destinés à l'exemple AFTER ci-dessous.
function DemoWarning() {
  return <p>📍 Données de démonstration</p>;
}

function Table({ data }: { data: unknown }) {
  return <pre>{JSON.stringify(data, null, 2)}</pre>;
}

// AFTER (with fallback):
function NewInvoiceList() {
  const { data, isUsingFallback } = useSafeInvoices();

  return (
    <>
      {isUsingFallback && <DemoWarning />}
      <Table data={data} /> {/* Always shows data */}
    </>
  );
}

// ============================================================================
// TROUBLESHOOTING
// ============================================================================

export const TROUBLESHOOTING = {
  problem: "Mock data not showing",
  solutions: [
    "1. Make sure you use useSafe* hooks, not use* hooks",
    "2. Check FallbackBanner is imported in your layout",
    "3. Check browser console for errors",
    "4. Make sure API URL is unreachable (test in Network tab)",
  ],

  problem_2: "Banner shows but data looks wrong",
  solutions_2: [
    "1. Check mock data in src/api/mock/index.ts",
    "2. Verify mockData types match your API types",
    "3. Check isUsingFallback flag is true",
    "4. Try clearing localStorage and refreshing",
  ],

  problem_3: "Need different mock data",
  solutions_3: [
    "1. Edit src/api/mock/index.ts",
    "2. Look for the entity type you need",
    "3. Modify the sample data",
    "4. Safe hooks will automatically use new data",
  ],
};

// ============================================================================
// KEY DIFFERENCES FROM PREVIOUS VERSION
// ============================================================================

export const NEW_FEATURES = {
  before: "API client worked, but failed if backend was unavailable",

  after: [
    "✅ Automatic fallback to mock data",
    "✅ Visible indicator when in demo mode",
    "✅ Retry button to reconnect to API",
    "✅ Fully functional offline",
    "✅ Perfect for demo/presentations",
    "✅ Tracks which endpoints failed",
  ],

  how_to_enable: "Use useSafe* hooks instead of use* hooks",

  setup_time: "2 minutes (add FallbackBanner to your layout)",
};

// ============================================================================
// QUICK CHECKLIST
// ============================================================================

export const SETUP_CHECKLIST = [
  "[ ] Wrap app with <KaribuApiProvider>",
  "[ ] Add <FallbackBanner /> to main layout",
  "[ ] Replace hooks: useInvoices → useSafeInvoices",
  "[ ] Test by disconnecting API (Network tab)",
  "[ ] Verify mock data shows up",
  "[ ] Verify banner appears",
  "[ ] Done! ✅",
];

// ============================================================================
// NEXT STEPS
// ============================================================================

export const NEXT_STEPS = [
  "1. Read FALLBACK_GUIDE.md for detailed documentation",
  "2. Look at COMPLETE_EXAMPLE.tsx for working code",
  "3. Replace your components to use safe hooks",
  "4. Test with API disconnected",
  "5. Deploy and enjoy offline-capable app!",
];
