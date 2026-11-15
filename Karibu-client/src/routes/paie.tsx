import { createFileRoute } from "@tanstack/react-router";
import { useState } from "react";
import { AdminLayout } from "@/components/AdminLayout";
import { VentilationSection } from "@/components/paie/VentilationSection";
import { PeriodsSection } from "@/components/paie/PeriodsSection";
import { PayrollLinesSection } from "@/components/paie/PayrollLinesSection";
import { ExportSection } from "@/components/paie/ExportSection";
import { PayrollItemsSection } from "@/components/paie/PayrollItemsSection";
import { MappingsSection } from "@/components/paie/MappingsSection";
import { ProfilesSection } from "@/components/paie/ProfilesSection";
import { PayrollFilesSection } from "@/components/paie/PayrollFilesSection";

const TABS = [
  { id: "ventilation", label: "Ventilation" },
  { id: "lignes", label: "Lignes de paie" },
  { id: "export", label: "Export" },
  { id: "periodes", label: "Périodes" },
  { id: "rubriques", label: "Rubriques" },
  { id: "mappings", label: "Mappings" },
  { id: "profils", label: "Profils d'export" },
  { id: "dossiers", label: "Dossiers de paie" },
] as const;

type TabId = (typeof TABS)[number]["id"];

export const Route = createFileRoute("/paie")({
  component: Paie,
  head: () => ({
    meta: [
      { title: "Paie — Karibu Dagoni" },
      {
        name: "description",
        content: "Ventilation des pointages et export vers le logiciel de paie.",
      },
    ],
  }),
});

function Paie() {
  const [activeTab, setActiveTab] = useState<TabId>("ventilation");
  const [linesRefreshKey, setLinesRefreshKey] = useState(0);

  return (
    <AdminLayout allowedRoles={["tenant_admin"]}>
      <div className="min-h-screen px-lg py-xl">
        <div className="mx-auto flex max-w-container-max flex-col gap-lg">
          <header>
            <h1 className="font-display-lg text-display-lg text-primary">Paie</h1>
            <p className="mt-xs font-body-lg text-on-surface-variant">
              Ventilation des pointages en rubriques et export vers votre logiciel de paie (Sage
              100, Silae, CSV).
            </p>
          </header>

          <nav className="flex flex-wrap gap-xs" role="tablist">
            {TABS.map((tab) => (
              <button
                aria-selected={activeTab === tab.id}
                className={`rounded-full px-md py-sm text-label-md ${
                  activeTab === tab.id
                    ? "bg-primary text-on-primary"
                    : "bg-surface-container-high text-on-surface hover:text-primary"
                }`}
                key={tab.id}
                onClick={() => setActiveTab(tab.id)}
                role="tab"
                type="button"
              >
                {tab.label}
              </button>
            ))}
          </nav>

          {activeTab === "ventilation" && (
            <VentilationSection onGenerated={() => setLinesRefreshKey((key) => key + 1)} />
          )}
          {activeTab === "lignes" && <PayrollLinesSection refreshKey={linesRefreshKey} />}
          {activeTab === "export" && <ExportSection />}
          {activeTab === "periodes" && <PeriodsSection />}
          {activeTab === "rubriques" && <PayrollItemsSection />}
          {activeTab === "mappings" && <MappingsSection />}
          {activeTab === "profils" && <ProfilesSection />}
          {activeTab === "dossiers" && <PayrollFilesSection />}
        </div>
      </div>
    </AdminLayout>
  );
}
