# 🔄 Fallback System - Complete Overview

## What is the Fallback System?

The fallback system allows your app to **gracefully degrade when the API is unavailable**. Instead of showing errors or blank screens, it automatically switches to **mock data** and notifies the user they're viewing demo data.

```
API Available?  → Yes → Show Real Data ✅
                   ↓
                   No → Show Mock Data + Warning ⚠️
```

---

## ✨ Key Features

- ✅ **Automatic fallback** - No API? No problem, use demo data
- ✅ **Zero configuration** - Works out of the box
- ✅ **Visual feedback** - Yellow banner shows when in demo mode
- ✅ **Retry button** - User can reconnect when API is back
- ✅ **Type-safe** - Mock data matches real API types
- ✅ **Development-friendly** - Develop without backend
- ✅ **Production-ready** - Handles API failures gracefully
- ✅ **Analytics-aware** - Track which endpoints fail

---

## 🚀 Quick Start (2 minutes)

### Step 1: Wrap your app

```tsx
import { KaribuApiProvider } from "@/api/react-provider";
import { FallbackBanner } from "@/components/FallbackBanner";

export function App() {
  return (
    <KaribuApiProvider config={{ baseURL: "http://localhost:3000" }}>
      <FallbackBanner />
      {/* Your routes */}
    </KaribuApiProvider>
  );
}
```

### Step 2: Use safe hooks

```tsx
// ❌ Old way (no fallback)
const { data } = useInvoices();

// ✅ New way (with automatic fallback)
const { data, isUsingFallback } = useSafeInvoices();
```

### Step 3: Done! 🎉

Test by disconnecting your API - the app continues to work with demo data.

---

## 📚 Safe Hooks Available

All of these have automatic fallback:

| Hook                            | Purpose                       |
| ------------------------------- | ----------------------------- |
| `useSafeCurrentUser()`          | Current user profile          |
| `useSafeInvoices(params)`       | List invoices                 |
| `useSafeInvoice(id)`            | Single invoice                |
| `useSafePointages(params)`      | Attendance records            |
| `useSafeMyPointages(params)`    | My attendance                 |
| `useSafePlans(params)`          | Plans/subscriptions           |
| `useSafeTeamMembers(params)`    | Team members                  |
| `useSafeBeneficiaries(params)`  | Beneficiaries                 |
| `useSafePayrollItems(params)`   | Payroll items                 |
| `useSafePayrollPeriods(params)` | Payroll periods               |
| `useSafeReports(params)`        | Reports                       |
| `useSafeWebhooks(params)`       | Webhooks                      |
| `useFallbackStatus()`           | Fallback notification message |
| `useIsFallbackMode()`           | Is currently in fallback mode |

---

## 🔍 How It Works

### The Flow

```
User loads component
    ↓
Safe hook starts loading
    ├─ Try API endpoint
    │  ├─ Success? → Return API data ✅
    │  │            isUsingFallback = false
    │  │
    │  └─ Fail? ↓
    ├─ Log failure
    ├─ Return mock data ⚠️
    │  isUsingFallback = true
    │
    └─ Show FallbackBanner
       Component renders normally
```

### Hook Return Type

```typescript
{
  data: T | null; // Real or mock data
  status: "idle" | "pending" | "success" | "error";
  error: Error | null; // The error that triggered fallback
  isUsingFallback: boolean; // true if using mock data
  execute: () => Promise<T | null>; // Retry function
}
```

---

## 💡 Usage Examples

### Example 1: Simple Display

```tsx
function InvoiceList() {
  const { data, status, isUsingFallback } = useSafeInvoices();

  if (status === "pending") return <Spinner />;

  return (
    <div>
      {isUsingFallback && <p>📍 Showing demo invoices</p>}
      <ul>
        {data?.data.map((inv) => (
          <li key={inv.id}>{inv.number}</li>
        ))}
      </ul>
    </div>
  );
}
```

### Example 2: With Error Message

