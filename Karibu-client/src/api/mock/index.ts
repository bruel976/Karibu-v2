/**
 * Mock Data for Development & Testing
 * Used as fallback when API is unavailable
 */

import {
  User,
  LoginResponse,
  MeResponse,
  Permission,
  Plan,
  Pointage,
  Invoice,
  InvoiceLine,
  Tenant,
  TenantSettings,
  PayrollItem,
  PayrollPeriod,
  PayrollItemMapping,
  PayrollProfile,
  PayrollLine,
  PayrollFile,
  PayrollAllocationPreview,
  TeamUser,
  Invitation,
  Beneficiary,
  WebhookSubscription,
  WebhookDelivery,
  Report,
  PaginatedResponse,
} from "../types";

// Mock User
export const MOCK_USER: User = {
  id: "user-mock-123",
  email: "demo@karibu.app",
  name: "Demo User",
};

// Mock Login Response
export const MOCK_LOGIN_RESPONSE: LoginResponse = {
  user: MOCK_USER,
  role: "tenant_admin",
  permissions: {},
  password_reset_required: false,
  tokens: {
    access_token: "mock_token_abc123",
    refresh_token: "mock_refresh_token_xyz789",
    token_type: "Bearer",
    expires_in: 3600,
    refresh_expires_at: "2099-01-01T00:00:00+00:00",
  },
};

// Mock réponse de GET /auth/me
export const MOCK_ME: MeResponse = {
  user: MOCK_USER,
  role: "tenant_admin",
  permissions: {},
  password_reset_required: false,
};

// Mock Permissions
export const MOCK_PERMISSIONS: Permission[] = [
  { name: "auth.account", description: "Access account" },
  { name: "invoices.list", description: "View invoices" },
  { name: "invoices.pay", description: "Pay invoices" },
  { name: "pointages.record", description: "Record attendance" },
  { name: "team.manage", description: "Manage team" },
  { name: "payroll.manage", description: "Manage payroll" },
];

// Mock Plans
// Grille publique — miroir de PlanService::publicPlans()
export const MOCK_PUBLIC_PLANS = [
  {
    id: "starter",
    name: "Starter",
    monthly_price: "29.00",
    description: "Idéal pour les petites structures.",
  },
  {
    id: "pro",
    name: "Pro",
    monthly_price: "49.00",
    description: "Pour les équipes en croissance.",
  },
  {
    id: "business",
    name: "Business",
    monthly_price: "99.00",
    description: "Solution complète multi-sites.",
  },
  {
    id: "enterprise",
    name: "Entreprise",
    monthly_price: "0.00",
    description: "Sur devis — accompagnement personnalisé.",
  },
];

export const MOCK_PLANS: Plan[] = [
  {
    id: "plan-1",
    name: "Starter",
    price: 29,
    features: ["Basic attendance", "5 team members"],
  },
  {
    id: "plan-2",
    name: "Professional",
    price: 99,
    features: ["Full attendance", "50 team members", "Payroll management"],
  },
  {
    id: "plan-3",
    name: "Enterprise",
    price: 299,
    features: ["Everything", "Unlimited users", "Custom integration", "Priority support"],
  },
];

// Mock Pointages
export const MOCK_POINTAGES: Pointage[] = [
  {
    id: "pointage-1",
    date: "2026-08-28",
    arrival_time: "08:30:00",
    departure_time: "17:30:00",
  },
  {
    id: "pointage-2",
    date: "2026-08-27",
    arrival_time: "08:15:00",
    departure_time: "17:45:00",
  },
  {
    id: "pointage-3",
    date: "2026-08-26",
    arrival_time: "08:45:00",
    departure_time: null,
  },
];

// Mock Invoices
export const MOCK_INVOICES: Invoice[] = [
  {
    id: "invoice-1",
    number: "INV-2026-001",
    amount: 5000,
    status: "paid",
  },
  {
    id: "invoice-2",
    number: "INV-2026-002",
    amount: 3500,
    status: "pending",
  },
  {
    id: "invoice-3",
    number: "INV-2026-003",
    amount: 2200,
    status: "pending",
  },
];

// Mock Invoice Lines
export const MOCK_INVOICE_LINES: InvoiceLine[] = [
  {
    id: "line-1",
    description: "Professional Services",
    amount: 3000,
    quantity: 1,
  },
  {
    id: "line-2",
    description: "Technical Support",
    amount: 1500,
    quantity: 3,
  },
  {
    id: "line-3",
    description: "Training",
    amount: 500,
    quantity: 1,
  },
];

