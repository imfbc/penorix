import { createServerClient } from "@supabase/ssr";
import createIntlMiddleware from "next-intl/middleware";
import { NextResponse, type NextRequest } from "next/server";
import { getSupabaseEnv } from "@/lib/env";
import { routing } from "@/i18n/routing";

const handleI18n = createIntlMiddleware(routing);

const PROTECTED = ["/home", "/onboarding"];
const AUTH_PAGES = ["/login", "/signup"];

function splitLocale(pathname: string) {
  const [, first, ...rest] = pathname.split("/");
  const locale = routing.locales.find((l) => l === first);
  return { locale, path: "/" + rest.join("/") };
}

const matches = (path: string, list: string[]) =>
  list.some((p) => path === p || path.startsWith(p + "/"));

export async function proxy(request: NextRequest) {
  const response = handleI18n(request);

  const env = getSupabaseEnv();
  if (!env) return response; // Not configured yet: pages explain what is missing.

  // Refresh the Supabase session cookie on every request.
  const supabase = createServerClient(env.url, env.key, {
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll(cookiesToSet) {
        cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
        cookiesToSet.forEach(({ name, value, options }) => response.cookies.set(name, value, options));
      },
    },
  });
  const { data } = await supabase.auth.getClaims();
  const signedIn = Boolean(data?.claims);

  const { locale, path } = splitLocale(request.nextUrl.pathname);
  if (!locale) return response; // i18n is redirecting to a locale prefix.

  let target: string | null = null;
  if (!signedIn && matches(path, PROTECTED)) {
    target = `/${locale}/login?next=${encodeURIComponent(request.nextUrl.pathname)}`;
  } else if (signedIn && matches(path, AUTH_PAGES)) {
    target = `/${locale}/home`;
  }
  if (!target) return response;

  const redirect = NextResponse.redirect(new URL(target, request.url));
  response.cookies.getAll().forEach((c) => redirect.cookies.set(c));
  return redirect;
}

export const config = {
  // Skip API routes, the OAuth/e-mail callback, Next internals and any file with an extension.
  matcher: ["/((?!api|auth|_next|_vercel|.*\\..*).*)"],
};
