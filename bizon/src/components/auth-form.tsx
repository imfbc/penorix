"use client";

import { useTranslations } from "next-intl";
import { useActionState } from "react";
import { signInAction, signInWithGoogleAction, signUpAction, type AuthState } from "@/app/[locale]/(auth)/actions";
import { Alert, Button, Field, Input } from "@/components/ui";
import { Link } from "@/i18n/navigation";

export function AuthForm({
  mode,
  brand,
  next,
  initialError,
  configured,
}: {
  mode: "login" | "signup";
  brand: string;
  next?: string;
  initialError?: string;
  configured: boolean;
}) {
  const t = useTranslations("auth");
  const tErr = useTranslations("errors");
  const [state, action, pending] = useActionState<AuthState, FormData>(
    mode === "login" ? signInAction : signUpAction,
    undefined,
  );

  if (state?.checkEmail) {
    return (
      <div className="space-y-3">
        <h1 className="text-2xl font-semibold text-brand-900">{t("checkEmailTitle")}</h1>
        <p className="text-muted">{t("checkEmailBody", { email: state.checkEmail })}</p>
      </div>
    );
  }

  const errorKey = state?.error ?? (initialError === "callback" ? "callback" : initialError ? "generic" : undefined);
  const isLogin = mode === "login";

  return (
    <div className="space-y-6">
      <div className="space-y-1">
        <h1 className="text-2xl font-semibold text-brand-900">{isLogin ? t("loginTitle") : t("signupTitle")}</h1>
        <p className="text-muted">{isLogin ? t("loginSubtitle") : t("signupSubtitle", { brand })}</p>
      </div>

      {!configured && <Alert tone="info">{t("notConfigured")}</Alert>}
      {errorKey && <Alert>{tErr(errorKey as Parameters<typeof tErr>[0])}</Alert>}

      <form action={signInWithGoogleAction}>
        {next && <input type="hidden" name="next" value={next} />}
        <Button type="submit" variant="secondary" className="w-full" disabled={!configured}>
          <GoogleIcon />
          {t("google")}
        </Button>
      </form>

      <div className="flex items-center gap-3 text-sm text-muted">
        <span className="h-px flex-1 bg-line" />
        {t("or")}
        <span className="h-px flex-1 bg-line" />
      </div>

      <form action={action} className="space-y-4">
        {next && <input type="hidden" name="next" value={next} />}
        <Field label={t("email")} htmlFor="email">
          <Input id="email" name="email" type="email" autoComplete="email" required inputMode="email" defaultValue={state?.email} />
        </Field>
        <Field label={t("password")} htmlFor="password" hint={isLogin ? undefined : t("passwordHint")}>
          <Input
            id="password"
            name="password"
            type="password"
            autoComplete={isLogin ? "current-password" : "new-password"}
            required
            minLength={8}
            maxLength={72}
          />
        </Field>
        <Button type="submit" className="w-full" disabled={pending || !configured}>
          {isLogin ? t("submitLogin") : t("submitSignup")}
        </Button>
      </form>

      <p className="text-center text-sm text-muted">
        {isLogin ? t("noAccount", { brand }) : t("haveAccount")}{" "}
        <Link href={isLogin ? "/signup" : "/login"} className="font-medium text-brand-700 underline">
          {isLogin ? t("submitSignup") : t("submitLogin")}
        </Link>
      </p>
    </div>
  );
}

function GoogleIcon() {
  return (
    <svg aria-hidden viewBox="0 0 24 24" className="size-5">
      <path fill="#4285F4" d="M23.49 12.27c0-.79-.07-1.54-.19-2.27H12v4.51h6.47c-.29 1.48-1.14 2.73-2.4 3.58v3h3.86c2.26-2.09 3.56-5.17 3.56-8.82z" />
      <path fill="#34A853" d="M12 24c3.24 0 5.95-1.08 7.93-2.91l-3.86-3c-1.08.72-2.45 1.16-4.07 1.16-3.13 0-5.78-2.11-6.73-4.96H1.29v3.09C3.26 21.3 7.31 24 12 24z" />
      <path fill="#FBBC05" d="M5.27 14.29c-.25-.72-.38-1.49-.38-2.29s.14-1.57.38-2.29V6.62H1.29C.47 8.24 0 10.06 0 12s.47 3.76 1.29 5.38l3.98-3.09z" />
      <path fill="#EA4335" d="M12 4.75c1.77 0 3.35.61 4.6 1.8l3.42-3.42C17.95 1.19 15.24 0 12 0 7.31 0 3.26 2.7 1.29 6.62l3.98 3.09C6.22 6.86 8.87 4.75 12 4.75z" />
    </svg>
  );
}
