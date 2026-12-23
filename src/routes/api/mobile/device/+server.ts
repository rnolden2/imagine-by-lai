import { json } from '@sveltejs/kit';
import { z } from 'zod';
import type { RequestHandler } from './$types';
import { authorizeDevice } from '#lib/server/games/authorization';
import {
	requireParent,
	requireOrigin,
	readBody,
	childIdSchema,
	hash,
	checkResult
} from '#lib/server/games/common';
import { getDatabase } from '#lib/server/db';

export const POST: RequestHandler = async (event) => {
	requireOrigin(event);
	requireParent(event);
	const { childIds } = await readBody(
		event,
		z.object({ childIds: z.array(childIdSchema).min(1).max(50) }).strict(),
		8192
	);
	return json({ id: await authorizeDevice(event, [...new Set(childIds)]) });
};

/** A device may revoke its own access; no caller-supplied device ID is accepted. */
export const DELETE: RequestHandler = async (event) => {
	requireOrigin(event);
	const token = event.cookies.get('word_kitchen_device');
	if (token) {
		const db = await getDatabase();
		checkResult(
			await db
				.from('game_devices')
				.update({ revoked_at: new Date().toISOString() })
				.eq('token_hash', hash(token))
		);
	}
	event.cookies.delete('word_kitchen_device', { path: '/' });
	event.cookies.delete('session', { path: '/' });
	return json({ revoked: true });
};
