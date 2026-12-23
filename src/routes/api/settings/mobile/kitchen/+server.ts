import { json, error } from '@sveltejs/kit';
import { requireParent, childIdSchema } from '#lib/server/games/common';
import { requireChild } from '#lib/server/games/authorization';
import { learningContext } from '#lib/server/games/learning-context';
import { concepts } from '#lib/server/games/curated';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	requireParent(event);
	const child = childIdSchema.safeParse(Number(event.url.searchParams.get('childId')));
	if (!child.success) error(400, 'Choose a child profile.');
	await requireChild(event, child.data);
	const context = await learningContext(child.data);
	return json(
		{
			settings: context.settings,
			notice: context.notice,
			exclusions: [
				...concepts
					.filter((c) => c.kind === 'ingredient')
					.map((c) => ({ id: c.id, label: c.label })),
				...['dairy', 'egg', 'wheat'].map((id) => ({ id, label: `All ${id}` }))
			]
		},
		{ headers: { 'Cache-Control': 'private,no-store' } }
	);
};
