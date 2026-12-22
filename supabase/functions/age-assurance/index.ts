import { createClient } from "npm:@supabase/supabase-js@2.95.0";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
let serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
if (secretKeysRaw) {
  try { serviceRoleKey = JSON.parse(secretKeysRaw).default || serviceRoleKey; } catch { /* use legacy key if present */ }
}
if (!serviceRoleKey) throw new Error("Missing Supabase server secret key.");
const RESEND_API_KEY = Deno.env.get("RESEND_API_KEY");
const FROM_EMAIL = Deno.env.get("GUARDIAN_CONSENT_FROM_EMAIL");
const PRIVACY_NOTICE_URL = Deno.env.get("BAKENYE_PRIVACY_NOTICE_URL");
const CONSENT_VERSION = "guardian-consent-v1";
const supabase = createClient(SUPABASE_URL, serviceRoleKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});

function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

function ageOnDate(dob: string, today = new Date()): number | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dob)) return null;
  const [year, month, day] = dob.split("-").map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 ||
      date.getUTCDate() !== day) return null;
  const now = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate()));
  if (date.getTime() > now.getTime()) return null;
  let age = now.getUTCFullYear() - year;
  if (now.getUTCMonth() < month - 1 ||
      (now.getUTCMonth() === month - 1 && now.getUTCDate() < day)) age--;
  return age;
}

function randomToken(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function ensureMemberProfile(user: { id: string; email?: string; user_metadata?: Record<string, unknown> }, ageBand: string) {
  const { data: existing, error: readError } = await supabase
    .from("member_profiles").select("user_id").eq("user_id", user.id).maybeSingle();
  if (readError) throw readError;
  const ageFields = {
    age_band: ageBand,
    age_band_set_at: new Date().toISOString(),
    is_discoverable: false,
    show_online_status: false,
  };
  if (existing) {
    const { error } = await supabase.from("member_profiles").update(ageFields).eq("user_id", user.id);
    if (error) throw error;
    return;
  }
  const metadata = user.user_metadata ?? {};
  const base = (user.email?.split("@")[0] ?? "member").toLowerCase().replace(/[^a-z0-9_]/g, "").slice(0, 18) || "member";
  const { error } = await supabase.from("member_profiles").insert({
    user_id: user.id,
    username: `${base}_${user.id.slice(0, 6)}`,
    display_name: typeof metadata.display_name === "string" ? metadata.display_name : "Bakenye learner",
    bio: "", location_label: "", interests: [], ...ageFields,
  });
  if (error) throw error;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "GET" && req.method !== "POST") return response({ error: "Method not allowed" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  const jwt = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
  if (!jwt) return response({ error: "Sign in is required." }, 401);
  const { data: { user }, error: authError } = await supabase.auth.getUser(jwt);
  if (authError || !user) return response({ error: "Your session could not be verified." }, 401);

  if (req.method === "GET") {
    const { data, error } = await supabase.rpc("_age_assurance_status", { p_user_id: user.id });
    if (error) return response({ error: "Could not load age-assurance status." }, 500);
    const row = Array.isArray(data) ? data[0] : null;
    return response({
      age_band: row?.age_band ?? null,
      status: row?.status ?? "not_started",
      consented_at: row?.consented_at ?? null,
    });
  }

  let body: { date_of_birth?: string; guardian_email?: string };
  try { body = await req.json(); } catch { return response({ error: "Invalid request body." }, 400); }
  const age = typeof body.date_of_birth === "string" ? ageOnDate(body.date_of_birth) : null;
  if (age === null) return response({ error: "Enter a valid date of birth." }, 400);
  if (age < 13) {
    return response({
      error: "Bakenye accounts are currently available from age 13. No date of birth was stored.",
      code: "MINIMUM_AGE",
    }, 403);
  }

  const ageBand = age >= 18 ? "18_plus" : age <= 15 ? "13_15" : "16_17";
  if (ageBand === "18_plus") {
    const { error } = await supabase.rpc("_age_assurance_set", {
      p_user_id: user.id,
      p_age_band: ageBand,
      p_status: "verified",
    });
    if (error) return response({ error: "Could not save age assurance." }, 500);
    try { await ensureMemberProfile(user, ageBand); } catch { return response({ error: "Age was verified, but the community profile could not be updated." }, 500); }
    return response({ status: "verified", age_band: ageBand });
  }

  const guardianEmail = (body.guardian_email ?? "").trim().toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(guardianEmail)) {
    return response({ error: "Enter a valid parent or legal guardian email address." }, 400);
  }
  if (user.email && guardianEmail === user.email.toLowerCase()) {
    return response({ error: "Use a parent or legal guardian email address, not your own." }, 400);
  }
  if (!RESEND_API_KEY || !FROM_EMAIL || !PRIVACY_NOTICE_URL || !PRIVACY_NOTICE_URL.startsWith("https://")) {
    return response({
      error: "Guardian consent is unavailable until the verified email sender and published HTTPS privacy notice are configured.",
      code: "EMAIL_NOT_CONFIGURED",
    }, 503);
  }

  const token = randomToken();
  const tokenHash = await sha256(token);
  const expiresAt = new Date(Date.now() + 72 * 60 * 60 * 1000).toISOString();
  const { error: saveError } = await supabase.rpc("_age_assurance_set", {
    p_user_id: user.id,
    p_age_band: ageBand,
    p_status: "pending_guardian",
    p_guardian_email: guardianEmail,
    p_token_hash: tokenHash,
    p_expires_at: expiresAt,
  });
  if (saveError) return response({ error: "Could not create the guardian-consent request." }, 500);

  const confirmationUrl = `${SUPABASE_URL}/functions/v1/guardian-consent-confirm?token=${encodeURIComponent(token)}`;
  const emailPayload = {
    from: FROM_EMAIL,
    to: [guardianEmail],
    subject: "Bakenye: parent or guardian consent requested",
    html: `<div style="font-family:Arial,sans-serif;line-height:1.6;max-width:620px">
      <h2>Bakenye parent or guardian consent</h2>
      <p>A Bakenye account holder has indicated that they are aged ${ageBand === "13_15" ? "13–15" : "16–17"} and has provided this email as their parent or legal guardian's address.</p>
      <p><strong>Please proceed only if you are the child's parent or legal guardian and have authority to give this consent.</strong></p>
      <p>Bakenye requests your permission to process the young person's account email, display name, age group, learning progress and information they choose to submit in community features, for the purposes and retention practices described in the privacy notice. Community discovery, messaging, groups and presence remain disabled until you confirm.</p>
      <p><a href="${PRIVACY_NOTICE_URL}">Read the Bakenye privacy notice</a></p>
      <p><a href="${confirmationUrl}">Review and give consent</a></p>
      <p>This one-time link expires in 72 hours. If you did not expect this request, ignore this email. No consent will be recorded.</p>
      <p>Consent record version: ${CONSENT_VERSION}</p>
    </div>`,
  };
  const mail = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { "Authorization": `Bearer ${RESEND_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify(emailPayload),
  });
  if (!mail.ok) {
    await supabase.rpc("_age_assurance_clear_pending", { p_user_id: user.id });
    return response({ error: "The consent email could not be sent. Please retry later." }, 502);
  }
  // The email address is needed only to deliver the message; do not retain it
  // while the request is pending.
  await supabase.rpc("_age_assurance_clear_guardian_email", { p_user_id: user.id });

  try { await ensureMemberProfile(user, ageBand); } catch {
    return response({ error: "Consent email sent, but the community profile could not be initialized." }, 500);
  }

  return response({ status: "pending_guardian", age_band: ageBand });
});