```tsx
function InvoiceList() {
  const { data, error, isUsingFallback } = useSafeInvoices();

  return (
    <div>
      {isUsingFallback && error && (
        <div className="warning">
          ⚠️ API unavailable - showing demo data
          <p className="small">{error.message}</p>
        </div>
      )}
      <InvoiceTable data={data?.data} />
    </div>
  );
}
```

### Example 3: With Retry Button

```tsx
function InvoiceList() {
  const { data, isUsingFallback, execute } = useSafeInvoices();

  return (
    <div>
      {isUsingFallback && <button onClick={() => execute()}>🔄 Retry API Connection</button>}
      <InvoiceTable data={data?.data} />
    </div>
  );
}
```

---

## 🎨 UI Components

### FallbackBanner

Shows a yellow warning banner at the top when in fallback mode.

```tsx
import { FallbackBanner } from "@/components/FallbackBanner";

export function App() {
  return (
    <>
      <FallbackBanner /> {/* Add once to main layout */}
      {/* Your app */}
    </>
  );
}
```

**When shown:**

```
┌─────────────────────────────────────────────────┐
│ 📍 Using demo data • [API is unavailable]   [✕] │
└─────────────────────────────────────────────────┘
```

### FallbackBadge

Small inline badge indicating demo mode.

```tsx
import { FallbackBadge } from "@/components/FallbackBanner";

function UserProfile() {
  const { data, isUsingFallback } = useSafeCurrentUser();

  return (
    <div>
      <h1>
        {data?.name} {isUsingFallback && <FallbackBadge />}
      </h1>
    </div>
  );
}
```

**Shows as:** `● Demo Mode`

---

## 🔧 Advanced Configuration

### Listen to Fallback Events

```tsx
import { fallbackManager } from "@/api/utils/fallback";

// Called when any endpoint falls back to mock data
fallbackManager.setOnFallback((notification) => {
  console.log(`${notification.endpoint} fell back to mock data`);
  // Send to analytics
  // Show custom notification
  // Log to monitoring
});
```

### Check Fallback Status

```tsx
import { fallbackManager } from "@/api/utils/fallback";

// Is app currently in fallback mode?
if (fallbackManager.isUsingFallback()) {
  console.log("Using demo data");

  // Get all failed endpoints
  const failures = fallbackManager.getFallbacks();
  console.log(failures); // ['GET /invoices', 'GET /users']
}
```

### Disable Console Logging

```tsx
import { fallbackManager } from "@/api/utils/fallback";

// Production: disable verbose logging
if (process.env.NODE_ENV === "production") {
  fallbackManager.setLogging(false);
}
```

---

## 📊 Architecture

### Files Created

| File                                | Purpose                      |
| ----------------------------------- | ---------------------------- |
| `src/api/mock/index.ts`             | Mock data for all entities   |
| `src/api/utils/fallback.ts`         | FallbackManager class        |
| `src/api/hooks/safe-hooks.ts`       | 18+ safe hooks with fallback |
| `src/components/FallbackBanner.tsx` | UI components                |
| `src/api/FALLBACK_GUIDE.md`         | Detailed documentation       |
| `src/api/COMPLETE_EXAMPLE.tsx`      | Working example app          |
| `src/api/FALLBACK_SYSTEM.ts`        | Quick reference              |

### Data Flow

```
┌─────────────────────────────────────────────────┐
│ Safe Hook (useSafeInvoices, etc)                │
├─────────────────────────────────────────────────┤
│ ↓                                               │
│ useSafeAsync wrapper                            │
│ ↓                                               │
│ Try API client → Catch error                    │
│ ├─ Success: Return data                         │
│ └─ Fail: fallbackManager.registerFallback()     │
│    Return mockData                              │
├─────────────────────────────────────────────────┤
│ ↓                                               │
│ Component receives:                             │
│ - data (API or mock)                            │
│ - isUsingFallback (boolean)                     │
│ - error (original error, if any)                │
└─────────────────────────────────────────────────┘
```

---

## ⚙️ How to Customize Mock Data

Mock data is in `src/api/mock/index.ts`.

