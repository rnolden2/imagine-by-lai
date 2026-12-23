import { beforeEach, expect, it, vi } from 'vitest';
const mocks = vi.hoisted(() => ({ db: vi.fn(), child: vi.fn() }));
vi.mock('./db', () => ({ getDatabase: mocks.db }));
vi.mock('./games/authorization', () => ({ requireChild: mocks.child }));
vi.mock('./games/generation', () => ({ generationPolicy: { dailyJobs: 5 } }));
import { GET } from '../../routes/api/settings/mobile/generation/+server';
const event = (parent = true) =>
	({
		locals: { user: { isAdmin: parent } },
		url: new URL(
			'https://app.example/api/settings/mobile/generation?childId=2&key=11111111-1111-4111-8111-111111111111'
		)
	}) as Parameters<typeof GET>[0];
let query: Record<string, ReturnType<typeof vi.fn>>;
beforeEach(() => {
	vi.clearAllMocks();
	query = {};
	for (const key of ['select', 'eq', 'order', 'limit']) query[key] = vi.fn(() => query);
	query.then = vi.fn((resolve) =>
		resolve({
			data: [
				{
					id: 'job',
					status: 'queued',
					stage: 'plan',
					recipe_id: null,
					input: { favoriteName: 'Muffins', settings: { private: true } },
					checkpoint: { secret: true }
				}
			],
			error: null
		})
	);
	mocks.db.mockResolvedValue({ from: vi.fn(() => query) });
	mocks.child.mockResolvedValue({});
});
it('rejects child devices before reading jobs', async () => {
	await expect(GET(event(false))).rejects.toMatchObject({ status: 403 });
	expect(mocks.db).not.toHaveBeenCalled();
});
it('recovers by child and request key and returns only public job fields', async () => {
	const response = await GET(event());
	const body = await response.json();
	expect(query.eq).toHaveBeenCalledWith('child_id', 2);
	expect(query.eq).toHaveBeenCalledWith('idempotency_key', '11111111-1111-4111-8111-111111111111');
	expect(body.job.favoriteName).toBe('Muffins');
	expect(body.job).not.toHaveProperty('input');
	expect(body.job).not.toHaveProperty('checkpoint');
	expect(response.headers.get('Cache-Control')).toBe('private,no-store');
});
