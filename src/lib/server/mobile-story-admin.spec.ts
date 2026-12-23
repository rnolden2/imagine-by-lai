import { beforeEach, expect, it, vi } from 'vitest';
import type { RequestEvent } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({ db: vi.fn(), assert: vi.fn(), sign: vi.fn(), list: vi.fn() }));
vi.mock('./db', () => ({ getDatabase: mocks.db }));
vi.mock('./image-storage', () => ({
	assertStoryImageObject: mocks.assert,
	getSignedImageUrl: mocks.sign,
	listUnassignedStoryImages: mocks.list,
	deliverStoryImage: async (row: unknown) => row
}));
import { listManagedStories, listManagedImages, mutateManagedStory } from './mobile-story-admin';
function event(method = 'GET', body?: unknown, parent = true, origin = 'https://app.example') {
	const url = new URL('https://app.example/api/settings/mobile/stories');
	return {
		url,
		locals: { user: { isAdmin: parent } },
		request: new Request(url, {
			method,
			headers: { origin, 'content-type': 'application/json' },
			...(body ? { body: JSON.stringify(body) } : {})
		})
	} as RequestEvent;
}
let query: Record<string, ReturnType<typeof vi.fn>>;
beforeEach(() => {
	vi.clearAllMocks();
	query = {};
	for (const name of ['select', 'order', 'range', 'delete', 'update', 'eq'])
		query[name] = vi.fn(() => query);
	query.then = vi.fn((resolve) => resolve({ data: [], error: null }));
	query.maybeSingle = vi.fn(async () => ({ data: { id: 2 }, error: null }));
	mocks.db.mockResolvedValue({ from: vi.fn(() => query) });
	mocks.sign.mockResolvedValue('https://storage.example/signed');
	mocks.assert.mockImplementation((name) => {
		if (name === 'invalid') throw Error('invalid');
	});
});
it('denies child devices before reading or mutating story assets', async () => {
	for (const fn of [listManagedStories, listManagedImages, mutateManagedStory])
		await expect(fn(event('GET', undefined, false))).rejects.toMatchObject({ status: 403 });
	expect(mocks.db).not.toHaveBeenCalled();
	expect(mocks.list).not.toHaveBeenCalled();
});
it('validates origin, deletion confirmation and image object before writes', async () => {
	await expect(
		mutateManagedStory(
			event('DELETE', { storyId: 2, confirmation: 'DELETE' }, true, 'https://evil.example')
		)
	).rejects.toMatchObject({ status: 403 });
	await expect(mutateManagedStory(event('DELETE', { storyId: 2 }))).rejects.toMatchObject({
		status: 400
	});
	await expect(
		mutateManagedStory(event('PATCH', { storyId: 2, objectName: 'invalid' }))
	).rejects.toMatchObject({ status: 400 });
	expect(mocks.db).not.toHaveBeenCalled();
	expect(mocks.sign).not.toHaveBeenCalled();
});
it('assigns the validated object and signed URL to only the selected story', async () => {
	await mutateManagedStory(event('PATCH', { storyId: 2, objectName: 'story/image.png' }));
	expect(query.update).toHaveBeenCalledWith({
		image_url: 'https://storage.example/signed',
		image_object_name: 'story/image.png'
	});
	expect(query.eq).toHaveBeenCalledWith('id', 2);
});
it('preserves image-maintenance conflict messages instead of reporting success', async () => {
	query.then.mockImplementation((resolve) =>
		resolve({ data: null, error: { message: 'IMAGE_UNAVAILABLE' } })
	);
	await expect(
		mutateManagedStory(event('DELETE', { storyId: 2, confirmation: 'DELETE' }))
	).rejects.toMatchObject({ status: 409 });
});
