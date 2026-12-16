# Prompt for the promo website agent

Copy everything below the line into the agent.

---

You are improving the promo website for **GoNurse**, an Android app that helps Ethiopian nursing students prepare for the national nursing licensing exam (the exit exam, EHPLE). Make it a clean, serious, fast landing page that makes a student want to download the app and pay to unlock it.

## Where things are

- Website folder (the only folder you may change): `C:\works\gonurse\promo\`
- A first version already exists there: `index.html`, `style.css`, `site.js`, `config.js`, `icon.png` (app logo, 512 px), `favicon.png`. Read all of it first. Keep what is good, fix what is wrong (listed below) and improve the design. A full rewrite is fine if it ends up cleaner.
- Real screenshots from the app, taken on a phone today: `C:\works\gonurse\promo\screenshots\` (PNG, 1048 x 2192 each, status bar already cropped off):

| File | What it shows |
|---|---|
| `01-home.png` | Home: "ACE YOUR EXIT EXAM" bar, Study Notes (12 courses, 441 notes), Exam Practice (488 questions), Latest news from Tikvah University (Amharic headlines) |
| `02-library.png` | Library: list of courses with units and notes counts |
| `03-course.png` | Pharmacology course: search box and the 8 unit cards |
| `04-unit-notes.png` | Reading a unit: "Renal & Cardiovascular", the whole unit on one page |
| `05-digoxin.png` | Reading the Digoxin section, clean text |
| `06-highlight.png` | The pen bar open (scroll, highlighter, pen, eraser, undo, clear, 5 colours) and two highlighted lines |
| `07-source-link.png` | Long-press on a paragraph: "Open in my notes", jumps to the page of the original handout PDF |
| `08-ask-ai.png` | Ask AI: a paragraph selected, ChatGPT and DeepSeek buttons above it |
| `09-practice.png` | Practice tab: courses with question counts |
| `10-practice-units.png` | Practice for one course: all units mixed, or one unit |
| `11-question.png` | A practice question before answering (A to D) |
| `12-answer.png` | After answering: correct answer in green, and every option has its own short explanation |
| `13-dark-home.png` | Home in dark mode |
| `14-dark-notes.png` | Reading notes in dark mode |

Pick the strongest 5 to 8 for the page (suggested: hero = `05-digoxin` or `04-unit-notes`; features = `12-answer`, `08-ask-ai`, `06-highlight`, `01-home`, `14-dark-notes`). Do not crop out important content. For the web, make resized copies (about 540 px wide, WebP or optimized PNG) in a new folder like `promo/img/`, and keep the originals.

## Facts you may use (all true today)

- 12 courses, 76 units, 441 notes, 488 practice questions, each with an explained answer.
- Courses: Pharmacology; Medical-Surgical Nursing; Obstetrics & Gynecology Nursing; Pediatrics & Child Health Nursing; Fundamentals of Nursing; Psychiatric & Mental Health Nursing; Communicable Disease Control; Community Health Nursing; Leadership, Management, Ethics & Nursing Education; Research Methods, Biostatistics & Epidemiology; Nutrition; First Aid & Emergency Care. The existing `index.html` already has the per-course units and question counts; keep them.
- Notes are full readable notes in simple English. You tap a unit and read the whole unit on one page, like a book. An up arrow at the bottom left takes you back to the top.
- Practice: single best answer, four options, the same style as the exam. After you answer, every option shows why it is right or wrong. Practise a whole course or one unit.
- Ask AI: double-tap a paragraph, then tap ChatGPT or DeepSeek. The app sends the lines with a ready question ("Explain in Amharic", "Simpler", "Quiz me"). You need the ChatGPT or DeepSeek app or a browser, and internet for this part only.
- Pen: highlighter (sticks to the text), pen, eraser, undo, clear, 5 colours. Marks are saved on the note.
- For courses made from real handouts, a long-press on a paragraph opens the matching page of the original handout PDF. Do not say this works for every course.
- My files: add your own PDF handouts; they open in the app and remember your page.
- Exit exam news (registration dates, announcements) is collected for you and shown on Home.
- Works offline: notes and questions are inside the app. Internet is only needed to pay, get new content, read news and use Ask AI. New notes and questions arrive by themselves when online.
- Dark mode.
- Android only (no iPhone yet).
- Price: **100 birr, one time**, opens all 12 courses on one phone for life. No subscription, no card, no account.
- Free to try: Pharmacology is free to read before paying.
- How paying works now (the existing site is out of date here, fix it):
  1. Install and read Pharmacology for free.
  2. In the app, open Unlock and send 100 birr with Telebirr to the number shown in the app.
  3. Paste the whole SMS you get from 127, or add a screenshot of the Telebirr receipt. Add your name and phone number and tap Send.
  4. Most payments unlock by themselves within minutes. If not, we check it by hand.
- Changing phones: message us and we move the unlock to the new phone. No second payment.
- Exam share by area (from the 2024 EHPLE nursing information booklet; already in the page, keep it): Adult health 36.5%, Child health 27%, Maternal health 9.5%, Mental health 7.5%, Health promotion 5.5%, Professionalism 5%, Leadership 5%, Research 4%.

## Do not claim

- No user counts, pass rates, ratings, reviews or testimonials. There are none yet; do not invent them.
- Not official: GoNurse is not made by or connected to the Ministry of Health. These are study notes and practice questions, not the real exam questions. Keep the "Not affiliated with the Ministry of Health" line.
- Do not promise iPhone, a web version or features not listed above.
- No made-up Amharic. Write the site in English. Only use Amharic if the owner gives you the exact text.

## Things to fix in the current version

- The HTML phone mock in the hero shows an "Activity" tab that no longer exists (the app has Home, Library, Practice). Replace the fake mock with real screenshots.
- The pay steps and FAQ say "enter the transaction number". Change them to the flow above (paste the 127 SMS or add a screenshot).
- Set `price: '100 birr'` in `config.js`. Leave `downloadUrl`, `telebirr` and `telegram` empty for the owner to fill. Keep the logic in `site.js` that hides or fills these.

## Design rules (strict, from the owner)

- **No rounded corners anywhere**: `border-radius: 0` on cards, buttons, inputs, images, screenshots, badges. Show screenshots as flat rectangles with a thin 1 px border or a soft shadow, not inside a rounded fake phone frame.
- **Colours from the app**: red `#D12824` (brand), dark red `#9E1B18`, brown `#BA7749` (second colour), dark brown `#7A4A2A`, cream `#F8D9B4`, paper `#FFFAF5`, white. Dark sections can use `#1C1614`.
- **No emoji** anywhere.
- **No filled colour boxes behind icons, numbers or letters**, and no light tinted same-colour backgrounds to highlight things. Use plain line icons and clean borders.
- **No coloured stripes** on the top or left of cards.
- Lists: no box around each row and no 1-2-3 numbering. Group rows in one flat block split by thin lines.
- Tone: serious, clear and calm, like a real product. Short sentences in simple English (most readers use English as a second language). No hype words like "revolutionary" or "ultimate".

