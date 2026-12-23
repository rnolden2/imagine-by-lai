import { error, type RequestEvent } from '@sveltejs/kit';
import { z } from 'zod';
import { requireParent, checkResult, childIdSchema } from './games/common';
import { requireChild } from './games/authorization';
import { requireOrigin, readBody } from './request';
import { profileSchema } from './profile-validation';
import { getDatabase } from './db';
import { MATH_OPERATIONS } from '#lib/math';
const fields = 'id,name,grade,gender,character_description,story_themes,story_length_minutes';
export async function listMobileProfiles(event: RequestEvent) {
	requireParent(event);
	const db = await getDatabase();
	return {
		profiles:
			checkResult(
				await db.from('child_profiles').select(fields).order('name', { ascending: true })
			) ?? []
	};
}
export async function saveMobileProfile(event: RequestEvent) {
	requireParent(event);
	requireOrigin(event);
	const editing = event.request.method === 'PATCH';
	const body = await readBody(
		event,
		z.object({ id: childIdSchema.optional(), profile: profileSchema.strict() }).strict(),
		16384
	);
	if ((editing && !body.id) || (!editing && body.id)) error(400, 'Invalid profile request.');
	const db = await getDatabase();
	const query = editing
		? db.from('child_profiles').update(body.profile).eq('id', body.id!)
		: db.from('child_profiles').insert(body.profile);
	const profile = checkResult(await query.select(fields).maybeSingle());
	if (!profile) error(404, 'Child profile not found.');
	return { profile };
}
export async function deleteMobileProfile(event: RequestEvent) {
	requireParent(event);
	requireOrigin(event);
	const { id } = await readBody(
		event,
		z.object({ id: childIdSchema, confirmation: z.literal('DELETE') }).strict(),
		1024
	);
	const db = await getDatabase();
	checkResult(await db.from('child_profiles').delete().eq('id', id));
	return { success: true };
}
export async function saveMobileMath(event: RequestEvent) {
	requireParent(event);
	requireOrigin(event);
	const body = await readBody(
		event,
		z
			.object({
				childId: childIdSchema,
				operations: z.array(z.enum(MATH_OPERATIONS)).min(1).max(7),
				maxNumber: z.union([z.literal(10), z.literal(20), z.literal(100), z.literal(1000)]),
				denominators: z.array(z.number().int().min(2).max(12)).min(1).max(11),
				minuteStep: z.union([z.literal(5), z.literal(15), z.literal(30), z.literal(60)]),
				recognitionMax: z.number().int().min(2).max(20)
			})
			.strict(),
		8192
	);
	await requireChild(event, body.childId);
	const db = await getDatabase();
	checkResult(
		await db.from('math_settings').upsert(
			{
				child_id: body.childId,
				operations: [...new Set(body.operations)],
				config: {
					maxNumber: body.maxNumber,
					fractions: { denominators: [...new Set(body.denominators)] },
					time: { minuteStep: body.minuteStep },
					recognition: { maxNumber: body.recognitionMax }
				},
				updated_at: new Date().toISOString()
			},
			{ onConflict: 'child_id' }
		)
	);
	return { success: true };
}
