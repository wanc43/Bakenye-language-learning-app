# Bakenye Flutter admin console

The admin console is available from Profile only when the signed-in user's
`public.profiles` row has an active `admin` or `super_admin` role.

## Moderation

- Review pending community posts and approve, reject or hide them.
- Review open community reports and mark them under review, resolved or dismissed.
- All writes are protected by Supabase row-level security and the
  `private.is_admin()` database helper.

## Publishing

- Publish official news articles.
- Publish time-bounded community announcements.
- Publish community events with a scheduled date, time, venue and location.

## Safety

The client checks the user's profile role for navigation and visibility.
This is only a user-experience check: database RLS policies remain the
security boundary. Never grant admin roles through client-side code.
