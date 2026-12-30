"use client";

import { useTranslations } from "next-intl";
import { useActionState, useState } from "react";
import { createCompanyAction, type OnboardingState } from "@/app/[locale]/onboarding/actions";
import { Alert, Button, Card, Chip, Field, Input, Select, Textarea } from "@/components/ui";
import {
  FACILITY_TAGS,
  ROLE_TAGS,
  SHIPPING_TAGS,
  SIZE_TIERS,
  TERMS_TAGS,
  type SizeTier,
} from "@/lib/company-options";

export type CategoryGroup = { id: string; name: string; children: { id: string; name: string }[] };

type Values = {
  name: string;
  country: string;
  description: string;
  website: string;
  sizeTier: SizeTier;
  categories: string[];
  tags: string[];
  phone: string;
  contactEmail: string;
  addressLine1: string;
  addressLine2: string;
  city: string;
  region: string;
  postalCode: string;
};

const INITIAL: Values = {
  name: "",
  country: "",
  description: "",
  website: "",
  sizeTier: "scout",
  categories: [],
  tags: [],
  phone: "",
  contactEmail: "",
  addressLine1: "",
  addressLine2: "",
  city: "",
  region: "",
  postalCode: "",
};

const STEPS = ["basics", "industry", "capabilities", "contact"] as const;

const toggle = (list: string[], item: string) =>
  list.includes(item) ? list.filter((i) => i !== item) : [...list, item];

