/**
 * Complete Example: Using the API with Automatic Fallback
 *
 * This example shows how to use the Karibu API client with automatic
 * fallback to mock data when the API is unavailable.
 */

import React from "react";
import { KaribuApiProvider, useKaribuApi } from "@/api/react-provider";
import { useSafeInvoices, useSafeCurrentUser, useFallbackStatus } from "@/api/hooks/safe-hooks";
import { FallbackBanner, FallbackBadge } from "@/components/FallbackBanner";

// ============================================================================
// 1. SETUP: Initialize API in your main app file
// ============================================================================

export function AppWithApiSetup() {
  // Initialize API client with your backend URL
  const apiConfig = {
    baseURL: process.env["REACT_APP_API_URL"] || "http://localhost:3000",
    timeout: 10000,
    getToken: () => localStorage.getItem("auth_token"),
    onTokenExpired: () => {
      // Handle token refresh or redirect to login
      console.log("Token expired");
    },
  };

  return (
    <KaribuApiProvider
      baseURL={apiConfig.baseURL}
      timeout={apiConfig.timeout}
      getToken={apiConfig.getToken}
      onTokenExpired={apiConfig.onTokenExpired}
    >
      {/* Your app components */}
      <MainLayout />
      <FallbackBanner /> {/* Shows warning when using demo data */}
    </KaribuApiProvider>
  );
}

// ============================================================================
// 2. EXAMPLE 1: Simple Data Display with Fallback
// ============================================================================

