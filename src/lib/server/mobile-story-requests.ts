import { error, isHttpError, type RequestEvent } from '@sveltejs/kit';
import { z } from 'zod';
import { access, requireChild } from './games/authorization';
import { readBody, requireOrigin } from './request';
import { requireParent } from './games/common';
import { assertStoryImageObject } from './image-storage';
import {
	enqueueStoryJob,
	recoverStoryJob,
	authorizeStoryJob,
	cancelStoryJob,
	storyJobFailure
} from './story-jobs';
const actorSchema = z.union([z.literal('parent'), z.string().uuid()]);
const requestSchema = z
	.object({
		key: z.string().uuid(),
		actor: actorSchema,
		childId: z.number().int().positive().safe(),
		prompt: z.string().trim().min(10).max(4000),
		themes: z.array(z.string().trim().min(1).max(200)).max(10).nullable()
	})
	.strict();
function failure(cause: unknown): never {
	if (isHttpError(cause)) throw cause;
	const known = storyJobFailure(cause);
	error(
		known?.status ?? 503,
		known ? String(known.body.error) : 'Story generation is temporarily unavailable.'
	);
}
async function requireActor(event: RequestEvent, actor: string) {
	const scope = await access(event);
	if ((scope.deviceId ?? 'parent') !== actor)
		error(409, 'Restore the original parent or device session to resume this request.');
}
function publicJob(job: Record<string, unknown>) {
	return {
		id: job.id,
		status: job.status,
		stage: job.stage,
		storyId: job.result_story_id ?? null,
		errorCode: job.error_code ?? null
	};
}
export async function createMobileStory(event: RequestEvent) {
	requireOrigin(event);
	const body = await readBody(event, requestSchema, 16384);
	await requireActor(event, body.actor);
	await requireChild(event, body.childId);
	try {
		const job = await enqueueStoryJob(event, {
			key: body.key,
			kind: 'create',
			childId: body.childId,
			input: { prompt: body.prompt, themes: body.themes }
		});
		return { job: publicJob(job) };
	} catch (cause) {
		failure(cause);
	}
}
export async function recoverMobileStory(event: RequestEvent) {
	const parsed = z
		.object({ key: z.string().uuid(), actor: actorSchema })
		.safeParse(Object.fromEntries(event.url.searchParams));
	if (!parsed.success) error(400, 'Invalid recovery request.');
	await requireActor(event, parsed.data.actor);
	try {
		const id = await recoverStoryJob(event, parsed.data.key);
		return { job: id ? publicJob(await authorizeStoryJob(event, id)) : null };
	} catch (cause) {
		failure(cause);
	}
}
export async function getMobileStoryJob(event: RequestEvent) {
	try {
		return { job: publicJob(await authorizeStoryJob(event, event.params.jobId!)) };
	} catch (cause) {
		failure(cause);
	}
}
export async function cancelMobileStoryJob(event: RequestEvent) {
	requireOrigin(event);
	try {
		await cancelStoryJob(event, event.params.jobId!);
		return await getMobileStoryJob(event);
	} catch (cause) {
		failure(cause);
	}
}

const imageRequestBase = {
	key: z.string().uuid(),
	actor: z.literal('parent'),
	childId: z.literal(0),
	themes: z.null()
};
const imageRequestSchema = z.discriminatedUnion('kind', [
	z
		.object({
			...imageRequestBase,
			kind: z.literal('regenerate_image'),
			storyId: z.number().int().positive().safe(),
			prompt: z.string().max(4000)
		})
		.strict(),
	z
		.object({
			...imageRequestBase,
			kind: z.literal('from_image'),
			sourceObject: z.string().min(1).max(1024),
			prompt: z.string().trim().min(1).max(4000)
		})
		.strict()
]);
export async function createMobileStoryImage(event: RequestEvent) {
	requireParent(event);
	requireOrigin(event);
	const body = await readBody(event, imageRequestSchema, 16384);
	await requireActor(event, body.actor);
	if (body.kind === 'from_image') {
		try {
			assertStoryImageObject(body.sourceObject);
		} catch {
			error(400, 'Choose a valid story image from the library.');
		}
	}
	try {
		const job = await enqueueStoryJob(
			event,
			body.kind === 'regenerate_image'
				? { key: body.key, kind: body.kind, storyId: body.storyId, input: {} }
				: {
						key: body.key,
						kind: body.kind,
						input: { prompt: body.prompt, source_object: body.sourceObject }
					}
		);
		return { job: publicJob(job) };
	} catch (cause) {
		failure(cause);
	}
}
