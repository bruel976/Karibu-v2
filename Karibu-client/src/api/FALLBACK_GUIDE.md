# API Fallback System - Documentation

## 🎯 Overview

The API client now supports **automatic fallback to mock data** when the API is unavailable. This allows you to:

✅ Develop without a live API
✅ Test UI with realistic data
✅ Debug network issues
✅ Demo the app to stakeholders
✅ Work offline

---

## 🔄 How It Works

```
┌─────────────────────────────────────────────────┐
│ User Action (e.g., load invoices)               │
└────────────────┬────────────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────────────┐
│ Try to fetch from API                           │
└────────────────┬────────────────────────────────┘
                 │
        ┌────────┴────────┐
        ▼                 ▼
    SUCCESS         FAILURE/TIMEOUT
        │                 │
        ▼                 ▼
  Return data      Log fallback usage
  (API)            Use mock data
  Status: success  Status: success
  isFallback: false isFallback: true
        │                 │
        └────────┬────────┘
                 ▼
        Display data to user
        Show warning banner
```

---

## 📦 Safe Hooks

Use the `Safe*` versions of hooks instead of the regular ones:

### Before (regular hooks - no fallback)

```tsx
import { useInvoices, useCurrentUser } from "@/api/hooks";

function MyComponent() {
  const { data: invoices, status, error } = useInvoices();
  // If API fails: error state, no data shown
}
```

### After (safe hooks - with fallback)

```tsx
import { useSafeInvoices, useSafeCurrentUser } from "@/api/hooks/safe-hooks";

function MyComponent() {
  const { data: invoices, status, error, isUsingFallback } = useSafeInvoices();
  // If API fails: shows demo data, isUsingFallback = true
}
```

---

## 🎣 Available Safe Hooks

All these hooks have automatic fallback to mock data:

### Data Loading Hooks

- `useSafeCurrentUser()` - Current user
- `useSafePermissions()` - User permissions
- `useSafeInvoices(params)` - List invoices
- `useSafeInvoice(id)` - Single invoice
- `useSafeInvoiceLines(id)` - Invoice lines
- `useSafePointages(params)` - List pointages
- `useSafeMyPointages(params)` - My pointages
- `useSafePlans(params)` - List plans
- `useSafeTeamMembers(params)` - Team members
- `useSafeBeneficiaries(params)` - Beneficiaries
- `useSafeInvitations(params)` - Invitations
- `useSafePayrollItems(params)` - Payroll items
- `useSafePayrollPeriods(params)` - Payroll periods
- `useSafeWebhooks(params)` - Webhooks
- `useSafeReports(params)` - Reports
- `useSafeTenantDashboard()` - Tenant dashboard
- `useSafeTenantSettings()` - Tenant settings

### Status Hooks

- `useFallbackStatus()` - Get fallback message/status
- `useIsFallbackMode()` - Check if currently using fallback

---

## 📊 Hook Return Type

```typescript
interface SafeAsyncState<T> {
  data: T | null; // The data (API or mock)
  status: "idle" | "pending" | "success" | "error";
  error: Error | null; // The original error (if fallback was used)
  isUsingFallback: boolean; // TRUE if using mock data
  execute: () => Promise<T | null>; // Retry function
}
```

---

## 💡 Usage Examples

### Example 1: Simple List Component

```tsx
import { useSafeInvoices } from "@/api/hooks/safe-hooks";

function InvoiceList() {
  const { data: response, status, isUsingFallback } = useSafeInvoices({ page: 1 });

  if (status === "pending") return <div>Loading...</div>;

  return (
    <>
      {isUsingFallback && <div className="warning">Using demo data</div>}
      <ul>
        {response?.data.map((invoice) => (
          <li key={invoice.id}>{invoice.number}</li>
        ))}
      </ul>
    </>
  );
}
```

### Example 2: With Error Display

```tsx
import { useSafeInvoices } from "@/api/hooks/safe-hooks";

function InvoiceList() {
  const { data: response, error, isUsingFallback } = useSafeInvoices();

  if (error && isUsingFallback) {
    return (
      <div className="card">
        <p className="warning">⚠️ API unavailable - showing demo data</p>
        <p className="text-sm">{error.message}</p>
        {/* Show demo data anyway */}
      </div>
    );
  }

  return <InvoiceTable data={response?.data} />;
}
```

### Example 3: Global Banner

```tsx
// Add to your main layout/App.tsx
import { FallbackBanner } from "@/components/FallbackBanner";

export function App() {
  return (
    <>
      <FallbackBanner /> {/* Shows when using fallback */}
      <Router>{/* Your routes */}</Router>
    </>
  );
}
```

### Example 4: Retry Failed Requests

```tsx
import { useSafeInvoices } from "@/api/hooks/safe-hooks";

function InvoiceList() {
  const { data, error, isUsingFallback, execute } = useSafeInvoices();

  return (
    <div>
      {isUsingFallback && <button onClick={() => execute()}>Retry API Connection</button>}
      {/* Show data */}
    </div>
  );
}
```

