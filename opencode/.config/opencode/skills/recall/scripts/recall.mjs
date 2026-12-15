#!/usr/bin/env bun

import {
  chmodSync,
  closeSync,
  existsSync,
  mkdirSync,
  openSync,
  readFileSync,
  readdirSync,
  renameSync,
  statSync,
  unlinkSync,
  utimesSync,
  writeFileSync,
} from 'node:fs';
import { Database } from 'bun:sqlite';
import * as os from 'node:os';
import * as path from 'node:path';

const PROG = 'recall';
const VERSION = '2.0.0';

const MAX_TURN_CHARS = 65536;
const SNIPPET_CHARS = 200;
const PEEK_TURN_CHARS = 400;
const DEFAULT_LIMIT = 10;
const DEFAULT_PEEK = 3;
const MIN_PREFILTER_TERM_CHARS = 16;
const MIN_ID_CHARS = 16;
const SCHEMA = 'oc1';
const MTIME_TOLERANCE_NS = 4096n; // float utimes rounding slack

const home = () => os.homedir();

function dbPath() {
  const dataHome = process.env.XDG_DATA_HOME || path.join(home(), '.local', 'share');
  return process.env.OPENCODE_RECALL_DB || path.join(dataHome, 'opencode', 'opencode.db');
}

function connectDb() {
  const dbFile = dbPath();
  if (!existsSync(dbFile)) die(`no OpenCode database at ${dbFile}`);
  let db;
  try {
    db = new Database(dbFile, { readonly: true });
    db.exec('PRAGMA busy_timeout = 5000');
    db.query('select 1 from session_v2 limit 1').get();
    db.query('select 1 from session_message limit 1').get();
  } catch (error) {
    die(`cannot read OpenCode database at ${dbFile}: ${error.message}`);
  }
  return db;
}

function cacheRoot() {
  const base = process.env.OPENCODE_RECALL_CACHE || process.env.XDG_RUNTIME_DIR || os.tmpdir();
  let user = process.env.USER;
  if (!user) {
    try {
      user = os.userInfo().username;
    } catch {
      user = 'user';
    }
  }
  // own namespace: never shared with the pi recall cache
  return path.join(base, 'opencode-recall', user, SCHEMA);
}

function privateDir(dir, levels = 2) {
  mkdirSync(dir, { recursive: true });
  let current = dir;
  for (let i = 0; i <= levels; i++) {
    try {
      chmodSync(current, 0o700);
    } catch {}
    current = path.dirname(current);
  }
}

function stem(name) {
  const base = path.basename(name);
  const dot = base.lastIndexOf('.');
  return dot === -1 ? base : base.slice(0, dot);
}

function isDir(p) {
  try {
    return statSync(p).isDirectory();
  } catch {
    return false;
  }
}

function blockText(content) {
  if (typeof content === 'string') return content;
  const parts = [];
  if (Array.isArray(content)) {
    for (const block of content) {
      if (block && typeof block === 'object' && !Array.isArray(block) && block.type === 'text') {
        const text = block.text;
        if (typeof text === 'string' && text) parts.push(text);
      }
    }
  }
  return parts.join(' ');
}

function flattenText(text) {
  return text.trim().split(/\s+/).join(' ');
}

