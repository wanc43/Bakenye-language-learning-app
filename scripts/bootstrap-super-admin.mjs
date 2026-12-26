import { createClient } from '@supabase/supabase-js';

const supabaseUrl = process.env.SUPABASE_URL;
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
const targetUserId = process.env.BAKENYE_BOOTSTRAP_USER_ID;

if (!supabaseUrl || !serviceRoleKey || !targetUserId) {
  console.error('Set SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and BAKENYE_BOOTSTRAP_USER_ID in your local shell.');
  process.exit(1);
}

if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(targetUserId)) {
  console.error('BAKENYE_BOOTSTRAP_USER_ID must be a valid Supabase Auth user UUID.');
  process.exit(1);
}

const supabase = createClient(supabaseUrl, serviceRoleKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const { data: existing, error: lookupError } = await supabase.auth.admin.getUserById(targetUserId);
if (lookupError || !existing.user) {
  console.error('Could not find the target Auth user:', lookupError?.message ?? 'User not found');
  process.exit(1);
}

const metadata = existing.user.app_metadata ?? {};
if (metadata.role === 'super_admin') {
  console.log('This account is already a super administrator. No change made.');
  process.exit(0);
}

const { data, error } = await supabase.auth.admin.updateUserById(targetUserId, {
  app_metadata: { ...metadata, role: 'super_admin' },
});

if (error || !data.user) {
  console.error('Could not assign the initial super administrator:', error?.message ?? 'Unknown error');
  process.exit(1);
}

console.log(`Initial super administrator assigned to Auth user ${data.user.id}. Sign out and sign in again to refresh the JWT.`);
