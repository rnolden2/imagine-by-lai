import { dev } from '$app/env';
import { json } from '@sveltejs/kit';
import { z } from 'zod';
import type { RequestHandler } from './$types';
import { ADMIN_PASSWORD } from '#lib/server/secrets';
import { ADMIN_SESSION_SECONDS } from '#lib/server/admin-session';
import { authenticateParent } from '#lib/server/parent-login';
import { readBody, requireOrigin } from '#lib/server/request';
import { access } from '#lib/server/games/authorization';

export const POST: RequestHandler = async (event) => {
	requireOrigin(event);
	const { password } = await readBody(
		event,
		z.object({ password: z.string().min(1).max(1024) }).strict(),
		8192
	);
	const token = await authenticateParent(password, ADMIN_PASSWORD);
	event.cookies.set('session', token, {
		path: '/',
		httpOnly: true,
		sameSite: 'strict',
		secure: !dev,
		maxAge: ADMIN_SESSION_SECONDS
	});
	return json({ parent: true, expiresIn: ADMIN_SESSION_SECONDS });
};

export const GET: RequestHandler = async (event) => {
	const scope = await access(event);
	return json({
		parent: scope.parent,
		childIds: scope.childIds,
		actor: scope.deviceId ?? 'parent'
	});
};

/** Lock parent access while retaining any separately authorized child device. */
export const DELETE: RequestHandler = async (event) => {
	requireOrigin(event);
	event.cookies.delete('session', { path: '/' });
	return json({ parent: false });
};