function sessionTurns(db, sessionId) {
  const row = db.query('select title, directory from session_v2 where id = ?').get(sessionId);
  if (!row) return [];
  const turns = [];
  const title = String(row.title ?? '').trim();
  if (title) turns.push({ line_no: -3, role: 'title', text: flattenText(title).slice(0, MAX_TURN_CHARS) });
  const directory = String(row.directory ?? '').trim();
  if (directory) turns.push({ line_no: -2, role: 'cwd', text: flattenText(directory).slice(0, MAX_TURN_CHARS) });
  const messages = db.query('select type, seq, data from session_message where session_id = ? order by seq').all(sessionId);
  let summaryAdded = false;
  for (const msg of messages) {
    if (msg.seq === null || msg.seq === undefined) continue;
    const lineNo = Number(msg.seq);
    if (!Number.isFinite(lineNo)) continue;
    if (typeof msg.data !== 'string') continue;
    let obj;
    try {
      obj = JSON.parse(msg.data);
    } catch {
      continue;
    }
    if (obj === null || typeof obj !== 'object' || Array.isArray(obj)) continue;
    if (msg.type === 'user') {
      const text = obj.text;
      if (typeof text === 'string' && text.trim()) {
        turns.push({ line_no: lineNo, role: 'user', text: flattenText(text).slice(0, MAX_TURN_CHARS) });
      }
    } else if (msg.type === 'assistant') {
      const text = blockText(obj.content);
      if (text.trim()) {
        turns.push({ line_no: lineNo, role: 'assistant', text: flattenText(text).slice(0, MAX_TURN_CHARS) });
      }
    } else if (msg.type === 'compaction' && !summaryAdded) {
      const summary = obj.summary;
      if (typeof summary === 'string' && summary.trim()) {
        turns.push({ line_no: lineNo, role: 'summary', text: flattenText(summary).slice(0, MAX_TURN_CHARS) });
        summaryAdded = true;
      }
    }
  }
  return turns;
}

function shardPath(cache, sessionId) {
  return path.join(cache, `${sessionId}.t`);
}

function nsFromUpdated(updated) {
  const ms = typeof updated === 'bigint' ? updated : BigInt(Math.trunc(Number(updated) || 0));
  return ms * 1000000n;
}

// shard mtime doubles as session recency; carry the update time close
function writeShard(cache, sessionId, turns, mtimeNs) {
  const finalPath = shardPath(cache, sessionId);
  let fd;
  let tmp;
  for (;;) {
    const candidate = path.join(cache, `.${sessionId}.${Math.random().toString(36).slice(2)}.tmp`);
    try {
      fd = openSync(candidate, 'wx', 0o600);
      tmp = candidate;
      break;
    } catch (error) {
      if (error.code !== 'EEXIST') throw error;
    }
  }
  try {
    const content = turns.map((t) => `${sessionId}\t${t.line_no}\t${t.role}\t${t.text}\n`).join('');
    writeFileSync(fd, content, 'utf8');
    closeSync(fd);
    fd = undefined;
    renameSync(tmp, finalPath);
    utimesSync(finalPath, Number(mtimeNs) / 1e9, Number(mtimeNs) / 1e9);
  } catch (error) {
    if (fd !== undefined) {
      try {
        closeSync(fd);
      } catch {}
    }
    try {
      unlinkSync(tmp);
    } catch {}
    throw error;
  }
}

function syncCache(cache, force = false) {
  privateDir(cache);
  const db = connectDb();
  let sessions = [];
  try {
    sessions = db.query('select id, coalesce(time_updated, time_created, 0) as updated from session_v2').all();
  } finally {
    db.close();
  }
  let indexed = 0;
  const seen = new Set();
  for (const row of sessions) {
    const sessionId = String(row.id);
    seen.add(sessionId);
    const shard = shardPath(cache, sessionId);
    try {
      const updatedNs = nsFromUpdated(row.updated);
      let shardStat = null;
      try {
        shardStat = statSync(shard, { bigint: true });
      } catch {}
      if (!force && shardStat && shardStat.mtimeNs + MTIME_TOLERANCE_NS >= updatedNs) continue;
      const db2 = connectDb();
      let turns;
      try {
        turns = sessionTurns(db2, sessionId);
      } finally {
        db2.close();
      }
      writeShard(cache, sessionId, turns, updatedNs);
    } catch {
      continue;
    }
    indexed += 1;
  }
  let shards = [];
  try {
    shards = readdirSync(cache).filter((f) => f.endsWith('.t'));
  } catch {}
  for (const shard of shards) {
    if (!seen.has(stem(shard))) {
      try {
        unlinkSync(path.join(cache, shard));
      } catch {}
    }
  }
  return indexed;
}

function currentSessionId() {
  const sessionId = process.env.OPENCODE_SESSION_ID;
  return sessionId && sessionId.trim() ? sessionId.trim() : null;
}

