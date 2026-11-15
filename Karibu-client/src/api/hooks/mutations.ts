import { useState } from "react";
import { useKaribuApi } from "../react-provider";
import { isMockAuthEnabled } from "../config";
import { KaribuApiManager } from "../index";
import type {
  BeneficiaryCreateRequest,
  InvitationCreateRequest,
  PlanCreateRequest,
  PayrollItemCreateRequest,
  PayrollItemUpdateRequest,
  PayrollItemMappingRequest,
  PayrollPeriodCreateRequest,
  PayrollPeriodUpdateRequest,
  PayrollProfileRequest,
  PayrollExportRequest,
  PayrollLineRequest,
  PayrollAllocationRequest,
  PayrollFileRequest,
  TenantCreateRequest,
  UserCreateRequest,
  WebhookCreateRequest,
  WebhookUpdateRequest,
} from "../types";

interface MutationState<T> {
  status: "idle" | "pending" | "success" | "error";
  data: T | null;
  error: Error | null;
}

type MutationFn<T, Args extends unknown[]> = (
  api: KaribuApiManager,
) => (...args: Args) => Promise<T>;

/**
 * Generic mutation hook wrapping the Karibu API manager.
 * Does NOT fall back to mock data on failure (mutations must surface errors).
 */
function useApiMutation<T, Args extends unknown[]>(mutationFn: MutationFn<T, Args>) {
  const karibuApi = useKaribuApi();
  const [state, setState] = useState<MutationState<T>>({
    status: "idle",
    data: null,
    error: null,
  });

  const execute = async (...args: Args): Promise<T> => {
    setState({ status: "pending", data: null, error: null });

    // Mode mock : aucune écriture ne part, on simule un succès pour garder
    // l'interface utilisable (le rafraîchissement des listes sert les mocks).
    if (isMockAuthEnabled()) {
      await new Promise((resolve) => setTimeout(resolve, 300));
      const stub = {} as T;
      setState({ status: "success", data: stub, error: null });
      return stub;
    }

    try {
      const result = await mutationFn(karibuApi)(...args);
      setState({ status: "success", data: result, error: null });
      return result;
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error));
      setState({ status: "error", data: null, error: err });
      throw err;
    }
  };

  const reset = () => {
    setState({ status: "idle", data: null, error: null });
  };

  return { execute, reset, ...state };
}

// ============================================================================
// Authentication
// ============================================================================

export function useLogin() {
  return useApiMutation(
    (api) => (email: string, password: string) => api.auth.login({ email, password }),
  );
}

export function useLogout() {
  return useApiMutation((api) => () => api.auth.logout());
}

export function useChangePassword() {
  return useApiMutation(
    (api) => (currentPassword: string | null, password: string) =>
      api.auth.changePassword({
        mot_de_passe_actuel: currentPassword ?? "",
        nouveau_mot_de_passe: password,
      }),
  );
}

// ============================================================================
// Team / Employees / Beneficiaries
// ============================================================================

export function useCreateTeamMember() {
  return useApiMutation((api) => (request: UserCreateRequest) => api.team.addTeamMember(request));
}

export function useUpdateTeamMember() {
  return useApiMutation(
    (api) => (userId: string, request: Record<string, unknown>) =>
      api.team.updateTeamMember(userId, request),
  );
}

export function useDeleteTeamMember() {
  return useApiMutation((api) => (userId: string) => api.team.removeTeamMember(userId));
}

export function useHardDeleteTeamMember() {
  return useApiMutation((api) => (userId: string) => api.team.hardRemoveTeamMember(userId));
}

export function useCreateBeneficiary() {
  return useApiMutation(
    (api) => (request: BeneficiaryCreateRequest) => api.team.createBeneficiary(request),
  );
}

export function useUpdateBeneficiary() {
  return useApiMutation(
    (api) => (beneficiaryId: string, request: Record<string, unknown>) =>
      api.team.updateBeneficiary(beneficiaryId, request),
  );
}

export function useDeleteBeneficiary() {
  return useApiMutation(
    (api) => (beneficiaryId: string) => api.team.deleteBeneficiary(beneficiaryId),
  );
}

export function useUploadBeneficiarySignature() {
  return useApiMutation(
    (api) => (beneficiaryId: string, signature: string) =>
      api.team.uploadBeneficiarySignature(beneficiaryId, signature),
  );
}

// ============================================================================
// Invitations
// ============================================================================

export function useSendInvitation() {
  return useApiMutation(
    (api) => (request: InvitationCreateRequest) => api.team.sendInvitation(request),
  );
}

