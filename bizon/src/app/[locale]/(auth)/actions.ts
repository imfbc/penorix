"use server";

import { getLocale } from "next-intl/server";
import { redirect } from "next/navigation";
import { z } from "zod";
import { mapAuthError, type AuthErrorKey } from "@/lib/auth-errors";
import { getSupabaseEnv } from "@/lib/env";
import { createClient } from "@/lib/supabase/server";
import { getOrigin, safeNext } from "@/lib/urls";

/** `email` is echoed back on errors so the field is not emptied (React resets uncontrolled forms after an action). */
export type AuthState = { error?: AuthErrorKey; checkEmail?: string; email?: string } | undefined;

const emailOf = (formData: FormData) => String(formData.get("email") ?? "").trim();

const credentials = z.object({
  email: z.string().trim().toLowerCase().email(),
  password: z.string().min(8).max(72),
});

export async function signUpAction(_prev: AuthState, formData: FormData): Promise<AuthState> {
  const email = emailOf(formData);
  if (!getSupabaseEnv()) return { error: "not_configured", email };
  const locale = await getLocale();

  const parsed = credentials.safeParse({ email, password: formData.get("password") });
  if (!parsed.success) {
    const emailBad = parsed.error.issues.some((i) => i.path[0] === "email");
    return { error: emailBad ? "invalid_email" : "weak_password", email };
  }

  const supabase = await createClient();
  const origin = await getOrigin();
  const { data, error } = await supabase.auth.signUp({
    ...parsed.data,
    options: {
      data: { locale }, // read by the handle_new_user() trigger to store the language
      emailRedirectTo: `${origin}/auth/callback?next=${encodeURIComponent(`/${locale}/onboarding`)}`,
    },
  });
  if (error) return { error: mapAuthError(error), email };

  // With e-mail confirmation on there is no session yet: ask the user to check their inbox.
  if (!data.session) return { checkEmail: parsed.data.email };
  redirect(`/${locale}/onboarding`);
}

export async function signInAction(_prev: AuthState, formData: FormData): Promise<AuthState> {
  const email = emailOf(formData);
  if (!getSupabaseEnv()) return { error: "not_configured", email };
  const locale = await getLocale();

  const parsed = credentials.safeParse({ email, password: formData.get("password") });
  if (!parsed.success) return { error: "invalid_credentials", email };

  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword(parsed.data);
  if (error) return { error: mapAuthError(error), email };

  // `next` is a full path such as /ko/home (set by the proxy). /home sends people without a company to /onboarding.
  redirect(safeNext(formData.get("next"), `/${locale}/home`));
}

export async function signInWithGoogleAction(formData: FormData) {
  if (!getSupabaseEnv()) return;
  const locale = await getLocale();
  const supabase = await createClient();
  const origin = await getOrigin();
  const next = safeNext(formData.get("next"), `/${locale}/home`);

  const { data, error } = await supabase.auth.signInWithOAuth({
    provider: "google",
    options: { redirectTo: `${origin}/auth/callback?next=${encodeURIComponent(next)}` },
  });
  if (error || !data.url) redirect(`/${locale}/login?error=generic`);
  redirect(data.url); // the Google consent page (external URL)
}

export async function signOutAction() {
  const locale = await getLocale();
  if (getSupabaseEnv()) {
    const supabase = await createClient();
    await supabase.auth.signOut();
  }
  redirect(`/${locale}`);
}
