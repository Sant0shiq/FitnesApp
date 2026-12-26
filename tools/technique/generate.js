// Генератор кадров техники (наши герои) и схем мышц для FitLevel.
// Нужны Node, Playwright (Chromium) и ImageMagick (convert): PNG ужимаются в палитру, чтобы приложение не тяжелело.
// Запуск: HERO_STRIPS=<папка heroN/<key>.png> BODY_DIST=<react-native-body-highlighter/dist> node tools/technique/generate.js
// Полоса героя — картинка из 3 кадров в ряд (Gemini, 1224×689). Контуры мышц: react-native-body-highlighter (MIT, © ELABBASSI Hicham).
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const body = require('./body.js');
const root = path.resolve(__dirname, '../..');
const cat = JSON.parse(fs.readFileSync(path.join(__dirname, 'catalog.json'), 'utf8'));
const STRIPS = process.env.HERO_STRIPS;
const HEROES = ['hero1', 'hero2', 'hero3', 'hero4', 'hero5', 'hero6'];
// Границы трёх кадров в полосе шириной 1224 (между кадрами тонкие разделители).
const PANELS = [[4, 396], [414, 396], [824, 396]];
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
    await render(page, body(highlight(e.primary, e.secondary)), 600, imageset(`muscles_${e.key}`, `muscles_${e.key}.png`, false), 48);
  }
  const heroFrames = {};
  for (const hero of HEROES) {
    for (const e of cat.exercises) {
      const strip = path.join(STRIPS, hero, `${e.key}.png`);
      if (!fs.existsSync(strip)) continue;
      const panels = (cat.heroPanels || {})[`${hero}/${e.key}`] || [1, 2, 3];
      // Иногда Gemini рисует кадры в светлых рамках: тогда режем кадры с отступом внутрь рамки.
      const px = (x, y) => parseFloat(execFileSync('convert', [strip, '-format', `%[fx:p{${x},${y}}.intensity]`, 'info:']).toString());
      const framed = [px(3, 3), px(612, 686), px(612, 3), px(200, 686)].some(v => v > 0.6);
      const inset = framed ? 26 : 0;
      for (const [i, p] of panels.entries()) {
        const [x, w] = PANELS[p - 1];
        const name = `hero_${hero}_${e.key}_${i + 1}`;
        const out = imageset(name, `${name}.jpg`, false);
        execFileSync('convert', [strip, '-crop', `${w - 2 * inset}x${689 - 2 * inset}+${x + inset}+${inset}`, '+repage',
          '-resize', '360x', '-quality', '80', '-strip', out]);
      }
      (heroFrames[hero] = heroFrames[hero] || {})[e.key] = panels.length;
    }
  }
  for (const [g, m] of Object.entries(cat.groups)) {
    await render(page, body(highlight(m.primary, m.secondary)), 600, imageset(`muscles_group_${groupIds[g]}`, `muscles_group_${groupIds[g]}.png`, false), 48);
  }
  await browser.close();

  const name = s => cat.sideNames[s] || cat.names[s.split('@')[0]];
  let swift = `// Сгенерировано tools/technique/generate.js из tools/technique/catalog.json. Не править вручную.\n\nimport Foundation\n\nextension ExerciseTechnique {\n    static let catalog: [String: ExerciseTechnique] = [\n`;
  swift += cat.exercises.map(e => `        ${JSON.stringify(e.key)}: ExerciseTechnique(\n            primaryMuscles: ${swiftList(e.primary.map(name))},\n            secondaryMuscles: ${swiftList(e.secondary.map(name))},\n            cues: ${swiftList(e.cues)}\n        )`).join(',\n');
  swift += `\n    ]\n\n    static let groups: [String: MuscleGroupMap] = [\n`;
  swift += Object.entries(cat.groups).map(([g, m]) => `        ${JSON.stringify(g)}: MuscleGroupMap(imageName: "muscles_group_${groupIds[g]}", primaryMuscles: ${swiftList(m.primary.map(name))}, secondaryMuscles: ${swiftList(m.secondary.map(name))})`).join(',\n');
  swift += `\n    ]\n\n    /// Сколько кадров героя нарисовано для упражнения (hero_<id>_<key>_1…N).\n    static let heroFrames: [String: [String: Int]] = [\n`;
  swift += Object.entries(heroFrames).map(([h, m]) => `        ${JSON.stringify(h)}: [${Object.entries(m).map(([k, n]) => `${JSON.stringify(k)}: ${n}`).join(', ')}]`).join(',\n') || '        :';
  swift += `\n    ]\n}\n`;
  fs.writeFileSync(path.join(root, 'Services/ExerciseTechniqueCatalog.swift'), swift);
  console.log('done');
})();