export function useCancelInvitation() {
  return useApiMutation((api) => (invitationId: string) => api.team.cancelInvitation(invitationId));
}

// ============================================================================
// Pointages
// ============================================================================

export function useRecordArrival() {
  return useApiMutation((api) => () => api.pointages.recordArrival());
}

export function useRecordDeparture() {
  return useApiMutation((api) => () => api.pointages.recordDeparture());
}

export function useRecordDepartureForPointage() {
  return useApiMutation(
    (api) => (pointageId: string) => api.pointages.recordDepartureForPointage(pointageId),
  );
}

export function useCreatePointage() {
  return useApiMutation(
    (api) => (request: Record<string, unknown>) => api.pointages.createPointage(request),
  );
}

export function useUpdatePointage() {
  return useApiMutation(
    (api) => (pointageId: string, request: Record<string, unknown>) =>
      api.pointages.updatePointage(pointageId, request),
  );
}

export function useDeletePointage() {
  return useApiMutation((api) => (pointageId: string) => api.pointages.deletePointage(pointageId));
}

export function useResolvePointageAnomaly() {
  return useApiMutation(
    (api) =>
      (
        pointageId: string,
        anomalyId: string,
        request: { action: "resolved" | "dismissed"; note?: string | undefined },
      ) =>
        api.pointages.resolvePointageAnomaly(pointageId, anomalyId, request),
  );
}

// ============================================================================
// Plans
// ============================================================================

export function useCreatePlan() {
  return useApiMutation((api) => (request: PlanCreateRequest) => api.plans.createPlan(request));
}

export function useUpdatePlan() {
  return useApiMutation(
    (api) => (planId: string, request: Record<string, unknown>) =>
      api.plans.updatePlan(planId, request),
  );
}

export function useDeletePlan() {
  return useApiMutation((api) => (planId: string) => api.plans.deletePlan(planId));
}

// ============================================================================
// Invoices
// ============================================================================

export function usePayInvoice() {
  return useApiMutation(
    (api) => (invoiceId: string, amount: number, paymentMethod?: string) =>
      api.invoices.payInvoice(
        invoiceId,
        paymentMethod ? { amount, payment_method: paymentMethod } : { amount },
      ),
  );
}

// ============================================================================
// Admin - Subscriptions
// ============================================================================

export function useCreateSubscription() {
  return useApiMutation(
    (api) => (request: Record<string, unknown>) => api.admin.createSubscription(request),
  );
}

export function useUpdateSubscription() {
  return useApiMutation(
    (api) => (subscriptionId: string, request: Record<string, unknown>) =>
      api.admin.updateSubscription(subscriptionId, request),
  );
}

export function useDeleteSubscription() {
  return useApiMutation(
    (api) => (subscriptionId: string) => api.admin.deleteSubscription(subscriptionId),
  );
}

export function useChangeTenantPlan() {
  return useApiMutation(
    (api) => (tenantId: string, planId: string) => api.admin.changeTenantPlan(tenantId, planId),
  );
}

export function useRenewTenantSubscription() {
  return useApiMutation(
    (api) => (tenantId: string, days: number) => api.admin.renewTenantSubscription(tenantId, days),
  );
}

export function useSuspendTenantSubscription() {
  return useApiMutation(
    (api) => (tenantId: string) => api.admin.suspendTenantSubscription(tenantId),
  );
}

export function useReactivateTenantSubscription() {
  return useApiMutation(
    (api) => (tenantId: string) => api.admin.reactivateTenantSubscription(tenantId),
  );
}

// ============================================================================
// Admin - Tenants
// ============================================================================

export function useCreateTenant() {
  return useApiMutation((api) => (request: TenantCreateRequest) => api.admin.createTenant(request));
}

export function useUpdateTenant() {
  return useApiMutation(
    (api) => (tenantId: string, request: Record<string, unknown>) =>
      api.admin.updateTenant(tenantId, request),
  );
}

export function useDeleteTenant() {
  return useApiMutation((api) => (tenantId: string) => api.admin.deleteTenant(tenantId));
}

export function useImpersonateTenant() {
  return useApiMutation((api) => (tenantId: string) => api.admin.impersonateTenant(tenantId));
}

// ============================================================================
// Tenant Settings
// ============================================================================

export function useUpdateTenantSettings() {
  return useApiMutation(
    (api) => (settings: Record<string, unknown>) => api.tenants.updateTenantSettings(settings),
  );
}

export function useUploadTenantLogo() {
  return useApiMutation((api) => (file: File) => api.tenants.uploadTenantLogo(file));
}

// ============================================================================
// Paie (payroll)
// ============================================================================

