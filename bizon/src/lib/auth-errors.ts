/** Maps Supabase auth error codes to our own translation keys (`errors.*`). */
export type AuthErrorKey =
  | "invalid_credentials"
  | "email_not_confirmed"
  | "user_exists"
  | "weak_password"
  | "invalid_email"
  | "rate_limited"
  | "not_configured"
  | "generic";

export function mapAuthError(error: { code?: string; status?: number }): AuthErrorKey {
  switch (error.code) {
    case "invalid_credentials":
      return "invalid_credentials";
    case "email_not_confirmed":
      return "email_not_confirmed";
    case "user_already_exists":
    case "email_exists":
      return "user_exists";
    case "weak_password":
      return "weak_password";
    case "validation_failed":
    case "email_address_invalid":
      return "invalid_email";
    case "over_request_rate_limit":
    case "over_email_send_rate_limit":
      return "rate_limited";
    default:
      return error.status === 429 ? "rate_limited" : "generic";
  }
}