## Technical requirements

- Plain static HTML, CSS and a little JS. No framework, no build step, no external CDNs, fonts or trackers. It must work when you open `index.html` straight from disk and on any static host (GitHub Pages, Netlify, Cloudflare Pages). Use relative paths only.
- Mobile first. Most visitors open the link from Telegram on a cheap Android phone with slow, costly data. Keep the whole page under about 1.5 MB: compress images, give them `width`/`height`, and use `loading="lazy"` below the fold. Use system fonts.
- Make a share image `promo/og-image.png` (1200 x 630) from the logo, the tagline "Ace your exit exam" and one or two screenshots, and point `og:image` and `twitter:image` at it. Telegram shows it when the link is shared.
- Accessibility: real alt text on screenshots, good contrast, visible focus, works at 320 px wide and on desktop.
- Before you finish, open the page in a browser at phone width (360 px) and at desktop width and check it with screenshots. Fix anything broken, cut off or overlapping.

## When done

- Change only files inside `C:\works\gonurse\promo\`. Do not touch `app/`, `admin/`, `supabase/` or anything else.
- Commit only the `promo/` folder with a clear message and push. If push asks for a login, stop and tell the owner.
- Report briefly: which screenshots you used and where, what you changed, and the values the owner still has to fill in `config.js`.
