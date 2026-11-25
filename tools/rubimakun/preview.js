// るびまくんを SVG に書き出す（Issue #27）。Illustrator を開かずに形を確かめるための下見。
//   node tools/rubimakun/preview.js <出力先ディレクトリ> [形の台本。tools/rubimakun の中の名前（既定 poses.js）]
// 出るもの: sheet.svg（全部の姿を並べた一枚）と、姿ごとの <id>.svg（地なし）
const fs = require('fs');
const path = require('path');
const out = process.argv[2];
const R = require(path.resolve(__dirname, process.argv[3] || 'poses.js'));
if (!out) { console.error('出力先ディレクトリを渡してくれ'); process.exit(1); }
fs.mkdirSync(out, { recursive: true });

const f = (n) => String(Math.round(n * 100) / 100);

function d(sh) {
  const ns = sh.nodes;
  let s = `M${f(ns[0].a[0])} ${f(ns[0].a[1])}`;
  const seg = (a, b) => {
    if (a.o || b.i) {
      const c1 = a.o || a.a, c2 = b.i || b.a;
      s += ` C${f(c1[0])} ${f(c1[1])} ${f(c2[0])} ${f(c2[1])} ${f(b.a[0])} ${f(b.a[1])}`;
    } else {
      s += ` L${f(b.a[0])} ${f(b.a[1])}`;
    }
  };
  for (let n = 1; n < ns.length; n++) seg(ns[n - 1], ns[n]);
  if (sh.closed) { seg(ns[ns.length - 1], ns[0]); s += ' Z'; }
  return s;
}

function el(sh) {
  const fill = sh.fill || 'none';
  const stroke = sh.stroke
    ? ` stroke="${sh.stroke}" stroke-width="${f(sh.sw)}" stroke-linecap="round" stroke-linejoin="round"`
    : '';
  return `<path d="${d(sh)}" fill="${fill}"${stroke}><title>${sh.name}</title></path>`;
}

const body = (pose) => pose.shapes.map(el).join('\n    ');

for (const pose of R.POSES) {
  fs.writeFileSync(path.join(out, `${pose.id}.svg`),
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${R.SIZE} ${R.SIZE}" width="${R.SIZE}" height="${R.SIZE}">\n` +
    `  <title>るびまくん: ${pose.name}</title>\n  <g>\n    ${body(pose)}\n  </g>\n</svg>\n`);
}

const cols = 4, gap = 24, label = 36;
const rows = Math.ceil(R.POSES.length / cols);
const W = cols * R.SIZE + (cols + 1) * gap;
const H = rows * (R.SIZE + label) + (rows + 1) * gap;
let cells = '';
R.POSES.forEach((pose, n) => {
  const x = gap + (n % cols) * (R.SIZE + gap);
  const y = gap + Math.floor(n / cols) * (R.SIZE + label + gap);
  cells += `  <g transform="translate(${x} ${y})">\n` +
    `    <rect width="${R.SIZE}" height="${R.SIZE}" fill="${R.PAPER}"/>\n    ${body(pose)}\n` +
    `    <text x="0" y="${R.SIZE + 26}" font-family="Hiragino Sans, sans-serif" font-size="20" fill="#726e64">${pose.name}</text>\n  </g>\n`;
});
fs.writeFileSync(path.join(out, 'sheet.svg'),
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}">\n` +
  `  <rect width="${W}" height="${H}" fill="#e4e1d6"/>\n${cells}</svg>\n`);

console.log(`${R.POSES.length} 枚を書き出した → ${out}`);
