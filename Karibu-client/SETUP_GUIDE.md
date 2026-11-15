# 🎯 Getting Started - 5 Minute Setup

## TL;DR - Just Do These 3 Things

### 1️⃣ Wrap Your App

Copy this to your main App component:

```tsx
import { KaribuApiProvider } from "@/api/react-provider";
import { FallbackBanner } from "@/components/FallbackBanner";

export function App() {
  return (
    <KaribuApiProvider
      config={{
        baseURL: process.env.REACT_APP_API_URL || "http://localhost:3000",
        getToken: () => localStorage.getItem("auth_token"),
      }}
    >
      <FallbackBanner /> {/* Shows yellow banner when API is down */}
      {/* Your existing routes */}
    </KaribuApiProvider>
  );
}
```

### 2️⃣ Use Safe Hooks in Components

Replace your old hooks with safe versions:

```tsx
// ❌ OLD
import { useInvoices } from "@/api/hooks";
const { data, error } = useInvoices();

// ✅ NEW
import { useSafeInvoices } from "@/api/hooks/safe-hooks";
const { data, isUsingFallback } = useSafeInvoices();
```

### 3️⃣ That's It! ✅

Your app now:

- ✅ Works when API is available (uses real data)
- ✅ Works when API is down (uses mock data)
- ✅ Shows a yellow banner when using demo data
- ✅ Lets users retry the API connection

---

## 🔍 What Changed?

### Before (Without Fallback)

```
API Down?
  └─> Blank screen / Error message ❌
```

### After (With Fallback)

```
API Down?
  ├─> Yellow banner shows up ⚠️
  └─> Demo data displays normally ✅
```

---

## 🎣 Available Safe Hooks

Just replace `use` with `useSafe` in your imports:

```tsx
// Data Loading
useSafeCurrentUser();
useSafeInvoices(params);
useSafeInvoice(id);
useSafePointages(params);
useSafePlans(params);
useSafeTeamMembers(params);
useSafeBeneficiaries(params);
useSafePayrollItems(params);
useSafePayrollPeriods(params);
useSafeWebhooks(params);
useSafeReports(params);

// Status
useFallbackStatus(); // Get message + status
useIsFallbackMode(); // Check if using fallback
```

---

## 📋 Step-by-Step Setup

### Step 1: Update Your Main App Component

```tsx
// src/App.tsx (or main App component)

import { KaribuApiProvider } from "@/api/react-provider";
import { FallbackBanner } from "@/components/FallbackBanner";
import { Router } from "./router"; // Your existing router

export function App() {
  return (
    <KaribuApiProvider
      config={{
        baseURL: process.env.REACT_APP_API_URL || "http://localhost:3000",
        timeout: 10000,
        getToken: () => localStorage.getItem("auth_token"),
        onTokenExpired: () => {
          // Handle token refresh
          console.log("Token expired");
        },
      }}
    >
      <FallbackBanner /> {/* Add this line */}
      <Router />
    </KaribuApiProvider>
  );
}
```

### Step 2: Update Your Components

```tsx
// src/pages/InvoicesPage.tsx

// Before:
// import { useInvoices } from '@/api/hooks'
// After:
import { useSafeInvoices } from "@/api/hooks/safe-hooks";

export function InvoicesPage() {
  // Before: const { data, error, status } = useInvoices()
  // After:
  const { data, status, isUsingFallback } = useSafeInvoices({
    page: 1,
    perPage: 10,
  });

  if (status === "pending") return <Spinner />;

  return (
    <div>
      {/* Show indicator if using demo data */}
      {isUsingFallback && <p style={{ color: "#f59e0b" }}>📍 Using demo invoices</p>}

      {/* Display data (real or demo) */}
      <table>
        <tbody>
          {data?.data.map((invoice) => (
            <tr key={invoice.id}>
              <td>{invoice.number}</td>
              <td>{invoice.client_name}</td>
              <td>{invoice.total_amount}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
```

### Step 3: Test It!

1. Open your app
2. Go to Network tab in browser dev tools
3. Click the offline button
4. Refresh the page
5. See the yellow banner appear ⚠️
6. See demo data display ✅
7. Click online again
8. See real data load

---

## 🧪 Testing the Fallback

### Manual Test

```
1. Open app
2. Network tab → Go offline
3. Refresh page
4. See yellow banner
5. See demo data
✅ It works!
```

### Simulating API Error

```tsx
// Temporarily break API to test
const config = {
  baseURL: "http://wrong-url.test", // Invalid URL
};

// Your app should now show demo data
// When you fix the URL, it switches back to real API
```

---

## 🎨 Customizing the UI

### Hide the Banner

```tsx
// Just don't include FallbackBanner in your layout
// Remove this line:
// <FallbackBanner />
```

### Custom Banner

```tsx
import { useFallbackStatus } from "@/api/hooks/safe-hooks";

export function CustomFallbackBanner() {
  const { message, isUsingFallback } = useFallbackStatus();

  if (!isUsingFallback) return null;

  return (
    <div className="your-banner">
      <p>⚠️ Demo Mode: {message}</p>
    </div>
  );
}
```

