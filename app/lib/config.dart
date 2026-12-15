/// App-wide settings that may need changing without touching UI code.
library;

/// Public repo serving `version.json` and `<course>_notes.json` at its root.
/// The keys of `version.json` are the courses.
const contentBaseUrl =
    'https://raw.githubusercontent.com/xvolv/gonurse-content/main/';

/// Bundled copy of the same files, for the first launch offline
/// (the repo's `content/` folder, see ../pubspec.yaml).
const bundledContentDir = 'packages/gonurse_files/content/';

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

/// Source PDFs are bundled from the repo's `files/` folder (see ../pubspec.yaml).
const sourceFilesAssetDir = 'packages/gonurse_files/files/';

/// The notes file of a course, both bundled and on the server.
String notesFile(String courseId) => '${courseId}_notes.json';

/// Payment details shown on the Unlock screen. Leave a value empty to hide
/// that line. [payTelegram] is a username without the @.
const payPrice = '';
const payTelebirr = '';
const payTelegram = '';

/// The one course open before unlocking; every other course is locked.
const freeCourse = 'fundamentals';
