import { error, type RequestEvent } from '@sveltejs/kit';
import { z } from 'zod';
import { requireParent, requireOrigin, readBody, checkResult, childIdSchema } from './games/common';
import { getDatabase } from './db';
import {
	deliverStoryImage,
	assertStoryImageObject,
	getSignedImageUrl,
	listUnassignedStoryImages
} from './image-storage';
export async function listManagedStories(event: RequestEvent) {
	requireParent(event);
	const parsed = z
		.object({
			page: z.coerce.number().int().min(1).max(10000).default(1),
			missing: z.enum(['true', 'false']).default('false')
		})
		.safeParse(Object.fromEntries(event.url.searchParams));
	if (!parsed.success) error(400, 'Invalid story page.');
	const { page, missing } = parsed.data;
	const db = await getDatabase();
	let query = db
		.from('stories')
		.select('id,prompt,image_url,image_object_name,child_id,created_at');
	if (missing === 'true')
		query = query.is('image_object_name', null).or('image_url.is.null,image_url.eq.');
	const rows =
		checkResult(
			await query
				.order('created_at', { ascending: false })
				.order('id', { ascending: false })
				.range((page - 1) * 24, page * 24)
		) ?? [];
	const stories = await Promise.all(
		rows.slice(0, 24).map(async (row) => {
			const delivered = await deliverStoryImage(row);
			return {
				id: row.id,
				title: row.prompt,
				childId: row.child_id,
				imageUrl: delivered.image_url,
				createdAt: row.created_at
			};
		})
	);
	return { stories, page, hasMore: rows.length > 24 };
}
export async function listManagedImages(event: RequestEvent) {
	requireParent(event);
	const token = event.url.searchParams.get('pageToken') ?? '';
	if (token.length > 2048) error(400, 'Invalid image page.');
	const db = await getDatabase();
	return listUnassignedStoryImages(new Set(), new Set(), token || undefined, async (objects) => {
		if (!objects.length) return new Set();
		const rows =
			checkResult(
				await db.from('stories').select('image_object_name').in('image_object_name', objects)
			) ?? [];
		return new Set(
			rows.map((row) => row.image_object_name).filter((name): name is string => !!name)
		);
	});
}
function checkedMutation<T>(result: { data: T; error: unknown }) {
	const message = (result.error as { message?: unknown } | null)?.message;
	if (typeof message === 'string') {
		if (message.includes('IMAGE_MIGRATION_REQUIRED'))
			error(
				409,
				'Image maintenance must finish before this change. An administrator can resolve unsupported legacy images.'
			);
		if (message.includes('IMAGE_UNAVAILABLE'))
			error(
				409,
				'This illustration is being removed. Refresh the image library and choose another illustration.'
			);
	}
	return checkResult(result);
}
export async function mutateManagedStory(event: RequestEvent) {
	requireParent(event);
	requireOrigin(event);
	if (event.request.method === 'DELETE') {
		const body = await readBody(
			event,
			z.object({ storyId: childIdSchema, confirmation: z.literal('DELETE') }).strict(),
			1024
		);
		const db = await getDatabase();
		checkedMutation(await db.from('stories').delete().eq('id', body.storyId));
		return { success: true };
	}
	const body = await readBody(
		event,
		z.object({ storyId: childIdSchema, objectName: z.string().min(1).max(1024) }).strict(),
		2048
	);
	try {
		assertStoryImageObject(body.objectName);
	} catch {
		error(400, 'Choose a valid story image from the library.');
	}
	const url = await getSignedImageUrl(body.objectName);
	const db = await getDatabase();
	const row = checkedMutation(
		await db
			.from('stories')
			.update({ image_url: url, image_object_name: body.objectName })
			.eq('id', body.storyId)
			.select('id')
			.maybeSingle()
	);
	if (!row) error(404, 'Story not found.');
	return { success: true };
}
