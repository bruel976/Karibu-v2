# Karibu API Client - Integration Guide

## 📋 Overview

This guide explains how to integrate and use the Karibu API client in your application.

## 🎯 Quick Setup

### 1. Initialize API in your main application file

**src/main.tsx** (or **src/main.ts**)

```tsx
import React from "react";
import ReactDOM from "react-dom/client";
import App from "./App";
import { KaribuApiProvider } from "@/api/react-provider";
import { getConfigForEnvironment } from "@/api/config";

// Get configuration for current environment
const config = getConfigForEnvironment();

// Render app with API provider
ReactDOM.createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    <KaribuApiProvider {...config}>
      <App />
    </KaribuApiProvider>
  </React.StrictMode>,
);
```

### 2. Use API in components

**src/components/Dashboard.tsx**

```tsx
import { useCurrentUser, useInvoices } from "@/api/hooks";

export function Dashboard() {
  const { data: user, status: userStatus } = useCurrentUser();
  const { data: invoices, status: invoicesStatus } = useInvoices();

  if (userStatus === "pending" || invoicesStatus === "pending") {
    return <div>Loading...</div>;
  }

  return (
    <div>
      <h1>Welcome, {user?.name}!</h1>
      <p>You have {invoices?.data.length} invoices</p>
    </div>
  );
}
```

## 📁 Project Structure

```
src/
├── api/                           # Karibu API Client
│   ├── index.ts                   # Main entry point, exports KaribuApiManager
│   ├── config.ts                  # Configuration management
│   ├── setup.ts                   # Application setup helpers
│   ├── hooks.ts                   # React hooks
│   ├── react-provider.tsx         # React Context Provider
│   ├── USAGE_EXAMPLE.ts           # Comprehensive usage examples
│   ├── types/
│   │   └── index.ts               # All TypeScript type definitions
│   ├── services/
│   │   ├── auth.service.ts        # Authentication
│   │   ├── gdpr.service.ts        # GDPR operations
│   │   ├── plan.service.ts        # Plans management
│   │   ├── pointage.service.ts    # Attendance tracking
│   │   ├── invoice.service.ts     # Invoicing
│   │   ├── tenant.service.ts      # Tenant management
│   │   ├── payroll.service.ts     # Payroll operations
│   │   ├── team.service.ts        # Team/users management
│   │   ├── webhook.service.ts     # Webhooks
│   │   ├── report.service.ts      # Reports
│   │   └── admin.service.ts       # Admin operations
│   ├── utils/
│   │   └── client.ts              # HTTP client (ApiClient)
│   └── README.md                  # API documentation
│
├── components/
│   ├── auth/
│   │   ├── LoginForm.tsx
│   │   └── LogoutButton.tsx
│   ├── invoices/
│   │   ├── InvoiceList.tsx
│   │   └── InvoiceDetail.tsx
│   ├── payroll/
│   │   ├── PayrollDashboard.tsx
│   │   └── PayrollItems.tsx
│   └── ...
│
├── hooks/
│   └── useAuth.ts                 # Custom auth hook (if needed)
│
├── App.tsx                        # Root component
└── main.tsx                       # Application entry point
```

## 🔐 Authentication Flow

### Login

```tsx
import { useKaribuAuth } from "@/api/react-provider";
import { useState } from "react";

export function LoginForm() {
  const auth = useKaribuAuth();
  const [error, setError] = useState<string | null>(null);

  async function handleLogin(email: string, password: string) {
    try {
      const result = await auth.login({ email, password });

      // Store tokens securely
      localStorage.setItem("access_token", result.access_token);
      localStorage.setItem("refresh_token", result.refresh_token);

      // Redirect to dashboard
      window.location.href = "/dashboard";
    } catch (error) {
      setError((error as any)?.message || "Login failed");
    }
  }

  return (
    <form
      onSubmit={(e) => {
        e.preventDefault();
        const formData = new FormData(e.currentTarget);
        handleLogin(formData.get("email") as string, formData.get("password") as string);
      }}
    >
      <input name="email" type="email" placeholder="Email" required />
      <input name="password" type="password" placeholder="Password" required />
      {error && <div className="error">{error}</div>}
      <button type="submit">Login</button>
    </form>
  );
}
```

### Protected Routes

```tsx
import { useCurrentUser } from "@/api/hooks";
import { Navigate } from "react-router-dom";

export function ProtectedRoute({ children }: { children: React.ReactNode }) {
  const { data: user, status } = useCurrentUser();

  if (status === "pending") return <div>Loading...</div>;
  if (status === "error" || !user) return <Navigate to="/login" />;

  return <>{children}</>;
}
```

## 📊 Common Patterns

### Loading Data

```tsx
import { useInvoices } from "@/api/hooks";
import { useState } from "react";

export function InvoiceList() {
  const [page, setPage] = useState(1);
  const { data: response, status, error } = useInvoices({ page, per_page: 20 });

  if (status === "pending") return <div>Loading...</div>;
  if (status === "error") return <div>Error: {error?.message}</div>;
  if (!response?.data.length) return <div>No invoices found</div>;

  return (
    <div>
      {response.data.map((invoice) => (
        <div key={invoice.id}>
          <h3>{invoice.number}</h3>
          <p>Amount: ${invoice.amount / 100}</p>
          <p>Status: {invoice.status}</p>
        </div>
      ))}

      <div className="pagination">
        <button onClick={() => setPage((p) => Math.max(1, p - 1))} disabled={page === 1}>
          Previous
        </button>
        <span>
          Page {page} of {response.pagination.last_page}
        </span>
        <button
          onClick={() => setPage((p) => p + 1)}
          disabled={page === response.pagination.last_page}
        >
          Next
        </button>
      </div>
    </div>
  );
}
```

