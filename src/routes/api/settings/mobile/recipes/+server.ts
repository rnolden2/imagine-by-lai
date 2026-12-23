import { json, error } from '@sveltejs/kit';
import { requireParent, checkResult } from '#lib/server/games/common';
import { getDatabase } from '#lib/server/db';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	requireParent(event);
	const offset = Number(event.url.searchParams.get('offset') ?? 0);
	if (!Number.isSafeInteger(offset) || offset < 0 || offset > 100000) error(400, 'Invalid page.');
	const db = await getDatabase();
	const rows =
		checkResult(
			await db
				.from('game_recipe_revisions')
				.select('id,recipe_id,revision,definition,status')
				.order('created_at', { ascending: false })
				.order('id')
				.range(offset, offset + 25)
		) ?? [];
	return json(
		{
			recipes: rows.slice(0, 25).map((row) => ({
				id: row.id,
				title: row.definition.title,
				status: row.status,
				revision: row.revision
			})),
			nextOffset: rows.length > 25 ? offset + 25 : null
		},
		{ headers: { 'Cache-Control': 'private,no-store' } }
	);
};