function parseShardRows(lines, base) {
  const turns = [];
  for (const raw of lines) {
    const parts = raw.split('\t');
    if (parts.length < 4 || parts[0] !== base) continue;
    const lineNo = Number(parts[1]);
    if (!Number.isInteger(lineNo)) continue;
    turns.push({ line_no: lineNo, role: parts[2], text: parts.slice(3).join('\t') });
  }
  return turns;
}

function parseShard(shard) {
  try {
    return parseShardRows(readFileSync(shard, 'utf8').split('\n'), stem(shard));
  } catch {
    return [];
  }
}

function loadCache(cache, terms) {
  const mtimes = {};
  const turnsBySession = {};
  const loweredTerms = [...new Set((terms || []).map((t) => t.toLowerCase()))];
  const prefilter = loweredTerms.length > 0 && loweredTerms.every((t) => t.length >= MIN_PREFILTER_TERM_CHARS);
  let shards = [];
  try {
    shards = readdirSync(cache).filter((f) => f.endsWith('.t'));
  } catch {}
  for (const name of shards) {
    const shard = path.join(cache, name);
    let shardStat;
    try {
      shardStat = statSync(shard);
    } catch {
      continue;
    }
    mtimes[stem(name)] = shardStat.mtimeMs / 1000;
    let data = null;
    try {
      data = readFileSync(shard);
    } catch {}
    if (data === null) {
      turnsBySession[stem(name)] = [];
      continue;
    }
    if (prefilter && !loweredTerms.some((t) => data.toString('utf8').toLowerCase().includes(t))) {
      turnsBySession[stem(name)] = [];
      continue;
    }
    turnsBySession[stem(name)] = parseShardRows(data.toString('utf8').split('\n'), stem(name));
  }
  return [mtimes, turnsBySession];
}

function cachedTurns(sessionId) {
  const shard = shardPath(cacheRoot(), sessionId);
  if (!existsSync(shard)) return null;
  const turns = parseShard(shard);
  return turns.length ? turns : null;
}

function unionSize(...sets) {
  return new Set(sets.flatMap((s) => [...s])).size;
}

function minSpan(hits, loweredTerms) {
  const events = [];
  for (const hit of hits) {
    for (let i = 0; i < loweredTerms.length; i++) {
      if (loweredTerms[i].length && hit.low.includes(loweredTerms[i])) events.push([hit.pos, i]);
    }
  }
  events.sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  const wanted = new Set(events.map((e) => e[1])).size;
  let best = null;
  const counts = new Map();
  let covered = 0;
  let lo = 0;
  for (const [pos, termI] of events) {
    counts.set(termI, (counts.get(termI) || 0) + 1);
    if (counts.get(termI) === 1) covered += 1;
    while (covered === wanted) {
      const distance = pos - events[lo][0];
      if (best === null || distance < best[0]) best = [distance, (pos + events[lo][0]) / 2];
      const leftTerm = events[lo][1];
      counts.set(leftTerm, counts.get(leftTerm) - 1);
      if (counts.get(leftTerm) === 0) covered -= 1;
      lo += 1;
    }
  }
  return best;
}

