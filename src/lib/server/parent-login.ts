import { error, isHttpError } from '@sveltejs/kit';
import { createAdminSession, MIN_ADMIN_PASSWORD_LENGTH, passwordsMatch } from './admin-session';
import { limit } from './games/common';

/** Shared rate-limit bucket for browser and mobile password attempts. */
export async function authenticateParent(password: unknown, configuredPassword: string) {
	if (configuredPassword.length < MIN_ADMIN_PASSWORD_LENGTH)
		error(503, 'Admin access is not configured securely.');
	try {
		await limit('app:login', 30, 300);
	} catch (cause) {
		if (isHttpError(cause) && cause.status === 429)
			error(429, 'Too many login attempts. Please wait five minutes.');
		error(503, 'Login is temporarily unavailable. Please try again shortly.');
	}
	if (!passwordsMatch(password, configuredPassword)) error(401, 'Invalid password.');
	return createAdminSession(configuredPassword);
}
