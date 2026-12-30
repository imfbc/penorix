import { NextResponse, type NextRequest } from "next/server";
import { routing } from "@/i18n/routing";
import { getSupabaseEnv } from "@/lib/env";
import { createClient } from "@/lib/supabase/server";
import { safeNext } from "@/lib/urls";

/** Lands here from the e-mail confirmation link and from Google sign-in. */
export async function GET(request: NextRequest) {
  const { searchParams, origin } = new URL(request.url);
  const code = searchParams.get("code");
  const next = safeNext(searchParams.get("next"), `/${routing.defaultLocale}/home`);
  const localeInNext = routing.locales.find((l) => next === `/${l}` || next.startsWith(`/${l}/`));
  const locale = localeInNext ?? routing.defaultLocale;

  if (code && getSupabaseEnv()) {
    const supabase = await createClient();
    const { error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) {
      // Use the configured public origin when behind a proxy, so the user stays on the right domain.
      const base = process.env.NEXT_PUBLIC_SITE_URL?.replace(/\/$/, "") ?? origin;
      return NextResponse.redirect(`${base}${next}`);
    }
  }
  return NextResponse.redirect(`${origin}/${locale}/login?error=callback`);
}
