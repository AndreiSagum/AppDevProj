/// Supabase project the app stores its data in. Override at build time with
/// `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...`.
///
/// The key must be the project's *publishable* (anon) key, which is meant to ship inside apps.
/// Never put the secret / service_role key here.
const String supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://wiyneybkvbmkwrsdcddi.supabase.co',
);

const String supabaseKey = String.fromEnvironment('SUPABASE_KEY', defaultValue: kPublishableKey);

/// Publishable key of the project above (Dashboard -> Project Settings -> API Keys).
const String kPublishableKey = 'sb_publishable_D9FS7_YcU88Dp9iibVVZaw_zNhn7omb';
