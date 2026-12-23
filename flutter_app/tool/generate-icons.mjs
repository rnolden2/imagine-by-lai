// Run from any directory: node flutter_app/tool/generate-icons.mjs
// The same editable paths produce SVG, iOS PNGs, and Android adaptive vectors.
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import sharp from 'sharp';

const root = fileURLToPath(new URL('../', import.meta.url));
const purple = '#7354C7';
const shapes = [
	[
		'#50349C',
		'M236 480 Q374 430 512 504 Q650 430 788 480 L788 744 Q650 698 512 770 Q374 698 236 744 Z'
	],
	['#FFF8E9', 'M248 448 Q380 414 500 486 L500 722 Q378 656 248 694 Z'],
	['#FFEAC2', 'M524 486 Q644 414 776 448 L776 694 Q646 656 524 722 Z'],
	['#D9C8F4', 'M292 514 Q380 500 452 540 L452 560 Q380 522 292 536 Z'],
	['#D9C8F4', 'M292 572 Q380 558 452 598 L452 618 Q380 580 292 594 Z'],
	['#DEBB83', 'M572 540 Q644 500 732 514 L732 536 Q644 522 572 560 Z'],
	['#DEBB83', 'M572 598 Q644 558 732 572 L732 594 Q644 580 572 618 Z'],
	['#FFCF60', 'M512 222 Q530 306 606 326 Q530 346 512 430 Q494 346 418 326 Q494 306 512 222 Z'],
	['#FFF8E9', 'M329 296 Q338 333 370 342 Q338 351 329 388 Q320 351 288 342 Q320 333 329 296 Z'],
	['#FFF8E9', 'M696 250 Q703 280 730 288 Q703 296 696 326 Q689 296 662 288 Q689 280 696 250 Z']
];
const svgPaths = shapes.map(([fill, d]) => `<path fill="${fill}" d="${d}"/>`).join('\n');
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><rect width="1024" height="1024" fill="${purple}"/>${svgPaths}</svg>\n`;
await writeFile(path.join(root, 'assets/branding/launcher.svg'), svg);
const ios = path.join(root, 'ios/Runner/Assets.xcassets/AppIcon.appiconset');
const manifest = JSON.parse(await readFile(path.join(ios, 'Contents.json'), 'utf8'));
const written = new Set();
for (const entry of manifest.images) {
	if (written.has(entry.filename)) continue;
	written.add(entry.filename);
	const size = Number(entry.size.split('x')[0]) * Number(entry.scale.replace('x', ''));
	await sharp(Buffer.from(svg))
		.resize(size, size)
		.removeAlpha()
		.png()
		.toFile(path.join(ios, entry.filename));
}
const res = path.join(root, 'android/app/src/main/res');
for (const [density, size] of Object.entries({
	mdpi: 48,
	hdpi: 72,
	xhdpi: 96,
	xxhdpi: 144,
	xxxhdpi: 192
})) {
	await sharp(Buffer.from(svg))
		.resize(size, size)
		.removeAlpha()
		.png()
		.toFile(path.join(res, `mipmap-${density}/ic_launcher.png`));
}
for (const dir of ['drawable', 'values', 'mipmap-anydpi-v26', 'mipmap-anydpi-v33']) {
	await mkdir(path.join(res, dir), { recursive: true });
}
// Keep artwork inside the adaptive icon's central safe region; launchers mask
// the solid background into their preferred circle, squircle, or rounded square.
const vector = (
	monochrome = false
) => `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="1024" android:viewportHeight="1024">
<group android:scaleX="0.72" android:scaleY="0.72" android:translateX="143.36" android:translateY="143.36">
${shapes
	.filter((_, i) => !monochrome || i === 0 || i >= 7)
	.map(
		([fill, d]) =>
			`<path android:fillColor="${monochrome ? '#FFFFFFFF' : fill}" android:pathData="${d}"/>`
	)
	.join('\n')}
</group></vector>\n`;
await writeFile(path.join(res, 'drawable/ic_launcher_foreground.xml'), vector());
await writeFile(path.join(res, 'drawable/ic_launcher_monochrome.xml'), vector(true));
await writeFile(
	path.join(res, 'values/launcher_colors.xml'),
	`<resources><color name="launcher_background">${purple}</color></resources>\n`
);
for (const version of [26, 33]) {
	await writeFile(
		path.join(res, `mipmap-anydpi-v${version}/ic_launcher.xml`),
		`<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
<background android:drawable="@color/launcher_background"/>
<foreground android:drawable="@drawable/ic_launcher_foreground"/>
${version === 33 ? '<monochrome android:drawable="@drawable/ic_launcher_monochrome"/>' : ''}
</adaptive-icon>\n`
	);
}
// Validate exported sizes and opacity, including the App Store's 1024px asset.
for (const entry of manifest.images) {
	const metadata = await sharp(path.join(ios, entry.filename)).metadata();
	const expected = Number(entry.size.split('x')[0]) * Number(entry.scale.replace('x', ''));
	if (metadata.width !== expected || metadata.height !== expected || metadata.hasAlpha) {
		throw new Error(`Invalid iOS icon: ${entry.filename}`);
	}
}
console.log(
	`Generated and checked ${written.size} iOS icons, 5 Android PNGs, adaptive and monochrome vectors.`
);
