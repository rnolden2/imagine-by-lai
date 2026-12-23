import { json, error } from '@sveltejs/kit';
import { z } from 'zod';
import {
	requireParent,
	requireOrigin,
	readBody,
	checkResult,
	childIdSchema,
	rpc
} from '#lib/server/games/common';
import { requireChild } from '#lib/server/games/authorization';
import { getDatabase } from '#lib/server/db';
import { gradeSchema } from '#lib/server/profile-validation';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	requireParent(event);
	const parsed = z
		.object({
			lessonOffset: z.coerce.number().int().min(0).max(100000).default(0),
			deviceOffset: z.coerce.number().int().min(0).max(100000).default(0)
		})
		.safeParse(Object.fromEntries(event.url.searchParams));
	if (!parsed.success) error(400, 'Invalid page.');
	const { lessonOffset, deviceOffset } = parsed.data;
	const db = await getDatabase();
	const [children, lessons, devices] = await Promise.all([
		db.from('child_profiles').select('id,name').order('name'),
		db
			.from('lessons')
			.select('id,lesson')
			.order('lesson')
			.order('id')
			.range(lessonOffset, lessonOffset + 50),
		db
			.from('game_devices')
			.select('id,child_ids,expires_at')
			.is('revoked_at', null)
			.gt('expires_at', new Date().toISOString())
			.order('expires_at')
			.order('id')
			.range(deviceOffset, deviceOffset + 50)
	]);
	const lessonRows = checkResult(lessons) ?? [],
		deviceRows = checkResult(devices) ?? [];
	return json(
		{
			children: checkResult(children) ?? [],
			lessons: lessonRows.slice(0, 50),
			devices: deviceRows.slice(0, 50),
			nextLessonOffset: lessonRows.length > 50 ? lessonOffset + 50 : null,
			nextDeviceOffset: deviceRows.length > 50 ? deviceOffset + 50 : null
		},
		{ headers: { 'Cache-Control': 'private,no-store' } }
	);
};
const mutation = z.discriminatedUnion('action', [
	z
		.object({ action: z.literal('lesson_add'), lesson: z.string().trim().min(1).max(1000) })
		.strict(),
	z
		.object({
			action: z.literal('lesson_delete'),
			id: childIdSchema,
			confirmation: z.literal('DELETE')
		})
		.strict(),
	z
		.object({
			action: z.literal('math_clear'),
			childId: childIdSchema,
			confirmation: z.literal('CLEAR')
		})
		.strict(),
	z
		.object({
			action: z.literal('spelling_clear'),
			grade: gradeSchema.nullable(),
			confirmation: z.literal('CLEAR')
		})
		.strict()
]);
export const POST: RequestHandler = async (event) => {
	requireParent(event);
	requireOrigin(event);
	const body = await readBody(event, mutation, 8192);
	const db = await getDatabase();
	switch (body.action) {
		case 'lesson_add':
			checkResult(
				await db.from('lessons').upsert({ lesson: body.lesson }, { onConflict: 'lesson' })
			);
			break;
		case 'lesson_delete':
			checkResult(await db.from('lessons').delete().eq('id', body.id));
			break;
		case 'math_clear':
			await requireChild(event, body.childId);
			checkResult(await db.from('math_attempts').delete().eq('child_id', body.childId));
			break;
		case 'spelling_clear':
			await rpc('wk_clear_spelling_history', { p_grade: body.grade });
			break;
	}
	return json({ ok: true });
};
