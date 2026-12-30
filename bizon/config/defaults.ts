/**
 * Fallback values for operational settings.
 * The source of truth is the `app_settings` table (editable by admins);
 * these only apply when a row is missing. Never hard-code these numbers elsewhere.
 */
export const settingDefaults = {
  "credits.quote_cost": 1,
  "credits.signup_bonus": 10,
  "profile.max_categories": 5,
} as const;

export type SettingKey = keyof typeof settingDefaults;
