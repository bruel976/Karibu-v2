// API Response Types
export interface ApiResponse<T = unknown> {
  data?: T;
  error?: ApiError;
}

export interface ApiError {
  code: string;
  message: string;
  details?: unknown;
}

export interface PaginatedResponse<T> {
  data: T[];
  pagination: {
    current_page: number;
    per_page: number;
    total: number;
    last_page: number;
  };
}

// Authentication Types
export interface LoginRequest {
  email: string;
  password: string;
}

export interface AuthTokens {
  access_token: string;
  refresh_token: string;
  token_type: string;
  expires_in: number;
  refresh_expires_at: string;
}

// Réponse réelle de POST /auth/login : enveloppe déballée par le client.
export interface LoginResponse {
  user: User;
  role: string;
  permissions: Record<string, string>;
  password_reset_required: boolean;
  tokens: AuthTokens;
}

// Réponse de GET /auth/me : enveloppe déballée par le client.
export interface MeResponse {
  user: User;
  role: string;
  tenant?: Tenant;
  permissions: Record<string, string>;
  password_reset_required: boolean;
  pending_email?: string;
}

export interface RefreshTokenRequest {
  refresh_token: string;
}

export interface OtpRequest {
  identifiant: string;
}

export interface OtpVerifyRequest {
  identifiant: string;
  code: string;
  device_id?: string;
}

export interface InvitationAcceptRequest {
  invitation_token: string;
  password: string;
  password_confirmation: string;
  [key: string]: unknown;
}

export interface ChangePasswordRequest {
  mot_de_passe_actuel?: string;
  nouveau_mot_de_passe: string;
}

// Réponse de POST /auth/change-password : nouveaux jetons (sessions révoquées).
export interface ChangePasswordResponse {
  tokens: AuthTokens;
}

export interface EmailChangeRequest {
  email: string;
}

export interface EmailConfirmRequest {
  code: string;
}

export interface User {
  id: string;
  email: string;
  name?: string;
  role?: string;
  company?: string;
  tenant?: {
    name?: string;
    [key: string]: unknown;
  };
  [key: string]: unknown;
}

export interface Permission {
  name: string;
  description?: string;
}

export interface Session {
  token: string;
  [key: string]: unknown;
}

// GDPR Types
export interface GdprConsent {
  id: string;
  consent: boolean;
  [key: string]: unknown;
}

// Plan Types
export interface Plan {
  id: string;
  name: string;
  monthly_price?: string;
  description?: string | null;
  is_active?: boolean;
  [key: string]: unknown;
}

// Grille publique des forfaits (GET /plans/public, sans authentification).
export interface PublicPlan {
  id: string;
  name: string;
  monthly_price: string;
  description?: string | null;
  [key: string]: unknown;
}

export interface PlanCreateRequest {
  /** Code lisible du forfait (a-z, 0-9, - et _), choisi à la création. */
  id: string;
  name: string;
  monthly_price: number;
  description?: string | null;
  is_active?: boolean;
  [key: string]: unknown;
}

export type PlanUpdateRequest = Partial<PlanCreateRequest>;

export interface PlanOption {
  slug: string;
  name: string;
  [key: string]: unknown;
}

// Pointage Types
export interface PointageAnomaly {
  id: string;
  pointage_session_id?: string | undefined;
  type: string;
  message?: string | undefined;
  status?: "open" | "resolved" | "dismissed" | undefined;
  resolution_note?: string | null | undefined;
  resolved_at?: string | null | undefined;
  resolved_by?: string | null | undefined;
  source?: string | undefined;
  detected_at?: string | undefined;
  [key: string]: unknown;
}

export interface Pointage {
  id: string;
  arrival_time?: string | undefined;
  departure_time?: string | null | undefined;
  date: string;
  status?: "not_started" | "in_progress" | "completed" | "anomaly" | undefined;
  anomalies?: PointageAnomaly[] | undefined;
  [key: string]: unknown;
}

export interface PointageCreateRequest {
  date?: string;
  [key: string]: unknown;
}

export type PointageUpdateRequest = Partial<PointageCreateRequest>;

// Invoice Types
export interface Invoice {
  id: string;
  number: string;
  amount: number;
  status: "pending" | "paid" | "cancelled";
  [key: string]: unknown;
}

export interface InvoiceLine {
  id: string;
  description: string;
  amount: number;
  quantity: number;
  [key: string]: unknown;
}

export interface InvoicePayRequest {
  amount: number;
  payment_method?: string;
}

// Tenant Types
export interface Tenant {
  id: string;
  name: string;
  [key: string]: unknown;
}

export interface TenantCreateRequest {
  name: string;
  [key: string]: unknown;
}

export type TenantUpdateRequest = Partial<TenantCreateRequest>;

export interface TenantSettings {
  id: string;
  [key: string]: unknown;
}

export interface TenantDashboard {
  [key: string]: unknown;
}

