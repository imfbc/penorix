import { getTranslations } from "next-intl/server";
import { buttonClass, Card } from "@/components/ui";
import { Link } from "@/i18n/navigation";
import { getSupabaseEnv } from "@/lib/env";
import { createClient } from "@/lib/supabase/server";

export default async function LandingPage() {
  const t = await getTranslations("landing");

  let signedIn = false;
  if (getSupabaseEnv()) {
    const supabase = await createClient();
    signedIn = Boolean((await supabase.auth.getUser()).data.user);
  }

  const steps = ["one", "two", "three"] as const;

  return (
    <div className="space-y-14">
      <section className="space-y-5 py-6 sm:py-12">
        <p className="text-sm font-medium uppercase tracking-wide text-muted">{t("eyebrow")}</p>
        <h1 className="max-w-2xl text-4xl font-semibold tracking-tight text-brand-900 sm:text-5xl">{t("title")}</h1>
        <p className="max-w-xl text-lg text-muted">{t("subtitle")}</p>
        <div className="flex flex-col gap-3 sm:flex-row">
          {signedIn ? (
            <Link href="/home" className={buttonClass("primary")}>
              {t("ctaHome")}
            </Link>
          ) : (
            <>
              <Link href="/signup" className={buttonClass("primary")}>
                {t("ctaPrimary")}
              </Link>
              <Link href="/login" className={buttonClass("secondary")}>
                {t("ctaSecondary")}
              </Link>
            </>
          )}
        </div>
      </section>

      <section className="space-y-4">
        <h2 className="text-xl font-semibold text-brand-900">{t("stepsTitle")}</h2>
        <ol className="grid gap-4 sm:grid-cols-3">
          {steps.map((s, i) => (
            <li key={s}>
              <Card className="h-full space-y-2">
                <span className="flex size-8 items-center justify-center rounded-full bg-brand-100 text-sm font-semibold text-brand-700">
                  {i + 1}
                </span>
                <h3 className="font-semibold text-brand-900">{t(`steps.${s}.title`)}</h3>
                <p className="text-sm text-muted">{t(`steps.${s}.body`)}</p>
              </Card>
            </li>
          ))}
        </ol>
      </section>

      <section className="space-y-2 rounded-xl bg-brand-900 p-6 text-white">
        <h2 className="text-xl font-semibold">{t("trustTitle")}</h2>
        <p className="max-w-2xl text-brand-200">{t("trustBody")}</p>
      </section>
    </div>
  );
}
