// Messages d'erreur présentables à l'utilisateur final.
//
// L'enveloppe d'erreur de l'API ({ error: { code, message, details? } }) met
// l'information utile d'une VALIDATION_FAILED dans `details`
// ({ champ: [messages] }) — `message` n'est que le générique « Les données
// envoyées sont invalides. ». Ce module recompose un message champ par champ,
// en français : les messages de validation Laravel arrivent en anglais (la
// locale de l'API est `en`).
//
// Logique miroir de celle de l'app mobile
// (mobile/lib/core/api/api_error_messages.dart) : garder les deux catalogues
// alignés.

import type { ApiError } from "../types";

/**
 * Erreur HTTP réellement `Error` : les routes font `error instanceof Error`,
 * qu'un objet littéral ne satisfait pas — elles retombaient sur leur texte de
 * repli au lieu d'afficher le message du serveur.
 */
export class ApiRequestError extends Error implements ApiError {
  readonly code: string;
  readonly details?: unknown;
  readonly status: number;

  constructor(code: string, message: string, status: number, details?: unknown) {
    super(message);
    this.name = "ApiRequestError";
    this.code = code;
    this.status = status;
    this.details = details;
  }
}

/** Libellés français des champs validés côté serveur. */
const FIELD_LABELS: Record<string, string> = {
  identifiant: "L’identifiant",
  code: "Le code",
  email: "L’adresse email",
  phone: "Le numéro de téléphone",
  name: "Le nom",
  first_name: "Le prénom",
  last_name: "Le nom",
  password: "Le mot de passe",
  mot_de_passe: "Le mot de passe",
  mot_de_passe_actuel: "Le mot de passe actuel",
  nouveau_mot_de_passe: "Le nouveau mot de passe",
  referent_phone: "Le téléphone du référent",
  referent_email: "L’email du référent",
  referent_first_name: "Le prénom du référent",
  referent_last_name: "Le nom du référent",
  address: "L’adresse",
  siret: "Le numéro SIRET",
  logo: "Le logo",
  signature: "La signature",
  photo: "La photo",
  date: "La date",
  start_date: "La date de début",
  end_date: "La date de fin",
  role: "Le rôle",
  period: "La période",
  url: "L’adresse web",
  signature_required: "La signature exigée",
  geolocation_required: "La géolocalisation exigée",
  sms_notifications: "Les notifications SMS",
  standard_start_time: "L’heure de début standard",
  late_threshold_minutes: "Le seuil de retard",
  min_duration_minutes: "La durée minimale d’une mission",
  payroll_target_software: "Le logiciel de paie cible",
  payroll_management_mode: "Le mode de gestion de la paie",
  payroll_night_start: "Le début de la plage de nuit (paie)",
  payroll_night_end: "La fin de la plage de nuit (paie)",
};

const fieldLabel = (field: string): string => FIELD_LABELS[field] ?? field.replace(/[_.]/g, " ");

/**
 * Traduit les motifs de validation Laravel en formulation française neutre.
 * Un message sans motif connu (personnalisé côté serveur, déjà français)
 * ressort tel quel.
 */
const VALIDATION_PATTERNS: Array<[RegExp, (m: RegExpMatchArray) => string]> = [
  [/has already been taken/i, () => "cette valeur est déjà utilisée"],
  [/field is required/i, () => "ce champ est obligatoire"],
  [/must be at least (\d+) characters/i, (m) => `doit contenir au moins ${m[1]} caractères`],
  [/may not be greater than (\d+) characters/i, (m) => `ne doit pas dépasser ${m[1]} caractères`],
  [
    /must be between (\d+) and (\d+) characters/i,
    (m) => `doit contenir entre ${m[1]} et ${m[2]} caractères`,
  ],
  [/must be a valid email/i, () => "doit être une adresse email valide"],
  [/must be a valid date/i, () => "doit être une date valide"],
  [/must be a valid URL/i, () => "doit être une adresse web valide"],
  [/field format is invalid|format is invalid/i, () => "n’a pas le bon format"],
  [/must be a number|must be an integer|must be a numeric/i, () => "doit être un nombre"],
  [/must be a string/i, () => "doit être un texte"],
  [/must be an image/i, () => "doit être une image"],
  [/confirmation does not match/i, () => "ne correspond pas à la confirmation"],
  [/may not be greater than ([\d.,]+)/i, (m) => `ne doit pas dépasser ${m[1]}`],
  [/must be at least ([\d.,]+)/i, (m) => `doit être au moins ${m[1]}`],
  [/is prohibited/i, () => "ne doit pas être renseigné"],
];

export function translateValidationMessage(raw: string): string {
  const msg = raw.trim();
  for (const [pattern, render] of VALIDATION_PATTERNS) {
    const match = msg.match(pattern);
    if (match) return render(match);
  }
  return msg;
}

/**
 * Construit un message utilisateur à partir du `details` d'une
 * VALIDATION_FAILED. Renvoie `null` si le détail n'est pas une liste
 * champ → messages exploitable. Limité à 3 champs, un message par champ.
 */
export function composeValidationMessage(details: unknown): string | null {
  if (typeof details !== "object" || details === null || Array.isArray(details)) {
    return null;
  }

  const parts: string[] = [];
  for (const [field, raw] of Object.entries(details)) {
    if (parts.length >= 3) {
      parts.push("…");
      break;
    }
    const first = Array.isArray(raw) ? raw[0] : raw;
    if (typeof first !== "string" || first.trim() === "") continue;
    const translated = translateValidationMessage(first);
    const endsSentence = /[.!?…]$/.test(translated);
    parts.push(`${fieldLabel(field)} : ${translated}${endsSentence ? "" : "."}`);
  }

  return parts.length > 0 ? parts.join(" ") : null;
}

/**
 * Message à afficher pour une erreur quelconque : détail de validation
 * recomposé si présent, sinon le message de l'erreur, sinon un repli neutre.
 */
export function userMessageForError(
  error: unknown,
  fallback = "Une erreur est survenue. Veuillez réessayer.",
): string {
  if (error instanceof ApiRequestError) {
    const composed = composeValidationMessage(error.details);
    if (composed) return composed;
    return error.message || fallback;
  }
  if (error instanceof Error && error.message) return error.message;
  return fallback;
}
