import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const authorization = request.headers.get("Authorization");
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
  let secretKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (secretKeysRaw) {
    try { secretKey = JSON.parse(secretKeysRaw).default || secretKey; } catch { /* use legacy key if present */ }
  }
  if (!authorization || !url || !anonKey || !secretKey) {
    return new Response(JSON.stringify({ error: "Unauthorized" }), {
      status: 401,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    const userClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData, error: authError } = await userClient.auth.getUser();
    if (authError || !userData.user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const body = await request.json();
    const exerciseId = typeof body.exercise_id === "string" ? body.exercise_id : "";
    const optionId = typeof body.option_id === "string" ? body.option_id : "";
    if (!exerciseId || !optionId) {
      return new Response(JSON.stringify({ error: "exercise_id and option_id are required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // The service key stays inside the Edge Function and is never returned to the client.
    const adminClient = createClient(url, secretKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: exercise, error: exerciseError } = await adminClient
      .from("exercises")
      .select("id, lesson_id, is_published")
      .eq("id", exerciseId)
      .maybeSingle();
    if (exerciseError || !exercise?.is_published) {
      return new Response(JSON.stringify({ error: "Exercise not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: lesson } = await adminClient
      .from("lessons").select("id, module_id, is_published")
      .eq("id", exercise.lesson_id).maybeSingle();
    const { data: module } = lesson
      ? await adminClient.from("learning_modules").select("id, path_id, is_published")
          .eq("id", lesson.module_id).maybeSingle()
      : { data: null };
    const { data: path } = module
      ? await adminClient.from("learning_paths").select("id, is_published")
          .eq("id", module.path_id).maybeSingle()
      : { data: null };

    if (!lesson?.is_published || !module?.is_published || !path?.is_published) {
      return new Response(JSON.stringify({ error: "Exercise not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const [{ data: selectedOption }, { data: answerKey }] = await Promise.all([
      adminClient.from("exercise_options").select("id")
        .eq("id", optionId).eq("exercise_id", exerciseId).maybeSingle(),
      adminClient.from("exercise_answer_keys").select("correct_option_id")
        .eq("exercise_id", exerciseId).maybeSingle(),
    ]);

    const correct = Boolean(selectedOption && answerKey && answerKey.correct_option_id === optionId);
    return new Response(JSON.stringify({ correct }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (_error) {
    return new Response(JSON.stringify({ error: "Unable to check answer" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
