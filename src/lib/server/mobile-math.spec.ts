import { readFileSync } from 'node:fs';
import { beforeEach, expect, it, vi } from 'vitest';
import { error } from '@sveltejs/kit';
import { parseMathAttempt } from './math-attempt';
const mocks = vi.hoisted(() => ({ child: vi.fn(), load: vi.fn() }));
vi.mock('#lib/server/games/authorization', () => ({ requireChild: mocks.child }));
vi.mock('#lib/server/math-practice', () => ({ loadMathPractice: mocks.load }));
import { GET } from '../../routes/api/mobile/math/+server';
const event = (child = '2') =>
	({ url: new URL(`https://app.example/api/mobile/math?childId=${child}`) }) as Parameters<
		typeof GET
	>[0];
beforeEach(() => {
	vi.clearAllMocks();
	mocks.child.mockImplementation(async (_e, id) => {
		if (id !== 2) error(404, 'Not found');
	});
	mocks.load.mockResolvedValue({
		users: [{ id: 2, grade: 'K' }],
		mathSettings: [
			{
				child_id: 2,
				operations: ['fractions', 'time'],
				config: {
					maxNumber: 20,
					fractions: { denominators: [3, 6] },
					time: { minuteStep: 30 },
					recognition: { maxNumber: 5 }
				}
			}
		]
	});
});
it('returns resolved settings for the authorized child', async () => {
	expect(await (await GET(event())).json()).toEqual({
		childId: 2,
		settings: {
			operations: ['fractions', 'time'],
			maxNumber: 20,
			denominators: [3, 6],
			minuteStep: 30,
			recognitionMax: 5
		}
	});
});
it('rejects other children before loading settings', async () => {
	await expect(GET(event('3'))).rejects.toMatchObject({ status: 404 });
	expect(mocks.load).not.toHaveBeenCalled();
});
it('grades all 140 math contract fixtures correctly', () => {
	const fixtures = JSON.parse(
		readFileSync(new URL('./fixtures/math-contracts.json', import.meta.url), 'utf8')
	) as unknown[];
	expect(fixtures).toHaveLength(140);
	for (const fixture of fixtures)
		expect(parseMathAttempt(fixture)).toMatchObject({ is_correct: true });
});
