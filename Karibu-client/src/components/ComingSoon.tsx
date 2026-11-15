import { AdminLayout } from "@/components/AdminLayout";
import type { UserRole } from "@/lib/auth";
import type { LucideIcon } from "lucide-react";

export function ComingSoon({
  title,
  description,
  icon: Icon,
  allowedRoles,
  statusTitle = "Bientôt disponible",
  statusDescription = "Ce module est en cours de préparation. Les données seront affichées ici dès son activation.",
}: {
  title: string;
  description: string;
  icon: LucideIcon;
  allowedRoles?: readonly UserRole[];
  statusTitle?: string;
  statusDescription?: string;
}) {
  return (
    <AdminLayout allowedRoles={allowedRoles}>
      <div className="flex w-full flex-col px-lg py-xl">
        <header className="mb-xl">
          <h1 className="mb-xs font-display-lg text-display-lg text-on-background">{title}</h1>
          <p className="max-w-2xl font-body-lg text-body-lg text-on-surface-variant">
            {description}
          </p>
        </header>
        <div className="flex flex-col items-center justify-center gap-md rounded-xl bg-surface-container-lowest p-xl shadow-md">
          <Icon className="size-12 text-primary" />
          <p className="font-headline-md text-headline-md text-on-surface">{statusTitle}</p>
          <p className="max-w-md text-center font-body-md text-body-md text-on-surface-variant">
            {statusDescription}
          </p>
        </div>
      </div>
    </AdminLayout>
  );
}
