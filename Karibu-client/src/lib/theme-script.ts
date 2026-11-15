/** Local storage key shared by the init script and the ThemeProvider. */
export const THEME_STORAGE_KEY = "karibu-theme";

/**
 * Runs in the root shell's <head>, before the body paints: applies the stored
 * explicit choice or the OS preference so the app never flashes in the wrong
 * theme. Kept in sync with ThemeProvider's resolution rules.
 */
export const themeInitScript = `(function(){try{var s=localStorage.getItem(${JSON.stringify(
  THEME_STORAGE_KEY,
)});var t=(s==="light"||s==="dark")?s:(window.matchMedia("(prefers-color-scheme: light)").matches?"light":"dark");document.documentElement.setAttribute("data-theme",t);}catch(e){document.documentElement.setAttribute("data-theme","dark");}})();`;
