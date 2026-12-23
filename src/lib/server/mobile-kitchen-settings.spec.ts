import { beforeEach, expect, it, vi } from 'vitest';
const mocks = vi.hoisted(() => ({ child: vi.fn(), context: vi.fn() }));
vi.mock('./games/authorization', () => ({ requireChild: mocks.child }));
vi.mock('./games/learning-context', () => ({ learningContext: mocks.context }));
import { GET } from '../../routes/api/settings/mobile/kitchen/+server';
const event = (parent = true) =>
	({
		url: new URL('https://app.example/api/settings/mobile/kitchen?childId=2'),
		locals: { user: { isAdmin: parent } }
	}) as Parameters<typeof GET>[0];
beforeEach(() => {
	vi.clearAllMocks();
	mocks.child.mockResolvedValue({});
	mocks.context.mockResolvedValue({
		settings: { revision: 4, excludedFoodConceptIds: ['dairy'] },
		notice: 'Practice words ready'
	});
});
it('requires parent access before loading preferences', async () => {
	await expect(GET(event(false))).rejects.toMatchObject({ status: 403 });
	expect(mocks.context).not.toHaveBeenCalled();
	expect(mocks.child).not.toHaveBeenCalled();
});
it('returns resolved preferences and the same food groups as web controls', async () => {
	const result = await GET(event());
	const body = await result.json();
	expect(mocks.child).toHaveBeenCalledWith(expect.anything(), 2);
	expect(body.settings.revision).toBe(4);
	expect(body.exclusions).toEqual(
		expect.arrayContaining([
			{ id: 'dairy', label: 'All dairy' },
			{ id: 'egg', label: 'All egg' },
			{ id: 'wheat', label: 'All wheat' }
		])
	);
	expect(result.headers.get('Cache-Control')).toBe('private,no-store');
});
