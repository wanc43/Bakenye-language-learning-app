import { createClient } from 'npm:@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const allowedRoles = new Set([
  'super_admin',
  'admin',
  'historian',
  'community_leader',
  'reporter',
  'staff',
  'member',
  'public',
  'customer',
]);

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });

  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const authorization = req.headers.get('Authorization');

  if (!supabaseUrl || !anonKey || !serviceRoleKey || !authorization?.startsWith('Bearer ')) {
    return json({ error: 'Server configuration or authentication is missing' }, 401);
  }

  const token = authorization.slice('Bearer '.length);
  const authClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: { user: actor }, error: authError } = await authClient.auth.getUser(token);
  if (authError || !actor || actor.app_metadata?.role !== 'super_admin') {
    return json({ error: 'Only an authenticated super administrator can assign roles' }, 403);
  }

  let payload: { userId?: string; role?: string };
  try {
    payload = await req.json();
  } catch {
    return json({ error: 'Invalid JSON body' }, 400);
  }

  const userId = payload.userId?.trim();
  const role = payload.role?.trim().toLowerCase();
  if (!userId || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
    return json({ error: 'A valid target user ID is required' }, 400);
  }
  if (!role || !allowedRoles.has(role)) {
    return json({ error: 'The requested role is not allowed' }, 400);
  }
  if (actor.id === userId) {
    return json({ error: 'You cannot change your own role' }, 400);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: targetResult, error: targetError } = await adminClient.auth.admin.getUserById(userId);
  if (targetError || !targetResult.user) {
    return json({ error: 'Target account was not found' }, 404);
  }

  const existingMetadata = targetResult.user.app_metadata ?? {};
  const { data: updated, error: updateError } = await adminClient.auth.admin.updateUserById(userId, {
    app_metadata: { ...existingMetadata, role },
  });
  if (updateError || !updated.user) {
    return json({ error: updateError?.message ?? 'Role update failed' }, 400);
  }

  // Keep the profile role synchronized for display only; it is never an authorization source.
  const { error: profileError } = await adminClient
    .from('profiles')
    .update({ role })
    .eq('id', userId);

  if (profileError) {
    return json({
      userId,
      role,
      warning: 'Auth role updated, but the display profile could not be synchronized.',
    }, 200);
  }

  return json({ userId, role, email: updated.user.email ?? '', message: 'Role updated. The target user must refresh their session.' });
});
