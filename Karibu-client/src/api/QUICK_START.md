# Karibu API Client - Quick Start Guide

## 🎯 In 5 Minutes

### Step 1: Initialize in your app

```tsx
// src/main.tsx
import { KaribuApiProvider } from "@/api/react-provider";
import { getConfigForEnvironment } from "@/api/config";

const config = getConfigForEnvironment();

ReactDOM.render(
  <KaribuApiProvider {...config}>
    <App />
  </KaribuApiProvider>,
  document.getElementById("root"),
);
```

### Step 2: Use in any component

```tsx
import { useCurrentUser, useInvoices } from "@/api/hooks";

function Dashboard() {
  const { data: user, status: userStatus } = useCurrentUser();
  const { data: invoices, status: invoicesStatus } = useInvoices();

  if (userStatus === "pending" || invoicesStatus === "pending") {
    return <div>Loading...</div>;
  }

  return (
    <div>
      <h1>Welcome, {user?.name}!</h1>
      <p>Total invoices: {invoices?.data.length}</p>
    </div>
  );
}
```

---

## 📖 Common Tasks

### Login

```tsx
import { useKaribuAuth } from "@/api/react-provider";

function LoginForm() {
  const auth = useKaribuAuth();

  const handleLogin = async (email: string, password: string) => {
    try {
      const result = await auth.login({ email, password });
      localStorage.setItem("access_token", result.access_token);
      localStorage.setItem("refresh_token", result.refresh_token);
      window.location.href = "/dashboard";
    } catch (error) {
      console.error("Login failed:", error);
    }
  };

  return (
    // Your form here
    <form
      onSubmit={(e) => {
        e.preventDefault();
        const form = new FormData(e.currentTarget);
        handleLogin(form.get("email") as string, form.get("password") as string);
      }}
    >
      <input name="email" type="email" required />
      <input name="password" type="password" required />
      <button type="submit">Login</button>
    </form>
  );
}
```

### Get Invoices

```tsx
import { useInvoices } from "@/api/hooks";

function InvoiceList() {
  const {
    data: response,
    status,
    error,
  } = useInvoices({
    page: 1,
    per_page: 20,
  });

  if (status === "pending") return <div>Loading...</div>;
  if (error) return <div>Error: {error.message}</div>;

  return (
    <ul>
      {response?.data.map((invoice) => (
        <li key={invoice.id}>
          {invoice.number} - ${invoice.amount / 100}
        </li>
      ))}
    </ul>
  );
}
```

### Record Attendance

```tsx
import { useRecordArrival, useRecordDeparture } from "@/api/hooks";

function AttendanceButtons() {
  const { execute: recordArrival, status: arrivalStatus } = useRecordArrival();
  const { execute: recordDeparture, status: departureStatus } = useRecordDeparture();

  return (
    <div>
      <button onClick={recordArrival} disabled={arrivalStatus === "pending"}>
        {arrivalStatus === "pending" ? "Recording..." : "Record Arrival"}
      </button>
      <button onClick={recordDeparture} disabled={departureStatus === "pending"}>
        {departureStatus === "pending" ? "Recording..." : "Record Departure"}
      </button>
    </div>
  );
}
```

### Add Team Member

```tsx
import { useKaribuTeam } from "@/api/react-provider";
import { useState } from "react";

function AddTeamMember() {
  const team = useKaribuTeam();
  const [loading, setLoading] = useState(false);

  const handleSubmit = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    setLoading(true);

    try {
      const form = new FormData(e.currentTarget);
      await team.addTeamMember({
        email: form.get("email") as string,
        name: form.get("name") as string,
      });
      alert("Team member added!");
      e.currentTarget.reset();
    } catch (error) {
      alert("Failed to add team member");
    } finally {
      setLoading(false);
    }
  };

  return (
    <form onSubmit={handleSubmit}>
      <input name="name" placeholder="Name" required />
      <input name="email" type="email" placeholder="Email" required />
      <button type="submit" disabled={loading}>
        {loading ? "Adding..." : "Add Member"}
      </button>
    </form>
  );
}
```

### Upload Logo

```tsx
import { useKaribuTenant } from "@/api/react-provider";
import { useState } from "react";

function LogoUploader() {
  const tenant = useKaribuTenant();
  const [preview, setPreview] = useState<string>();

  const handleFileChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;

    // Show preview
    const reader = new FileReader();
    reader.onload = (e) => setPreview(e.target?.result as string);
    reader.readAsDataURL(file);

    // Upload
    try {
      await tenant.uploadTenantLogo(file);
      alert("Logo uploaded!");
    } catch (error) {
      alert("Upload failed");
    }
  };

  return (
    <div>
      {preview && <img src={preview} alt="Preview" style={{ maxWidth: "200px" }} />}
      <input type="file" accept="image/*" onChange={handleFileChange} />
    </div>
  );
}
```

### Generate Report

