"use server";

import { getLocale } from "next-intl/server";
import { redirect } from "next/navigation";
import { companySchema, firstValidationError, mapRpcError } from "@/lib/company-schema";
import { createClient } from "@/lib/supabase/server";
import { getSupabaseEnv } from "@/lib/env";

export type OnboardingState = { error?: string } | undefined;

export async function createCompanyAction(_prev: OnboardingState, formData: FormData): Promise<OnboardingState> {
  if (!getSupabaseEnv()) return { error: "not_configured" };
  const locale = await getLocale();

  const parsed = companySchema.safeParse({
    name: formData.get("name") ?? "",
    country: formData.get("country") ?? "",
    description: formData.get("description") ?? "",
    website: formData.get("website") ?? "",
    sizeTier: formData.get("sizeTier") ?? "scout",
    categories: formData.getAll("category").map(String),
    tags: formData.getAll("tag").map(String),
    phone: formData.get("phone") ?? "",
    contactEmail: formData.get("contactEmail") ?? "",
    addressLine1: formData.get("addressLine1") ?? "",
    addressLine2: formData.get("addressLine2") ?? "",
    city: formData.get("city") ?? "",
    region: formData.get("region") ?? "",
    postalCode: formData.get("postalCode") ?? "",
  });
  if (!parsed.success) return { error: firstValidationError(parsed.error) };
  const v = parsed.data;

  const supabase = await createClient();
  const { data: auth } = await supabase.auth.getUser();
  if (!auth.user) return { error: "not_authenticated" };

  // One database function creates the company, membership, industries, tags, contacts and
  // welcome credits in a single transaction.
  const { error } = await supabase.rpc("create_company", {
    p_name: v.name,
    p_country_code: v.country,
    p_description: v.description,
    p_website: v.website,
    p_size_tier: v.sizeTier,
    p_category_ids: v.categories,
    p_tags: v.tags,
    p_phone: v.phone,
    p_contact_email: v.contactEmail,
    p_address_line1: v.addressLine1,
    p_address_line2: v.addressLine2,
    p_city: v.city,
    p_region: v.region,
    p_postal_code: v.postalCode,
  });
  if (error) {
    const key = mapRpcError(error.message);
    if (key !== "company_exists") return { error: key };
  }

  redirect(`/${locale}/home`);
}