function rankSessions(mtimes, turnsBySession, terms, limit, peek, exclude = null) {
  const loweredTerms = [...new Set(terms.map((t) => t.toLowerCase()))];
  const results = [];
  for (const base of Object.keys(turnsBySession)) {
    if (base === exclude) continue;
    const turns = turnsBySession[base];
    let name = '';
    let project = '';
    let summary = '';
    let firstUser = '';
    const hits = [];
    const convSeen = new Set();
    const titleSeen = new Set();
    const pathSeen = new Set();
    let pos = 0;
    for (const turn of turns) {
      const low = turn.text.toLowerCase();
      const matched = [];
      for (let i = 0; i < loweredTerms.length; i++) {
        if (low.includes(loweredTerms[i])) matched.push(i);
      }
      if (turn.role === 'title') {
        name = turn.text;
        matched.forEach((i) => titleSeen.add(i));
        continue;
      }
      if (turn.role === 'cwd') {
        matched.forEach((i) => pathSeen.add(i));
        project = turn.text.replace(/\/+$/, '').split('/').pop();
        continue;
      }
      if (turn.role === 'summary') {
        if (!summary) summary = turn.text;
      } else if (turn.role === 'user' && !firstUser) {
        firstUser = turn.text;
      }
      if (matched.length) {
        matched.forEach((i) => convSeen.add(i));
        hits.push({ line_no: turn.line_no, pos, role: turn.role, text: turn.text, terms: matched.length, low });
      }
      pos += 1;
    }
    if (!hits.length) continue;

    let title = name || (summary ? `[summary] ${summary}` : '');
    if (!title) title = firstUser.length > 80 ? `${firstUser.slice(0, 80)}\u2026` : firstUser;

    let span;
    let center = hits.reduce((best, h) => (h.terms > best.terms || (h.terms === best.terms && h.pos < best.pos) ? h : best)).pos;
    const window = convSeen.size === loweredTerms.length ? minSpan(hits, loweredTerms) : null;
    if (window !== null) {
      span = window[0];
      center = window[1];
    } else if (unionSize(convSeen, titleSeen) === loweredTerms.length) {
      span = 'title';
    } else if (unionSize(convSeen, titleSeen, pathSeen) === loweredTerms.length) {
      span = 'path';
    } else {
      span = 'partial';
    }
    results.push({
      session: base,
      span,
      hits: hits.length,
      turns: pos,
      mtime: mtimes[base] ?? 0,
      title,
      project,
      center,
      lines: hits,
    });
  }

  results.sort((a, b) => {
    const tier = (r) => (typeof r.span === 'number' ? 0 : { title: 1, path: 2 }[r.span] ?? 3);
    const spanInt = (r) => (typeof r.span === 'number' ? r.span : 0);
    return tier(a) - tier(b) || spanInt(a) - spanInt(b) || b.hits - a.hits || b.mtime - a.mtime;
  });
  const ranked = results.slice(0, limit);
  for (const result of ranked) {
    const near = [...result.lines]
      .sort((x, y) => Math.abs(x.pos - result.center) - Math.abs(y.pos - result.center) || x.pos - y.pos)
      .slice(0, peek);
    result.lines = near.sort((x, y) => x.line_no - y.line_no);
  }
  return ranked;
}

function centeredSnippet(text, terms, width = SNIPPET_CHARS) {
  if (width <= 0) return text;
  if (text.length <= width) return text;
  const low = text.toLowerCase();
  let pos = null;
  for (const term of terms) {
    const found = low.indexOf(term.toLowerCase());
    if (found !== -1 && (pos === null || found < pos)) pos = found;
  }
  if (pos === null) pos = 0;
  const start = pos - Math.min(pos, Math.floor(width / 2));
  const end = Math.min(text.length, start + width);
  const head = start ? '\u2026' : '';
  const tail = end < text.length ? '\u2026' : '';
  return head + text.slice(start, end) + tail;
}

function shortIds(bases, known) {
  const stems = new Map(known.map((b) => [b, b]));
  const values = [...stems.values()];
  const out = {};
  for (const base of bases) {
    const stemName = stems.get(base) ?? base;
    let size = MIN_ID_CHARS;
    while (size < stemName.length && values.filter((other) => other.includes(stemName.slice(0, size))).length !== 1) {
      size += 4;
    }
    out[base] = stemName.slice(0, size);
  }
  return out;
}

function emitJson(results, terms, ids, width = SNIPPET_CHARS) {
  const payload = {
    results: results.map((r) => ({
      id: ids[r.session],
      title: r.title,
      project: r.project,
      hits: r.hits,
      span: r.span,
      turns: r.turns,
      lines: r.lines.map((h) => ({ line: h.line_no, role: h.role, text: centeredSnippet(h.text, terms, width) })),
    })),
  };
  console.log(JSON.stringify(payload));
}

