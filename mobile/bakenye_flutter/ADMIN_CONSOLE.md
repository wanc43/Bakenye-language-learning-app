# Bakenye Flutter admin console

The admin console is available from Profile only when the signed-in user's
`public.profiles` row has an active `admin` or `super_admin` role.

## Moderation

- Review pending cultural submissions and approve them into the archive using the contributor-selected visibility or reject them.
- Preview submitted images using short-lived signed URLs; audio recordings can be played in the review queue; PDF attachments remain private in Storage.
- Review contributor verification requests and mark contributors verified or reject requests.
- Review pending community posts and approve, reject or hide them.
- Review open community reports and mark them under review, resolved or dismissed.
- All writes are protected by Supabase row-level security and the
  `private.is_admin()` database helper.

## Publishing

- Publish official news articles.
- Publish time-bounded community announcements.
- Publish community events with a scheduled date, time, venue and location.

## Contributor submissions

The Explore screen allows signed-in users to submit stories and attach one
photo, audio file or PDF up to 15 MB. Files are uploaded to the private
`cultural-media` bucket under a folder named for the authenticated user.
Contributors choose public, signed-in community or administrator-only visibility. The submission stores only the Storage object path. The app generates
short-lived signed URLs for previews; it does not store expiring URLs in the
database. Uploaded files remain private until an approved, consented archive
record links to the object path. Public and community archive media then follow
the record's `access_level`; pending files are not readable by other users.

Contributor verification requests collect a self-described role, experience
summary and optional community references. They do not request government
identity documents. Verification is an editorial status and does not
automatically approve submitted cultural material.

## Supabase migrations

- `cultural_media_and_contributor_verification`
- `cultural_media_paths`
- `cultural_media_published_access`
- `cultural_submission_access_level`

All four migrations have been applied to the configured Bakenye Supabase project.

## Safety

The client checks the user's profile role for navigation and visibility.
This is only a user-experience check: database RLS policies remain the
security boundary. Never grant admin roles through client-side code.
