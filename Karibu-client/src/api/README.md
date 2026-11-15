# Karibu API Client

A comprehensive TypeScript client library for the Karibu Dagoni API. This library provides full type safety and a clean, intuitive interface to interact with all Karibu API endpoints.

## 📦 Installation

The API client is included in this project and located in `/src/api/`.

## 🚀 Quick Start

```typescript
import { createKaribuApi } from "@/api";

// Initialize the API client
const karibuApi = createKaribuApi({
  baseURL: "https://api.your-domain.com/api",
  timeout: 30000,
  getToken: () => localStorage.getItem("access_token"),
  onTokenExpired: () => {
    // Handle token expiration
    window.location.href = "/login";
  },
});

// Use the API
const currentUser = await karibuApi.auth.getCurrentUser();
console.log("Hello", currentUser.name);
```

## 📁 Project Structure

```
src/api/
├── index.ts                 # Main entry point, exports KaribuApiManager
├── types/
│   └── index.ts            # TypeScript type definitions for all endpoints
├── services/
│   ├── auth.service.ts     # Authentication endpoints
│   ├── gdpr.service.ts     # GDPR consent management
│   ├── plan.service.ts     # Plans and pricing
│   ├── pointage.service.ts # Attendance tracking
│   ├── invoice.service.ts  # Invoicing
│   ├── tenant.service.ts   # Tenant management
│   ├── payroll.service.ts  # Payroll management
│   ├── team.service.ts     # Team and users management
│   ├── webhook.service.ts  # Webhook subscriptions
│   ├── report.service.ts   # Report generation
│   └── admin.service.ts    # Admin operations
├── utils/
│   └── client.ts           # Low-level HTTP client (ApiClient)
└── USAGE_EXAMPLE.ts        # Usage examples for all services
```

## 🔑 API Services

### Authentication (`karibuApi.auth`)

- Login and session management
- OTP verification
- Password management
- User profile updates
- Email changes
- Permission retrieval
- Session management

```typescript
await karibuApi.auth.login({ email: "user@example.com", password: "pass" });
const user = await karibuApi.auth.getCurrentUser();
const permissions = await karibuApi.auth.getPermissions();
```

### GDPR (`karibuApi.gdpr`)

- Manage user consent
- Revoke consent

```typescript
const consent = await karibuApi.gdpr.getConsent();
await karibuApi.gdpr.updateConsent(true);
```

### Plans (`karibuApi.plans`)

- List and manage subscription plans
- Manage plan options

```typescript
const plans = await karibuApi.plans.listPlans();
const plan = await karibuApi.plans.getPlan("plan-id");
```

### Pointage/Attendance (`karibuApi.pointages`)

- Record arrival and departure
- Manage attendance records

```typescript
await karibuApi.pointages.recordArrival();
const myAttendance = await karibuApi.pointages.getMyPointages();
```

### Invoices (`karibuApi.invoices`)

- List and manage invoices
- View invoice lines
- Process payments

```typescript
const invoices = await karibuApi.invoices.listInvoices();
await karibuApi.invoices.payInvoice("invoice-id", { amount: 1000 });
```

### Tenants (`karibuApi.tenants`)

- Manage tenant settings
- Upload logo and manage API keys
- View tenant dashboard

```typescript
const settings = await karibuApi.tenants.getTenantSettings();
await karibuApi.tenants.uploadTenantLogo(logoFile);
```

### Payroll (`karibuApi.payroll`)

- Ventiler les pointages en rubriques de paie (aperçu puis génération figée)
- Gérer les lignes de paie, rubriques, mappings logiciel cible et profils d'export
- Générer l'export du mois pour le logiciel de paie (Sage 100, Silae, CSV)

```typescript
// Aperçu de la ventilation (ne fige rien), puis génération des lignes
const preview = await karibuApi.payroll.previewPayrollAllocation({ period: "2026-08" });
const result = await karibuApi.payroll.generatePayrollAllocation({ period: "2026-08" });

// Rubriques (codes canoniques) et mappings vers le logiciel cible
const items = await karibuApi.payroll.listPayrollItems();
await karibuApi.payroll.createPayrollMapping({
  payroll_item_id: items.data[0].id,
  target_software: "sage100",
  target_code: "1000",
});

// Export : le fichier arrive en base64, prêt à télécharger
const exportResult = await karibuApi.payroll.createPayrollExport({ period: "2026-08" });
// { filename, mime_type, content_base64, lines, target_software, warnings }
```

L'interface complète est branchée dans le backoffice : page **Paie** (`/paie`).

### Team (`karibuApi.team`)

- Manage team members
- Handle invitations
- Manage beneficiaries

```typescript
const teamMembers = await karibuApi.team.listTeamMembers();
await karibuApi.team.sendInvitation({ email: "user@example.com" });
```

