import { Storage } from '@google-cloud/storage';
import { randomUUID } from 'node:crypto';
import { error } from '@sveltejs/kit';
import { z } from 'zod';
import { atomic, key, later, type Row } from '../db/store';
import { generateStoryImage } from '../ai';
import { GCS_BUCKET_NAME } from '../secrets';
import { createWorkerTask } from '../worker';
import { starterCatalog } from '#lib/science/starter';
const table = 'science_activity_images';
const bucket = () => new Storage().bucket(GCS_BUCKET_NAME);
const activities = new Map(starterCatalog.map((r) => [r.activity.id, r.activity]));
export const requestSchema = z
	.object({ activityId: z.string().max(90), kind: z.enum(['experiment', 'supplies']) })
	.strict();
type ScienceImageKind = 'experiment' | 'supplies';
type Activity = (typeof starterCatalog)[number]['activity'];
export async function present(row: Row) {
	const url = row.object_name
		? (
				await bucket()
					.file(row.object_name)
					.getSignedUrl({ version: 'v4', action: 'read', expires: Date.now() + 3600000 })
			)[0]
		: null;
	return {
		activityId: row.activity_id,
		kind: row.kind,
		status: row.status,
		url,
		errorCode: row.error_code ?? null,
		updatedAt: row.updated_at
	};
}
export async function listImages() {
	return Promise.all((await atomic((s) => s.rows(table))).map(present));
}
export async function requestImage({ activityId, kind }: z.infer<typeof requestSchema>) {
	if (!activities.has(activityId)) error(404, 'Unknown activity.');
	const id = key(activityId, kind),
		token = randomUUID();
	const row = await atomic(async (s) => {
		const old = await s.one(table, id);
		if (old?.status === 'pending' && old.updated_at > later(-300))
			error(409, 'Already painting this picture.');
		return s.put(table, {
			...old,
			id,
			activity_id: activityId,
			kind,
			token,
			status: 'pending',
			started: false,
			error_code: null
		});
	});
	try {
		await createWorkerTask({
			id: 'science-' + token,
			path: '/api/internal/science/worker',
			payload: { id, token },
			notBefore: row.created_at
		});
	} catch {
		await finish(id, token, null);
		error(503, 'Could not schedule the picture.');
	}
	return present(row);
}
async function finish(id: string, token: string, path: string | null) {
	await atomic(async (s) => {
		const row = await s.one(table, id);
		if (row?.token === token)
			s.put(table, {
				...row,
				status: path ? 'ready' : 'failed',
				object_name: path ?? row.object_name ?? null,
				error_code: path ? null : 'PROVIDER_FAILED'
			});
	});
}
export async function paint(id: string, token: string) {
	const row = await atomic(async (s) => {
		const r = await s.one(table, id);
		if (!r || r.token !== token || r.started || r.status !== 'pending') return null;
		return s.put(table, { ...r, started: true });
	});
	if (!row) return;
	try {
		const bytes = await generateStoryImage(prompt(activities.get(row.activity_id)!, row.kind));
		const path = 'imagine-by-lai/science/' + token + '.png';
		await bucket()
			.file(path)
			.save(bytes, {
				contentType: 'image/png',
				resumable: false,
				preconditionOpts: { ifGenerationMatch: 0 }
			});
		await finish(id, token, path);
	} catch {
		await finish(id, token, null);
	}
}
export function prompt(activity: Activity, kind: ScienceImageKind) {
	const materials = activity.materials.map((m) => `${m.quantity} ${m.name}`).join(', ');
	const place = activity.setting === 'outdoor' ? 'outdoors in a garden' : 'at a kitchen table';
	const shared =
		"Children's picture-book illustration, warm flat colours, soft outlines, friendly and tidy. " +
		'Original characters only: no trademarked or branded characters, logos, product names, packaging text or real people. ' +
		'No words, letters, numbers or labels anywhere in the image. Everyone is safe and careful.';
	if (kind === 'supplies') {
		return (
			`A neat top-down flat lay of the supplies for a children's science activity called "${activity.title}", ` +
			`arranged on a plain table: ${materials}. Each item is drawn simply and clearly, evenly spaced, nothing else in the frame. ${shared}`
		);
	}
	const steps = activity.steps.slice(0, 2).join(' ');
	const safety = activity.safety.slice(0, 2).join(' ');
	return (
		`A child and a grown-up ${place} doing a science activity called "${activity.title}" (${activity.question}). ` +
		`What they are doing: ${steps} Visible supplies: ${materials}. ` +
		`They follow these safety habits: ${safety} ${shared}`
	);
}
