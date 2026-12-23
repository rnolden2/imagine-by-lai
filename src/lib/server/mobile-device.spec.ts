import { beforeEach, expect, it, vi } from 'vitest';
const mocks = vi.hoisted(() => ({ authorize: vi.fn(), db: vi.fn(), eq: vi.fn() }));
vi.mock('#lib/server/games/authorization', () => ({ authorizeDevice: mocks.authorize }));
vi.mock('#lib/server/db', () => ({ getDatabase: mocks.db }));
import { POST, DELETE } from '../../routes/api/mobile/device/+server';
import { hash } from './games/common';
function event(method: string, parent: boolean, body?: unknown, origin = 'https://app.example') {
	const url = new URL('https://app.example/api/mobile/device');
	return {
		url,
		request: new Request(url, {
			method,
			headers: { origin, 'content-type': 'application/json' },
			...(body ? { body: JSON.stringify(body) } : {})
		}),
		locals: { user: parent ? { isAdmin: true } : undefined },
		cookies: { get: () => 'device-token', delete: vi.fn() }
	} as unknown as Parameters<typeof POST>[0];
}
beforeEach(() => {
	vi.clearAllMocks();
	mocks.authorize.mockResolvedValue('device-id');
	mocks.eq.mockResolvedValue({ data: null, error: null });
	mocks.db.mockResolvedValue({ from: () => ({ update: () => ({ eq: mocks.eq }) }) });
});
it('only parents can provision valid child lists', async () => {
	await expect(POST(event('POST', false, { childIds: [2] }))).rejects.toMatchObject({
		status: 403
	});
	await expect(POST(event('POST', true, { childIds: [] }))).rejects.toMatchObject({ status: 400 });
	expect(mocks.authorize).not.toHaveBeenCalled();
	const e = event('POST', true, { childIds: [2, 2, 3] });
	expect(await (await POST(e)).json()).toEqual({ id: 'device-id' });
	expect(mocks.authorize).toHaveBeenCalledWith(e, [2, 3]);
});
it('revokes only the cookie-owning device and deletes its credentials', async () => {
	const e = event('DELETE', false);
	expect(await (await DELETE(e)).json()).toEqual({ revoked: true });
	expect(mocks.eq).toHaveBeenCalledWith('token_hash', hash('device-token'));
	expect(e.cookies.delete).toHaveBeenCalledWith('word_kitchen_device', { path: '/' });
	expect(e.cookies.delete).toHaveBeenCalledWith('session', { path: '/' });
});
it('rejects cross-origin revocation before database access', async () => {
	await expect(
		DELETE(event('DELETE', false, undefined, 'https://evil.example'))
	).rejects.toMatchObject({ status: 403 });
	expect(mocks.db).not.toHaveBeenCalled();
});
