import { createKaribuApi } from "./index";

/**
 * Karibu API Usage Example
 *
 * This file demonstrates how to use the Karibu API client in your application.
 */

// 1. Initialize the API client
const karibuApi = createKaribuApi({
  baseURL: "https://api.karibu.example.com/api",
  timeout: 30000,
  getToken: () => {
    // Get token from your auth store/context
    return localStorage.getItem("access_token");
  },
  onTokenExpired: () => {
    // Handle token expiration
    console.log("Token expired");
    // Redirect to login or refresh token
  },
});

// ============================================
// Authentication Examples
// ============================================

async function authExample() {
  try {
    // Login
    const loginResponse = await karibuApi.auth.login({
      email: "user@example.com",
      password: "password123",
    });

    // Store tokens
    localStorage.setItem("access_token", loginResponse.tokens.access_token);
    localStorage.setItem("refresh_token", loginResponse.tokens.refresh_token);

    // Get current user
    const currentUser = await karibuApi.auth.getCurrentUser();
    console.log("Current user:", currentUser);

    // Get user permissions
    const permissions = await karibuApi.auth.getPermissions();
    console.log("User permissions:", permissions);

    // Change password
    await karibuApi.auth.changePassword({
      mot_de_passe_actuel: "oldPassword",
      nouveau_mot_de_passe: "newPassword123",
    });

    // Logout
    await karibuApi.auth.logout();
  } catch (error) {
    console.error("Auth error:", error);
  }
}

// ============================================
// Plans Examples
// ============================================

async function plansExample() {
  try {
    // Get public plans
    const publicPlans = await karibuApi.plans.getPublicPlans();
    console.log("Public plans:", publicPlans);

    // List all plans
    const plans = await karibuApi.plans.listPlans({ page: 1, per_page: 10 });
    console.log("Plans:", plans);

    // Get specific plan
    const plan = await karibuApi.plans.getPlan("plan-id-123");
    console.log("Plan:", plan);

    // Create plan
    const newPlan = await karibuApi.plans.createPlan({
      id: "premium",
      name: "Premium Plan",
      monthly_price: 99,
      description: "Forfait premium",
    });
    console.log("Created plan:", newPlan);

    // Get plan options
    const options = await karibuApi.plans.getPlanOptions("plan-id-123");
    console.log("Plan options:", options);
  } catch (error) {
    console.error("Plans error:", error);
  }
}

// ============================================
// Pointage (Attendance) Examples
// ============================================

async function pointageExample() {
  try {
    // Record arrival
    const arrival = await karibuApi.pointages.recordArrival();
    console.log("Arrival recorded:", arrival);

    // Record departure
    const departure = await karibuApi.pointages.recordDeparture();
    console.log("Departure recorded:", departure);

    // Get my pointages
    const myPointages = await karibuApi.pointages.getMyPointages({ page: 1 });
    console.log("My pointages:", myPointages);

    // List all pointages
    const allPointages = await karibuApi.pointages.listPointages({ page: 1 });
    console.log("All pointages:", allPointages);
  } catch (error) {
    console.error("Pointage error:", error);
  }
}

// ============================================
// Invoice Examples
// ============================================

async function invoiceExample() {
  try {
    // List invoices
    const invoices = await karibuApi.invoices.listInvoices({ page: 1 });
    console.log("Invoices:", invoices);

    // Get specific invoice
    const invoice = await karibuApi.invoices.getInvoice("invoice-id-123");
    console.log("Invoice:", invoice);

    // Get invoice lines
    const lines = await karibuApi.invoices.getInvoiceLines("invoice-id-123");
    console.log("Invoice lines:", lines);

    // Pay invoice
    const paid = await karibuApi.invoices.payInvoice("invoice-id-123", {
      amount: 1000,
      payment_method: "card",
    });
    console.log("Invoice paid:", paid);
  } catch (error) {
    console.error("Invoice error:", error);
  }
}

// ============================================
// Team Examples
// ============================================

async function teamExample() {
  try {
    // List team members
    const teamMembers = await karibuApi.team.listTeamMembers({ page: 1 });
    console.log("Team members:", teamMembers);

    // Add team member
    const newMember = await karibuApi.team.addTeamMember({
      email: "newmember@example.com",
      name: "New Member",
    });
    console.log("New member added:", newMember);

    // Send invitation
    const invitation = await karibuApi.team.sendInvitation({
      email: "invite@example.com",
    });
    console.log("Invitation sent:", invitation);

    // List invitations
    const invitations = await karibuApi.team.listInvitations({ page: 1 });
    console.log("Invitations:", invitations);

    // List beneficiaries
    const beneficiaries = await karibuApi.team.listBeneficiaries({ page: 1 });
    console.log("Beneficiaries:", beneficiaries);
  } catch (error) {
    console.error("Team error:", error);
  }
}

// ============================================
// Payroll Examples
// ============================================

