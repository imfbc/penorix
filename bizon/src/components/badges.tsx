import { useTranslations } from "next-intl";

const base = "inline-flex items-center rounded-full px-2.5 py-1 text-xs font-medium";

export function VerificationBadge({ level }: { level: "unverified" | "business_verified" | "advanced_verified" }) {
  const t = useTranslations("badges.verification");
  const tone =
    level === "advanced_verified"
      ? "bg-emerald-100 text-emerald-800"
      : level === "business_verified"
        ? "bg-sky-100 text-sky-800"
        : "bg-brand-100 text-brand-500";
  return <span className={`${base} ${tone}`}>{t(level)}</span>;
}

export function CohortBadge({ cohort }: { cohort: "founding" | "pioneer" | "regular" }) {
  const t = useTranslations("badges.cohort");
  return <span className={`${base} bg-amber-100 text-amber-800`}>{t(cohort)}</span>;
}

export function SizeBadge({ tier }: { tier: "scout" | "ranger" | "captain" | "titan" }) {
  const t = useTranslations("options.size");
  return <span className={`${base} bg-brand-100 text-brand-700`}>{t(`${tier}.name`)}</span>;
}
