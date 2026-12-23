import { error, json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { requireChild } from '#lib/server/games/authorization';
import { loadMathPractice } from '#lib/server/math-practice';
import { resolveMathSettings } from '#lib/math';
export const GET: RequestHandler = async (event) => {
	const childId = Number(event.url.searchParams.get('childId'));
	if (!Number.isSafeInteger(childId) || childId <= 0) error(400, 'Invalid child.');
	await requireChild(event, childId);
	const data = await loadMathPractice(event);
	const child = data.users.find((user) => user.id === childId);
	if (!child) error(404, 'Child not found.');
	return json({
		childId,
		settings: resolveMathSettings(
			child.grade,
			data.mathSettings.find((row) => row.child_id === childId)
		)
	});
};