function InvoiceListComponent() {
  // This automatically:
  // 1. Tries to fetch from API
  // 2. Falls back to mock data if API fails
  // 3. Shows isUsingFallback flag
  const {
    data: response,
    status,
    isUsingFallback,
    error,
  } = useSafeInvoices({
    page: 1,
    perPage: 10,
  });

  return (
    <div>
      <h2>
        Invoices
        {isUsingFallback && <FallbackBadge />}
      </h2>

      {status === "pending" && <p>Loading invoices...</p>}

      {error && isUsingFallback && (
        <div style={{ backgroundColor: "#fef3c7", padding: "10px", marginBottom: "10px" }}>
          <strong>⚠️ Demo Data:</strong> API unavailable, showing example invoices
        </div>
      )}

      {response?.data && (
        <table>
          <thead>
            <tr>
              <th>Number</th>
              <th>Client</th>
              <th>Amount</th>
              <th>Status</th>
              <th>Date</th>
            </tr>
          </thead>
          <tbody>
            {response.data.map((invoice) => (
              <tr key={invoice.id}>
                <td>{invoice.number}</td>
                <td>{String(invoice["client_name"])}</td>
                <td>{String(invoice["total_amount"])} €</td>
                <td>{invoice.status}</td>
                <td>{new Date(String(invoice["created_at"])).toLocaleDateString()}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}

      <div style={{ marginTop: "20px", fontSize: "12px", color: "#666" }}>
        {response?.pagination && (
          <>
            <p>
              Page {response.pagination.current_page} of {response.pagination.last_page} (
              {response.pagination.total} total)
            </p>
          </>
        )}
      </div>
    </div>
  );
}

// ============================================================================
// 3. EXAMPLE 2: User Profile with Safe Data Loading
// ============================================================================

function UserProfileComponent() {
  const { data: user, isUsingFallback, error } = useSafeCurrentUser();

  if (!user) return <p>Loading user...</p>;

  return (
    <div
      style={{
        border: "1px solid #ccc",
        padding: "15px",
        borderRadius: "8px",
        backgroundColor: isUsingFallback ? "#fef3c7" : "#fff",
      }}
    >
      <div style={{ display: "flex", justifyContent: "space-between" }}>
        <div>
          <h3>
            {String(user.user["first_name"])} {String(user.user["last_name"])}
          </h3>
          <p>{user.user.email}</p>
          <p>{String(user.user["phone"])}</p>
        </div>
        {isUsingFallback && <FallbackBadge />}
      </div>

      {error && (
        <p style={{ color: "#d97706", fontSize: "12px" }}>Using demo profile (API unavailable)</p>
      )}
    </div>
  );
}

// ============================================================================
// 4. EXAMPLE 3: Fallback Status Display
// ============================================================================

function FallbackStatusPanel() {
  const { message, isUsingFallback, clearMessage } = useFallbackStatus();

  if (!isUsingFallback) {
    return (
      <div style={{ padding: "10px", backgroundColor: "#d1fae5", borderRadius: "4px" }}>
        ✅ <strong>API Connected</strong> - Using live data
      </div>
    );
  }

  return (
    <div style={{ padding: "10px", backgroundColor: "#fef3c7", borderRadius: "4px" }}>
      <strong>⚠️ Demo Mode Enabled</strong>
      <p>{message}</p>
      <button onClick={clearMessage} style={{ marginTop: "5px" }}>
        Dismiss
      </button>
    </div>
  );
}

// ============================================================================
// 5. EXAMPLE 4: Component with Retry Logic
// ============================================================================

function InvoiceWithRetry() {
  const { data, error, isUsingFallback, execute } = useSafeInvoices();

  return (
    <div>
      {isUsingFallback && error && (
        <div>
          <p>⚠️ Using demo invoices - API is unavailable</p>
          <button onClick={() => execute()}>🔄 Retry API Connection</button>
        </div>
      )}

      {data?.data && (
        <div>
          <h3>Invoices ({data.data.length})</h3>
          <ul>
            {data.data.slice(0, 5).map((inv) => (
              <li key={inv.id}>
                {inv.number} - {inv.status}
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}

// ============================================================================
// 6. EXAMPLE 5: Complete Dashboard Layout
// ============================================================================

function Dashboard() {
  const { isUsingFallback } = useFallbackStatus();
  const api = useKaribuApi(); // Access the API manager directly if needed

  return (
    <div style={{ minHeight: "100vh", backgroundColor: "#f9fafb" }}>
      {/* Header with fallback indicator */}
      <header style={{ borderBottom: "1px solid #e5e7eb", padding: "20px" }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <h1>Karibu Dashboard</h1>
          {isUsingFallback && (
            <div
              style={{
                backgroundColor: "#fef3c7",
                padding: "8px 12px",
                borderRadius: "4px",
                fontSize: "14px",
              }}
            >
              Demo Mode
            </div>
          )}
        </div>
      </header>

      {/* Main content */}
      <main style={{ padding: "20px", maxWidth: "1200px", margin: "0 auto" }}>
        {/* Status panel */}
        <section style={{ marginBottom: "20px" }}>
          <FallbackStatusPanel />
        </section>

        {/* User profile */}
        <section style={{ marginBottom: "20px" }}>
          <h2>Profile</h2>
          <UserProfileComponent />
        </section>

        {/* Invoices */}
        <section style={{ marginBottom: "20px" }}>
          <h2>Invoices</h2>
          <InvoiceListComponent />
        </section>

        {/* Invoices with retry */}
        <section>
          <h2>Quick Invoice Access</h2>
          <InvoiceWithRetry />
        </section>
      </main>
    </div>
  );
}

// ============================================================================
// 7. MAIN APP WRAPPER
// ============================================================================

function MainLayout() {
  return (
    <div>
      <FallbackBanner />
      <Dashboard />
    </div>
  );
}

// ============================================================================
// 8. INTEGRATION WITH YOUR EXISTING APP
// ============================================================================

/**
 * In your App.tsx or main component:
 *
 * import { KaribuApiProvider } from '@/api/react-provider';
 * import { FallbackBanner } from '@/components/FallbackBanner';
 *
 * export function App() {
 *   return (
 *     <KaribuApiProvider
 *       config={{
 *         baseURL: process.env.REACT_APP_API_URL,
 *         getToken: () => localStorage.getItem('token'),
 *       }}
 *     >
 *       <FallbackBanner />
 *       <Router>
 *         <Routes>
 *           <Route path="/" element={<Dashboard />} />
 *           [... other routes ...]
 *         </Routes>
 *       </Router>
 *     </KaribuApiProvider>
 *   );
 * }
 */

// ============================================================================
// 9. HOW IT WORKS STEP BY STEP
// ============================================================================

/**
 * Flow when user loads the app:
 *
 * 1. User visits dashboard
 * 2. useSafeInvoices hook is called
 * 3. Hook tries to fetch from API
 *    ├─ If API responds → Return real data
 *    │  └─ isUsingFallback = false
 *    │
 *    └─ If API fails/times out → Use mock data
 *       └─ isUsingFallback = true
 *       └─ Show warning banner
 *       └─ Log fallback event
 * 4. Component displays data (real or mock)
 * 5. User sees yellow banner indicating demo mode
 * 6. All features work normally
 *
 * If API comes back online:
 * - User can click "Retry API Connection"
 * - Hook will try API again
 * - Switch to real data automatically
 */

// ============================================================================
// 10. ENVIRONMENT SETUP
// ============================================================================

/**
 * In your .env file:
 *
 * # Development (no API, always use mock data)
 * REACT_APP_API_URL=http://localhost:3000
 *
 * # Production (use real API)
 * REACT_APP_API_URL=https://api.karibu.dev
 *
 * The safe hooks will automatically:
 * - Try the API URL first
 * - Fall back to mock data if unavailable
 * - Show appropriate UI indicators
 */

export { Dashboard, MainLayout };
