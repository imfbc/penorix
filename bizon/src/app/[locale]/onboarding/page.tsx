import { getLocale, getTranslations } from "next-intl/server";
import { redirect } from "next/navigation";
import { Alert } from "@/components/ui";
import { OnboardingWizard, type CategoryGroup } from "@/components/onboarding-wizard";
import { settingDefaults } from "@config/defaults";
import { countryOptions } from "@/lib/countries";
import { getSupabaseEnv } from "@/lib/env";
import { createClient } from "@/lib/supabase/server";

export default async function OnboardingPage() {
  const locale = await getLocale();
  const t = await getTranslations("onboarding");

  if (!getSupabaseEnv()) {
    const ta = await getTranslations("auth");
    return <Alert tone="info">{ta("notConfigured")}</Alert>;
  }

  const supabase = await createClient();
  const { data: auth } = await supabase.auth.getUser();
  if (!auth.user) redirect(`/${locale}/login?next=${encodeURIComponent(`/${locale}/onboarding`)}`);

  const { data: membership } = await supabase.from("company_members").select("company_id").maybeSingle();
  if (membership) redirect(`/${locale}/home`);

  const [{ data: categories }, { data: settings }] = await Promise.all([
    supabase.from("categories").select("id, parent_id, name_en, name_ko, sort_order").eq("is_active", true).order("sort_order"),
    supabase.from("app_settings").select("key, value").in("key", ["credits.signup_bonus", "profile.max_categories"]),
  ]);

  const num = (key: "credits.signup_bonus" | "profile.max_categories") => {
    const v = settings?.find((s) => s.key === key)?.value;
    return typeof v === "number" ? v : settingDefaults[key];
  };

  const label = (c: { name_en: string; name_ko: string }) => (locale === "ko" ? c.name_ko : c.name_en);
  const groups: CategoryGroup[] = (categories ?? [])
    .filter((c) => c.parent_id === null)
    .map((parent) => ({
      id: parent.id,
      name: label(parent),
      children: (categories ?? [])
        .filter((c) => c.parent_id === parent.id)
        .map((c) => ({ id: c.id, name: label(c) })),
    }))
    .filter((g) => g.children.length > 0);

  return (
    <div className="mx-auto max-w-2xl space-y-6">
      <div className="space-y-1">
        <h1 className="text-2xl font-semibold text-brand-900">{t("title")}</h1>
        <p className="text-muted">{t("subtitle")}</p>
      </div>
      <OnboardingWizard
        groups={groups}
        countries={countryOptions(locale)}
        maxCategories={num("profile.max_categories")}
        signupBonus={num("credits.signup_bonus")}
      />
    </div>
  );
}
