import { beforeEach, expect, it, vi } from 'vitest';
import { error } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({
	child: vi.fn(),
	library: vi.fn(),
	row: vi.fn(),
	envelope: vi.fn()
}));
vi.mock('./games/authorization', () => ({ requireChild: mocks.child }));
vi.mock('./games/library', () => ({ library: mocks.library }));
vi.mock('./games/sessions', () => ({ sessionRow: mocks.row, envelope: mocks.envelope }));
import { GET as library } from '../../routes/api/mobile/kitchen/+server';
import { GET as session } from '../../routes/api/mobile/kitchen/session/[sessionId]/+server';
const event = () =>
	({
		url: new URL('https://app.example/api/mobile/kitchen?childId=2'),
		locals: {},
		params: { sessionId: '11111111-1111-4111-8111-111111111111' }
	}) as Parameters<typeof library>[0] & Parameters<typeof session>[0];
beforeEach(() => {
	vi.clearAllMocks();
	mocks.child.mockResolvedValue({ parent: true, childIds: [2, 3], deviceId: null });
	mocks.library.mockResolvedValue({ cards: [] });
	mocks.row.mockResolvedValue({
		expires_at: new Date(Date.now() + 60000).toISOString(),
		state: { index: 0 },
		snapshot: { steps: [{ word: 'cat', instruction: 'Spell the word' }] }
	});
	mocks.envelope.mockResolvedValue({ id: 'id', childId: 2 });
});
it('scopes the library loader to only the selected authorized child', async () => {
	await library(event());
	expect(mocks.library.mock.calls[0][0].locals.access.childIds).toEqual([2]);
});
it('denies unauthorized children before loading recipes', async () => {
	mocks.child.mockImplementation(() => error(404, 'Not found'));
	await expect(library(event())).rejects.toMatchObject({ status: 404 });
	expect(mocks.library).not.toHaveBeenCalled();
});
it('provides current speech only after session authorization', async () => {
	expect(await (await session(event())).json()).toMatchObject({ speech: 'cat', childId: 2 });
	expect(mocks.row).toHaveBeenCalledOnce();
});
it('rejects expired sessions before delivering game state', async () => {
	mocks.row.mockResolvedValue({ expires_at: '2000-01-01' });
	await expect(session(event())).rejects.toMatchObject({ status: 410 });
	expect(mocks.envelope).not.toHaveBeenCalled();
});
