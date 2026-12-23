import { beforeEach, expect, it, vi } from 'vitest';
import { error } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({ authenticate: vi.fn(), access: vi.fn() }));
vi.mock('#lib/server/parent-login', () => ({ authenticateParent: mocks.authenticate }));
vi.mock('#lib/server/secrets', () => ({ ADMIN_PASSWORD: 'test-password-long' }));
vi.mock('#lib/server/games/authorization', () => ({ access: mocks.access }));
import { POST, GET, DELETE } from '../../routes/api/mobile/session/+server';
function event(method: string, body?: unknown, origin = 'https://app.example') {
	const url = new URL('https://app.example/api/mobile/session');
	return {
		url,
		request: new Request(url, {
			method,
			headers: { origin, 'content-type': 'application/json' },
			...(body === undefined ? {} : { body: JSON.stringify(body) })
		}),
		cookies: { set: vi.fn(), delete: vi.fn() },
		locals: {}
	} as unknown as Parameters<typeof POST>[0];
}
beforeEach(() => {
	vi.clearAllMocks();
	mocks.authenticate.mockResolvedValue('signed-token');
});
it('sets the existing http-only session cookie without returning its value', async () => {
	const e = event('POST', { password: 'secret' });
	const response = await POST(e);
	expect(await response.json()).toEqual({ parent: true, expiresIn: 28800 });
	expect(mocks.authenticate).toHaveBeenCalledWith('secret', 'test-password-long');
	expect(e.cookies.set).toHaveBeenCalledWith(
		'session',
		'signed-token',
		expect.objectContaining({ path: '/', httpOnly: true, sameSite: 'strict', maxAge: 28800 })
	);
});
it('rejects malformed and cross-origin login before password checks', async () => {
	await expect(POST(event('POST', { password: '', extra: true }))).rejects.toMatchObject({
		status: 400
	});
	await expect(
		POST(event('POST', { password: 'secret' }, 'https://evil.example'))
	).rejects.toMatchObject({ status: 403 });
	expect(mocks.authenticate).not.toHaveBeenCalled();
});
it('session inspection still requires authorized access', async () => {
	mocks.access.mockImplementationOnce(() => error(403, 'locked'));
	await expect(GET(event('GET'))).rejects.toMatchObject({ status: 403 });
	mocks.access.mockResolvedValueOnce({ parent: false, childIds: [2], deviceId: 'device' });
	expect(await (await GET(event('GET'))).json()).toEqual({
		parent: false,
		childIds: [2],
		actor: 'device'
	});
});
it('locking clears only the parent cookie and rejects cross-origin mutations', async () => {
	const e = event('DELETE');
	expect(await (await DELETE(e)).json()).toEqual({ parent: false });
	expect(e.cookies.delete).toHaveBeenCalledExactlyOnceWith('session', { path: '/' });
	await expect(DELETE(event('DELETE', undefined, 'https://evil.example'))).rejects.toMatchObject({
		status: 403
	});
});
