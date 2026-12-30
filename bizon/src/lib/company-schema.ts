import { z } from "zod";
import { ALL_TAGS, ROLE_TAGS, SIZE_TIERS } from "@/lib/company-options";

const optionalText = (max: number) =>
  z
    .string()
    .trim()
    .max(max)
    .transform((v) => (v === "" ? null : v))
    .nullable();

/** Server-side validation of the onboarding form. Error codes are translation keys (`errors.*`). */
export const companySchema = z.object({
  name: z.string().trim().min(2, "invalid_name").max(120, "invalid_name"),
  country: z.string().trim().toUpperCase().regex(/^[A-Z]{2}$/, "invalid_country"),
  description: optionalText(2000),
  website: optionalText(300).refine(
    (v) => v === null || /^https?:\/\/[^\s]+\.[^\s]+$/i.test(v),
    "invalid_website",
  ),
  sizeTier: z.enum(SIZE_TIERS),
  categories: z.array(z.string().uuid("invalid_category")).min(1, "category_required"),
  tags: z
    .array(z.string())
    .refine((tags) => tags.every((t) => ALL_TAGS.includes(t)), "invalid_tag")
    .refine((tags) => tags.some((t) => (ROLE_TAGS as readonly string[]).includes(t)), "role_required"),
  phone: optionalText(40),
  contactEmail: optionalText(254).refine(
    (v) => v === null || /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v),
    "invalid_email",
  ),
  addressLine1: optionalText(200),
  addressLine2: optionalText(200),
  city: optionalText(120),
  region: optionalText(120),
  postalCode: optionalText(20),
});

export type CompanyInput = z.infer<typeof companySchema>;

/** Every error code the onboarding flow may show; each has an `errors.*` translation. */
const ERROR_KEYS = [
  "company_exists",
  "invalid_name",
  "invalid_country",
  "invalid_website",
  "invalid_email",
  "category_required",
  "too_many_categories",
  "invalid_category",
  "invalid_tag",
  "role_required",
  "not_authenticated",
] as const;

/** First validation problem as a translation key. Unknown zod messages fall back to "generic". */
export function firstValidationError(error: z.ZodError) {
  const message = error.issues[0]?.message ?? "";
  return (ERROR_KEYS as readonly string[]).includes(message) ? message : "generic";
}

/** Maps create_company() exceptions to translation keys. */
export function mapRpcError(message: string | undefined) {
  return ERROR_KEYS.find((k) => message?.includes(k)) ?? "generic";
}