// Mock Team Members
export const MOCK_TEAM_MEMBERS: TeamUser[] = [
  {
    id: "user-1",
    email: "john.doe@example.com",
    name: "John Doe",
    role: "manager",
  },
  {
    id: "user-2",
    email: "jane.smith@example.com",
    name: "Jane Smith",
    role: "employee",
  },
  {
    id: "user-3",
    email: "bob.wilson@example.com",
    name: "Bob Wilson",
    role: "employee",
  },
];

// Mock Beneficiaries
export const MOCK_BENEFICIARIES: Beneficiary[] = [
  {
    id: "beneficiary-1",
    name: "John Doe",
  },
  {
    id: "beneficiary-2",
    name: "Jane Smith",
  },
  {
    id: "beneficiary-3",
    name: "Bob Wilson",
  },
];

// Mock Invitations
export const MOCK_INVITATIONS: Invitation[] = [
  {
    id: "invitation-1",
    email: "pending@example.com",
    token: "token-123",
    status: "pending",
  },
  {
    id: "invitation-2",
    email: "accepted@example.com",
    token: "token-456",
    status: "accepted",
  },
];

// Mock Payroll Items
export const MOCK_PAYROLL_ITEMS: PayrollItem[] = [
  {
    id: "item-1",
    code: "H_NORM",
    label: "Heures normales",
    type: "hourly",
    is_active: true,
  },
  {
    id: "item-2",
    code: "H_NUIT",
    label: "Heures de nuit",
    type: "hourly",
    is_active: true,
  },
  {
    id: "item-3",
    code: "H_SUP",
    label: "Heures supplémentaires",
    type: "hourly",
    is_active: true,
  },
  {
    id: "item-4",
    code: "ABS_CP",
    label: "Congés payés",
    type: "leave",
    is_active: true,
  },
];

// Mock Payroll Periods
export const MOCK_PAYROLL_PERIODS: PayrollPeriod[] = [
  {
    id: "period-1",
    period: "2026-08",
    status: "open",
  },
  {
    id: "period-2",
    period: "2026-07",
    status: "closed",
    closed_at: "2026-08-05T10:00:00.000000Z",
  },
];

// Mock Payroll Item Mappings
export const MOCK_PAYROLL_MAPPINGS: PayrollItemMapping[] = [
  {
    id: "mapping-1",
    payroll_item_id: "item-1",
    target_software: "sage100",
    target_code: "1000",
  },
  {
    id: "mapping-2",
    payroll_item_id: "item-2",
    target_software: "sage100",
    target_code: "1100",
  },
  {
    id: "mapping-3",
    payroll_item_id: "item-1",
    target_software: "silae",
    target_code: "HSN",
  },
];

// Mock Payroll Profiles
export const MOCK_PAYROLL_PROFILES: PayrollProfile[] = [
  {
    id: "profile-1",
    name: "Export Sage 100",
    format: "fixed_width",
    encoding: "latin1",
    include_header: false,
  },
  {
    id: "profile-2",
    name: "CSV générique",
    format: "csv",
    encoding: "utf-8",
    separator: ";",
    decimal_separator: ",",
    decimal_places: 2,
    include_header: true,
  },
];

// Mock Payroll Lines
export const MOCK_PAYROLL_LINES: PayrollLine[] = [
  {
    id: "line-1",
    employee_id: "user-2",
    period: "2026-08",
    canonical_code: "H_NORM",
    quantity_minutes: 8400,
    unit: "HEURE",
    payroll_number: "1001",
    payroll_file: "DOS-01",
    establishment: "Site de Mamoudzou",
    generated_at: "2026-09-01T09:00:00.000000Z",
  },
  {
    id: "line-2",
    employee_id: "user-2",
    period: "2026-08",
    canonical_code: "H_NUIT",
    quantity_minutes: 480,
    unit: "HEURE",
    payroll_number: "1001",
    payroll_file: "DOS-01",
    establishment: "Site de Mamoudzou",
    generated_at: "2026-09-01T09:00:00.000000Z",
  },
  {
    id: "line-3",
    employee_id: "user-3",
    period: "2026-08",
    canonical_code: "H_NORM",
    quantity_minutes: 7200,
    unit: "HEURE",
    payroll_number: "1002",
    payroll_file: "DOS-02",
    establishment: "Site de Dzoumogné",
    generated_at: "2026-09-01T09:00:00.000000Z",
  },
];

