import { beforeEach, expect, it, vi } from 'vitest';
import type { RequestEvent } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({ db: vi.fn(), child: vi.fn() }));
vi.mock('./db', () => ({ getDatabase: mocks.db }));
vi.mock('./games/authorization', () => ({ requireChild: mocks.child }));
import {
	listMobileSpellingWords,
	addMobileSpellingWord,
	deleteMobileSpellingWord
} from './mobile-spelling-settings';
function event(method: string, body?: unknown, parent = true, origin = 'https://app.example') {
	const url = new URL('https://app.example/api/settings/mobile/spelling?grade=K');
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
	for (const name of [
		'select',
		'order',
		'insert',
		'update',
		'delete',
		'eq',
		'upsert',
		'ilike',
		'range'
	])
		query[name] = vi.fn(() => query);
	query.maybeSingle = vi.fn(async () => ({ data: null, error: null }));
	query.then = vi.fn((resolve) => resolve({ data: [], error: null }));
	mocks.db.mockResolvedValue({ from: vi.fn(() => query) });
	mocks.child.mockResolvedValue(undefined);
});
it('rejects child devices before reading or mutating words', async () => {
	for (const fn of [listMobileSpellingWords, addMobileSpellingWord, deleteMobileSpellingWord])
		await expect(fn(event('POST', {}, false))).rejects.toMatchObject({ status: 403 });
	expect(mocks.db).not.toHaveBeenCalled();
});
it('validates origin and words before database access', async () => {
	await expect(
		addMobileSpellingWord(event('POST', { word: 'cat', grade: 'K' }, true, 'https://evil.example'))
	).rejects.toMatchObject({ status: 403 });
	for (const word of ['', 'cat%', '<script>', 'a'.repeat(81)])
		await expect(addMobileSpellingWord(event('POST', { word, grade: 'K' }))).rejects.toMatchObject({
			status: 400
		});
	expect(mocks.db).not.toHaveBeenCalled();
});
it('normalizes added words and treats already existing words as successful retries', async () => {
	await addMobileSpellingWord(event('POST', { word: ' CAT ', grade: 'K' }));
	expect(query.insert).toHaveBeenCalledWith({ word: 'cat', grade: 'K' });
	query.insert.mockClear();
	query.maybeSingle.mockResolvedValue({ data: { id: 1 }, error: null });
	await addMobileSpellingWord(event('POST', { word: 'cat', grade: 'K' }));
	expect(query.insert).not.toHaveBeenCalled();
});
it('returns bounded custom pages and the grade built-in list', async () => {
	query.then.mockImplementation((resolve) =>
		resolve({
			data: Array.from({ length: 51 }, (_, i) => ({ id: i + 1, word: `word${i}`, grade: 'K' })),
			error: null
		})
	);
	const result = await listMobileSpellingWords(event('GET'));
	expect(result.words).toHaveLength(50);
	expect(result.nextOffset).toBe(50);
	expect(result.builtInWords.length).toBeGreaterThan(0);
	expect(query.eq).toHaveBeenCalledWith('grade', 'K');
	expect(query.range).toHaveBeenCalledWith(0, 50);
});
it('scopes deletion by both word id and grade', async () => {
	await deleteMobileSpellingWord(event('DELETE', { id: 2, grade: 'K' }));
	expect(query.eq).toHaveBeenCalledWith('id', 2);
	expect(query.eq).toHaveBeenCalledWith('grade', 'K');
});
