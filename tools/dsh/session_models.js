// Prints which provider/model a dsh session actually used.
// Usage: node tools/dsh/session_models.js <session-id-fragment>
const zlib = require('zlib');
const fs = require('fs');
const path = require('path');

const root = path.join(process.env.USERPROFILE, '.dsh', 'sessions');
const needle = process.argv[2] || '';

function walk(dir, out) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out);
    else if (e.name.endsWith('.zstd') && p.includes(needle)) out.push(p);
  }
  return out;
}

const files = walk(root, []);
if (!files.length) { console.log('NO_SESSION_FOUND'); process.exit(1); }
for (const f of files) {
  let text;
  try { text = zlib.zstdDecompressSync(fs.readFileSync(f)).toString('utf8'); }
  catch (e) { console.log(f, 'DECOMPRESS_FAIL', e.message); continue; }
  const found = new Map();
  const re = /"(provider|providerId|model|modelId|api)"\s*:\s*"([^"]{1,80})"/g;
  let m;
  while ((m = re.exec(text))) found.set(`${m[1]}=${m[2]}`, (found.get(`${m[1]}=${m[2]}`) || 0) + 1);
  console.log(path.basename(path.dirname(f)));
  for (const [k, v] of found) console.log('  ' + k + '  x' + v);
}
