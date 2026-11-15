import { useState } from "react";
import { Download, FileDown } from "lucide-react";
import { useSafePayrollProfiles } from "@/api/hooks/safe-hooks";
import { useCreatePayrollExport } from "@/api/hooks/mutations";
import type { PayrollExportResult } from "@/api/types";
import { downloadBase64File } from "@/lib/download";
import {
  SectionHeader,
  formatPeriod,
  currentPeriod,
  TARGET_SOFTWARE_LABELS,
  inputClass,
} from "./shared";

/**
 * Génère le fichier d'export du mois pour le logiciel de paie cible,
 * puis le remet à l'utilisateur (le contenu arrive en base64).
 */
export function ExportSection() {
  const [period, setPeriod] = useState(currentPeriod());
  const [profileId, setProfileId] = useState("");
  const [result, setResult] = useState<PayrollExportResult | null>(null);
  const [notice, setNotice] = useState("");

  const { data: profilesData } = useSafePayrollProfiles({ page: 1, per_page: 100 });
  const profiles = profilesData?.data ?? [];
  const exportMutation = useCreatePayrollExport();

  const handleGenerate = async () => {
    setNotice("");
    setResult(null);
    try {
      const exportResult = await exportMutation.execute({
        period,
        ...(profileId ? { profile_id: profileId } : {}),
      });
      setResult(exportResult);
    } catch (error) {
      setNotice(
        error instanceof Error
          ? error.message
          : "La génération de l'export a échoué. Avez-vous figé la ventilation du mois ?",
      );
    }
  };

  const handleDownload = () => {
    if (!result) return;
    downloadBase64File(result.filename, result.mime_type, result.content_base64);
  };

  return (
    <section className="flex flex-col gap-lg">
      <SectionHeader
        title="Export vers le logiciel de paie"
        description="Génère le fichier du mois (Sage 100, Silae ou CSV) à partir des lignes figées."
      />

      <div className="flex flex-col gap-sm rounded-xl bg-surface-container-lowest p-md shadow-sm md:flex-row md:items-end">
        <label className="flex flex-1 flex-col gap-xs">
          <span className="text-caption text-on-surface-variant">Période</span>
          <input
            className={inputClass}
            type="month"
            value={period}
            onChange={(event) => setPeriod(event.target.value)}
          />
        </label>
        <label className="flex flex-1 flex-col gap-xs">
          <span className="text-caption text-on-surface-variant">Profil d'export</span>
          <select
            className={inputClass}
            value={profileId}
            onChange={(event) => setProfileId(event.target.value)}
          >
            <option value="">Profil par défaut du tenant</option>
            {profiles.map((profile) => (
              <option key={profile.id} value={profile.id}>
                {profile.name}
              </option>
            ))}
          </select>
        </label>
        <button
          className="flex items-center justify-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
          disabled={exportMutation.status === "pending"}
          onClick={handleGenerate}
          type="button"
        >
          <FileDown className="size-4" />
          {exportMutation.status === "pending" ? "Génération…" : "Générer l'export"}
        </button>
      </div>

      {notice && (
        <div className="rounded-lg bg-error-container px-md py-sm text-on-error-container">
          {notice}
        </div>
      )}

      {result && (
        <div className="rounded-xl bg-surface-container-lowest p-md shadow-sm">
          <h3 className="font-headline-md text-headline-md text-on-surface">
            Export prêt — {formatPeriod(period)}
          </h3>
          <dl className="mt-sm grid gap-sm text-body-md md:grid-cols-3">
            <div>
              <dt className="text-caption text-on-surface-variant">Fichier</dt>
              <dd className="text-on-surface">{result.filename}</dd>
            </div>
            <div>
              <dt className="text-caption text-on-surface-variant">Logiciel cible</dt>
              <dd className="text-on-surface">
                {TARGET_SOFTWARE_LABELS[result.target_software] ?? result.target_software}
              </dd>
            </div>
            <div>
              <dt className="text-caption text-on-surface-variant">Lignes exportées</dt>
              <dd className="text-on-surface">{result.lines}</dd>
            </div>
          </dl>

          {result.warnings.length > 0 && (
            <div className="mt-md rounded-lg bg-warning-container p-md text-body-md text-on-warning-container">
              <p className="font-label-md">Avertissements à vérifier avant l'import :</p>
              <ul className="mt-xs list-inside list-disc">
                {result.warnings.map((warning) => (
                  <li key={warning}>{warning}</li>
                ))}
              </ul>
            </div>
          )}

          <button
            className="mt-md flex items-center gap-xs rounded-full bg-primary px-lg py-sm text-on-primary"
            onClick={handleDownload}
            type="button"
          >
            <Download className="size-4" />
            Télécharger le fichier
          </button>
        </div>
      )}
    </section>
  );
}