function emitTable(results, terms, ids, color, width = SNIPPET_CHARS) {
  const bold = color ? '\x1b[1m' : '';
  const dim = color ? '\x1b[2m' : '';
  const yellow = color ? '\x1b[33m' : '';
  const reset = color ? '\x1b[0m' : '';
  results.forEach((r, i) => {
    if (i) console.log();
    console.log(`${bold}${r.title}${reset}`);
    console.log(`  ${dim}${ids[r.session]}  ${r.project}  hits=${r.hits} span=${r.span} turns=${r.turns}${reset}`);
    for (const hit of r.lines) {
      console.log(`  ${yellow}[${hit.role} ${hit.line_no}]${reset} ${centeredSnippet(hit.text, terms, width)}`);
    }
  });
}

function resolveSession(session) {
  const db = connectDb();
  let rows;
  try {
    rows = db.query('select id from session_v2').all();
  } finally {
    db.close();
  }
  const ids = rows.map((r) => String(r.id));
  const exact = ids.filter((id) => id === session);
  if (exact.length === 1) return exact[0];
  const matches = ids.filter((id) => id.includes(session));
  if (matches.length === 1) return matches[0];
  if (matches.length > 1) die(`ambiguous session '${session}': ${matches.length} matches`);
  die(`no session matches '${session}'`);
}

const ROLE_LABEL = { user: 'user', assistant: 'agent', title: 'name', summary: 'summary', cwd: 'path' };

function renderTurn(lineNo, role, text, width = PEEK_TURN_CHARS) {
  const clipped = width <= 0 ? text : text.slice(0, width);
  return `turn ${lineNo} ${ROLE_LABEL[role] ?? role}: ${clipped}`;
}

function cmdPeek(options) {
  if (!options.targets.length || options.targets.length % 2) {
    die(`usage: ${PROG} peek ID LINE [ID LINE...] [-C N]`);
  }
  const pairs = [];
  for (let i = 0; i < options.targets.length; i += 2) {
    const line = Number(options.targets[i + 1]);
    if (!Number.isInteger(line)) die(`LINE must be an integer, got '${options.targets[i + 1]}'`);
    if (line < 0) die(`line numbers are 0-based, got ${line}`);
    pairs.push([options.targets[i], line]);
  }
  if (options.width < 0) die('--width must be ≥ 0');
  const context = Math.max(0, options.context);
  const perSession = new Map();
  for (const [name, line] of pairs) {
    const sessionId = resolveSession(name);
    if (!perSession.has(sessionId)) perSession.set(sessionId, []);
    perSession.get(sessionId).push(line);
  }
  const cache = cacheRoot();
  const sections = [];
  for (const [sessionId, lines] of perSession) {
    let turns = cachedTurns(sessionId);
    if (turns === null) {
      try {
        syncCache(cache);
      } catch (error) {
        die(`cannot read OpenCode database: ${error.message}`);
      }
      turns = cachedTurns(sessionId);
    }
    if (turns === null) die(`no cached turns for ${sessionId}`);
    const turnNos = turns.map((t) => t.line_no);
    let wanted = lines.filter((n) => turnNos.includes(n));
    if (!wanted.length && turnNos.length) {
      for (const line of lines) {
        let nearest = turnNos[0];
        let best = Infinity;
        for (const n of turnNos) {
          const distance = Math.abs(n - line);
          if (distance < best) {
            best = distance;
            nearest = n;
          }
        }
        if (best <= Math.max(1, context)) wanted.push(nearest);
      }
    }
    const rendered = [];
    if (context && wanted.length) {
      const indices = [];
      turns.forEach((t, i) => {
        if (wanted.includes(t.line_no)) indices.push(i);
      });
      const neighborLines = new Set(wanted);
      for (const i of indices) {
        for (let j = Math.max(0, i - context); j < Math.min(turns.length, i + context + 1); j++) {
          neighborLines.add(turns[j].line_no);
        }
      }
      for (const t of turns) {
        if (neighborLines.has(t.line_no)) rendered.push(renderTurn(t.line_no, t.role, t.text, options.width));
      }
    } else {
      for (const t of turns) {
        if (wanted.includes(t.line_no)) rendered.push(renderTurn(t.line_no, t.role, t.text, options.width));
      }
    }
    sections.push([sessionId, lines[0], rendered]);
  }
  sections.forEach(([sessionId, line, rendered], i) => {
    if (i) console.log();
    console.log(`# ${sessionId}`);
    if (rendered.length) console.log(rendered.join('\n'));
    else console.log(`  (no readable turns near line ${line})`);
  });
  return 0;
}

