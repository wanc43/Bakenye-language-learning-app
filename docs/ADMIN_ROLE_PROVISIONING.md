# Admin role provisioning

The application treats Supabase Auth `app_metadata.role` as the only authorization source.

## Supported roles

- `super_admin`
- `admin`
- `historian`
- `community_leader`
- `reporter`
- `staff`

New sign-ups receive `user_metadata.role=member` only for display/default-account purposes. That value is never trusted for authorization. A user's `profiles.role` is also not an authorization source.

## Assigning an administrator

Assign roles only from a trusted server environment using the Supabase Admin Auth API (for example, a protected Edge Function or a one-time trusted operator script). The operation must:

1. Authenticate the operator independently and restrict it to an authorized owner.
2. Resolve the target account by its verified user ID.
3. Set `app_metadata.role` using the Supabase Admin API.
4. Never accept a requested role from an ordinary client without server-side authorization.
5. Never put the Supabase service-role key in browser code, Vite environment variables prefixed with `VITE_`, or source control.

After changing a role, the target user must refresh their session/sign in again to receive a JWT containing the new app metadata.

## Important rollout note

Do not apply the learning migration until every intended administrator has been provisioned with `app_metadata.role`. The learning-content RLS policies currently grant authoring access only to `admin` and `super_admin`; the other trusted staff roles can access the admin shell but are not authorized to author learning content.


## Deploying the role-assignment function

The repository includes `supabase/functions/admin-set-user-role/index.ts`. Deploy it from a trusted developer machine with the Supabase CLI after linking the correct project:

```sh
supabase link --project-ref mmkucjtoulveeowyiccv
supabase functions deploy admin-set-user-role
```

The function uses the project's server-provided `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` environment values. Do not copy the service-role key into the app or commit it. Only an authenticated user whose current trusted `app_metadata.role` is `super_admin` may call the function. The function blocks changing one's own role.

The browser role-management screen now calls this function. Role changes will fail closed until the function is deployed and a super administrator is provisioned. The database migration still needs separate review and approval; the function's profile synchronization is only for display and does not authorize access.


## First super administrator (one-time bootstrap)

The Edge Function intentionally requires an existing `super_admin`, so the first one must be assigned from a trusted local machine by the project owner:

1. Create your normal account through the app and verify the email address.
2. Find that account's Auth user UUID in Supabase Dashboard → Authentication → Users.
3. Run the bootstrap script locally. It reads secrets only from environment variables and does not print the service-role key.

PowerShell example:

```powershell
$env:SUPABASE_URL = "https://YOUR_PROJECT_REF.supabase.co"
$env:SUPABASE_SERVICE_ROLE_KEY = "YOUR_SERVICE_ROLE_KEY"
$env:BAKENYE_BOOTSTRAP_USER_ID = "YOUR_AUTH_USER_UUID"
node scripts/bootstrap-super-admin.mjs
```

Replace the placeholders locally. Never commit them, paste the service-role key into ChatGPT, or place it in any `VITE_*` variable. After the script confirms success, sign out and sign in again. Then deploy `admin-set-user-role` so that the super administrator can securely delegate other roles from the app.

The script is not run by CI and has not been executed against the live project.


## Dependency remediation status (December 2026)

The non-forced `npm audit fix` completed and the updated lockfile was committed to the development branch. The dependency workflow passed TypeScript and production build checks before committing. The audit now reports **6 remaining findings: 4 high, 1 moderate, 1 low, and 0 critical**, down from 27 findings including 4 critical. The remaining high findings include a Firebase dependency chain; npm reports that fully fixing it would require a breaking Firebase upgrade. That upgrade was deliberately not forced.

The application CI and Deno Edge Function checks also passed on the development branch after the role-provisioning changes. A fresh CI run is being triggered against the dependency-update commit.


## Updated dependency audit result

The unused `firebase` package was removed after confirming there are no Firebase imports in the application source. This removed the vulnerable Firebase/Firestore dependency chain without a breaking major-version upgrade. The compatible lockfile update passed TypeScript and production build checks. The latest audit reports **2 remaining findings: 1 moderate and 1 low, with 0 high and 0 critical**.


## Final compatible dependency audit (December 2026)

The unused Firebase dependency was removed, and the transitive `qs` package was pinned to patched version `6.17.2`. The latest non-forced npm audit now reports **zero vulnerabilities** (0 critical, 0 high, 0 moderate, 0 low). The dependency update workflow passed TypeScript and production build checks before committing the lockfile.
