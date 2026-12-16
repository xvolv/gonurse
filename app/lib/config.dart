/// App-wide settings that may need changing without touching UI code.
library;

/// Notes built into the app, for the first launch offline (the repo's
/// `bundle/` folder, made by tools/make_bundle.py): the free course in full
/// and the others as outlines. The full notes come from the server (the
/// pay function's "content" action), only for courses this phone may open.
const bundledContentDir = 'packages/gonurse_files/bundle/';

/// Exit-exam courses without notes yet: shown as name-only cards after the
/// real courses, in this order. A course drops off this list by itself once
/// `version.json` has a course with the same ID. (Maternity and Gynecology
/// are covered by `obgyn`; Medical-Surgical I & II by `medsurg`.)
const plannedCourses = {
  'first_aid': 'First Aid',
  'research': 'Research',
  'psychiatry': 'Psychiatry',
  'fundamentals': 'Fundamentals of Nursing',
  'nutrition': 'Nutrition',
  'pediatrics': 'Pediatrics',
  'community_health': 'Community Health',
  'cdc': 'CDC (Communicable Disease Control)',
  'leadership': 'Leadership & Management',
};

/// Chat sites for Ask AI (see `features/ask/ai_target.dart`).
const chatGptUrl = 'https://chatgpt.com/';
const deepSeekUrl = 'https://chat.deepseek.com/';

/// The notes file of a course, both bundled and on the server.
String notesFile(String courseId) => '${courseId}_notes.json';

/// The GoNurse server (Supabase). The publishable key is meant to be in the
/// app; it only allows what the database rules and functions allow.
const supabaseUrl = 'https://nmyhemkoaldernumvdqc.supabase.co';
const supabaseKey = 'sb_publishable_8KbV4IjY25AqVTUczef00Q_dVxHKLbz';

/// The course open before unlocking until the server's setting arrives
/// (the admin can change it); every other course is locked.
const freeCourse = 'pharmacology';

/// The latest GoNurse release on GitHub (the app offers it as an update).
const latestReleaseApi =
    'https://api.github.com/repos/xvolv/gonurse-apk/releases/latest';

/// The APK's file name on each release.
const releaseApkName = 'GoNurse.apk';
