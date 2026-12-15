// Brings exit-exam news from public Telegram channels into the news table.
// Called every 6 hours by a cron job (with the x-cron-key header), or by an
// admin from the app ("Fetch from Telegram now", with their login).
// Deployed with --no-verify-jwt; both are checked here.
//
// It reads each channel's public page (https://t.me/s/<channel>, no login),
// keeps posts that contain one of the source's match words, and adds the
// ones it hasn't seen. Items already in the table are never changed, so an
// admin's edit, pin or delete stays as it is.
import { cors, db, json } from "../_shared/core.ts";

const SOURCES = [
  {
    channel: "ethio_moe",
    label: "Ministry of Education",
    match: [
      "exit exam", "exit-exam", "መውጫ ፈተና", "nursing", "ነርስ",
      "health science", "ጤና ሳይንስ", "licens", "የብቃት ምዘና",
      "የከፍተኛ ትምህርት ፈተና",
    ],
  },
  {
    channel: "tikvahuniversity",
    label: "Tikvah-University",
    match: [
      "exit exam", "exit-exam", "መውጫ ፈተና", "nursing", "ነርስ", "ነርሲንግ",
      "licensing exam", "የብቃት ምዘና",
    ],
  },
];

const PAGES = 6; // about 20 posts a page
const MAX_AGE_DAYS = 120;
const TITLE_MAX = 110;
const BODY_MAX = 900;

type Post = { post: string; time: string; text: string };

/** Posts on one t.me/s page: id ("channel/123"), time and text. */
function readPage(html: string): Post[] {
  const posts: Post[] = [];
  const starts = [...html.matchAll(/<div[^>]*\bdata-post="([^"]+)"/g)];
  starts.forEach((m, i) => {
    const part = html.slice(m.index, starts[i + 1]?.index ?? html.length);
    const time = part.match(/<time[^>]*datetime="([^"]+)"/)?.[1] ?? "";
    posts.push({ post: m[1], time, text: messageText(part) });
  });
  return posts;
}

/**
 * The text of every message-text div in a post, divs inside counted. Telegram
 * sometimes nests one message-text div in another: the inner one is read
 * once, as part of the outer.
 */
function messageText(part: string): string {
  const out: string[] = [];
  const open = /<div[^>]*class="[^"]*\btgme_widget_message_text\b[^"]*"[^>]*>/g;
  let done = 0; // where the last div read ends
  for (const m of part.matchAll(open)) {
    if (m.index! < done) continue;
    let depth = 1;
    const tags = /<\/?div\b[^>]*>/g;
    tags.lastIndex = m.index! + m[0].length;
    let end = part.length;
    for (let t; (t = tags.exec(part));) {
      depth += t[0].startsWith("</") ? -1 : 1;
      if (depth === 0) {
        end = t.index;
        break;
      }
    }
    out.push(part.slice(m.index! + m[0].length, end));
    done = end;
  }
  return out.map(toText).join("\n\n");
}

function toText(html: string): string {
  return decode(
    html.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]+>/g, ""),
  );
}

function decode(s: string): string {
  const named: Record<string, string> = {
    amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ",
    lrm: "\u200e", rlm: "\u200f", zwj: "\u200d", zwnj: "\u200c",
    ndash: "\u2013", mdash: "\u2014", hellip: "\u2026", bull: "\u2022",
    middot: "\u00b7", laquo: "\u00ab", raquo: "\u00bb", lsquo: "\u2018",
    rsquo: "\u2019", ldquo: "\u201c", rdquo: "\u201d",
  };
  return s.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (all, e: string) => {
    if (e[0] === "#") {
      const n = e[1] === "x" || e[1] === "X"
        ? parseInt(e.slice(2), 16)
        : parseInt(e.slice(1), 10);
      return Number.isFinite(n) ? String.fromCodePoint(n) : all;
    }
    return named[e.toLowerCase()] ?? all;
  });
}

// Emoji and decorative symbols (check marks, pins, arrows): GoNurse shows
// none.
const SYMBOLS =
  /[\u{1F000}-\u{1FAFF}←-⇿⌀-⏿■-➿⤀-⥿⬀-⯿〰〽㊗㊙︎️‍⃣]/gu;