### Webhooks (`karibuApi.webhooks`)

- Create and manage webhook subscriptions
- View webhook deliveries

```typescript
const webhook = await karibuApi.webhooks.createWebhook({
  url: "https://example.com/webhook",
  events: ["invoice.paid", "user.created"],
});
```

### Reports (`karibuApi.reports`)

- Generate various reports
- Check report status
- Download generated reports

```typescript
const report = await karibuApi.reports.generateReport("payroll");
const blob = await karibuApi.reports.downloadReport(report.id);
```

### Admin (`karibuApi.admin`)

- Platform dashboard and analytics
- Tenant management (for super admins)
- Settings and audit logs
- Role and permission management

```typescript
const dashboard = await karibuApi.admin.getPlatformDashboard();
const tenants = await karibuApi.admin.listTenants();
```

## 🔐 Authentication

The client uses Bearer token authentication. Configure it during initialization:

```typescript
const karibuApi = createKaribuApi({
  baseURL: "https://api.your-domain.com/api",
  getToken: () => {
    // Return the current access token
    return localStorage.getItem("access_token");
  },
  onTokenExpired: () => {
    // Handle token expiration - redirect to login or refresh token
  },
});
```

## 📊 Pagination

All list endpoints return paginated responses:

```typescript
interface PaginatedResponse<T> {
  data: T[];
  pagination: {
    current_page: number;
    per_page: number;
    total: number;
    last_page: number;
  };
}

const response = await karibuApi.invoices.listInvoices({
  page: 1,
  per_page: 20,
});
```

## ❌ Error Handling

API errors are thrown as exceptions with the following structure:

```typescript
interface ApiError {
  code: string;
  message: string;
  details?: string;
}

try {
  await karibuApi.auth.login({ email: "user@example.com", password: "wrong" });
} catch (error) {
  const apiError = error as ApiError;
  console.error(`Error: ${apiError.code} - ${apiError.message}`);
}
```

## 🔄 Rate Limiting

The API enforces rate limits:

- **Anonymous users**: 60 requests/minute
- **Authenticated users**: 120 requests/minute
- **Auth endpoints**: Special limits (login: 10/min, refresh: 30/min, etc.)

## 📤 File Uploads

The client supports file uploads for operations like logo uploads:

```typescript
const logoFile = new File(["content"], "logo.png", { type: "image/png" });
const logo = await karibuApi.tenants.uploadTenantLogo(logoFile);
```

## 🛠️ Advanced Usage

### Custom Headers

```typescript
await karibuApi.invoices.listInvoices(
  { page: 1 },
  {
    headers: { "X-Custom-Header": "value" },
  },
);
```

### Custom Timeout

```typescript
await karibuApi.plans.listPlans(
  { page: 1 },
  {
    timeout: 60000, // 60 seconds
  },
);
```

## 📚 Full API Documentation

See `USAGE_EXAMPLE.ts` for detailed examples of all available endpoints and use cases.

## 🔄 HTTP Methods

The client supports all standard HTTP methods:

- `GET` - Retrieve data
- `POST` - Create data
- `PATCH` - Partially update data
- `PUT` - Replace data
- `DELETE` - Delete data

## 🌐 Base URL

Set the base URL during initialization:

```typescript
const karibuApi = createKaribuApi({
  baseURL: "https://api.your-domain.com/api",
  // ...
});
```

The API client will automatically handle:

- Request/response formatting
- Authentication headers
- Error handling
- Timeout management

## 📝 Type Safety

All endpoints are fully typed with TypeScript for maximum IDE support and type safety:

```typescript
const invoices = await karibuApi.invoices.listInvoices();
// invoices is typed as PaginatedResponse<Invoice>

const invoice = invoices.data[0];
// invoice is typed as Invoice

const payment = await karibuApi.invoices.payInvoice(invoice.id, {
  amount: 1000,
  payment_method: "card",
});
// payment is typed as Invoice
```

## 🚀 Best Practices

1. **Store tokens securely** - Use secure storage for auth tokens
2. **Handle token expiration** - Implement token refresh logic
3. **Use proper error handling** - Always wrap API calls in try-catch
4. **Respect rate limits** - Implement backoff strategies if needed
5. **Validate inputs** - Use TypeScript types to catch errors early
6. **Use pagination** - Always paginate large result sets
7. **Close resources** - Clean up file uploads and connections

## 🔒 Permissions

Different API endpoints require different permissions. The system enforces:

- Role-based access control (super_admin, tenant_admin, employee)
- Feature-based restrictions (options)
- Tenant isolation (users can only access their tenant's data)

## 📞 Support

For issues or questions about the API client, refer to:

- The official Karibu API documentation
- This project's USAGE_EXAMPLE.ts file
- Type definitions in `types/index.ts`
