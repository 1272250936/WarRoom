/// The app's name lives here. Change it here and in the two platform files listed in README.md.
const appName = 'WarRoom';

/// Both values are public by design: the database rules protect the data.
/// They come from env.json (see env.example.json). Never put a secret key in the app.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

final marathon = DateTime(2027, 1, 24);

/// The build file says "second week of February 2027". The countdown uses its Monday, as the prototype does.
final fest = DateTime(2027, 2, 8);
