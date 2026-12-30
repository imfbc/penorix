import { getLocale, getTranslations } from "next-intl/server";
import { redirect } from "next/navigation";
import { Alert, Card } from "@/components/ui";
import { CohortBadge, SizeBadge, VerificationBadge } from "@/components/badges";
import { getSupabaseEnv } from "@/lib/env";
import { createClient } from "@/lib/supabase/server";

export default async function HomePage() {
  const locale = await getLocale();
  const t = await getTranslations("home");

  if (!getSupabaseEnv()) {
    const ta = await getTranslations("auth");
    return <Alert tone="info">{ta("notConfigured")}</Alert>;
  }

  const supabase = await createClient();
  const { data: auth } = await supabase.auth.getUser();
  if (!auth.user) redirect(`/${locale}/login?next=${encodeURIComponent(`/${locale}/home`)}`);

  const { data: membership } = await supabase
    .from("company_members")
    .select("company:companies(id, name, country_code, size_tier, verification_level, join_cohort)")
    .maybeSingle();
  const company = membership?.company as
    | {
        id: string;
        name: string;
        country_code: string;
        size_tier: "scout" | "ranger" | "captain" | "titan";
        verification_level: "unverified" | "business_verified" | "advanced_verified";
        join_cohort: "founding" | "pioneer" | "regular";
      }
    | undefined;
  if (!company) redirect(`/${locale}/onboarding`);

  const { data: balance } = await supabase.rpc("credit_balance", { p_company_id: company.id });
  const country = new Intl.DisplayNames([locale], { type: "region" }).of(company.country_code) ?? company.country_code;
  const soon = ["rfq", "browse", "products", "verify"] as const;

  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-semibold text-brand-900">{t("welcome", { company: company.name })}</h1>

      <div className="grid gap-4 sm:grid-cols-2">
        <Card className="space-y-3">
          <h2 className="font-semibold text-brand-900">{t("profileTitle")}</h2>
          <p className="text-lg font-medium">{company.name}</p>
          <p className="text-sm text-muted">{country}</p>
          <div className="flex flex-wrap gap-2">
            <VerificationBadge level={company.verification_level} />
            <SizeBadge tier={company.size_tier} />
            <CohortBadge cohort={company.join_cohort} />
          </div>
        </Card>

        <Card className="space-y-2">
          <h2 className="font-semibold text-brand-900">{t("creditsTitle")}</h2>
          <p className="text-4xl font-semibold tabular-nums text-brand-900">{typeof balance === "number" ? balance : 0}</p>
          <p className="text-sm text-muted">{t("creditsHint")}</p>
        </Card>
      </div>

      <Card className="space-y-3">
        <h2 className="font-semibold text-brand-900">{t("soonTitle")}</h2>
        <ul className="space-y-1.5 text-muted">
          {soon.map((s) => (
            <li key={s} className="flex gap-2">
              <span aria-hidden className="text-brand-300">○</span>
              {t(`soon.${s}`)}
            </li>
          ))}
        </ul>
      </Card>
    </div>
  );
}
