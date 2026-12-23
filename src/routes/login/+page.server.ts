import { ADMIN_SESSION_SECONDS } from '#lib/server/admin-session';
import { authenticateParent } from '#lib/server/parent-login';
import { dev } from '$app/env';
import { resolve } from '$app/paths';
import { fail, redirect } from '@sveltejs/kit';
import type { Actions, PageServerLoad } from './$types';
import { ADMIN_PASSWORD } from '#lib/server/secrets';
import { isHttpError } from '@sveltejs/kit';

export const load: PageServerLoad = () => {
	// Always show the passcode form so settings stays locked behind an explicit unlock step.
	return {};
};

export const actions: Actions = {
	default: async ({ request, cookies }) => {
		const data = await request.formData();
		const password = data.get('password');

		let token: string;
		try {
			token = await authenticateParent(password, ADMIN_PASSWORD);
		} catch (cause) {
			if (isHttpError(cause)) return fail(cause.status, { error: cause.body.message });
			throw cause;
		}

		// Set a secure, http-only cookie to represent the session
		cookies.set('session', token, {
			maxAge: ADMIN_SESSION_SECONDS,
			path: '/',
			httpOnly: true,
			sameSite: 'strict',
			secure: !dev
		});
		// Redirect to the settings page on successful login
		throw redirect(303, resolve('/settings'));
	}
};