```tsx
// Add your own invoice to mock data
export const mockData = {
  invoices: {
    data: [
      {
        id: "inv-1",
        number: "INV-2026-001",
        client_name: "Acme Corp",
        // ... more fields
      },
      // Add more here
    ],
  },
  // ... other entities
};
```

All safe hooks will automatically use your updated mock data.

---

## 🧪 Testing

### Test with Mock Data

```tsx
it("displays invoices with fallback", () => {
  const { getByText } = render(<InvoiceList />);
  // Mock data is automatically used
  expect(getByText("INV-2026-001")).toBeTruthy();
});
```

### Test Error Handling

```tsx
it("shows warning when API fails", () => {
  // Hook catches error and returns mock data
  const { getByText } = render(<InvoiceList />);
  expect(getByText(/demo/i)).toBeTruthy();
});
```

### Manual Testing

1. Disconnect API (Network tab → Offline)
2. Refresh page
3. See yellow banner appear
4. Verify demo data loads
5. Click "Retry API"
6. Reconnect API (Network tab → Online)
7. Data should refresh to real API

---

## 🚀 Use Cases

### Development

```
Backend is still in progress
↓
Use safe hooks with mock data
↓
Build UI in parallel
↓
When backend ready, it just works
```

### Offline Demo

```
Show to stakeholders without internet
↓
Use safe hooks
↓
App works perfectly with demo data
↓
Impress them 🎉
```

### API Downtime

```
Production API goes down
↓
Safe hooks automatically use mock data
↓
Users see something instead of error
↓
Degraded gracefully
```

### Testing

```
Write tests without mocking
↓
Use safe hooks directly
↓
Tests use realistic mock data
↓
Faster test runs
```

---

## ⚠️ Limitations

- **Mock data is static** - No real mutations
- **No real-time updates** - Mock data doesn't change
- **API actions still fail** - POST/PUT/DELETE need real API
- **Limited filtering** - Mock data doesn't support all filters

**Use when:** You only need to READ data
**Don't use when:** You need to CREATE/UPDATE/DELETE data

---

## 🆘 Troubleshooting

### Mock data not showing

```
✅ Make sure you're using useSafe* hooks
✅ Check FallbackBanner is imported
✅ Verify API is actually unreachable
✅ Check browser console for errors
```

### Banner shows but data is wrong

```
✅ Edit src/api/mock/index.ts
✅ Update mockData for your entity
✅ Clear browser cache/localStorage
```

### Always using fallback even when API works

```
✅ Check API URL is correct
✅ Verify API is responding (test in Postman)
✅ Check browser Network tab for actual errors
✅ Verify auth token is valid
```

---

## 📊 Comparison

| Feature                  | Regular Hooks | Safe Hooks   |
| ------------------------ | ------------- | ------------ |
| Works when API available | ✅            | ✅           |
| Works when API down      | ❌ Error      | ✅ Mock data |
| Offline capable          | ❌            | ✅           |
| Shows data on failure    | ❌            | ✅           |
| Indicates fallback mode  | ❌            | ✅           |
| Setup complexity         | Simple        | Simple       |
| Performance              | Identical     | Identical    |

---

## 🎯 Next Steps

1. **Read** `FALLBACK_GUIDE.md` for detailed docs
2. **Check** `COMPLETE_EXAMPLE.tsx` for working code
3. **Install** `<FallbackBanner />` in your layout
4. **Replace** hooks: `use*` → `useSafe*`
5. **Test** by disconnecting API
6. **Deploy** with confidence!

---

## 📞 Questions?

- See `COMPLETE_EXAMPLE.tsx` for working code
- See `FALLBACK_GUIDE.md` for detailed documentation
- See `FALLBACK_SYSTEM.ts` for quick reference
- Check browser console for debug info

---

**Status:** ✅ Fully implemented and ready to use
**Files:** 7 new files, ~15KB of code
**Setup time:** 2 minutes
**Learning curve:** Minimal (just use `useSafe*` hooks)

Happy coding! 🚀
