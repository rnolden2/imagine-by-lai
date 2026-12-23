import { json, error } from '@sveltejs/kit';
import { z } from 'zod';
import { sessionRow, envelope } from '#lib/server/games/sessions';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	const parsed = z.string().uuid().safeParse(event.params.sessionId);
	if (!parsed.success) error(400, 'Invalid session.');
	const row = await sessionRow(event, parsed.data);
	if (Date.parse(row.expires_at) < Date.now()) error(410, 'SESSION_EXPIRED');
	const step = row.snapshot.steps[row.state.index];
	return json(
		{ ...(await envelope(row)), speech: step?.word ?? step?.instruction ?? '' },
		{ headers: { 'Cache-Control': 'private,no-store' } }
	);
};
