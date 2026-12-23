import { beforeEach, expect, it, vi } from 'vitest';
import { error } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({ child: vi.fn(), load: vi.fn() }));
vi.mock('#lib/server/games/authorization', () => ({ requireChild: mocks.child }));
vi.mock('#lib/server/spelling-practice', () => ({ loadSpellingPractice: mocks.load }));
import { GET } from '../../routes/api/mobile/spelling/+server';
function event(childId = '2') {
	return {
		url: new URL(`https://app.example/api/mobile/spelling?childId=${childId}`)
	} as Parameters<typeof GET>[0];
}
beforeEach(() => {
	vi.clearAllMocks();
	mocks.child.mockImplementation(async (_e, id) => {
		if (id !== 2) error(404, 'Not found');
	});
	mocks.load.mockResolvedValue({
		users: [
			{ id: 2, grade: '2' },
			{ id: 3, grade: '3' }
		],
		gradeWordLists: { '2': ['cat', 'café'] },
		customWords: [
			{ word: 'CAT', grade: '2' },
			{ word: 'cafe\u0301', grade: '2' },
			{ word: 'garden', grade: '2' },
			{ word: 'private-grade-word', grade: '3' }
		]
	});
});
it('returns only the selected grade and deduplicates normalized custom words', async () => {
	const response = await GET(event());
	expect(await response.json()).toEqual({
		childId: 2,
		grade: '2',
		words: ['cat', 'café', 'garden']
	});
});
it('rejects invalid and unauthorized children before loading word lists', async () => {
	await expect(GET(event('0'))).rejects.toMatchObject({ status: 400 });
	await expect(GET(event('3'))).rejects.toMatchObject({ status: 404 });
	expect(mocks.load).not.toHaveBeenCalled();
});
