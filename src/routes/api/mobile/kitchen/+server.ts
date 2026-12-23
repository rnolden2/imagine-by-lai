import { json, error } from '@sveltejs/kit';
import { childIdSchema } from '#lib/server/games/common';
import { requireChild } from '#lib/server/games/authorization';
import { library } from '#lib/server/games/library';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	const parsed = childIdSchema.safeParse(Number(event.url.searchParams.get('childId')));
	if (!parsed.success) error(400, 'Choose a child profile.');
	const scope = await requireChild(event, parsed.data);
	const scoped = {
		...event,
		locals: { ...event.locals, access: { ...scope, childIds: [parsed.data] } }
	};
	return json(await library(scoped), { headers: { 'Cache-Control': 'private,no-store' } });
};
