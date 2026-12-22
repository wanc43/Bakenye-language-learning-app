import { createClient } from "npm:@supabase/supabase-js@2.95.0";

const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
let serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
if (secretKeysRaw) {
  try { serviceRoleKey = JSON.parse(secretKeysRaw).default || serviceRoleKey; } catch { /* legacy fallback */ }
}
if (!serviceRoleKey) throw new Error("Missing Supabase server secret key.");
const supabase = createClient(Deno.env.get("SUPABASE_URL")!, serviceRoleKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});
const CONSENT_VERSION = "guardian-pre-signup-v1";
const PRIVACY_NOTICE_URL = Deno.env.get("BAKENYE_PRIVACY_NOTICE_URL") ?? "";

function page(title: string, body: string, status = 200) {
  return new Response(`<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title></head><body style="font-family:Arial,sans-serif;max-width:640px;margin:48px auto;padding:20px;line-height:1.6"><h1>${title}</h1>${body}</body></html>`, {
    status, headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" },
  });
}
async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
Deno.serve(async (req: Request) => {
  if (req.method === "GET") {
    const token = new URL(req.url).searchParams.get("token") ?? "";
    if (!/^[A-Za-z0-9_-]{40,50}$/.test(token)) return page("Invalid link", "<p>This consent link is invalid or incomplete.</p>", 400);
    return page("Bakenye guardian consent", `
      <p>No account has yet been created for the young person. You are being asked to confirm that you are their parent or legal guardian and have authority to give consent.</p>
      <p>Bakenye requests consent to process the young person's account details, age group, learning progress and information they choose to submit in community features, for the purposes and retention practices described in the privacy notice.</p>
      <p><a href="${PRIVACY_NOTICE_URL}">Read the Bakenye privacy notice</a></p>
      <p>Only continue if you have read the notice and voluntarily agree.</p>
      <form method="post">
        <input type="hidden" name="token" value="${token}">
        <label style="display:block;margin:18px 0"><input type="checkbox" name="guardian_attestation" value="yes" required> I confirm that I am the parent or legal guardian and I give this consent.</label>
        <button type="submit" style="padding:12px 18px">Confirm guardian consent</button>
      </form>
      <p>Opening this page does not record consent. If you did not expect this request, close the page.</p>`);
  }
  if (req.method !== "POST") return page("Invalid request", "<p>Open the consent link from the email.</p>", 405);
  let form: FormData;
  try { form = await req.formData(); } catch { return page("Invalid request", "<p>The form could not be read.</p>", 400); }
  const token = String(form.get("token") ?? "");
  if (form.get("guardian_attestation") !== "yes" || !/^[A-Za-z0-9_-]{40,50}$/.test(token)) {
    return page("Consent not recorded", "<p>The required guardian confirmation was not provided.</p>", 400);
  }
  const { data, error } = await supabase.rpc("_pre_signup_confirm", {
    p_guardian_token_hash: await sha256(token), p_consent_version: CONSENT_VERSION,
  });
  if (error) return page("Unable to process consent", "<p>Please try again later.</p>", 500);
  if (data !== true) return page("Link expired or already used", "<p>This one-time link has expired or has already been used. The young person must start the registration process again.</p>", 410);
  return page("Consent recorded", "<p>Thank you. Guardian consent has been recorded. No account has been created yet. The young person can now return to Bakenye, check the consent status and complete registration.</p>");
});
