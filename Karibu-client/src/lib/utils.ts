import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

/**
 * Nom affichable d'un compte : l'API porte `first_name` et `last_name`, jamais
 * un `name` unique.
 */
export function fullName(person: {
  first_name?: string | null | undefined;
  last_name?: string | null | undefined;
  name?: string | null | undefined;
}): string {
  const composed = [person.first_name, person.last_name].filter(Boolean).join(" ");
  return composed || person.name || "";
}
