import { error, type RequestEvent } from '@sveltejs/kit';
import { access, requireChild } from './games/authorization';
import { getDatabase, getDatabaseErrorMessage, throwFirestoreError } from './db';
import { deliverStoryImage } from './image-storage';
import { renderStoryMarkdown } from './story-markdown';

export async function mobileStoryLibrary(event: RequestEvent) {
	const scope = await access(event);
	const childId = Number(event.url.searchParams.get('childId'));
	const page = Number(event.url.searchParams.get('page') ?? 1);
	if (
		!Number.isSafeInteger(childId) ||
		childId <= 0 ||
		!Number.isSafeInteger(page) ||
		page < 1 ||
		page > 10000
	)
		error(400, 'Invalid library request.');
	await requireChild(event, childId);
	const db = await getDatabase();
	const result = await db
		.from('stories')
		.select('id,prompt,image_url,image_object_name,child_id,created_at')
		.or(`child_id.eq.${childId},child_id.is.null`)
		.order('created_at', { ascending: false })
		.order('id', { ascending: false })
		.range((page - 1) * 24, page * 24);
	if (result.error) throwFirestoreError('loading mobile story library', result.error);
	// Defensive check before signing images, in addition to the scoped query.
	const rows = (result.data ?? []).filter(
		(row) => row.child_id === null || Number(row.child_id) === childId
	);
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
	return { stories, page, hasMore: rows.length > 24, parent: scope.parent };
}

export async function mobileStory(event: RequestEvent) {
	const scope = await access(event);
	const id = Number(event.params.id);
	if (!Number.isSafeInteger(id) || id <= 0) error(400, 'Invalid story ID.');
	try {
		const db = await getDatabase();
		let query = db
			.from('stories')
			.select('id,prompt,content,image_url,image_object_name,child_id')
			.eq('id', id);
		if (!scope.parent)
			query = query.or(`child_id.is.null,child_id.in.(${scope.childIds.join(',')})`);
		const result = await query.maybeSingle();
		if (result.error) throwFirestoreError('loading mobile story', result.error);
		const story = result.data;
		if (
			!story ||
			(!scope.parent && story.child_id !== null && !scope.childIds.includes(Number(story.child_id)))
		)
			error(404, 'Story not found.');
		const delivered = await deliverStoryImage(story);
		return {
			id: story.id,
			title: story.prompt,
			childId: story.child_id,
			imageUrl: delivered.image_url,
			html: renderStoryMarkdown(story.content)
		};
	} catch (cause) {
		if (cause && typeof cause === 'object' && 'status' in cause) throw cause;
		error(503, getDatabaseErrorMessage(cause));
	}
}
