import { createClient } from "npm:@supabase/supabase-js@2.95.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
let serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
if (secretKeysRaw) {
  try { serviceRoleKey = JSON.parse(secretKeysRaw).default || serviceRoleKey; } catch { /* legacy fallback */ }
}
if (!serviceRoleKey) throw new Error("Missing Supabase server secret key.");
const RESEND_API_KEY = Deno.env.get("RESEND_API_KEY");
const FROM_EMAIL = Deno.env.get("GUARDIAN_CONSENT_FROM_EMAIL");
const PRIVACY_NOTICE_URL = Deno.env.get("BAKENYE_PRIVACY_NOTICE_URL");
const CONSENT_VERSION = "guardian-pre-signup-v1";
const supabase = createClient(SUPABASE_URL, serviceRoleKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Cache-Control": "no-store",
};
function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status, headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
function ageOnDate(dob: string, today = new Date()): number | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dob)) return null;
  const [year, month, day] = dob.split("-").map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) return null;
  const now = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate()));
  if (date.getTime() > now.getTime()) return null;
  let age = now.getUTCFullYear() - year;
  if (now.getUTCMonth() < month - 1 || (now.getUTCMonth() === month - 1 && now.getUTCDate() < day)) age--;
  return age;
}
function randomToken(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}
async function hmacFingerprint(value: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(serviceRoleKey),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(value));
  return Array.from(new Uint8Array(signature)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return response({ error: "Method not allowed" }, 405);
  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return response({ error: "Invalid request body." }, 400); }

  if (body.action === "status") {
    const requestId = typeof body.request_id === "string" ? body.request_id : "";
    const authorization = typeof body.signup_authorization === "string" ? body.signup_authorization : "";
    if (!/^[0-9a-f-]{36}$/i.test(requestId) || !/^[A-Za-z0-9_-]{40,50}$/.test(authorization)) {
      return response({ error: "Invalid registration request." }, 400);
    }
    const { data, error } = await supabase.rpc("_pre_signup_status", {
      p_request_id: requestId,
      p_signup_token_hash: await sha256(authorization),
    });
    if (error) return response({ error: "Could not check guardian consent status." }, 500);
    const row = Array.isArray(data) ? data[0] : null;
    if (!row) return response({ status: "expired" });
    return response({ status: row.status, age_band: row.age_band });
  }

  if (body.action !== "start") return response({ error: "Unsupported action." }, 400);
  const dob = typeof body.date_of_birth === "string" ? body.date_of_birth : "";
  const age = ageOnDate(dob);
  if (age === null) return response({ error: "Enter a valid date of birth." }, 400);
  if (age < 13) return response({ error: "Bakenye accounts are currently available from age 13. No date of birth was stored.", code: "MINIMUM_AGE" }, 403);

  const ageBand = age >= 18 ? "18_plus" : age <= 15 ? "13_15" : "16_17";
  const requestId = crypto.randomUUID();
  const signupAuthorization = randomToken();
  const signupTokenHash = await sha256(signupAuthorization);
  const expiresAt = new Date(Date.now() + (ageBand === "18_plus" ? 30 : 72) * 60 * 60 * 1000).toISOString();

  const rawIp = req.headers.get("cf-connecting-ip") ??
    req.headers.get("x-real-ip") ??
    req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ?? "";
  const ipFingerprint = rawIp ? await hmacFingerprint(`ip:${rawIp}`) : null;

  if (ageBand === "18_plus") {
    const { data: allowed, error: rateError } = await supabase.rpc("_pre_signup_allow_request", {
      p_ip_fingerprint: ipFingerprint,
      p_email_fingerprint: null,
    });
    if (rateError || allowed !== true) return response({ error: "Too many age-assurance requests. Please wait before trying again." }, 429);
    const { error } = await supabase.rpc("_pre_signup_create", {
      p_request_id: requestId, p_age_band: ageBand, p_status: "authorized",
      p_signup_token_hash: signupTokenHash, p_guardian_token_hash: null, p_expires_at: expiresAt,
    });
    if (error) return response({ error: "Could not create registration authorization." }, 500);
    return response({ status: "authorized", age_band: ageBand, request_id: requestId, signup_authorization: signupAuthorization });
  }

  const guardianEmail = typeof body.guardian_email === "string" ? body.guardian_email.trim().toLowerCase() : "";
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(guardianEmail)) {
    return response({ error: "Enter a valid parent or legal guardian email address." }, 400);
  }
  if (!RESEND_API_KEY || !FROM_EMAIL || !PRIVACY_NOTICE_URL || !PRIVACY_NOTICE_URL.startsWith("https://")) {
    return response({ error: "Guardian consent is unavailable until the verified email sender and published HTTPS privacy notice are configured.", code: "EMAIL_NOT_CONFIGURED" }, 503);
  }

  const { data: allowed, error: rateError } = await supabase.rpc("_pre_signup_allow_request", {
    p_ip_fingerprint: ipFingerprint,
    p_email_fingerprint: await hmacFingerprint(`guardian-email:${guardianEmail}`),
  });
  if (rateError || allowed !== true) return response({ error: "Too many age-assurance requests. Please wait before trying again." }, 429);

  const guardianToken = randomToken();
  const { error: saveError } = await supabase.rpc("_pre_signup_create", {
    p_request_id: requestId, p_age_band: ageBand, p_status: "pending_guardian",
    p_signup_token_hash: signupTokenHash, p_guardian_token_hash: await sha256(guardianToken), p_expires_at: expiresAt,
  });
  if (saveError) return response({ error: "Could not create the guardian-consent request." }, 500);

  const confirmationUrl = `${SUPABASE_URL}/functions/v1/guardian-pre-signup-confirm?token=${encodeURIComponent(guardianToken)}`;
  const mail = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { "Authorization": `Bearer ${RESEND_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from: FROM_EMAIL, to: [guardianEmail],
      subject: "Bakenye: permission requested before account registration",
      html: `<div style="font-family:Arial,sans-serif;line-height:1.6;max-width:620px">
        <h2>Bakenye parent or guardian consent</h2>
        <p>A young person has indicated they are aged ${ageBand === "13_15" ? "13–15" : "16–17"} and provided this address as their parent or legal guardian's email.</p>
        <p>Registration reference: <strong>${requestId.slice(-6).toUpperCase()}</strong>. Ask the young person to confirm that this reference matches the one shown in their Bakenye app.</p>
        <p>No Bakenye account has been created for the young person. If you consent, the young person may then create an account using their own email address.</p>
        <p>Bakenye requests consent to process the young person's account details, age group, learning progress and information they choose to submit in community features, for the purposes and retention practices described in the privacy notice.</p>
        <p><a href="${PRIVACY_NOTICE_URL}">Read the Bakenye privacy notice</a></p>
        <p><a href="${confirmationUrl}">Review and give consent</a></p>
        <p>This one-time link expires in 72 hours. Opening the link does not record consent. You must actively confirm on the page.</p>
        <p>If you are not the parent or legal guardian, or did not expect this request, ignore this email.</p>
        <p>Consent notice version: ${CONSENT_VERSION}</p>
      </div>`,
    }),
  });
  if (!mail.ok) {
    await supabase.rpc("_pre_signup_cancel", { p_request_id: requestId, p_signup_token_hash: signupTokenHash });
    return response({ error: "The guardian consent email could not be sent. Please retry later." }, 502);
  }
  return response({
    status: "pending_guardian", age_band: ageBand, request_id: requestId,
    signup_authorization: signupAuthorization,
  });
});
