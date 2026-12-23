import { error, json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { requireChild } from '#lib/server/games/authorization';
import { loadSpellingPractice } from '#lib/server/spelling-practice';
export const GET: RequestHandler = async (event) => {
	const childId = Number(event.url.searchParams.get('childId'));
	if (!Number.isSafeInteger(childId) || childId <= 0) error(400, 'Invalid child.');
	await requireChild(event, childId);
	const data = await loadSpellingPractice(event);
	const child = data.users.find((user) => user.id === childId);
	if (!child) error(404, 'Child not found.');
	const words = [
		...(data.gradeWordLists[child.grade] ?? []),
		...data.customWords.filter((word) => word.grade === child.grade).map((word) => word.word)
	];
	return json({
		childId,
		grade: child.grade,
		words: [...new Set(words.map((word) => word.trim().normalize('NFC').toLowerCase()))].filter(
			Boolean
		)
	});
};