function clean(text: string): string {
  const lines = text.replace(/ /g, " ").replace(SYMBOLS, "")
    .split("\n")
    .map((l) => l.replace(/[ \t]+/g, " ").replace(/^[ ‎‏]+|[ ‎‏]+$/g, ""))
    // Divider lines such as "------ // ------".
    .filter((l) => !/^[-—_=/\\|.\s‎‏]{3,}$/.test(l));
  return lines.join("\n").replace(/\n{3,}/g, "\n\n").trim();
}

function cut(text: string, n: number): string {
  if (text.length <= n) return text;
  const head = text.slice(0, n);
  const space = head.lastIndexOf(" ");
  return (space > 0 ? head.slice(0, space) : head).replace(/[ ,.;:-]+$/, "") +
    "…";
}

// A title is a real sentence: not a hashtag line, not a few letters.
function isTitle(line: string): boolean {
  const words = line.split(/\s+/).filter((w) => !w.startsWith("#")).join(" ");
  return words.length >= 12 && /[A-Za-zሀ-፿]{3}/.test(words);
}

function toItem(p: Post, label: string) {
  const lines = clean(p.text).split("\n").filter((l) => l.trim());
  const t = Math.max(0, lines.findIndex(isTitle));
  const [channel, num] = [
    p.post.slice(0, p.post.lastIndexOf("/")),
    p.post.slice(p.post.lastIndexOf("/") + 1),
  ];
  return {
    id: `tg-${channel}-${num}`,
    date: new Date(p.time).toISOString().slice(0, 10),
    tag: label,
    title: cut(lines[t].replace(/^[ *#:-]+|[ *#:-]+$/g, ""), TITLE_MAX),
    body: cut(lines.slice(t + 1).join("\n"), BODY_MAX),
    links: [{ label: "Read on Telegram", url: `https://t.me/${channel}/${num}` }],
    source: "telegram",
  };
}

async function channelPosts(channel: string): Promise<Post[]> {
  const found = new Map<string, Post>();
  let before: number | null = null;
  for (let i = 0; i < PAGES; i++) {
    const url = `https://t.me/s/${channel}` + (before ? `?before=${before}` : "");
    const res = await fetch(url, { headers: { "User-Agent": "Mozilla/5.0" } });
    if (!res.ok) throw new Error(`${res.status}`);
    const posts = readPage(await res.text());
    if (!posts.length) break;
    for (const p of posts) found.set(p.post, p);
    before = Math.min(...posts.map((p) => Number(p.post.split("/").pop())));
    if (before <= 1) break;
  }
  return [...found.values()];
}

async function isAdmin(req: Request): Promise<boolean> {
  const token = req.headers.get("Authorization")?.replace(/^Bearer /, "") ?? "";
  const { data: { user } } = await db.auth.getUser(token);
  if (!user) return false;
  const { data } = await db.from("admins").select("user_id")
    .eq("user_id", user.id).maybeSingle();
  return !!data;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  const key = req.headers.get("x-cron-key");
  const allowed = key
    ? key === Deno.env.get("NEWS_CRON_KEY")
    : await isAdmin(req);
  if (!allowed) return json({ error: "not allowed" }, 403);

  const oldest = Date.now() - MAX_AGE_DAYS * 86400_000;
  const items = [];
  const report: Record<string, string> = {};
  for (const s of SOURCES) {
    try {
      const posts = await channelPosts(s.channel);
      const words = s.match.map((w) => w.toLowerCase());
      let kept = 0;
      for (const p of posts) {
        const text = clean(p.text);
        if (!text || !p.time || Date.parse(p.time) < oldest) continue;
        if (!words.some((w) => text.toLowerCase().includes(w))) continue;
        items.push(toItem(p, s.label));
        kept++;
      }
      report[s.channel] = `${posts.length} posts read, ${kept} about the exam`;
    } catch (e) {
      // One broken channel must not stop the rest.
      report[s.channel] = `skipped (${e})`;
    }
  }

  // Only new ids are added; existing rows (edited, pinned, deleted) stay.
  const { data, error } = await db.from("news")
    .upsert(items, { onConflict: "id", ignoreDuplicates: true })
    .select("id");
  if (error) return json({ error: error.message, report }, 500);
  return json({ found: items.length, added: data?.length ?? 0, report });
});
