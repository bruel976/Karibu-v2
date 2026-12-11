import { Moon, Sun } from "lucide-react";

import { useTheme } from "@/lib/theme";
import { cn } from "@/lib/utils";

/**
 * Light/dark selector for the Karibu Dagoni design system. Icon visibility is
 * driven by CSS (data-theme variants), so the correct icon renders without
 * JS state and without hydration mismatch: sun in light mode, moon in dark.
 */
export function ThemeToggle({ className }: { className?: string }) {
  const { toggle } = useTheme();

  return (
    <button
      aria-label="Changer de thème"
      className={cn(
        "flex size-10 items-center justify-center rounded-full text-on-surface-variant transition-colors hover:bg-glass-hover-strong hover:text-on-surface",
        className,
      )}
      onClick={toggle}
      title="Changer de thème"
      type="button"
    >
      <Sun className="size-[19px] dark:hidden" strokeWidth={1.8} />
      <Moon className="hidden size-[19px] dark:block" strokeWidth={1.8} />
    </button>
  );
}
