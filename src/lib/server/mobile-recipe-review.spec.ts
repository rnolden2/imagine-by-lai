import { expect, it, vi } from 'vitest';
const mocks = vi.hoisted(() => ({ review: vi.fn() }));
vi.mock('./games/recipe-review', () => ({ recipeReview: mocks.review }));
import { GET } from '../../routes/api/settings/mobile/recipes/[revisionId]/+server';
const event = (parent = true, id = '11111111-1111-4111-8111-111111111111') =>
	({ locals: { user: { isAdmin: parent } }, params: { revisionId: id } }) as Parameters<
		typeof GET
	>[0];
it('rejects child devices and malformed revisions before reading recipe details', async () => {
	mocks.review.mockClear();
	await expect(GET(event(false))).rejects.toMatchObject({ status: 403 });
	await expect(GET(event(true, 'invalid'))).rejects.toMatchObject({ status: 400 });
	expect(mocks.review).not.toHaveBeenCalled();
});
it('uses the shared review loader and disables caching', async () => {
	mocks.review.mockResolvedValue({
		revision: { checksum: 'checksum' },
		recipe: { title: 'Muffins' }
	});
	const result = await GET(event());
	expect(await result.json()).toMatchObject({ revision: { checksum: 'checksum' } });
	expect(result.headers.get('Cache-Control')).toBe('private,no-store');
});
