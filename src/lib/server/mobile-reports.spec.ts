import { beforeEach, expect, it, vi } from 'vitest';
const mocks = vi.hoisted(() => ({ db: vi.fn(), parent: vi.fn(), rpc: vi.fn() }));
vi.mock('./db', () => ({ getDatabase: mocks.db }));
vi.mock('./games/parent', () => ({ parentData: mocks.parent }));
import { GET } from '../../routes/api/settings/mobile/reports/+server';
const event = (parent = true) =>
	({ locals: { user: { isAdmin: parent } } }) as Parameters<typeof GET>[0];
beforeEach(() => {
	vi.clearAllMocks();
	mocks.db.mockResolvedValue({ rpc: mocks.rpc });
	mocks.rpc.mockResolvedValue({
		data: {
			mathStats: [{ total: 1300, correct: 1200 }],
			spellingStats: [],
			mathAttemptCount: 1300,
			spellingAttemptCount: 0
		},
		error: null
	});
	mocks.parent.mockResolvedValue({
		evidenceTruncated: true,
		jobs: [{ input: 'private' }],
		devices: [{ id: 'private' }],
		profiles: [
			{
				id: 2,
				name: 'Sam',
				grade: 'K',
				points: 30,
				progress: [],
				words: [],
				settings: { revision: 1 },
				sessions: [
					{
						id: 's',
						title: 'Muffins',
						date: '2026-01-01',
						activeMs: 60000,
						evidence: [{ word: 'cat' }]
					}
				]
			}
		]
	});
});
it('rejects child devices before loading any report', async () => {
	await expect(GET(event(false))).rejects.toMatchObject({ status: 403 });
	expect(mocks.db).not.toHaveBeenCalled();
	expect(mocks.parent).not.toHaveBeenCalled();
});
it('preserves complete session counts and strips unrelated parent data', async () => {
	const response = await GET(event());
	const data = await response.json();
	expect(data.practice.mathStats[0]).toEqual({ total: 1300, correct: 1200 });
	expect(data.kitchen.evidenceTruncated).toBe(true);
	expect(data.kitchen.profiles[0].sessions[0]).toEqual({
		id: 's',
		title: 'Muffins',
		date: '2026-01-01',
		activeMs: 60000
	});
	expect(data.kitchen.profiles[0]).not.toHaveProperty('settings');
	expect(data.kitchen).not.toHaveProperty('jobs');
	expect(data.kitchen).not.toHaveProperty('devices');
	expect(response.headers.get('Cache-Control')).toBe('private,no-store');
});
