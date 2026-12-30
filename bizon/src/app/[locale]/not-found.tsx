import { useTranslations } from "next-intl";
import { buttonClass } from "@/components/ui";
import { Link } from "@/i18n/navigation";

export default function NotFound() {
  const t = useTranslations("common");
  return (
    <div className="space-y-4 py-16 text-center">
      <p className="text-5xl font-semibold text-brand-300">404</p>
      <Link href="/" className={buttonClass("secondary")}>
        {t("home")}
      </Link>
    </div>
  );
}