```tsx
import { useGenerateReport } from "@/api/hooks";
import { useState } from "react";

function ReportGenerator() {
  const { execute: generateReport, status } = useGenerateReport();
  const [reportId, setReportId] = useState<string>();

  const handleGenerateReport = async () => {
    try {
      const report = await generateReport("payroll", {
        period_id: "current",
      });
      setReportId(report.id);
      alert("Report generation started!");
    } catch (error) {
      alert("Failed to generate report");
    }
  };

  return (
    <div>
      <button onClick={handleGenerateReport} disabled={status === "pending"}>
        Generate Payroll Report
      </button>
      {reportId && <p>Report ID: {reportId}</p>}
    </div>
  );
}
```

---

## 🔑 Configuration

### Development

```typescript
// Automatically used when NODE_ENV === 'development'
{
  baseURL: 'http://localhost:8000/api',
  timeout: 30000,
  getToken: () => localStorage.getItem('access_token'),
  onTokenExpired: () => {
    localStorage.removeItem('access_token')
    window.location.href = '/login'
  }
}
```

### Production

```typescript
// Automatically used when NODE_ENV === 'production'
{
  baseURL: process.env.REACT_APP_API_URL || 'https://api.karibu.app/api',
  timeout: 30000,
  getToken: () => localStorage.getItem('access_token'),
  onTokenExpired: () => {
    // Handle token refresh or logout
    window.location.href = '/auth/login'
  }
}
```

### Environment Variables

```bash
# .env.development
REACT_APP_API_URL=http://localhost:8000/api

# .env.production
REACT_APP_API_URL=https://api.karibu.app/api
```

---

## 🚨 Error Handling

```tsx
import { ApiErrorHandler } from "@/api/setup";

async function loadData() {
  try {
    const data = await karibuApi.invoices.listInvoices();
    setData(data);
  } catch (error) {
    if (ApiErrorHandler.isAuthError(error)) {
      // Redirect to login
      window.location.href = "/login";
    } else if (ApiErrorHandler.isValidationError(error)) {
      // Show validation message
      showError("Invalid data submitted");
    } else {
      // Generic error
      const message = ApiErrorHandler.getUserMessage(error);
      showError(message);
    }
  }
}
```

---

## 🔄 Token Refresh

The API client automatically handles 401 responses. Configure automatic refresh:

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
      // Original request will be retried
    } catch {
      window.location.href = "/login";
    }
  },
};
```

---

## 📝 Protected Routes

```tsx
import { useCurrentUser } from "@/api/hooks";
import { Navigate } from "react-router-dom";

export function ProtectedRoute({ children }: { children: React.ReactNode }) {
  const { data: user, status } = useCurrentUser();

  if (status === "pending") return <div>Loading...</div>;
  if (status === "error" || !user) return <Navigate to="/login" />;

  return <>{children}</>;
}

// Usage
<Routes>
  <Route path="/login" element={<LoginPage />} />
  <Route
    path="/dashboard"
    element={
      <ProtectedRoute>
        <Dashboard />
      </ProtectedRoute>
    }
  />
</Routes>;
```

---

## 🧪 Testing

```tsx
import { vi } from "vitest";
import { render, screen } from "@testing-library/react";
import { Dashboard } from "./Dashboard";

// Mock the hooks
vi.mock("@/api/hooks", () => ({
  useCurrentUser: () => ({
    data: { id: "1", name: "Test User", email: "test@example.com" },
    status: "success",
    error: null,
  }),
  useInvoices: () => ({
    data: {
      data: [{ id: "1", number: "INV-001", amount: 1000 }],
      pagination: { current_page: 1, per_page: 10, total: 1, last_page: 1 },
    },
    status: "success",
    error: null,
  }),
}));

it("displays user name", () => {
  render(<Dashboard />);
  expect(screen.getByText(/Test User/)).toBeTruthy();
});
```

---

## 📚 More Resources

- **Full Documentation**: See `README.md`
- **Integration Guide**: See `INTEGRATION_GUIDE.md`
- **Code Examples**: See `USAGE_EXAMPLE.ts`
- **Type Definitions**: See `types/index.ts`
- **All Hooks**: See `hooks.ts`

---

## 🆘 Troubleshooting

### "useKaribuApi must be used within KaribuApiProvider"

**Solution**: Make sure `<KaribuApiProvider>` wraps your component tree in `main.tsx`

### "Cannot find module '@/api'"

**Solution**: Check your tsconfig.json has path alias configured:

```json
{
  "compilerOptions": {
    "paths": {
      "@/*": ["./src/*"]
    }
  }
}
```

### Token not being sent in requests

**Solution**: Ensure `getToken()` is returning the token correctly

### CORS errors

**Solution**: Check backend CORS configuration allows your frontend domain

---

## ✨ That's it!

You now have everything you need to:

- ✅ Authenticate users
- ✅ Manage invoices and payments
- ✅ Track attendance
- ✅ Manage payroll
- ✅ Handle team members
- ✅ Generate reports
- ✅ And more!

Start building! 🚀
