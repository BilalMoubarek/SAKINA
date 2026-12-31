# SAKINA Admin

The admin dashboard is a static page served at `/admin/` by the same web host as the Flutter web build.

## Connect a dedicated Supabase project

1. The dedicated SAKINA Supabase project is already created in the BiFa Creatives organization (region `eu-west-3`).
2. The schema and Storage bucket are already provisioned by the setup migration.
3. Create your own user in Supabase Authentication.
4. Promote that exact user to admin by running the final commented SQL statement in the setup script with your email.
5. The Project URL and publishable key are already configured in `web/admin/config.js`. Only the publishable key belongs in browser code. Never paste a service_role or secret key here.
6. Build and deploy the Flutter web app. The static dashboard is available at `/admin/`.

## Dashboard features

- Email/password sign-in and admin-role check using trusted `app_metadata`.
- Overview counts for reciters and published audio tracks.
- Add, edit, publish, unpublish, and delete reciters.
- Upload audio files to the `sakina-media` bucket and register tracks against a Surah and reciter.
- Search the catalogue and sign out.

## Security model

- The browser uses only the project's publishable/anon key.
- Every catalogue table has RLS enabled.
- Public app users can read only active reciters, active tracks, and explicitly public settings.
- Write operations and media uploads require `app_metadata.role = admin`.
- Never use `user_metadata` for authorization. Never expose a service-role or secret key.

## Current integration status

The dedicated SAKINA project is connected. The database schema, RLS policies, and public `sakina-media` bucket are provisioned. The first Auth user still needs to be created and promoted to the trusted admin role before dashboard sign-in can work.
