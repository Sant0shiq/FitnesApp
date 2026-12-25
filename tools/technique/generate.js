// Генератор картинок техники и схем мышц для FitLevel.
// Нужны Node, Playwright (Chromium) и ImageMagick (convert): PNG ужимаются в палитру, чтобы приложение не тяжелело.
// Запуск: WG_ASSETS=<workout-guide/packages/workout-guide/assets> BODY_DIST=<react-native-body-highlighter/dist> node tools/technique/generate.js
// Источники: Workout Guide (CC BY-SA 4.0, © Bryl Lim, на основе Everkinetic) и react-native-body-highlighter (MIT, © ELABBASSI Hicham).
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const body = require('./body.js');
const root = path.resolve(__dirname, '../..');
const cat = JSON.parse(fs.readFileSync(path.join(__dirname, 'catalog.json'), 'utf8'));
const WG = process.env.WG_ASSETS;
const assets = path.join(root, 'App/Assets.xcassets/Technique');

const groupIds = { 'Грудь': 'chest', 'Спина': 'back', 'Ноги': 'legs', 'Плечи': 'shoulders', 'Руки': 'arms', 'Пресс': 'abs' };
const FRONT = new Set(['abs','adductors','biceps','calves','chest','deltoids','forearm','obliques','quadriceps','tibialis','trapezius','triceps']);
const BACK = new Set(['adductors','calves','deltoids','forearm','gluteal','hamstring','lower-back','trapezius','triceps','upper-back']);

function highlight(primary, secondary) {
  const hl = { front: {}, back: {} };
  const put = (spec, color) => {
    const [slug, only] = spec.split('@');
    if (only !== 'back' && FRONT.has(slug)) hl.front[slug] = color;
    if (only !== 'front' && BACK.has(slug)) hl.back[slug] = color;
  };
  secondary.forEach(s => put(s, body.SEC));
  primary.forEach(s => put(s, body.PRI));
  return hl;
}
function imageset(name, file, template) {
  const dir = path.join(assets, name + '.imageset');
  fs.mkdirSync(dir, { recursive: true });
  const props = template ? ',\n  "properties" : { "template-rendering-intent" : "template" }' : '';
  fs.writeFileSync(path.join(dir, 'Contents.json'),
    `{\n  "images" : [ { "filename" : "${file}", "idiom" : "universal" } ],\n  "info" : { "author" : "xcode", "version" : 1 }${props}\n}\n`);
  return path.join(dir, file);
}
async function render(page, svg, size, out, colors) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<html><body style="margin:0;background:transparent">${svg.replace('<svg ', `<svg width="${size}" height="${size}" `)}</body></html>`);
  await page.screenshot({ path: out, omitBackground: true });
  execFileSync('convert', [out, '-colors', String(colors), 'PNG8:' + out]);
}
const swiftList = a => '[' + a.map(s => JSON.stringify(s)).join(', ') + ']';

(async () => {
  fs.rmSync(assets, { recursive: true, force: true });
  fs.mkdirSync(assets, { recursive: true });
  fs.writeFileSync(path.join(assets, 'Contents.json'), '{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n');
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const e of cat.exercises) {
    for (const [i, f] of e.frames.entries()) {
      const svg = fs.readFileSync(path.join(WG, e.slug, `frame-${f}.svg`), 'utf8').replace(/fill="#fff"/g, 'fill="#ffffff"');
      await render(page, svg, 480, imageset(`tech_${e.key}_${i + 1}`, `tech_${e.key}_${i + 1}.png`, true), 32);
    }
    await render(page, body(highlight(e.primary, e.secondary)), 600, imageset(`muscles_${e.key}`, `muscles_${e.key}.png`, false), 48);
  }
  for (const [g, m] of Object.entries(cat.groups)) {
    await render(page, body(highlight(m.primary, m.secondary)), 600, imageset(`muscles_group_${groupIds[g]}`, `muscles_group_${groupIds[g]}.png`, false), 48);
  }
  await browser.close();

  const name = s => cat.sideNames[s] || cat.names[s.split('@')[0]];
  let swift = `// Сгенерировано tools/technique/generate.js из tools/technique/catalog.json. Не править вручную.\n\nimport Foundation\n\nextension ExerciseTechnique {\n    static let catalog: [String: ExerciseTechnique] = [\n`;
  swift += cat.exercises.map(e => `        ${JSON.stringify(e.key)}: ExerciseTechnique(\n            frameCount: ${e.frames.length},\n            primaryMuscles: ${swiftList(e.primary.map(name))},\n            secondaryMuscles: ${swiftList(e.secondary.map(name))},\n            cues: ${swiftList(e.cues)}\n        )`).join(',\n');
  swift += `\n    ]\n\n    static let groups: [String: MuscleGroupMap] = [\n`;
  swift += Object.entries(cat.groups).map(([g, m]) => `        ${JSON.stringify(g)}: MuscleGroupMap(imageName: "muscles_group_${groupIds[g]}", primaryMuscles: ${swiftList(m.primary.map(name))}, secondaryMuscles: ${swiftList(m.secondary.map(name))})`).join(',\n');
  swift += `\n    ]\n}\n`;
  fs.writeFileSync(path.join(root, 'Services/ExerciseTechniqueCatalog.swift'), swift);
  console.log('done');
})();
