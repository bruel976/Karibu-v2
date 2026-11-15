import { ApiClient } from "../utils/client";
import {
  TeamUser,
  UserCreateRequest,
  UserUpdateRequest,
  Invitation,
  InvitationCreateRequest,
  Beneficiary,
  BeneficiaryCreateRequest,
  BeneficiaryUpdateRequest,
  BeneficiarySignature,
  PaginatedResponse,
} from "../types";

export class TeamService {
  constructor(private client: ApiClient) {}

  // Team Members
  async listTeamMembers(params?: Record<string, unknown>): Promise<PaginatedResponse<TeamUser>> {
    const response = await this.client.get<PaginatedResponse<TeamUser>>("/tenant/team", { params });
    return response;
  }

  async getTeamMember(userId: string): Promise<TeamUser> {
    const response = await this.client.get<TeamUser>(`/tenant/team/${userId}`);
    return response;
  }

  async addTeamMember(request: UserCreateRequest): Promise<TeamUser> {
    const response = await this.client.post<TeamUser>("/tenant/team", request);
    return response;
  }

  async updateTeamMember(userId: string, request: UserUpdateRequest): Promise<TeamUser> {
    const response = await this.client.patch<TeamUser>(`/tenant/team/${userId}`, request);
    return response;
  }

  async hardRemoveTeamMember(userId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/tenant/team/${userId}/hard`);
    return response;
  }

  async removeTeamMember(userId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/tenant/team/${userId}`);
    return response;
  }

  // Invitations
  async listInvitations(params?: Record<string, unknown>): Promise<PaginatedResponse<Invitation>> {
    const response = await this.client.get<PaginatedResponse<Invitation>>("/tenant/invitations", {
      params,
    });
    return response;
  }

  async getInvitation(invitationId: string): Promise<Invitation> {
    const response = await this.client.get<Invitation>(`/tenant/invitations/${invitationId}`);
    return response;
  }

  async sendInvitation(request: InvitationCreateRequest): Promise<Invitation> {
    const response = await this.client.post<Invitation>("/tenant/invitations", request);
    return response;
  }

  async cancelInvitation(invitationId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/invitations/${invitationId}`,
    );
    return response;
  }

  // Beneficiaries
  async listBeneficiaries(
    params?: Record<string, unknown>,
  ): Promise<PaginatedResponse<Beneficiary>> {
    const response = await this.client.get<PaginatedResponse<Beneficiary>>(
      "/tenant/beneficiaries",
      { params },
    );
    return response;
  }

  async getBeneficiary(beneficiaryId: string): Promise<Beneficiary> {
    const response = await this.client.get<Beneficiary>(`/tenant/beneficiaries/${beneficiaryId}`);
    return response;
  }

  async createBeneficiary(request: BeneficiaryCreateRequest): Promise<Beneficiary> {
    const response = await this.client.post<Beneficiary>("/tenant/beneficiaries", request);
    return response;
  }

  async updateBeneficiary(
    beneficiaryId: string,
    request: BeneficiaryUpdateRequest,
  ): Promise<Beneficiary> {
    const response = await this.client.patch<Beneficiary>(
      `/tenant/beneficiaries/${beneficiaryId}`,
      request,
    );
    return response;
  }

  async deleteBeneficiary(beneficiaryId: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(
      `/tenant/beneficiaries/${beneficiaryId}`,
    );
    return response;
  }

  async uploadBeneficiarySignature(
    beneficiaryId: string,
    signature: string,
  ): Promise<BeneficiarySignature> {
    const response = await this.client.put<BeneficiarySignature>(
      `/tenant/beneficiaries/${beneficiaryId}/signature`,
      { signature },
    );
    return response;
  }
}
