/// App-wide constants. Secrets are NOT stored here: pass the Supabase anon key at
/// build time with `--dart-define=SUPABASE_ANON_KEY=...`.
///
/// (PHP equivalent: config.php, which was git-ignored. The anon/publishable key is
/// safe to ship in a client because Row Level Security protects the data — but never
/// put the `service_role` key in a Flutter app.)
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://ksmoesukwmalkhnzxtpw.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_7LgrfVxFtVrlAvEY2sba4Q_MOczq7U9',
  );
  static const appRedirectOrigin = String.fromEnvironment(
    'APP_REDIRECT_ORIGIN',
  );

  // Storage buckets (created by the SQL migration)
  static const productImagesBucket = 'product-images';
  static const paymentProofsBucket = 'payment-proofs';

  // Business info (from index.php / footer.php / checkout.php)
  static const currencySymbol = '₱';
  static const phoneDisplay = '+63 952 486 7403';
  static const phoneTel = '+639524867403';
  static const email = 'milliesmunchies0@gmail.com';
  static const eWalletNumber = '0952 486 7403';
  static const eWalletAccountName = 'Millie S.';

  static const facebookUrl = 'https://www.facebook.com/profile.php?id=61581692026200';
  static const instagramUrl = 'https://www.instagram.com/milliesmunchiesph';
  static const tiktokUrl = 'https://www.tiktok.com/@milliesmunchiesph';
  static const whatsappUrl = 'https://wa.me/639524867403';
}