---

## 🔧 Configuration

### Enable/Disable Logging

```typescript
import { fallbackManager } from "@/api/utils/fallback";

// Disable console warnings for fallback
fallbackManager.setLogging(false);

// Enable console warnings
fallbackManager.setLogging(true);
```

### Listen to Fallback Events

```typescript
import { fallbackManager } from "@/api/utils/fallback";

fallbackManager.setOnFallback((notification) => {
  console.log(`API Fallback: ${notification.endpoint}`);
  // Send to monitoring service
  // Show custom notification
  // Log to analytics
});
```

### Check Fallback Status

```typescript
import { fallbackManager } from "@/api/utils/fallback";

if (fallbackManager.isUsingFallback()) {
  console.log("App is in fallback mode");
  console.log(fallbackManager.getFallbacks());
}
```

---

## 📝 Mock Data

Mock data is located in `/src/api/mock/index.ts` and includes:

- Users and permissions
- Plans (Starter, Professional, Enterprise)
- Invoices and line items
- Pointages (attendance records)
- Team members and beneficiaries
- Payroll items and periods
- Webhooks
- Reports
- Tenant dashboard data

All mock data is **realistic** and **suitable for demo/testing**.

---

## 🎨 UI Components

### FallbackBanner Component

Shows a yellow banner at the top when using fallback:

```tsx
import { FallbackBanner } from "@/components/FallbackBanner";

<FallbackBanner />; // Add to your layout
```

### FallbackBadge Component

Shows a small "Demo Mode" badge:

```tsx
import { FallbackBadge } from "@/components/FallbackBanner";

<FallbackBadge />;
```

---

## 🔐 Security Notes

- Mock data uses fake but realistic values
- No sensitive information in mock data
- Safe to demo to stakeholders
- All real data is replaced with demo equivalents
- Production: API should always be available

---

## 🚀 Development Workflow

```
1. Start development
   └─> API not available yet?
       └─> Use safe hooks
           └─> App works with mock data ✅

2. API becomes available
   └─> Change configuration
   └─> App automatically uses real API
   └─> Safe hooks still work

3. API goes down in production
   └─> Fallback kicks in automatically
   └─> Users see demo data
   └─> They're notified
   └─> Data is still visible
```

---

## 🧪 Testing

### Test with Mock Data

```tsx
import { vi } from "vitest";
import { render } from "@testing-library/react";
import { InvoiceList } from "./InvoiceList";

it("displays demo data in fallback mode", () => {
  // Mock data is automatically used
  const { getByText } = render(<InvoiceList />);
  expect(getByText("INV-2026-001")).toBeTruthy();
});
```

### Test Error Handling

```tsx
it("shows warning when API fails", () => {
  // The hook automatically falls back to mock data
  // isUsingFallback will be true
  const { getByText } = render(<InvoiceList />);
  expect(getByText(/demo data/i)).toBeTruthy();
});
```

---

## 🆘 Troubleshooting

### "Mock data not showing"

- Make sure you're using `useSafe*` hooks, not regular `use*` hooks
- Check that FallbackBanner/Badge components are imported

### "Always using fallback even when API works"

- Check your API URL configuration
- Verify API is responding
- Check browser console for network errors

### "Don't want to show fallback banner"

- Remove `<FallbackBanner />` from your layout
- Or use `isUsingFallback` prop to conditionally show it

### "Need different mock data"

- Edit `/src/api/mock/index.ts`
- Add your own mock data
- Create new mock datasets

---

## 📊 Example Flow

User visits app → Safe hook loads data:

```
useSafeInvoices()
  ├─ Try API
  │  ├─ Success? → Return real data, isUsingFallback = false ✅
  │  └─ Fail?    ↓
  ├─ Log fallback
  ├─ Return mock data, isUsingFallback = true ⚠️
  └─ Component renders with demo data
```

---

## 🎯 Benefits

✅ **No downtime** - Always show something to users
✅ **Better UX** - No blank screens or errors
✅ **Easy testing** - Use mock data without API
✅ **Offline demo** - Demo app without internet
✅ **Fast development** - Develop parallel to backend
✅ **Error transparency** - Users know it's demo data
✅ **Automatic** - No code changes needed

---

## 🚀 Next Steps

1. **Update your components** - Use safe hooks
2. **Add FallbackBanner** - Show when in fallback mode
3. **Test** - Try disconnecting your API
4. **Deploy** - Safe hooks work in production too!

---

## 📚 Files

- Mock data: `/src/api/mock/index.ts`
- Safe hooks: `/src/api/hooks/safe-hooks.ts`
- Fallback manager: `/src/api/utils/fallback.ts`
- UI components: `/src/components/FallbackBanner.tsx`
