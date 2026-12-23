import { json, error } from '@sveltejs/kit';
import { z } from 'zod';
import {
	requireParent,
	requireOrigin,
	readBody,
	childIdSchema,
	checkResult,
	rpc
} from '#lib/server/games/common';
import { requireChild } from '#lib/server/games/authorization';
import { getDatabase } from '#lib/server/db';
import { generationPolicy } from '#lib/server/games/generation';
import type { GenerationQuota } from '#lib/games/word-kitchen/generation-quota';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	requireParent(event);
	const parsed = z
		.object({
			childId: z.coerce.number().int().positive().safe(),
			key: z.string().uuid().optional()
		})
		.safeParse(Object.fromEntries(event.url.searchParams));
	if (!parsed.success) error(400, 'Invalid generation request.');
	const { childId, key } = parsed.data;
	await requireChild(event, childId);
	const db = await getDatabase();
	const fields = 'id,status,stage,error_code,recipe_id,created_at,input';
	let jobsQuery = db.from('game_generation_jobs').select(fields).eq('child_id', childId);
	if (key) jobsQuery = jobsQuery.eq('idempotency_key', key);
	const jobs =
		checkResult(await jobsQuery.order('created_at', { ascending: false }).limit(key ? 1 : 30)) ??
		[];
	const recipeIds = jobs.flatMap((job) => (job.recipe_id ? [job.recipe_id] : []));
	const revisions = recipeIds.length
		? (checkResult(
				await db
					.from('game_recipe_revisions')
					.select('id,recipe_id,revision')
					.in('recipe_id', recipeIds)
					.order('revision', { ascending: false })
			) ?? [])
		: [];
	const publicJobs = jobs.map((job) => ({
		id: job.id,
		status: job.status,
		stage: job.stage,
		errorCode: job.error_code,
		createdAt: job.created_at,
		favoriteName: job.input.favoriteName,
		revisionId: revisions.find((r) => r.recipe_id === job.recipe_id)?.id ?? null
	}));
	if (key)
		return json(
			{ job: publicJobs[0] ?? null },
			{ headers: { 'Cache-Control': 'private,no-store' } }
		);
	const [favorites, quota] = await Promise.all([
		db
			.from('game_favorite_foods')
			.select('id,display_name')
			.eq('child_id', childId)
			.order('created_at'),
		rpc<GenerationQuota>('wk_generation_quota', { p_daily: generationPolicy.dailyJobs })
	]);
	return json(
		{ favorites: checkResult(favorites) ?? [], jobs: publicJobs, quota },
		{ headers: { 'Cache-Control': 'private,no-store' } }
	);
};
// Scope deletion explicitly to the selected child rather than using an unscoped favorite id.
export const DELETE: RequestHandler = async (event) => {
	requireParent(event);
	requireOrigin(event);
	const body = await readBody(
		event,
		z.object({ childId: childIdSchema, id: z.string().uuid() }).strict()
	);
	await requireChild(event, body.childId);
	const db = await getDatabase();
	checkResult(
		await db.from('game_favorite_foods').delete().eq('id', body.id).eq('child_id', body.childId)
	);
	return json({ ok: true });
};
