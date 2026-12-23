import { json } from '@sveltejs/kit';
import { listImages, requestSchema, requestImage } from '#lib/server/science/images';
import { requireParent, limit, readBody } from '#lib/server/games/common';
export async function GET() {
	return json({ images: await listImages() });
}
export async function POST(event: import('./$types').RequestEvent) {
	requireParent(event);
	const body = await readBody(event, requestSchema, 4096);
	await limit('science:hour', 12, 3600);
	await limit('science:day', 60, 86400);
	return json({ image: await requestImage(body) }, { status: 202 });
}
