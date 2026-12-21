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