### Form Submission

```tsx
import { useKaribuTeam } from "@/api/react-provider";
import { useState } from "react";

export function AddTeamMemberForm() {
  const team = useKaribuTeam();
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setLoading(true);
    setError(null);

    const formData = new FormData(e.currentTarget);

    try {
      await team.addTeamMember({
        email: formData.get("email") as string,
        name: formData.get("name") as string,
      });

      alert("Team member added successfully!");
      e.currentTarget.reset();
    } catch (error) {
      setError((error as any)?.message || "Failed to add team member");
    } finally {
      setLoading(false);
    }
  }

  return (
    <form onSubmit={handleSubmit}>
      <input name="name" type="text" placeholder="Name" required />
      <input name="email" type="email" placeholder="Email" required />
      {error && <div className="error">{error}</div>}
      <button type="submit" disabled={loading}>
        {loading ? "Adding..." : "Add Member"}
      </button>
    </form>
  );
}
```

### File Upload

```tsx
import { useKaribuTenant } from "@/api/react-provider";
import { useState } from "react";

export function LogoUpload() {
  const tenant = useKaribuTenant();
  const [loading, setLoading] = useState(false);
  const [preview, setPreview] = useState<string | null>(null);

  async function handleFileChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;

    // Preview
    const reader = new FileReader();
    reader.onload = (event) => {
      setPreview(event.target?.result as string);
    };
    reader.readAsDataURL(file);

    // Upload
    setLoading(true);
    try {
      await tenant.uploadTenantLogo(file);
      alert("Logo uploaded successfully!");
    } catch (error) {
      alert("Failed to upload logo: " + (error as any)?.message);
    } finally {
      setLoading(false);
    }
  }

  return (
    <div>
      {preview && <img src={preview} alt="Logo preview" style={{ maxWidth: "200px" }} />}
      <input type="file" accept="image/*" onChange={handleFileChange} disabled={loading} />
    </div>
  );
}
```

## 🚨 Error Handling

```tsx
import { ApiErrorHandler } from "@/api/setup";

async function loadData() {
  try {
    const data = await karibuApi.invoices.listInvoices();
    setData(data);
  } catch (error) {
    if (ApiErrorHandler.isAuthError(error)) {
      // Session expired - redirect to login
      localStorage.removeItem("access_token");
      localStorage.removeItem("refresh_token");
      window.location.href = "/login";
    } else if (ApiErrorHandler.isValidationError(error)) {
      // Show validation errors
      showValidationError((error as any)?.details);
    } else if (ApiErrorHandler.isServerError(error)) {
      // Show server error
      showErrorNotification("Server error. Please try again later.");
    } else {
      // Generic error
      const message = ApiErrorHandler.getUserMessage(error);
      showErrorNotification(message);
    }
  }
}
```

## 🔄 Token Refresh

The API client automatically handles 401 responses by calling `onTokenExpired`. Implement automatic token refresh:

```typescript
// In config.ts
export const prodConfig = {
  baseURL: process.env.REACT_APP_API_URL,
  getToken: () => localStorage.getItem("access_token"),
  onTokenExpired: async () => {
    const refreshToken = localStorage.getItem("refresh_token");
    if (!refreshToken) {
      window.location.href = "/login";
      return;
    }

    try {
      const karibuApi = getKaribuApi();
      const result = await karibuApi!.auth.refresh({
        refresh_token: refreshToken,
      });

      localStorage.setItem("access_token", result.access_token);
      localStorage.setItem("refresh_token", result.refresh_token);

      // Retry the original request
    } catch {
      localStorage.removeItem("access_token");
      localStorage.removeItem("refresh_token");
      window.location.href = "/login";
    }
  },
};
```

## 🧪 Testing

### Mocking API in tests

```tsx
import { vi } from "vitest";
import { render, screen } from "@testing-library/react";
import { Dashboard } from "./Dashboard";

vi.mock("@/api/hooks", () => ({
  useCurrentUser: () => ({
    data: { id: "1", name: "Test User", email: "test@example.com" },
    status: "success",
    error: null,
  }),
  useInvoices: () => ({
    data: {
      data: [{ id: "1", number: "INV-001", amount: 1000, status: "paid" }],
      pagination: { current_page: 1, per_page: 10, total: 1, last_page: 1 },
    },
    status: "success",
    error: null,
  }),
}));

it("displays user name and invoice count", () => {
  render(<Dashboard />);
  expect(screen.getByText(/Welcome, Test User/)).toBeTruthy();
  expect(screen.getByText(/1 invoices/)).toBeTruthy();
});
```

## 📚 Resources

- [Full API Documentation](./README.md)
- [Usage Examples](./USAGE_EXAMPLE.ts)
- [Type Definitions](./types/index.ts)
- [React Hooks](./hooks.ts)

## 🆘 Troubleshooting

### "useKaribuApi must be used within KaribuApiProvider"

Make sure your component is wrapped with `<KaribuApiProvider>` at a parent level.

### "Token expired" loops

Check that `onTokenExpired` is properly implemented and token refresh is working.

### CORS errors

Ensure your API backend allows requests from your frontend domain.

### Blank page on load

Check browser console for errors. Make sure environment variables are set correctly.
