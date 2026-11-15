import { ApiClient } from "../utils/client";
import {
  LoginRequest,
  LoginResponse,
  RefreshTokenRequest,
  OtpRequest,
  OtpVerifyRequest,
  InvitationAcceptRequest,
  ChangePasswordRequest,
  ChangePasswordResponse,
  EmailChangeRequest,
  EmailConfirmRequest,
  User,
  Permission,
  Session,
  MeResponse,
} from "../types";

export class AuthService {
  constructor(private client: ApiClient) {}

  async login(request: LoginRequest): Promise<LoginResponse> {
    const response = await this.client.post<LoginResponse>("/auth/login", request);
    return response;
  }

  async refresh(request: RefreshTokenRequest): Promise<LoginResponse> {
    const response = await this.client.post<LoginResponse>("/auth/refresh", request);
    return response;
  }

  async requestOtp(request: OtpRequest): Promise<{ message: string }> {
    const response = await this.client.post<{ message: string }>("/auth/otp/request", request);
    return response;
  }

  async verifyOtp(request: OtpVerifyRequest): Promise<LoginResponse> {
    const response = await this.client.post<LoginResponse>("/auth/otp/verify", request);
    return response;
  }

  async acceptInvitation(request: InvitationAcceptRequest): Promise<LoginResponse> {
    const response = await this.client.post<LoginResponse>("/auth/invitation/accept", request);
    return response;
  }

  async getCurrentUser(): Promise<MeResponse> {
    const response = await this.client.get<MeResponse>("/auth/me");
    return response;
  }

  async logout(): Promise<{ revoked_sessions: number }> {
    const response = await this.client.post<{ revoked_sessions: number }>("/auth/logout");
    return response;
  }

  async changePassword(request: ChangePasswordRequest): Promise<ChangePasswordResponse> {
    const response = await this.client.post<ChangePasswordResponse>(
      "/auth/change-password",
      request,
    );
    return response;
  }

  async updateProfile(profile: Record<string, unknown>): Promise<User> {
    const response = await this.client.patch<User>("/auth/profile", profile);
    return response;
  }

  async requestEmailChange(request: EmailChangeRequest): Promise<{ message: string }> {
    const response = await this.client.post<{ message: string }>("/auth/email", request);
    return response;
  }

  async confirmEmailChange(request: EmailConfirmRequest): Promise<User> {
    const response = await this.client.post<User>("/auth/email/confirm", request);
    return response;
  }

  async cancelEmailChange(): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>("/auth/email");
    return response;
  }

  async getPermissions(): Promise<Permission[]> {
    const response = await this.client.get<Permission[]>("/auth/permissions");
    return response;
  }

  async getActiveSessions(): Promise<Session[]> {
    const response = await this.client.get<Session[]>("/auth/sessions");
    return response;
  }

  async logout_all_sessions(): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>("/auth/sessions");
    return response;
  }

  async logoutSession(token: string): Promise<{ message: string }> {
    const response = await this.client.delete<{ message: string }>(`/auth/sessions/${token}`);
    return response;
  }
}
