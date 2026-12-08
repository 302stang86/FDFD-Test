const fs = require('node:fs');
const vm = require('node:vm');
let html = fs.readFileSync('dev/character_editor.html', 'utf8');
const updates = JSON.parse(fs.readFileSync('dev/character_editor_updates.json', 'utf8'));
for (const [i, [before, after]] of updates.entries()) {
  if (!before || html.split(before).length !== 2) throw Error('Character editor update ' + i + ' must match exactly once');
  html = html.replace(before, () => after);
}
for (const match of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)) {
  if (!/\bsrc=|application\/json/i.test(match[1])) new vm.Script(match[2]);
}
console.log('Character editor: ' + updates.length + ' updates applied and scripts parsed');
