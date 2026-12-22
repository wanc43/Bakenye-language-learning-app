import { createClient } from "npm:@supabase/supabase-js@2.95.0";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { autoRefreshToken: false, persistSession: false } },
);
const CONSENT_VERSION = "guardian-consent-v1";

function html(title: string, message: string, status = 200) {
  return new Response(`<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title}</title></head><body style="font-family:Arial,sans-serif;max-width:640px;margin:48px auto;padding:20px;line-height:1.6"><h1>${title}</h1><p>${message}</p></body></html>`, {
    status,
    headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" },
  });
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req: Request) => {
  if (req.method !== "GET") return html("Invalid request", "Use the consent link in the email.", 405);
  const token = new URL(req.url).searchParams.get("token") ?? "";
  if (!/^[A-Za-z0-9_-]{40,50}$/.test(token)) {
    return html("Invalid link", "This consent link is invalid or incomplete.", 400);
  }
  const { data, error } = await supabase.rpc("_age_assurance_confirm", {
    p_token_hash: await sha256(token),
    p_consent_version: CONSENT_VERSION,
  });
  if (error) return html("Unable to process consent", "Please contact the Bakenye app administrator.", 500);
  if (data !== true) {
    return html("Link expired or already used", "This one-time link has expired or has already been used. The young person can request a new consent email.", 410);
  }
  return html("Consent recorded", "Thank you. Guardian consent has been recorded. The young person can return to Bakenye and refresh their account status.");
});
