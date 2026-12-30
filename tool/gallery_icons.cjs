// Run with Node and sharp 0.35.x available. All outputs are checked in.
// The Gallery painter uses the same 96-unit geometry as web/icons/pearl.svg.
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');

process.chdir(path.resolve(__dirname, '../pkg/droplets_ui/example'));
const pearl = fs.readFileSync('web/icons/pearl.svg', 'utf8');
const mark = pearl.match(/<path [^>]+\/>/)[0];
const paper = '#F6F5F2';

function write(file, data) {
  fs.mkdirSync(path.dirname(file), {recursive: true});
  fs.writeFileSync(file, data);
}

// Opaque artwork for platforms that apply their own masks. Keep the drop
// inside the maskable safe circle, even under a circular launcher crop.
async function png(size, scale, radius = 0, inset = 0) {
  const side = 96 - 2 * inset;
  const tile = scale ? `<rect x="${inset}" y="${inset}" width="${side}" height="${side}" rx="${radius}" fill="${paper}"/>` : '';
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96" width="${size*3}" height="${size*3}">
    ${tile}<g transform="translate(48 48) scale(${scale || 1}) translate(-48 -48)">${mark}</g>
  </svg>`;
  const image = sharp(Buffer.from(svg)).resize(size, size);
  if (scale && !radius) image.removeAlpha();
  return image.png().toBuffer();
}

async function ico(sizes, scale) {
  const header = Buffer.alloc(6 + 16 * sizes.length);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(sizes.length, 4);
  const images = [];
  let offset = header.length;
  for (const [i, size] of sizes.entries()) {
    const data = await png(size, scale, 21);
    const start = 6 + i * 16;
    header[start] = header[start + 1] = size % 256;
    header.writeUInt16LE(1, start + 4);
    header.writeUInt16LE(32, start + 6);
    header.writeUInt32LE(data.length, start + 8);
    header.writeUInt32LE(offset, start + 12);
    offset += data.length;
    images.push(data);
  }
  return Buffer.concat([header, ...images]);
}

async function generate() {
  const favicon = await ico([16, 32, 48, 64], .92);
  write('web/favicon.ico', favicon);
  write('web/fav.ico', favicon);
  write('web/favicon.png', await png(32, .92, 21));
  write('web/favicon.svg', pearl.replace('<path ', `<style>@media (prefers-color-scheme: dark) { path { fill: ${paper}; } }</style>\n  <path `));
  write('web/icons/apple-touch-icon.png', await png(180, .75));
  for (const size of [192, 512]) {
    write(`web/icons/Icon-${size}.png`, await png(size, .75));
    write(`web/icons/Icon-maskable-${size}.png`, await png(size, .68));
  }
  write('windows/runner/resources/app_icon.ico', await ico([16, 24, 32, 48, 64, 128, 256], .8));
  for (const platform of ['macos', 'ios']) {
    const dir = platform + '/Runner/Assets.xcassets/AppIcon.appiconset';
    const {images} = JSON.parse(fs.readFileSync(dir + '/Contents.json', 'utf8'));
    for (const {filename, size, scale} of images) {
      const px = parseFloat(size) * parseFloat(scale);
      const data = platform === 'ios' ? await png(px, .75) : await png(px, .65, 18, 8);
      write(dir + '/' + filename, data);
    }
  }
  for (const scale of [1, 2, 3]) {
    const suffix = scale === 1 ? '' : '@' + scale + 'x';
    write(`ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage${suffix}.png`, await png(80 * scale, 0));
  }
  const res = 'android/app/src/main/res';
  for (const [density, size] of Object.entries({mdpi:48, hdpi:72, xhdpi:96, xxhdpi:144, xxxhdpi:192})) {
    write(`${res}/mipmap-${density}/ic_launcher.png`, await png(size, .72, 20, 3));
  }
  write(res + '/drawable/pearl.xml', `<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="160" android:viewportHeight="160">
    <group android:translateX="32" android:translateY="32">
        <path android:fillColor="#141518" android:fillType="evenOdd"
            android:pathData="${mark.match(/ d="([^"]+)"/)[1]}" />
    </group>
</vector>
`);
}
generate().catch(error => { console.error(error); process.exitCode = 1; });
