import { beforeEach, expect, it, vi } from 'vitest';
import { error, type RequestEvent } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({
	access: vi.fn(),
	child: vi.fn(),
	db: vi.fn(),
	image: vi.fn(),
	rows: [] as Record<string, unknown>[],
	single: null as Record<string, unknown> | null
}));
vi.mock('./games/authorization', () => ({ access: mocks.access, requireChild: mocks.child }));
vi.mock('./db', () => ({
	getDatabase: mocks.db,
	getDatabaseErrorMessage: () => 'Unavailable',
	throwFirestoreError: () => {
		throw new Error('database');
	}
}));
vi.mock('./image-storage', () => ({ deliverStoryImage: mocks.image }));
import { mobileStoryLibrary, mobileStory } from './mobile-stories';
const query = {
	select: vi.fn(),
	or: vi.fn(),
	order: vi.fn(),
	eq: vi.fn(),
	range: vi.fn(),
	maybeSingle: vi.fn()
};
const event = (url = 'https://app.example/api/mobile/stories?childId=2&page=1', id = '7') =>
	({ url: new URL(url), params: { id } }) as unknown as RequestEvent;
const row = {
	id: 7,
	prompt: 'A kind dragon',
	child_id: 2,
	content:
		'# Hello\n\nA **kind** dragon. <script>alert(1)</script><img src="https://evil.example/x">',
	image_url: null,
	created_at: '2026-10-28'
};
beforeEach(() => {
	vi.clearAllMocks();
	mocks.rows = [row];
	mocks.single = row;
	mocks.access.mockResolvedValue({ parent: false, childIds: [2], deviceId: 'device' });
	mocks.child.mockImplementation(async (_event, childId) => {
		if (childId !== 2) error(404, 'Not found');
	});
	mocks.image.mockImplementation(async (story) => story);
	for (const key of ['select', 'or', 'order', 'eq'] as const) query[key].mockReturnValue(query);
	query.range.mockImplementation(async () => ({ data: mocks.rows, error: null }));
	query.maybeSingle.mockImplementation(async () => ({ data: mocks.single, error: null }));
	mocks.db.mockResolvedValue({ from: () => query });
});
it('scopes and paginates the library before image delivery', async () => {
	mocks.rows = Array.from({ length: 25 }, (_, i) => ({ ...row, id: i + 1 }));
	const result = await mobileStoryLibrary(event());
	expect(result.stories).toHaveLength(24);
	expect(result.hasMore).toBe(true);
	expect(query.or).toHaveBeenCalledWith('child_id.eq.2,child_id.is.null');
	expect(query.range).toHaveBeenCalledWith(0, 24);
	expect(mocks.image).toHaveBeenCalledTimes(24);
});
it('rejects unauthorized child and invalid pages before database work', async () => {
	await expect(
		mobileStoryLibrary(event('https://app.example/api/mobile/stories?childId=3'))
	).rejects.toMatchObject({ status: 404 });
	await expect(
		mobileStoryLibrary(event('https://app.example/api/mobile/stories?childId=2&page=-1'))
	).rejects.toMatchObject({ status: 400 });
	expect(mocks.db).not.toHaveBeenCalled();
});
it('excludes unexpected child rows before signing images', async () => {
	mocks.rows = [
		{ ...row, child_id: 3 },
		{ ...row, id: 8, child_id: null }
	];
	const result = await mobileStoryLibrary(event());
	expect(result.stories.map((s) => s.id)).toEqual([8]);
	expect(mocks.image).toHaveBeenCalledOnce();
});
it('sanitizes reader content and scopes the database lookup', async () => {
	const result = await mobileStory(event());
	expect(query.or).toHaveBeenCalledWith('child_id.is.null,child_id.in.(2)');
	expect(result.html).toContain('<strong>kind</strong>');
	expect(result.html).not.toMatch(/script|img|evil|alert/);
});
it('never signs or returns another child’s story', async () => {
	mocks.single = { ...row, child_id: 3 };
	await expect(mobileStory(event())).rejects.toMatchObject({ status: 404 });
	expect(mocks.image).not.toHaveBeenCalled();
});
it('allows shared stories and gives missing stories a 404', async () => {
	mocks.single = { ...row, child_id: null };
	expect((await mobileStory(event())).id).toBe(7);
	mocks.single = null;
	await expect(mobileStory(event())).rejects.toMatchObject({ status: 404 });
});
