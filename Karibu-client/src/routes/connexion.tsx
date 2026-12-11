import { createFileRoute, Link, Navigate, useNavigate } from "@tanstack/react-router";
import { useState, type FormEvent, type InputHTMLAttributes } from "react";
import { ArrowLeft, Eye, EyeOff, KeyRound, LogIn, RefreshCw, ShieldCheck } from "lucide-react";
import { LOGO_URL } from "@/components/AdminLayout";
import { ThemeToggle } from "@/components/ThemeToggle";
import { isMockAuthEnabled } from "@/api/config";
import { MOCK_LOGIN_HINTS, useAuth, type AuthUser } from "@/lib/auth";

export const Route = createFileRoute("/connexion")({
  component: Connexion,
  head: () => ({
    meta: [
      { title: "Connexion — Karibu Dagoni" },
      { name: "description", content: "Connectez-vous à votre espace Karibu Dagoni." },
    ],
  }),
});

type Step = "login" | "otp-identifiant" | "otp-code" | "password";

const OTP_SENT_MESSAGE =
  "Si cet identifiant correspond à un compte actif, un code vient de lui être envoyé.";

function Connexion() {
  const navigate = useNavigate();
  const { user, login, requestOtp, verifyOtp, definePassword } = useAuth();
  const [step, setStep] = useState<Step>("login");
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [showNewPassword, setShowNewPassword] = useState(false);
  const [showConfirmPassword, setShowConfirmPassword] = useState(false);
  const [identifiant, setIdentifiant] = useState("");
  const [otpCode, setOtpCode] = useState("");
  const [newPassword, setNewPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [otpUser, setOtpUser] = useState<AuthUser | null>(null);
  const [error, setError] = useState("");
  const [info, setInfo] = useState("");

  // Pendant le parcours OTP, l'utilisateur est déjà authentifié (jetons stockés)
  // : on ne redirige vers le tableau de bord que depuis l'écran de login.
  if (user && step === "login") {
    return <Navigate to="/dashboard" replace />;
  }

  const submitLogin = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setError("");
    setIsSubmitting(true);
    try {
      const authenticated = await login(email.trim(), password);
      if (authenticated) {
        void navigate({ to: "/dashboard", replace: true });
      } else {
        setError("Email ou mot de passe incorrect.");
      }
    } catch {
      setError("Email ou mot de passe incorrect.");
    } finally {
      setIsSubmitting(false);
    }
  };

  const submitIdentifiant = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setError("");
    setInfo("");
    setIsSubmitting(true);
    const normalizedIdentifiant = identifiant.trim();
    try {
      await requestOtp(normalizedIdentifiant);
      setIdentifiant(normalizedIdentifiant);
      setOtpCode("");
      setInfo(OTP_SENT_MESSAGE);
      setStep("otp-code");
    } catch {
      setError("Une erreur est survenue. Veuillez réessayer.");
    } finally {
      setIsSubmitting(false);
    }
  };

  const resendCode = async () => {
    setError("");
    setInfo("");
    setIsSubmitting(true);
    try {
      await requestOtp(identifiant.trim());
      setInfo(OTP_SENT_MESSAGE);
    } catch {
      setError("Une erreur est survenue. Veuillez réessayer.");
    } finally {
      setIsSubmitting(false);
    }
  };

  const submitCode = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setError("");
    setInfo("");
    setIsSubmitting(true);
    try {
      const authenticated = await verifyOtp(identifiant.trim(), otpCode.trim());
      if (authenticated) {
        setOtpUser(authenticated);
        setNewPassword("");
        setConfirmPassword("");
        setStep("password");
      } else {
        setError("Ce code est invalide ou expiré.");
      }
    } catch {
      setError("Ce code est invalide ou expiré.");
    } finally {
      setIsSubmitting(false);
    }
  };

  const submitPassword = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setError("");
    setInfo("");

    const minLength = otpUser?.role === "employee" ? 10 : 12;
    if (newPassword.length > 72) {
      setError("Le mot de passe ne doit pas dépasser 72 caractères.");
      return;
    }
    if (newPassword.length < minLength) {
      setError(`Le mot de passe doit contenir au moins ${minLength} caractères.`);
      return;
    }
    if (newPassword !== confirmPassword) {
      setError("Les deux mots de passe ne correspondent pas.");
      return;
    }

    setIsSubmitting(true);
    try {
      const defined = await definePassword(newPassword);
      if (defined) {
        setInfo("Votre mot de passe est défini.");
        void navigate({ to: "/dashboard", replace: true });
      } else {
        setError(
          "Le mot de passe n'a pas pu être défini. Vérifiez les exigences (longueur minimale, mot de passe non compromis) puis réessayez.",
        );
      }
    } catch {
      setError("Une erreur est survenue. Veuillez réessayer.");
    } finally {
      setIsSubmitting(false);
    }
  };

  const fillDemo = (demoEmail: string, demoPassword: string) => {
    setEmail(demoEmail);
    setPassword(demoPassword);
    setError("");
  };

  const resetToLogin = () => {
    setStep("login");
    setError("");
    setInfo("");
    setOtpCode("");
    setNewPassword("");
    setConfirmPassword("");
  };

  const inputClass =
    "rounded-xl border border-glass bg-glass px-sm py-sm outline-none focus:border-primary focus:bg-glass-strong";
  const primaryButtonClass =
    "rounded-full bg-primary px-lg py-sm font-label-md text-on-primary hover:bg-primary-container disabled:opacity-60";
  const backButtonClass =
    "inline-flex items-center gap-xs font-label-md text-on-surface-variant hover:text-on-surface";

  const minPasswordLength = otpUser?.role === "employee" ? 10 : 12;

  return (
    <main className="relative flex min-h-screen items-center justify-center overflow-hidden bg-transparent px-md py-xl">
      <div className="pointer-events-none absolute left-[8%] top-[12%] h-64 w-64 rounded-full bg-primary/20 blur-3xl" />
      <div className="pointer-events-none absolute bottom-[8%] right-[12%] h-72 w-72 rounded-full bg-tertiary/15 blur-3xl" />
      <div className="absolute right-md top-md z-10 md:right-lg md:top-lg">
        <ThemeToggle className="bg-glass border border-glass backdrop-blur-xl" />
      </div>
      <div className="relative grid w-full max-w-5xl overflow-hidden rounded-3xl border border-glass-border-strong bg-glass shadow-2xl backdrop-blur-[40px] md:grid-cols-2">
        <section className="border-b border-glass bg-primary/[0.14] p-xl text-on-primary-container backdrop-blur-[40px] md:border-b-0 md:border-r">
          <Link className="flex items-center gap-sm" to="/">
            <img alt="Karibu Dagoni" className="h-10 w-auto" src={LOGO_URL} />
            <span className="font-label-md">KARIBU DAGONI</span>
          </Link>
          <div className="mt-xl">
            <img
              alt="Illustration de sécurité et de connexion"
              className="mx-auto mb-lg h-80 w-full object-contain md:h-[28rem]"
              src="/login_image-removebg-preview.png"
            />
            <h1 className="mt-md font-headline-lg text-headline-lg">Votre espace de gestion</h1>
            <p className="mt-sm font-body-md text-on-primary-container/75">
              Accédez aux outils adaptés à votre rôle et à votre entreprise.
            </p>
          </div>
        </section>
        <section className="bg-glass-faint p-xl backdrop-blur-[40px]">
          {step === "login" && (
            <>
              <h2 className="font-headline-md text-headline-md text-on-surface">Se connecter</h2>
              <p className="mt-xs font-body-md text-on-surface-variant">
                Utilisez vos identifiants Karibu Dagoni.
              </p>
              <form className="mt-lg flex flex-col gap-md" onSubmit={submitLogin}>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-on-surface">Adresse email</span>
                  <input
                    className={inputClass}
                    placeholder="ex. nom@entreprise.fr"
                    required
                    type="email"
                    value={email}
                    onChange={(event) => setEmail(event.target.value)}
                  />
                </label>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-on-surface">Mot de passe</span>
                  <PasswordInput
                    className={inputClass}
                    placeholder="Votre mot de passe"
                    required
                    show={showPassword}
                    onToggle={() => setShowPassword((visible) => !visible)}
                    value={password}
                    onChange={(event) => setPassword(event.target.value)}
                  />
                </label>
                {error && (
                  <p className="rounded-lg bg-error-container px-sm py-sm text-caption text-on-error-container">
                    {error}
                  </p>
                )}
                <button className={primaryButtonClass} disabled={isSubmitting} type="submit">
                  {isSubmitting ? "Connexion..." : "Se connecter"}
                </button>
                <button
                  className="inline-flex items-center justify-center gap-xs rounded-full border border-glass px-lg py-sm font-label-md text-on-surface hover:bg-glass-hover-strong disabled:opacity-60"
                  onClick={() => {
                    setStep("otp-identifiant");
                    setError("");
                    setInfo("");
                  }}
                  type="button"
                >
                  <KeyRound className="size-4" />
                  Première connexion ? Recevoir un code
                </button>
              </form>
              {isMockAuthEnabled() && (
                <div className="mt-xl rounded-2xl border border-glass bg-glass-faint p-md backdrop-blur-xl">
                  <p className="font-label-md text-on-surface">Comptes de démonstration</p>
                  <div className="mt-sm flex flex-col gap-sm">
                    {MOCK_LOGIN_HINTS.map((demo) => (
                      <button
                        className="flex items-center justify-between rounded-xl border border-glass bg-glass-faint px-sm py-sm text-left hover:bg-glass-hover-strong"
                        key={demo.email}
                        onClick={() => fillDemo(demo.email, demo.password)}
                        type="button"
                      >
                        <span>
                          <strong className="block text-body-sm text-on-surface">
                            {demo.role}
                          </strong>
                          <span className="text-caption text-on-surface-variant">{demo.email}</span>
                        </span>
                        <LogIn className="size-5 text-primary" />
                      </button>
                    ))}
                  </div>
                </div>
              )}
            </>
          )}

          {step === "otp-identifiant" && (
            <>
              <h2 className="font-headline-md text-headline-md text-on-surface">
                Première connexion
              </h2>
              <p className="mt-xs font-body-md text-on-surface-variant">
                Saisissez l'identifiant de votre compte : nous vous enverrons un code de
                vérification.
              </p>
              <form className="mt-lg flex flex-col gap-md" onSubmit={submitIdentifiant}>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-on-surface">
                    E-mail ou numéro de téléphone
                  </span>
                  <input
                    className={inputClass}
                    placeholder="ex. nom@entreprise.fr ou +262 639 00 00 00"
                    required
                    type="text"
                    value={identifiant}
                    onChange={(event) => setIdentifiant(event.target.value)}
                  />
                </label>
                {error && (
                  <p className="rounded-lg bg-error-container px-sm py-sm text-caption text-on-error-container">
                    {error}
                  </p>
                )}
                <button className={primaryButtonClass} disabled={isSubmitting} type="submit">
                  {isSubmitting ? "Envoi..." : "Recevoir le code"}
                </button>
                <button className={backButtonClass} onClick={resetToLogin} type="button">
                  <ArrowLeft className="size-4" />
                  Retour à la connexion
                </button>
              </form>
            </>
          )}

          {step === "otp-code" && (
            <>
              <h2 className="font-headline-md text-headline-md text-on-surface">
                Saisissez le code reçu
              </h2>
              <p className="mt-xs font-body-md text-on-surface-variant">
                Un code à 6 chiffres a été envoyé à votre adresse e-mail ou par SMS.
              </p>
              <form className="mt-lg flex flex-col gap-md" onSubmit={submitCode}>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-on-surface">Code de vérification</span>
                  <input
                    className={`${inputClass} text-center text-headline-md tracking-[0.5em]`}
                    inputMode="numeric"
                    maxLength={6}
                    pattern="[0-9]{6}"
                    placeholder="••••••"
                    required
                    type="text"
                    value={otpCode}
                    onChange={(event) => setOtpCode(event.target.value)}
                  />
                </label>
                {info && (
                  <p className="rounded-lg bg-secondary-fixed/30 px-sm py-sm text-caption text-on-surface">
                    {info}
                  </p>
                )}
                {error && (
                  <p className="rounded-lg bg-error-container px-sm py-sm text-caption text-on-error-container">
                    {error}
                  </p>
                )}
                <button className={primaryButtonClass} disabled={isSubmitting} type="submit">
                  {isSubmitting ? "Vérification..." : "Vérifier le code"}
                </button>
                <div className="flex items-center justify-between">
                  <button
                    className="inline-flex items-center gap-xs font-label-md text-on-surface-variant hover:text-on-surface disabled:opacity-60"
                    disabled={isSubmitting}
                    onClick={() => void resendCode()}
                    type="button"
                  >
                    <RefreshCw className="size-4" />
                    Renvoyer le code
                  </button>
                  <button
                    className={backButtonClass}
                    onClick={() => {
                      setStep("otp-identifiant");
                      setError("");
                      setInfo("");
                    }}
                    type="button"
                  >
                    <ArrowLeft className="size-4" />
                    Retour
                  </button>
                </div>
              </form>
            </>
          )}

          {step === "password" && (
            <>
              <h2 className="font-headline-md text-headline-md text-on-surface">
                Définir votre mot de passe
              </h2>
              <p className="mt-xs font-body-md text-on-surface-variant">
                Votre compte est vérifié. Choisissez un mot de passe sécurisé pour vos prochaines
                connexions.
              </p>
              <form className="mt-lg flex flex-col gap-md" onSubmit={submitPassword}>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-on-surface">Nouveau mot de passe</span>
                  <PasswordInput
                    className={inputClass}
                    maxLength={72}
                    minLength={minPasswordLength}
                    required
                    show={showNewPassword}
                    onToggle={() => setShowNewPassword((visible) => !visible)}
                    value={newPassword}
                    onChange={(event) => setNewPassword(event.target.value)}
                  />
                </label>
                <label className="flex flex-col gap-xs">
                  <span className="font-label-md text-on-surface">Confirmer le mot de passe</span>
                  <PasswordInput
                    className={inputClass}
                    maxLength={72}
                    minLength={minPasswordLength}
                    required
                    show={showConfirmPassword}
                    onToggle={() => setShowConfirmPassword((visible) => !visible)}
                    value={confirmPassword}
                    onChange={(event) => setConfirmPassword(event.target.value)}
                  />
                </label>
                <p className="flex items-start gap-xs text-caption text-on-surface-variant">
                  <ShieldCheck className="mt-[2px] size-4 shrink-0 text-primary" />
                  Au moins {minPasswordLength} caractères
                  {otpUser?.role === "employee"
                    ? ""
                    : " (règles renforcées pour les administrateurs)"}
                  , 72 caractères maximum.
                </p>
                {info && (
                  <p className="rounded-lg bg-secondary-fixed/30 px-sm py-sm text-caption text-on-surface">
                    {info}
                  </p>
                )}
                {error && (
                  <p className="rounded-lg bg-error-container px-sm py-sm text-caption text-on-error-container">
                    {error}
                  </p>
                )}
                <button className={primaryButtonClass} disabled={isSubmitting} type="submit">
                  {isSubmitting ? "Enregistrement..." : "Définir le mot de passe"}
                </button>
              </form>
            </>
          )}
        </section>
      </div>
    </main>
  );
}

type PasswordInputProps = InputHTMLAttributes<HTMLInputElement> & {
  show: boolean;
  onToggle: () => void;
};

function PasswordInput({ className, show, onToggle, ...props }: PasswordInputProps) {
  return (
    <div className="relative">
      <input
        {...props}
        className={`${className ?? ""} w-full pr-10`}
        type={show ? "text" : "password"}
      />
      <button
        aria-label={show ? "Masquer le mot de passe" : "Afficher le mot de passe"}
        aria-pressed={show}
        className="absolute inset-y-0 right-1 flex items-center px-1 text-on-surface-variant transition-colors hover:text-on-surface"
        onClick={onToggle}
        type="button"
      >
        {show ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
      </button>
    </div>
  );
}
