/** Public Supabase settings. Returns null when .env.local is not filled in yet. */
export function getSupabaseEnv() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key || url.includes("YOUR-PROJECT-REF")) return null;
  return { url, key };
}
