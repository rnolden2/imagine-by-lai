import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { loadMathPractice } from '#lib/server/math-practice';
import { gameAvailability } from '#lib/server/game-availability';

export const GET: RequestHandler = async (event) => {
	// Reuse the scoped loader: mobile does not gain broader access than the web.
	const { users, mathSettings } = await loadMathPractice(event);
	return json({
		version: 1,
		parent: !!event.locals.user?.isAdmin,
		children: users,
		mathSettings,
		games: gameAvailability()
	});
};
