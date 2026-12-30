import { createBrowserClient } from "@supabase/ssr";
import { getSupabaseEnv } from "@/lib/env";

/** Supabase client for Client Components (used by realtime chat later). */
export function createClient() {
  const env = getSupabaseEnv();
  if (!env) throw new Error("supabase_not_configured");
  return createBrowserClient(env.url, env.key);
}
