import { beforeEach, expect, it, vi } from 'vitest';
import { error } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({ limit: vi.fn() }));
vi.mock('./games/common', () => ({ limit: mocks.limit }));
import { authenticateParent } from './parent-login';
import { verifyAdminSession } from './admin-session';
const password = 'a-long-test-parent-password';
beforeEach(() => {
	mocks.limit.mockReset();
	mocks.limit.mockResolvedValue(undefined);
});
it('issues a verifiable session and uses the shared login bucket', async () => {
	const token = await authenticateParent(password, password);
	expect(verifyAdminSession(token, password)).toBe(true);
	expect(mocks.limit).toHaveBeenCalledWith('app:login', 30, 300);
});
it('rejects invalid passwords after rate limiting', async () => {
	await expect(authenticateParent('wrong', password)).rejects.toMatchObject({ status: 401 });
	expect(mocks.limit).toHaveBeenCalledOnce();
});
it('fails closed for missing configuration', async () => {
	await expect(authenticateParent('', '')).rejects.toMatchObject({ status: 503 });
	expect(mocks.limit).not.toHaveBeenCalled();
});
it('fails closed when rate limiting is unavailable or exhausted', async () => {
	mocks.limit.mockRejectedValueOnce(new Error('db down'));
	await expect(authenticateParent(password, password)).rejects.toMatchObject({ status: 503 });
	mocks.limit.mockImplementationOnce(() => error(429, 'limited'));
	await expect(authenticateParent(password, password)).rejects.toMatchObject({ status: 429 });
});
