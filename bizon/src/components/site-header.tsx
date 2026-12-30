import { getTranslations } from "next-intl/server";
import { brand } from "@config/brand";
import { LanguageSwitcher } from "@/components/language-switcher";
import { Button, buttonClass } from "@/components/ui";
import { signOutAction } from "@/app/[locale]/(auth)/actions";
import { Link } from "@/i18n/navigation";
import { getSupabaseEnv } from "@/lib/env";
import { createClient } from "@/lib/supabase/server";

export async function SiteHeader() {
  const t = await getTranslations("common");

  let signedIn = false;
  if (getSupabaseEnv()) {
    const supabase = await createClient();
    const { data } = await supabase.auth.getUser();
    signedIn = Boolean(data.user);
  }

  return (
    <header className="border-b border-line bg-surface">
      <div className="mx-auto flex max-w-5xl items-center justify-between gap-3 px-4 py-2">
        <Link href={signedIn ? "/home" : "/"} className="text-lg font-semibold tracking-tight text-brand-900">
          {brand.name}
        </Link>
        <nav className="flex items-center gap-2">
          <LanguageSwitcher />
          {signedIn ? (
            <form action={signOutAction}>
              <Button type="submit" variant="ghost">
                {t("signOut")}
              </Button>
            </form>
          ) : (
            <>
              <Link href="/login" className={buttonClass("ghost")}>
                {t("signIn")}
              </Link>
              <Link href="/signup" className={`${buttonClass("primary")} hidden sm:inline-flex`}>
                {t("signUp")}
              </Link>
            </>
          )}
        </nav>
      </div>
    </header>
  );
}