async function payrollExample() {
  try {
    // List payroll items
    const items = await karibuApi.payroll.listPayrollItems({ page: 1 });
    console.log("Payroll items:", items);

    // Create payroll item
    const item = await karibuApi.payroll.createPayrollItem({
      code: "H_NORM",
      label: "Heures normales",
      type: "hourly",
    });
    console.log("Payroll item created:", item);

    // List payroll periods
    const periods = await karibuApi.payroll.listPayrollPeriods({ page: 1 });
    console.log("Payroll periods:", periods);

    // Create payroll period
    const period = await karibuApi.payroll.createPayrollPeriod({
      period: "2024-08",
    });
    console.log("Payroll period created:", period);

    // Preview payroll allocation
    const preview = await karibuApi.payroll.previewPayrollAllocation({
      period: "2024-08",
    });
    console.log("Payroll allocation preview:", preview);
  } catch (error) {
    console.error("Payroll error:", error);
  }
}

// ============================================
// Tenant Examples
// ============================================

async function tenantExample() {
  try {
    // Get tenant settings
    const settings = await karibuApi.tenants.getTenantSettings();
    console.log("Tenant settings:", settings);

    // Update tenant settings
    const updated = await karibuApi.tenants.updateTenantSettings({
      company_name: "New Company Name",
    });
    console.log("Updated settings:", updated);

    // Get tenant dashboard
    const dashboard = await karibuApi.tenants.getTenantDashboard();
    console.log("Dashboard:", dashboard);

    // Upload tenant logo
    const logoFile = new File(["logo content"], "logo.png", { type: "image/png" });
    const logo = await karibuApi.tenants.uploadTenantLogo(logoFile);
    console.log("Logo uploaded:", logo);

    // Generate API key
    const apiKey = await karibuApi.tenants.generateTenantApiKey();
    console.log("API key:", apiKey.key);
  } catch (error) {
    console.error("Tenant error:", error);
  }
}

// ============================================
// Webhook Examples
// ============================================

async function webhookExample() {
  try {
    // List webhooks
    const webhooks = await karibuApi.webhooks.listWebhooks({ page: 1 });
    console.log("Webhooks:", webhooks);

    // Create webhook
    const webhook = await karibuApi.webhooks.createWebhook({
      url: "https://example.com/webhook",
      events: ["user.created", "invoice.paid"],
    });
    console.log("Webhook created:", webhook);

    // Regenerate webhook secret
    const regenerated = await karibuApi.webhooks.regenerateWebhookSecret("webhook-123");
    console.log("Webhook secret regenerated:", regenerated);

    // List webhook deliveries
    const deliveries = await karibuApi.webhooks.listWebhookDeliveries("webhook-123", {
      page: 1,
    });
    console.log("Webhook deliveries:", deliveries);
  } catch (error) {
    console.error("Webhook error:", error);
  }
}

// ============================================
// Report Examples
// ============================================

async function reportExample() {
  try {
    // Generate report
    const report = await karibuApi.reports.generateReport("payroll", {
      period_id: "period-123",
    });
    console.log("Report generated:", report);

    // Get report status
    const status = await karibuApi.reports.getReportStatus(report.id);
    console.log("Report status:", status);

    // Download report
    if (status.status === "completed" && status.download_url) {
      const blob = await karibuApi.reports.downloadReport(report.id);
      // Save file or process blob
      const url = URL.createObjectURL(blob);
      const link = document.createElement("a");
      link.href = url;
      link.download = "report.pdf";
      link.click();
    }
  } catch (error) {
    console.error("Report error:", error);
  }
}

// ============================================
// Admin Examples
// ============================================

async function adminExample() {
  try {
    // Get platform dashboard
    const dashboard = await karibuApi.admin.getPlatformDashboard();
    console.log("Platform dashboard:", dashboard);

    // Get MRR analytics
    const mrr = await karibuApi.admin.getMRRAnalytics();
    console.log("MRR:", mrr);

    // List all tenants
    const tenants = await karibuApi.admin.listTenants({ page: 1 });
    console.log("All tenants:", tenants);

    // Create tenant
    const newTenant = await karibuApi.admin.createTenant({
      name: "New Company",
    });
    console.log("Tenant created:", newTenant);

    // Impersonate tenant
    const impersonated = await karibuApi.admin.impersonateTenant("tenant-123");
    console.log("Impersonated:", impersonated);

    // List platform options
    const options = await karibuApi.admin.listPlatformOptions({ page: 1 });
    console.log("Platform options:", options);

    // List audit logs
    const auditLogs = await karibuApi.admin.listAuditLogs({ page: 1 });
    console.log("Audit logs:", auditLogs);
  } catch (error) {
    console.error("Admin error:", error);
  }
}

// ============================================
// Error Handling
// ============================================

interface ApiError {
  code: string;
  message: string;
  details?: string;
}

function handleApiError(error: unknown) {
  if (error instanceof Error) {
    const apiError = error as unknown as ApiError;
    console.error("API Error:", {
      code: apiError.code,
      message: apiError.message,
      details: apiError.details,
    });
  } else {
    console.error("Unknown error:", error);
  }
}

export {
  authExample,
  plansExample,
  pointageExample,
  invoiceExample,
  teamExample,
  payrollExample,
  tenantExample,
  webhookExample,
  reportExample,
  adminExample,
};