export function useCreatePayrollItem() {
  return useApiMutation(
    (api) => (request: PayrollItemCreateRequest) => api.payroll.createPayrollItem(request),
  );
}

export function useUpdatePayrollItem() {
  return useApiMutation(
    (api) => (itemId: string, request: PayrollItemUpdateRequest) =>
      api.payroll.updatePayrollItem(itemId, request),
  );
}

export function useDeletePayrollItem() {
  return useApiMutation((api) => (itemId: string) => api.payroll.deletePayrollItem(itemId));
}

export function useCreatePayrollMapping() {
  return useApiMutation(
    (api) => (request: PayrollItemMappingRequest) => api.payroll.createPayrollMapping(request),
  );
}

export function useUpdatePayrollMapping() {
  return useApiMutation(
    (api) => (mappingId: string, request: Partial<PayrollItemMappingRequest>) =>
      api.payroll.updatePayrollMapping(mappingId, request),
  );
}

export function useDeletePayrollMapping() {
  return useApiMutation(
    (api) => (mappingId: string) => api.payroll.deletePayrollMapping(mappingId),
  );
}

export function useCreatePayrollPeriod() {
  return useApiMutation(
    (api) => (request: PayrollPeriodCreateRequest) => api.payroll.createPayrollPeriod(request),
  );
}

export function useUpdatePayrollPeriod() {
  return useApiMutation(
    (api) => (periodId: string, request: PayrollPeriodUpdateRequest) =>
      api.payroll.updatePayrollPeriod(periodId, request),
  );
}

export function useDeletePayrollPeriod() {
  return useApiMutation((api) => (periodId: string) => api.payroll.deletePayrollPeriod(periodId));
}

export function useCreatePayrollProfile() {
  return useApiMutation(
    (api) => (request: PayrollProfileRequest) => api.payroll.createPayrollProfile(request),
  );
}

export function useUpdatePayrollProfile() {
  return useApiMutation(
    (api) => (profileId: string, request: Partial<PayrollProfileRequest>) =>
      api.payroll.updatePayrollProfile(profileId, request),
  );
}

export function useDeletePayrollProfile() {
  return useApiMutation(
    (api) => (profileId: string) => api.payroll.deletePayrollProfile(profileId),
  );
}

export function useCreatePayrollExport() {
  return useApiMutation(
    (api) => (request: PayrollExportRequest) => api.payroll.createPayrollExport(request),
  );
}

export function useGeneratePayrollAllocation() {
  return useApiMutation(
    (api) => (request: PayrollAllocationRequest) => api.payroll.generatePayrollAllocation(request),
  );
}

export function useCreatePayrollLine() {
  return useApiMutation(
    (api) => (request: PayrollLineRequest) => api.payroll.createPayrollLine(request),
  );
}

export function useUpdatePayrollLine() {
  return useApiMutation(
    (api) => (lineId: string, request: Partial<PayrollLineRequest>) =>
      api.payroll.updatePayrollLine(lineId, request),
  );
}

export function useDeletePayrollLine() {
  return useApiMutation((api) => (lineId: string) => api.payroll.deletePayrollLine(lineId));
}

export function useCreatePayrollFile() {
  return useApiMutation(
    (api) => (request: PayrollFileRequest) => api.payroll.createPayrollFile(request),
  );
}

export function useUploadPayrollFile() {
  return useApiMutation(
    (api) => (file: File, additionalData?: Record<string, unknown>) =>
      api.payroll.uploadPayrollFile(file, additionalData),
  );
}

export function useUpdatePayrollFile() {
  return useApiMutation(
    (api) => (fileId: string, request: PayrollFileRequest) =>
      api.payroll.updatePayrollFile(fileId, request),
  );
}

export function useDeletePayrollFile() {
  return useApiMutation((api) => (fileId: string) => api.payroll.deletePayrollFile(fileId));
}

// ============================================================================
// Webhooks sortants (tenant_admin)
// ============================================================================

export function useCreateWebhook() {
  return useApiMutation(
    (api) => (request: WebhookCreateRequest) => api.webhooks.createWebhook(request),
  );
}

export function useUpdateWebhook() {
  return useApiMutation(
    (api) => (webhookId: string, request: WebhookUpdateRequest) =>
      api.webhooks.updateWebhook(webhookId, request),
  );
}

export function useDeleteWebhook() {
  return useApiMutation((api) => (webhookId: string) => api.webhooks.deleteWebhook(webhookId));
}

export function useRegenerateWebhookSecret() {
  return useApiMutation(
    (api) => (webhookId: string) => api.webhooks.regenerateWebhookSecret(webhookId),
  );
}