function parseOptions(rest, intOpts, boolOpts) {
  const values = {};
  const positionals = [];
  for (let i = 0; i < rest.length; i++) {
    const arg = rest[i];
    if (arg === '-h' || arg === '--help') return { help: true, values, positionals };
    let matched = false;
    if (boolOpts) {
      for (const [flag, key] of Object.entries(boolOpts)) {
        if (arg === flag) {
          values[key] = true;
          matched = true;
          break;
        }
      }
      if (matched) continue;
    }
    if (intOpts) {
      for (const [flag, key] of Object.entries(intOpts)) {
        const short = flag.length === 2;
        let inline;
        if (arg.startsWith(`${flag}=`)) inline = arg.slice(flag.length + 1);
        else if (short && arg.startsWith(flag) && arg.length > 2) inline = arg.slice(2);
        if (arg === flag || inline !== undefined) {
          const raw = inline !== undefined ? inline : rest[++i];
          const n = Number(raw);
          if (!Number.isInteger(n)) die(`invalid int value: '${raw}'`);
          values[key] = n;
          matched = true;
          break;
        }
      }
      if (matched) continue;
    }
    if (/^-\d/.test(arg)) {
      positionals.push(arg);
      continue;
    }
    if (arg.startsWith('-')) die(`unrecognized argument: '${arg}'`);
    positionals.push(arg);
  }
  return { help: false, values, positionals };
}

function printHelp() {
  console.log(`usage: ${PROG} [-h] [--version] {find,peek,index} ...`);
  console.log();
  console.log('search OpenCode session history');
  console.log();
  console.log('subcommands:');
  console.log('  find    search session history, ranked');
  console.log('  peek    print formatted turns around matched line numbers');
  console.log('  index   cache control');
}

function printFindHelp() {
  console.log(`usage: ${PROG} find [-h] [-n N] [-k N] [--json] [--table] [--no-color] [--self] [--rebuild] [--width N] TERM [TERM ...]`);
  console.log();
  console.log('search session history, ranked (AND terms, case-insensitive)');
  console.log();
  console.log('  -n N          max sessions (default 10)');
  console.log('  -k N          lines per session, nearest the term window (default 3)');
  console.log('  --json        JSON output (default when stdout is not a tty)');
  console.log('  --table       human table output even when piped');
  console.log('  --no-color    plain table output');
  console.log('  --self        include the current (echoing) session');
  console.log('  --rebuild     force full cache rebuild before searching');
  console.log('  --width N     snippet chars per hit, centered on the match (default 200; 0 = whole turn)');
}

function printPeekHelp() {
  console.log(`usage: ${PROG} peek [-h] [-C N] [--width N] ID LINE [ID LINE ...]`);
  console.log();
  console.log('print formatted turns around matched line numbers');
  console.log();
  console.log('  -C N, --context N  add N neighbor turns each side (default 0)');
  console.log('  --width N          chars per rendered turn (default 400; 0 = whole turn)');
}

function printIndexHelp() {
  console.log(`usage: ${PROG} index [-h] [--rebuild | --status]`);
  console.log();
  console.log('cache control');
  console.log();
  console.log('  --rebuild   force full rebuild');
  console.log('  --status    show shard count and cache path');
}