// Mock Payroll Files
export const MOCK_PAYROLL_FILES: PayrollFile[] = [
  {
    id: "file-1",
    number: "DOS-01",
    establishments: ["Site de Mamoudzou"],
  },
  {
    id: "file-2",
    number: "DOS-02",
    establishments: ["Site de Dzoumogné"],
  },
];

// Mock Payroll Allocation Preview
export const MOCK_PAYROLL_ALLOCATION: PayrollAllocationPreview = {
  period: "2026-08",
  night_window: { start: "21:00", end: "06:00" },
  employees: [
    {
      employee_id: "user-2",
      employee_name: "Jane Smith",
      payroll_number: "1001",
      elements: [
        { code: "H_NORM", minutes: 8400, unit: "HEURE" },
        { code: "H_NUIT", minutes: 480, unit: "HEURE" },
      ],
      meta: {
        worked_minutes: 9600,
        quota_minutes: 8400,
        overage_minutes: 1200,
        ignored_pointages: 0,
      },
    },
    {
      employee_id: "user-3",
      employee_name: "Bob Wilson",
      payroll_number: "1002",
      elements: [{ code: "H_NORM", minutes: 7200, unit: "HEURE" }],
      meta: {
        worked_minutes: 7200,
        quota_minutes: 8400,
        overage_minutes: 0,
        ignored_pointages: 1,
      },
    },
  ],
};

// Mock Tenant Settings
export const MOCK_TENANT_SETTINGS: TenantSettings = {
  id: "tenant-1",
  company_name: "Demo Company",
  company_email: "contact@democompany.com",
  phone: "+1234567890",
  address: "123 Main St, City, Country",
  timezone: "UTC",
};

// Mock Webhooks
export const MOCK_WEBHOOKS: WebhookSubscription[] = [
  {
    id: "webhook-1",
    url: "https://example.com/webhooks/payroll",
    events: ["export.ready", "period.closed"],
  },
  {
    id: "webhook-2",
    url: "https://example.com/webhooks/invoice",
    events: ["invoice.paid", "invoice.overdue"],
  },
];

// Mock Webhook Deliveries
export const MOCK_WEBHOOK_DELIVERIES: WebhookDelivery[] = [
  {
    id: "delivery-1",
    webhook_id: "webhook-1",
    event: "invoice.paid",
    status: "success",
    attempts: 1,
    response_code: 200,
    response: "OK",
    delivered_at: "2026-11-10T09:30:00Z",
  },
  {
    id: "delivery-2",
    webhook_id: "webhook-1",
    event: "invoice.overdue",
    status: "failed",
    attempts: 6,
    response_code: 500,
    response: "Internal Server Error",
    delivered_at: "2026-11-12T15:12:00Z",
  },
];

// Mock Reports
export const MOCK_REPORTS: Report[] = [
  {
    id: "report-1",
    status: "completed",
    download_url: "/reports/payroll-august-2026.pdf",
  },
  {
    id: "report-2",
    status: "completed",
    download_url: "/reports/payroll-july-2026.pdf",
  },
  {
    id: "report-3",
    status: "pending",
  },
];

// Mock Tenant
export const MOCK_TENANT: Tenant = {
  id: "tenant-1",
  name: "Demo Company",
};

