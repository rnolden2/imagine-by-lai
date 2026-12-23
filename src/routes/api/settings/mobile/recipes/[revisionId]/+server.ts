import { json, error } from '@sveltejs/kit';
import { z } from 'zod';
import { requireParent } from '#lib/server/games/common';
import { recipeReview } from '#lib/server/games/recipe-review';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	requireParent(event);
	if (!z.string().uuid().safeParse(event.params.revisionId).success)
		error(400, 'Invalid revision.');
	return json(await recipeReview(event), { headers: { 'Cache-Control': 'private,no-store' } });
};