function parseFind(rest) {
  const parsed = parseOptions(
    rest,
    { '-n': 'n', '-k': 'k', '--width': 'width' },
    { '--json': 'json', '--table': 'table', '--no-color': 'noColor', '--self': 'self', '--rebuild': 'rebuild' },
  );
  if (parsed.help) {
    printFindHelp();
    process.exit(0);
  }
  if (!parsed.positionals.length) die(`usage: ${PROG} find TERM [TERM ...]`);
  return {
    terms: parsed.positionals,
    n: parsed.values.n ?? DEFAULT_LIMIT,
    k: parsed.values.k ?? DEFAULT_PEEK,
    width: parsed.values.width ?? SNIPPET_CHARS,
    json: parsed.values.json === true,
    table: parsed.values.table === true,
    noColor: parsed.values.noColor === true,
    self: parsed.values.self === true,
    rebuild: parsed.values.rebuild === true,
  };
}

function parsePeek(rest) {
  const parsed = parseOptions(rest, { '-C': 'context', '--context': 'context', '--width': 'width' }, null);
  if (parsed.help) {
    printPeekHelp();
    process.exit(0);
  }
  return {
    targets: parsed.positionals,
    context: parsed.values.context ?? 0,
    width: parsed.values.width ?? PEEK_TURN_CHARS,
  };
}

function parseIndex(rest) {
  const parsed = parseOptions(rest, null, { '--rebuild': 'rebuild', '--status': 'status' });
  if (parsed.help) {
    printIndexHelp();
    process.exit(0);
  }
  return {
    rebuild: parsed.values.rebuild === true,
    status: parsed.values.status === true,
  };
}

function cmdFind(options) {
  const cache = cacheRoot();
  if (!existsSync(dbPath())) die(`no OpenCode database at ${dbPath()}`);
  const exclude = options.self ? null : currentSessionId();
  try {
    if (options.rebuild) {
      const indexed = syncCache(cache, true);
      console.error(`rebuilt ${indexed} session(s)`);
    } else {
      const indexed = syncCache(cache);
      if (indexed) console.error(`indexed ${indexed} session(s)`);
    }
  } catch (error) {
    die(`cannot read OpenCode database: ${error.message}`);
  }
  const [mtimes, turnsBySession] = loadCache(cache, options.terms);
  if (options.width < 0) die('--width must be ≥ 0');
  const results = rankSessions(mtimes, turnsBySession, options.terms, options.n, options.k, exclude);
  const ids = shortIds(results.map((r) => r.session), Object.keys(mtimes));
  const jsonMode = options.json || (!process.stdout.isTTY && !options.table);
  if (jsonMode) emitJson(results, options.terms, ids, options.width);
  else if (results.length) emitTable(results, options.terms, ids, !options.noColor, options.width);
  else console.log('nothing in history matches');
  return 0;
}

function cmdIndex(options) {
  const cache = cacheRoot();
  if (options.status) {
    let shards = 0;
    if (isDir(cache)) {
      try {
        shards = readdirSync(cache).filter((f) => f.endsWith('.t')).length;
      } catch {}
    }
    console.log(`cache=${cache}  shards=${shards}  db=${dbPath()}`);
    return 0;
  }
  if (!existsSync(dbPath())) die(`no OpenCode database at ${dbPath()}`);
  try {
    if (options.rebuild) {
      const indexed = syncCache(cache, true);
      console.log(`rebuilt ${indexed} session(s), cache=${cache}`);
    } else {
      const indexed = syncCache(cache);
      console.log(`indexed ${indexed} session(s), cache=${cache}`);
    }
  } catch (error) {
    die(`cannot read OpenCode database: ${error.message}`);
  }
  return 0;
}

function die(message) {
  console.error(`${PROG}: ${message}`);
  process.exit(2);
}

function main(argv) {
  if (argv.length === 0) {
    printHelp();
    return 0;
  }
  const command = argv[0];
  if (command === '-h' || command === '--help') {
    printHelp();
    return 0;
  }
  if (command === '--version') {
    console.log(`${PROG} ${VERSION}`);
    return 0;
  }
  if (command === 'find') return cmdFind(parseFind(argv.slice(1)));
  if (command === 'peek') return cmdPeek(parsePeek(argv.slice(1)));
  if (command === 'index') return cmdIndex(parseIndex(argv.slice(1)));
  die(`invalid choice: '${command}' (choose from 'find', 'peek', 'index')`);
}

main(process.argv.slice(2));