// Mock Tenant Dashboard — miroir de TenantService::dashboard()
export const MOCK_TENANT_DASHBOARD = {
  tenant: { id: "demo-tenant", name: "Aide Domicile Mayotte", status: "active" },
  employees: 38,
  team: 42,
  beneficiaries: 92,
  pointages_today: 12,
  open_missions: 8,
  minutes_this_month: 74700,
  expires_on: "2027-01-31",
  sessions: { total: 92, completed: 84 },
  anomalies: 3,
  weekly_hours: [
    { day: "Lun.", hours: 142 },
    { day: "Mar.", hours: 168 },
    { day: "Mer.", hours: 154 },
    { day: "Jeu.", hours: 181 },
    { day: "Ven.", hours: 176 },
    { day: "Sam.", hours: 92 },
    { day: "Dim.", hours: 34 },
  ],
  weekly_sessions: [
    { day: "Lun.", completed: 78, planned: 86 },
    { day: "Mar.", completed: 84, planned: 92 },
    { day: "Mer.", completed: 81, planned: 88 },
    { day: "Jeu.", completed: 89, planned: 94 },
    { day: "Ven.", completed: 86, planned: 90 },
    { day: "Sam.", completed: 42, planned: 48 },
    { day: "Dim.", completed: 18, planned: 24 },
  ],
  status_distribution: { completed: 72, in_progress: 16, anomaly: 8, not_started: 4 },
  recent_sessions: [
    {
      employee: "Fatima M'Bae",
      beneficiary: "Mme Mariam Saïd",
      time: "08:30",
      status: "completed",
      date: "2026-09-10",
    },
    {
      employee: "Ibrahim Ali",
      beneficiary: "M. Moussa Ahamada",
      time: "09:12",
      status: "anomaly",
      date: "2026-09-10",
    },
    {
      employee: "Zainaba Saïd",
      beneficiary: "Mme Salima Y.",
      time: "10:05",
      status: "in_progress",
      date: "2026-09-10",
    },
    {
      employee: "Moussa Ahamada",
      beneficiary: "Mme Fatima M'Bae",
      time: "11:20",
      status: "completed",
      date: "2026-09-10",
    },
  ],
  team_today: [
    { name: "Fatima M'Bae", area: "Mamoudzou", state: "En intervention" },
    { name: "Ibrahim Ali", area: "Sada", state: "Terminé" },
    { name: "Zainaba Saïd", area: "Koungou", state: "En intervention" },
  ],
};

// Mock Platform Dashboard — miroir de PlatformDashboardService::overview()
export const MOCK_PLATFORM_DASHBOARD = {
  tenants: { total: 245, active: 221, trial: 16, suspended: 8 },
  users: 1543,
  pointages_today: 84,
  active_subscriptions: 128,
  available_plans: 3,
  new_tenants_this_month: 4,
  mrr: "44800.00",
  arr: "537600.00",
  mrr_growth: 5.4,
};

// Mock MRR Analytics — miroir de PlatformDashboardService::mrr()
export const MOCK_MRR_ANALYTICS = {
  mrr: "44800.00",
  arr: "537600.00",
  active_subscriptions: 128,
  average_per_tenant: "350.00",
  previous_mrr: "42500.00",
  growth: 5.4,
  history: [
    { month: "Mars", mrr: 31200 },
    { month: "Avr.", mrr: 34800 },
    { month: "Mai", mrr: 36500 },
    { month: "Juin", mrr: 38900 },
    { month: "Juil.", mrr: 41200 },
    { month: "Août", mrr: 42500 },
    { month: "Sept.", mrr: 44800 },
  ],
};

// Mock Plan Distribution — miroir de PlatformDashboardService::planDistribution()
export const MOCK_PLAN_DISTRIBUTION = {
  total: 128,
  distribution: [
    {
      plan_id: "business-standard",
      plan: "Business Standard",
      tenants: 64,
      share: 50.0,
      mrr: "22400.00",
    },
    {
      plan_id: "enterprise-pro",
      plan: "Enterprise Pro",
      tenants: 42,
      share: 32.8,
      mrr: "16800.00",
    },
    { plan_id: "starter-care", plan: "Starter Care", tenants: 22, share: 17.2, mrr: "5600.00" },
  ],
};

// Mock Subscriptions
export const MOCK_SUBSCRIPTIONS = [
  {
    id: "sub-1",
    company: "Hopital de Mamoudzou",
    plan: "Enterprise Pro",
    status: "Actif",
    renewal: "12/10/2024",
  },
  {
    id: "sub-2",
    company: "Clinique de Mamoudzou",
    plan: "Business Standard",
    status: "Actif",
    renewal: "05/02/2025",
  },
  {
    id: "sub-3",
    company: "Assoc. Aide aux Séniors",
    plan: "Starter Care",
    status: "Suspendu",
    renewal: "Expiré",
  },
];