### Customize Mock Data

```tsx
// Edit: src/api/mock/index.ts
export const mockData = {
  invoices: {
    data: [
      {
        id: "your-id",
        number: "YOUR-NUMBER",
        client_name: "Your Client",
        // ... your data
      },
    ],
  },
  // Update other entities
};
```

---

## 🔧 Configuration

### API URL

```tsx
// Environment variable (recommended)
<KaribuApiProvider
  config={{
    baseURL: process.env.REACT_APP_API_URL,
  }}
>
```

### Token

```tsx
<KaribuApiProvider
  config={{
    getToken: () => {
      // Return current auth token
      return localStorage.getItem('auth_token');
    },
  }}
>
```

### Timeout

```tsx
<KaribuApiProvider
  config={{
    timeout: 5000, // 5 seconds
  }}
>
```

### Token Expiration

```tsx
<KaribuApiProvider
  config={{
    onTokenExpired: () => {
      // Called when token expires
      // Redirect to login, refresh token, etc.
      window.location.href = '/login';
    },
  }}
>
```

---

## 📊 What's in the Box

### Safe Hooks (18+)

All with automatic fallback to mock data:

- `useSafeCurrentUser()` - User profile
- `useSafeInvoices(params)` - List invoices
- `useSafeInvoice(id)` - Single invoice
- `useSafePointages(params)` - Attendance
- And 14 more...

### Mock Data

- 10 realistic users
- 15 sample invoices
- 3 subscription plans
- 8 team members
- Complete payroll data
- And more...

### UI Components

- `<FallbackBanner />` - Yellow warning banner
- `<FallbackBadge />` - Small indicator badge

### Type Definitions

- 40+ TypeScript interfaces
- Full type safety

---

## ❓ Quick Q&A

**Q: Do I need to change all components?**
A: No! Just the ones that load data. Keep everything else the same.

**Q: Will this slow down my app?**
A: No. Safe hooks have the same performance as regular hooks.

**Q: What if I don't want the banner?**
A: Just don't add `<FallbackBanner />`. The fallback still works.

**Q: How do I use real API data?**
A: Just use regular `use*` hooks from `@/api/hooks`. Both work side-by-side.

**Q: Can I edit mock data?**
A: Yes! Edit `src/api/mock/index.ts`. Safe hooks use it immediately.

**Q: What about mutations (POST, PUT, DELETE)?**
A: Mock data doesn't support mutations. Use regular hooks for actions.

---

## 📚 Need More Help?

1. **Quick overview:** Read `FALLBACK_README.md` (5 min)
2. **Detailed guide:** Read `src/api/FALLBACK_GUIDE.md` (15 min)
3. **Working example:** Look at `src/api/COMPLETE_EXAMPLE.tsx` (10 min)
4. **Quick ref:** Check `src/api/FALLBACK_SYSTEM.ts` (3 min)
5. **File guide:** See `FILES_CREATED.md` (10 min)

---

## ✅ Checklist

- [ ] Wrapped app with `<KaribuApiProvider>`
- [ ] Added `<FallbackBanner />` to layout
- [ ] Replaced `use*` with `useSafe*` hooks in at least one component
- [ ] Tested with API offline (Network tab)
- [ ] Saw yellow banner appear
- [ ] Saw demo data display
- [ ] Tested with API online
- [ ] Verified data switched back to real API
- [ ] Ready to deploy! 🚀

---

## 🎉 You're Done!

Your app now works offline and gracefully handles API failures.

**Total setup time:** 5 minutes
**Lines of code added:** ~10-20
**Breaking changes:** None
**Value added:** Massive ⭐⭐⭐⭐⭐

---

## 🚀 What's Next?

1. **Commit your changes**

   ```bash
   git add .
   git commit -m "feat: Add API fallback system with mock data"
   ```

2. **Tell your team**
   - Share this guide
   - Show the demo
   - Celebrate! 🎉

3. **Keep developing**
   - Use `useSafe*` hooks
   - Test with API offline
   - Deploy with confidence

---

## 💡 Pro Tips

**Tip 1:** Add retry button

```tsx
const { data, isUsingFallback, execute } = useSafeInvoices();

{
  isUsingFallback && <button onClick={execute}>Retry</button>;
}
```

**Tip 2:** Track fallback events

```tsx
import { fallbackManager } from "@/api/utils/fallback";

fallbackManager.setOnFallback((notification) => {
  console.log(`${notification.endpoint} fell back to mock data`);
  // Send to analytics, alerting service, etc.
});
```

**Tip 3:** Monitor fallback status

```tsx
import { useIsFallbackMode } from "@/api/hooks/safe-hooks";

const isOffline = useIsFallbackMode();
if (isOffline) {
  // Show warning to user
}
```

---

**Ready? Let's go! 🚀**

More questions? Check the full docs:

- `API_FALLBACK_SUMMARY.md` - System overview
- `FALLBACK_README.md` - Complete guide
- `src/api/FALLBACK_GUIDE.md` - Detailed docs
