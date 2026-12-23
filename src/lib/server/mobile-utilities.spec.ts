import { beforeEach, expect, it, vi } from 'vitest';
const mocks = vi.hoisted(() => ({ db: vi.fn(), child: vi.fn(), rpc: vi.fn() }));
vi.mock('./db', () => ({ getDatabase: mocks.db }));
vi.mock('./games/authorization', () => ({ requireChild: mocks.child }));
import { POST } from '../../routes/api/settings/mobile/utilities/+server';
const event = (body: unknown, parent = true, origin = 'https://app.example') =>
	({
		locals: { user: { isAdmin: parent } },
		url: new URL('https://app.example'),
		request: new Request('https://app.example', {
			method: 'POST',
			headers: { origin, 'content-type': 'application/json' },
			body: JSON.stringify(body)
		})
	}) as Parameters<typeof POST>[0];
let query: Record<string, ReturnType<typeof vi.fn>>;
beforeEach(() => {
	vi.clearAllMocks();
	query = {};
	for (const name of ['delete', 'eq', 'upsert']) query[name] = vi.fn(() => query);
	query.then = vi.fn((resolve) => resolve({ data: null, error: null }));
	mocks.rpc.mockResolvedValue({ data: null, error: null });
	mocks.db.mockResolvedValue({ from: vi.fn(() => query), rpc: mocks.rpc });
	mocks.child.mockResolvedValue({});
});
it('denies nonparents and cross-origin requests before accessing data', async () => {
	await expect(
		POST(event({ action: 'lesson_add', lesson: 'Kindness' }, false))
	).rejects.toMatchObject({ status: 403 });
	await expect(
		POST(event({ action: 'lesson_add', lesson: 'Kindness' }, true, 'https://evil.example'))
	).rejects.toMatchObject({ status: 403 });
	expect(mocks.db).not.toHaveBeenCalled();
});
it('requires explicit confirmation before clearing history and scopes math deletion', async () => {
	await expect(POST(event({ action: 'math_clear', childId: 2 }))).rejects.toMatchObject({
		status: 400
	});
	await POST(event({ action: 'math_clear', childId: 2, confirmation: 'CLEAR' }));
	expect(mocks.child).toHaveBeenCalledWith(expect.anything(), 2);
	expect(query.eq).toHaveBeenCalledWith('child_id', 2);
});
it('uses the existing grade-aware spelling cleanup and idempotent lesson upsert', async () => {
	await POST(event({ action: 'spelling_clear', grade: 'K', confirmation: 'CLEAR' }));
	expect(mocks.rpc).toHaveBeenCalledWith('wk_clear_spelling_history', { p_grade: 'K' });
	await POST(event({ action: 'lesson_add', lesson: '  Be kind  ' }));
	expect(query.upsert).toHaveBeenCalledWith({ lesson: 'Be kind' }, { onConflict: 'lesson' });
});