export interface TenantLogo {
  url: string;
  [key: string]: unknown;
}

export interface TenantApiKey {
  key: string;
  [key: string]: unknown;
}

// Payroll Types
export const PAYROLL_PERIOD_STATUSES = ["open", "closed"] as const;
export type PayrollPeriodStatus = (typeof PAYROLL_PERIOD_STATUSES)[number];

export const EXPORT_PROFILE_FORMATS = ["csv", "fixed_width", "xlsx"] as const;
export type ExportProfileFormat = (typeof EXPORT_PROFILE_FORMATS)[number];

export const TARGET_SOFTWARES = ["generic", "sage100", "silae"] as const;
export type TargetSoftware = (typeof TARGET_SOFTWARES)[number];

export interface PayrollItem {
  id: string;
  code: string;
  label: string;
  type: string;
  is_active?: boolean;
  is_system?: boolean;
  [key: string]: unknown;
}

export interface PayrollItemCreateRequest {
  code: string;
  label: string;
  type: string;
  is_active?: boolean;
  [key: string]: unknown;
}

export type PayrollItemUpdateRequest = Partial<PayrollItemCreateRequest>;

export interface PayrollItemMapping {
  id: string;
  payroll_item_id: string;
  target_software: string;
  target_code: string;
  [key: string]: unknown;
}

export interface PayrollPeriod {
  id: string;
  period: string;
  status: PayrollPeriodStatus;
  closed_at?: string | null;
  [key: string]: unknown;
}

export interface PayrollPeriodCreateRequest {
  period: string;
  status?: PayrollPeriodStatus;
  [key: string]: unknown;
}

export interface PayrollPeriodUpdateRequest {
  status: PayrollPeriodStatus;
  [key: string]: unknown;
}

export interface PayrollProfile {
  id: string;
  name: string;
  format: ExportProfileFormat;
  encoding?: string | null;
  separator?: string | null;
  decimal_separator?: string | null;
  decimal_places?: number | null;
  include_header?: boolean;
  column_mapping?: Record<string, unknown>[] | null;
  [key: string]: unknown;
}

export interface PayrollProfileTemplate {
  id: string;
  name: string;
  description?: string;
  target_software: string;
  format: ExportProfileFormat;
  [key: string]: unknown;
}

export interface PayrollExportRequest {
  period: string;
  profile_id?: string;
  [key: string]: unknown;
}

export interface PayrollExportResult {
  filename: string;
  mime_type: string;
  content_base64: string;
  lines: number;
  target_software: string;
  warnings: string[];
  [key: string]: unknown;
}

export interface PayrollLine {
  id: string;
  employee_id: string;
  period: string;
  canonical_code: string;
  quantity_minutes: number;
  unit: string;
  payroll_number?: string | null;
  payroll_file?: string | null;
  establishment?: string | null;
  generated_at?: string;
  [key: string]: unknown;
}

export interface PayrollAllocationElement {
  code: string;
  minutes: number;
  unit: string;
  [key: string]: unknown;
}

export interface PayrollAllocationEmployee {
  employee_id: string;
  employee_name: string;
  payroll_number?: string | null;
  elements: PayrollAllocationElement[];
  meta: Record<string, unknown> & { ignored_pointages?: number };
  [key: string]: unknown;
}

export interface PayrollAllocationPreview {
  period: string;
  night_window: { start: string; end: string };
  employees: PayrollAllocationEmployee[];
  [key: string]: unknown;
}

export interface PayrollAllocationGenerateResult {
  period: string;
  employees: number;
  lines_written: number;
  lines_removed: number;
  [key: string]: unknown;
}

export interface PayrollItemMappingRequest {
  payroll_item_id: string;
  target_software: string;
  target_code: string;
  [key: string]: unknown;
}

export interface PayrollProfileRequest {
  name: string;
  format: ExportProfileFormat;
  encoding?: string | null;
  separator?: string | null;
  decimal_separator?: string | null;
  decimal_places?: number | null;
  include_header?: boolean;
  column_mapping?: Record<string, unknown>[] | null;
  [key: string]: unknown;
}

export interface PayrollLineRequest {
  employee_id: string;
  period: string;
  canonical_code: string;
  quantity_minutes: number;
  unit: string;
  payroll_number?: string | null;
  payroll_file?: string | null;
  establishment?: string | null;
  [key: string]: unknown;
}

export interface PayrollFileRequest {
  number: string;
  establishments?: string[];
  [key: string]: unknown;
}

export interface PayrollAllocationRequest {
  period: string;
  employee_id?: string;
  [key: string]: unknown;
}

// Team/User Types
export interface TeamUser {
  id: string;
  email: string;
  name: string;
  role: string;
  [key: string]: unknown;
}

export interface UserCreateRequest {
  email: string;
  name?: string;
  [key: string]: unknown;
}