export function OnboardingWizard({
  groups,
  countries,
  maxCategories,
  signupBonus,
}: {
  groups: CategoryGroup[];
  countries: { code: string; name: string }[];
  maxCategories: number;
  signupBonus: number;
}) {
  const t = useTranslations("onboarding");
  const tOpt = useTranslations("options");
  const tCommon = useTranslations("common");
  const tErr = useTranslations("errors");

  const [step, setStep] = useState(0);
  const [values, setValues] = useState<Values>(INITIAL);
  const [stepError, setStepError] = useState<string | null>(null);
  const [state, action, pending] = useActionState<OnboardingState, FormData>(createCompanyAction, undefined);

  const set = <K extends keyof Values>(key: K, value: Values[K]) => setValues((v) => ({ ...v, [key]: value }));
  const hasTag = (tag: string) => values.tags.includes(tag);
  const isLast = step === STEPS.length - 1;

  /** Returns a translation key from `errors.*` when the current step is incomplete. */
  function validate(index: number): string | null {
    if (index === 0) {
      if (values.name.trim().length < 2) return "invalid_name";
      if (!values.country) return "invalid_country";
      if (values.website.trim() && !/^https?:\/\/\S+\.\S+$/i.test(values.website.trim())) return "invalid_website";
    }
    if (index === 1) {
      if (values.categories.length === 0) return "category_required";
      if (!ROLE_TAGS.some((r) => hasTag(r))) return "role_required";
    }
    return null;
  }

  function goNext() {
    const problem = validate(step);
    setStepError(problem);
    if (!problem) setStep((s) => s + 1);
  }

  const serverError = state?.error;
  const errorKey = stepError ?? serverError;

  return (
    <form
      action={action}
      onSubmit={(e) => {
        // Enter in a text field must not skip ahead or submit early.
        if (!isLast) {
          e.preventDefault();
          goNext();
        }
      }}
      noValidate
      className="space-y-6"
    >
      {/* All answers travel as hidden fields so earlier steps need not stay mounted. */}
      <input type="hidden" name="name" value={values.name} />
      <input type="hidden" name="country" value={values.country} />
      <input type="hidden" name="description" value={values.description} />
      <input type="hidden" name="website" value={values.website} />
      <input type="hidden" name="sizeTier" value={values.sizeTier} />
      {values.categories.map((id) => (
        <input key={id} type="hidden" name="category" value={id} />
      ))}
      {values.tags.map((tag) => (
        <input key={tag} type="hidden" name="tag" value={tag} />
      ))}
      <input type="hidden" name="phone" value={values.phone} />
      <input type="hidden" name="contactEmail" value={values.contactEmail} />
      <input type="hidden" name="addressLine1" value={values.addressLine1} />
      <input type="hidden" name="addressLine2" value={values.addressLine2} />
      <input type="hidden" name="city" value={values.city} />
      <input type="hidden" name="region" value={values.region} />
      <input type="hidden" name="postalCode" value={values.postalCode} />

      <div>
        <p className="mb-2 text-sm font-medium text-muted" aria-live="polite">
          {t("stepLabel", { current: step + 1, total: STEPS.length })} · {t(`steps.${STEPS[step]}`)}
        </p>
        <div className="flex gap-1.5" aria-hidden>
          {STEPS.map((s, i) => (
            <span key={s} className={`h-1.5 flex-1 rounded-full ${i <= step ? "bg-brand-600" : "bg-brand-100"}`} />
          ))}
        </div>
      </div>

      {errorKey && <Alert>{tErr(errorKey as Parameters<typeof tErr>[0])}</Alert>}

      <Card className="space-y-5">
        {step === 0 && (
          <>
            <Field label={t("basics.name")} htmlFor="c-name">
              <Input id="c-name" value={values.name} onChange={(e) => set("name", e.target.value)} maxLength={120} autoComplete="organization" />
            </Field>
            <Field label={t("basics.country")} htmlFor="c-country">
              <Select id="c-country" value={values.country} onChange={(e) => set("country", e.target.value)} autoComplete="country">
                <option value="">{tCommon("select")}</option>
                {countries.map((c) => (
                  <option key={c.code} value={c.code}>
                    {c.name}
                  </option>
                ))}
              </Select>
            </Field>
            <Field label={t("basics.description")} hint={t("basics.descriptionHint")} optionalLabel={tCommon("optional")} htmlFor="c-desc">
              <Textarea id="c-desc" value={values.description} onChange={(e) => set("description", e.target.value)} maxLength={2000} />
            </Field>
            <Field label={t("basics.website")} optionalLabel={tCommon("optional")} htmlFor="c-web">
              <Input id="c-web" type="url" inputMode="url" placeholder="https://" value={values.website} onChange={(e) => set("website", e.target.value)} maxLength={300} />
            </Field>
          </>
        )}

        {step === 1 && (
          <>
            <fieldset className="space-y-3">
              <legend className="font-semibold text-brand-900">{t("industry.rolesTitle")}</legend>
              <p className="text-sm text-muted">{t("industry.rolesHint")}</p>
              <div className="flex flex-wrap gap-2">
                {ROLE_TAGS.map((tag) => (
                  <Chip key={tag} checked={hasTag(tag)} onChange={() => set("tags", toggle(values.tags, tag))}>
                    {tOpt(`role.${tag}`)}
                  </Chip>
                ))}
              </div>
            </fieldset>

            <fieldset className="space-y-3">
              <legend className="font-semibold text-brand-900">{t("industry.title")}</legend>
              <p className="text-sm text-muted">
                {t("industry.hint", { max: maxCategories })} · {t("industry.selected", { count: values.categories.length, max: maxCategories })}
              </p>
              <div className="space-y-4">
                {groups.map((g) => (
                  <div key={g.id} className="space-y-2">
                    <p className="text-sm font-medium text-brand-700">{g.name}</p>
                    <div className="flex flex-wrap gap-2">
                      {g.children.map((c) => (
                        <Chip
                          key={c.id}
                          checked={values.categories.includes(c.id)}
                          disabled={values.categories.length >= maxCategories}
                          onChange={() => set("categories", toggle(values.categories, c.id))}
                        >
                          {c.name}
                        </Chip>
                      ))}
                    </div>
                  </div>
                ))}
              </div>
            </fieldset>
          </>
        )}

        {step === 2 && (
          <>
            <fieldset className="space-y-3">
              <legend className="font-semibold text-brand-900">{t("capabilities.sizeTitle")}</legend>
              <p className="text-sm text-muted">{t("capabilities.sizeHint")}</p>
              <div className="grid gap-2 sm:grid-cols-2">
                {SIZE_TIERS.map((tier) => (
                  <label
                    key={tier}
                    className={`flex min-h-11 cursor-pointer gap-3 rounded-lg border p-3 has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-brand-600 ${
                      values.sizeTier === tier ? "border-brand-600 bg-brand-50" : "border-line bg-surface hover:bg-brand-50"
                    }`}
                  >
                    <input
                      type="radio"
                      name="size-ui"
                      checked={values.sizeTier === tier}
                      onChange={() => set("sizeTier", tier)}
                      className="mt-1 accent-brand-600"
                    />
                    <span>
                      <span className="block font-medium text-ink">{tOpt(`size.${tier}.name`)}</span>
                      <span className="block text-sm text-muted">{tOpt(`size.${tier}.description`)}</span>
                    </span>
                  </label>
                ))}
              </div>
            </fieldset>

            {(
              [
                ["shippingTitle", "shipping", SHIPPING_TAGS],
                ["facilityTitle", "facility", FACILITY_TAGS],
                ["termsTitle", "terms", TERMS_TAGS],
              ] as const
            ).map(([titleKey, group, tags]) => (
              <fieldset key={group} className="space-y-3">
                <legend className="font-semibold text-brand-900">{t(`capabilities.${titleKey}`)}</legend>
                <div className="flex flex-wrap gap-2">
                  {tags.map((tag) => (
                    <Chip key={tag} checked={hasTag(tag)} onChange={() => set("tags", toggle(values.tags, tag))}>
                      {tOpt(`${group}.${tag}` as Parameters<typeof tOpt>[0])}
                    </Chip>
                  ))}
                </div>
              </fieldset>
            ))}
          </>
        )}

        {step === 3 && (
          <>
            <Alert tone="info">{t("contact.privacy")}</Alert>
            <Field label={t("contact.phone")} optionalLabel={tCommon("optional")} htmlFor="c-phone">
              <Input id="c-phone" type="tel" autoComplete="tel" value={values.phone} onChange={(e) => set("phone", e.target.value)} maxLength={40} />
            </Field>
            <Field label={t("contact.email")} hint={t("contact.emailHint")} optionalLabel={tCommon("optional")} htmlFor="c-email">
              <Input id="c-email" type="email" autoComplete="email" value={values.contactEmail} onChange={(e) => set("contactEmail", e.target.value)} maxLength={254} />
            </Field>
            <Field label={t("contact.address1")} optionalLabel={tCommon("optional")} htmlFor="c-a1">
              <Input id="c-a1" autoComplete="address-line1" value={values.addressLine1} onChange={(e) => set("addressLine1", e.target.value)} maxLength={200} />
            </Field>
            <Field label={t("contact.address2")} optionalLabel={tCommon("optional")} htmlFor="c-a2">
              <Input id="c-a2" autoComplete="address-line2" value={values.addressLine2} onChange={(e) => set("addressLine2", e.target.value)} maxLength={200} />
            </Field>
            <div className="grid gap-4 sm:grid-cols-3">
              <Field label={t("contact.city")} optionalLabel={tCommon("optional")} htmlFor="c-city">
                <Input id="c-city" autoComplete="address-level2" value={values.city} onChange={(e) => set("city", e.target.value)} maxLength={120} />
              </Field>
              <Field label={t("contact.region")} optionalLabel={tCommon("optional")} htmlFor="c-region">
                <Input id="c-region" autoComplete="address-level1" value={values.region} onChange={(e) => set("region", e.target.value)} maxLength={120} />
              </Field>
              <Field label={t("contact.postal")} optionalLabel={tCommon("optional")} htmlFor="c-postal">
                <Input id="c-postal" autoComplete="postal-code" value={values.postalCode} onChange={(e) => set("postalCode", e.target.value)} maxLength={20} />
              </Field>
            </div>
            {signupBonus > 0 && <p className="text-sm font-medium text-success">{t("bonus", { credits: signupBonus })}</p>}
          </>
        )}
      </Card>

      <div className="flex justify-between gap-3">
        <Button type="button" variant="secondary" disabled={step === 0 || pending} onClick={() => { setStepError(null); setStep((s) => s - 1); }}>
          {tCommon("back")}
        </Button>
        {/* Both are submit buttons so the Enter / "Go" key behaves like a click. onSubmit above
            turns a submit on a non-final step into "go to next step". Keys keep them separate nodes. */}
        {isLast ? (
          <Button key="finish" type="submit" disabled={pending}>
            {t("finish")}
          </Button>
        ) : (
          <Button key="next" type="submit">
            {tCommon("next")}
          </Button>
        )}
      </div>
    </form>
  );
}
