import { beforeEach, expect, it, vi } from 'vitest';
import type { RequestEvent } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({ db: vi.fn(), child: vi.fn() }));
vi.mock('./db', () => ({ getDatabase: mocks.db }));
vi.mock('./games/authorization', () => ({ requireChild: mocks.child }));
import {
	listMobileProfiles,
	saveMobileProfile,
	deleteMobileProfile,
	saveMobileMath
} from './mobile-parent';
const profile = {
	name: 'Sam',
	grade: 'K',
	gender: 'boy',
	character_description: null,
	story_themes: ['space'],
	story_length_minutes: 5
};
function event(method: string, body?: unknown, parent = true, origin = 'https://app.example') {
	const url = new URL('https://app.example/api/settings/mobile/profiles');
	return {
		url,
		locals: { user: { isAdmin: parent } },
		request: new Request(url, {
			method,
			headers: { origin, 'content-type': 'application/json' },
			...(body === undefined ? {} : { body: JSON.stringify(body) })
		})
	} as RequestEvent;
}
let query: Record<string, ReturnType<typeof vi.fn>>;
beforeEach(() => {
	vi.clearAllMocks();
	query = {};
	for (const name of ['select', 'order', 'insert', 'update', 'delete', 'eq', 'upsert'])
		query[name] = vi.fn(() => query);
	query.maybeSingle = vi.fn(async () => ({ data: { id: 2, ...profile }, error: null }));
	query.then = vi.fn((resolve) => resolve({ data: [], error: null }));
	mocks.db.mockResolvedValue({ from: vi.fn(() => query) });
	mocks.child.mockResolvedValue(undefined);
});
it('rejects every parent endpoint before database access for a child device', async () => {
	for (const fn of [listMobileProfiles, saveMobileProfile, deleteMobileProfile, saveMobileMath]) {
		await expect(fn(event('POST', {}, false))).rejects.toMatchObject({ status: 403 });
	}
	expect(mocks.db).not.toHaveBeenCalled();
});
it('rejects cross-origin writes and invalid profile fields', async () => {
	await expect(
		saveMobileProfile(event('POST', { profile }, true, 'https://evil.example'))
	).rejects.toMatchObject({ status: 403 });
	await expect(
		saveMobileProfile(event('POST', { profile: { ...profile, grade: '99' } }))
	).rejects.toMatchObject({ status: 400 });
	expect(mocks.db).not.toHaveBeenCalled();
});
it('creates validated profiles and scopes edits to the requested id', async () => {
	expect(await saveMobileProfile(event('POST', { profile }))).toMatchObject({ profile: { id: 2 } });
	expect(query.insert).toHaveBeenCalledWith(profile);
	await saveMobileProfile(event('PATCH', { id: 2, profile }));
	expect(query.update).toHaveBeenCalledWith(profile);
	expect(query.eq).toHaveBeenCalledWith('id', 2);
});
it('requires explicit deletion confirmation', async () => {
	await expect(deleteMobileProfile(event('DELETE', { id: 2 }))).rejects.toMatchObject({
		status: 400
	});
	expect(mocks.db).not.toHaveBeenCalled();
	await deleteMobileProfile(event('DELETE', { id: 2, confirmation: 'DELETE' }));
	expect(query.delete).toHaveBeenCalledOnce();
	expect(query.eq).toHaveBeenCalledWith('id', 2);
});
it('preserves custom fraction, clock and counting settings', async () => {
	await saveMobileMath(
		event('POST', {
			childId: 2,
			operations: ['fractions', 'time'],
			maxNumber: 20,
			denominators: [3, 6],
			minuteStep: 30,
			recognitionMax: 5
		})
	);
	expect(mocks.child).toHaveBeenCalledWith(expect.anything(), 2);
	expect(query.upsert).toHaveBeenCalledWith(
		expect.objectContaining({
			child_id: 2,
			operations: ['fractions', 'time'],
			config: {
				maxNumber: 20,
				fractions: { denominators: [3, 6] },
				time: { minuteStep: 30 },
				recognition: { maxNumber: 5 }
			}
		}),
		{ onConflict: 'child_id' }
	);
});
it('rejects empty practice modes before accessing the database', async () => {
	await expect(
		saveMobileMath(
			event('POST', {
				childId: 2,
				operations: [],
				maxNumber: 20,
				denominators: [3],
				minuteStep: 30,
				recognitionMax: 5
			})
		)
	).rejects.toMatchObject({ status: 400 });
	expect(mocks.db).not.toHaveBeenCalled();
});
