import { json } from '@sveltejs/kit';
import { z } from 'zod';
import { verifyWorker } from '#lib/server/worker';
import { readBody } from '#lib/server/request';
import { paint } from '#lib/server/science/images';
export async function POST(event: import('./$types').RequestEvent) {
	await verifyWorker(event);
	const { id, token } = await readBody(
		event,
		z.object({ id: z.string().length(64), token: z.string().uuid() })
	);
	await paint(id, token);
	return json({ ok: true });
}