export type UserUpdateRequest = Partial<UserCreateRequest>;

// Invitation Types
export interface Invitation {
  id: string;
  email: string;
  token: string;
  status: "pending" | "accepted" | "cancelled";
  [key: string]: unknown;
}

export interface InvitationCreateRequest {
  email: string;
  [key: string]: unknown;
}

// Beneficiary Types
export interface Beneficiary {
  id: string;
  name: string;
  [key: string]: unknown;
}

export interface BeneficiaryCreateRequest {
  first_name?: string | undefined;
  last_name?: string | undefined;
  [key: string]: unknown;
}

export type BeneficiaryUpdateRequest = Partial<BeneficiaryCreateRequest>;

export interface BeneficiarySignature {
  signature: string;
  [key: string]: unknown;
}

// Webhook Types
export interface WebhookSubscription {
  id: string;
  url: string;
  events: string[];
  [key: string]: unknown;
}

export interface WebhookCreateRequest {
  url: string;
  events: string[];
  [key: string]: unknown;
}

export type WebhookUpdateRequest = Partial<WebhookCreateRequest>;

export interface WebhookDelivery {
  id: string;
  status: string;
  response: unknown;
  [key: string]: unknown;
}

// Report Types
export interface Report {
  id: string;
  status: "pending" | "completed" | "failed";
  download_url?: string;
  [key: string]: unknown;
}

// Admin Types
export interface PlatformDashboard {
  [key: string]: unknown;
}

// Réglages plateforme tels que rendus par GET /admin/settings : les secrets
// sont masqués (« •••••••• ») quand ils sont renseignés, et `configured` dit
// si le canal est utilisable.
export interface PlatformSmtpSettings {
  host: string;
  port: number;
  secure: boolean;
  user: string;
  password: string;
  from: string;
  configured: boolean;
}

export interface PlatformTwilioSettings {
  sid: string;
  auth_token: string;
  from: string;
  configured: boolean;
}

export interface PlatformContactSettings {
  email: string;
  phone: string;
  location: string;
}

export type OtpMode = "stub" | "twilio" | "email";

export interface PlatformSettings {
  otp_mode: OtpMode;
  smtp: PlatformSmtpSettings;
  twilio: PlatformTwilioSettings;
  contact: PlatformContactSettings;
  [key: string]: unknown;
}

// GET /admin/settings/public : sous-ensemble lisible sans authentification.
export interface PlatformPublicSettings {
  otp_mode: OtpMode;
  contact: PlatformContactSettings;
  [key: string]: unknown;
}

// PUT /admin/settings : chaque champ est optionnel (patch). Un secret vidé
// (null) est effacé ; un secret absent est conservé.
export interface PlatformSettingsUpdateRequest {
  otp_mode?: OtpMode;
  smtp?: {
    host?: string | null;
    port?: number;
    secure?: boolean;
    user?: string | null;
    password?: string | null;
    from?: string | null;
  };
  twilio?: {
    sid?: string | null;
    auth_token?: string | null;
    from?: string | null;
  };
  contact?: {
    email?: string | null;
    phone?: string | null;
    location?: string | null;
  };
}

export interface TestEmailResult {
  success: boolean;
  to: string;
  message_id: string | null;
  transport: string;
  [key: string]: unknown;
}

export interface Subscription {
  id: string;
  tenant_id?: string;
  plan_id?: string;
  status?: string;
  starts_on?: string;
  ends_on?: string | null;
  [key: string]: unknown;
}

// GET /admin/audit — miroir du modèle AuditLog (app/Models/AuditLog.php).
// La relation `actor` n'est incluse que par GET /admin/audit/{id}.
export interface AuditLog {
  id: string;
  action: string;
  actor_id: string | null;
  actor_role: string | null;
  tenant_id: string | null;
  target_type: string | null;
  target_id: string | null;
  ip: string | null;
  impersonated_by: string | null;
  created_at: string;
  actor?: User | null;
  [key: string]: unknown;
}

export interface GdprRequest {
  id: string;
  type?: string;
  status?: string;
  user_id?: string;
  [key: string]: unknown;
}

export interface AdminInvoice {
  id: string;
  number?: string;
  tenant_id?: string;
  amount?: number;
  status?: "pending" | "paid" | "cancelled";
  [key: string]: unknown;
}

export interface AdminInvoiceLine {
  id: string;
  invoice_id?: string;
  description?: string;
  amount?: number;
  quantity?: number;
  [key: string]: unknown;
}

// Tenant Types (additional)
export interface TenantOption {
  slug: string;
  name?: string;
  enabled?: boolean;
  [key: string]: unknown;
}

// Payroll Types (additional)
export interface PayrollFile {
  id: string;
  number: string;
  establishments?: string[];
  [key: string]: unknown;
}

// Health Check
export interface HealthStatus {
  status: string;
  [key: string]: unknown;
}