// Mock Audit Logs — miroir des actions réellement journalisées (AuditLogger)
export const MOCK_AUDIT_LOGS = [
  {
    id: "9f2c1a00-1000-4000-8000-000000000001",
    action: "platform.settings.updated",
    actor_id: "u-admin-1",
    actor_role: "super_admin",
    tenant_id: null,
    target_type: "platform_settings",
    target_id: null,
    ip: "197.11.220.4",
    impersonated_by: null,
    created_at: "2026-09-16T07:48:02.000000Z",
  },
  {
    id: "9f2c1a00-1000-4000-8000-000000000002",
    action: "subscription.plan_changed",
    actor_id: "u-admin-1",
    actor_role: "super_admin",
    tenant_id: "t-hopital-mamoudzou",
    target_type: "subscription",
    target_id: "sub-1",
    ip: "197.11.220.4",
    impersonated_by: null,
    created_at: "2026-09-15T15:22:41.000000Z",
  },
  {
    id: "9f2c1a00-1000-4000-8000-000000000003",
    action: "auth.impersonate",
    actor_id: "u-admin-1",
    actor_role: "super_admin",
    tenant_id: "t-hopital-mamoudzou",
    target_type: "tenant",
    target_id: "t-hopital-mamoudzou",
    ip: "197.11.220.4",
    impersonated_by: null,
    created_at: "2026-09-15T14:05:17.000000Z",
  },
  {
    id: "9f2c1a00-1000-4000-8000-000000000004",
    action: "auth.login_failed",
    actor_id: null,
    actor_role: null,
    tenant_id: null,
    target_type: null,
    target_id: null,
    ip: "88.173.60.12",
    impersonated_by: null,
    created_at: "2026-09-15T11:37:55.000000Z",
  },
  {
    id: "9f2c1a00-1000-4000-8000-000000000005",
    action: "gdpr.exported",
    actor_id: null,
    actor_role: null,
    tenant_id: null,
    target_type: "users",
    target_id: "u-employee-12",
    ip: null,
    impersonated_by: null,
    created_at: "2026-09-14T20:10:08.000000Z",
  },
  {
    id: "9f2c1a00-1000-4000-8000-000000000006",
    action: "subscription.suspended",
    actor_id: "u-admin-1",
    actor_role: "super_admin",
    tenant_id: "t-aide-seniors",
    target_type: "subscription",
    target_id: "sub-3",
    ip: "197.11.220.4",
    impersonated_by: null,
    created_at: "2026-09-14T09:02:33.000000Z",
  },
  {
    id: "9f2c1a00-1000-4000-8000-000000000007",
    action: "tenant.anonymized",
    actor_id: null,
    actor_role: null,
    tenant_id: "t-clinique-mamoudzou",
    target_type: "tenants",
    target_id: "t-clinique-mamoudzou",
    ip: null,
    impersonated_by: null,
    created_at: "2026-09-12T16:44:59.000000Z",
  },
  {
    id: "9f2c1a00-1000-4000-8000-000000000008",
    action: "auth.logout",
    actor_id: "u-tenant-admin-2",
    actor_role: "tenant_admin",
    tenant_id: "t-hopital-mamoudzou",
    target_type: null,
    target_id: null,
    ip: "197.11.220.9",
    impersonated_by: "u-admin-1",
    created_at: "2026-09-12T08:15:26.000000Z",
  },
];

// Generic paginated response helper
export function createMockPaginatedResponse<T>(
  data: T[],
  page: number = 1,
  perPage: number = 20,
): PaginatedResponse<T> {
  const total = data.length;
  const lastPage = Math.ceil(total / perPage);
  const start = (page - 1) * perPage;
  const end = start + perPage;

  return {
    data: data.slice(start, end),
    pagination: {
      current_page: page,
      per_page: perPage,
      total,
      last_page: lastPage,
    },
  };
}

// Mock data repository
export const MOCK_DATA = {
  users: [MOCK_USER],
  permissions: MOCK_PERMISSIONS,
  plans: MOCK_PLANS,
  pointages: MOCK_POINTAGES,
  invoices: MOCK_INVOICES,
  invoiceLines: MOCK_INVOICE_LINES,
  teamMembers: MOCK_TEAM_MEMBERS,
  beneficiaries: MOCK_BENEFICIARIES,
  invitations: MOCK_INVITATIONS,
  payrollItems: MOCK_PAYROLL_ITEMS,
  payrollPeriods: MOCK_PAYROLL_PERIODS,
  payrollMappings: MOCK_PAYROLL_MAPPINGS,
  payrollProfiles: MOCK_PAYROLL_PROFILES,
  payrollLines: MOCK_PAYROLL_LINES,
  payrollFiles: MOCK_PAYROLL_FILES,
  payrollAllocation: MOCK_PAYROLL_ALLOCATION,
  webhooks: MOCK_WEBHOOKS,
  reports: MOCK_REPORTS,
  platformDashboard: MOCK_PLATFORM_DASHBOARD,
  mrrAnalytics: MOCK_MRR_ANALYTICS,
  planDistribution: MOCK_PLAN_DISTRIBUTION,
  subscriptions: MOCK_SUBSCRIPTIONS,
  auditLogs: MOCK_AUDIT_LOGS,
};
