import { json } from '@sveltejs/kit';
import { requireParent, checkResult } from '#lib/server/games/common';
import { parentData } from '#lib/server/games/parent';
import { getDatabase } from '#lib/server/db';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) => {
	requireParent(event);
	const db = await getDatabase();
	const [practiceResult, kitchen] = await Promise.all([
		db.rpc('app_practice_summaries'),
		parentData(event)
	]);
	const practice = checkResult(practiceResult);
	return json(
		{
			practice,
			kitchen: {
				evidenceTruncated: kitchen.evidenceTruncated,
				profiles: kitchen.profiles.map((profile) => ({
					id: profile.id,
					name: profile.name,
					grade: profile.grade,
					points: profile.points,
					progress: profile.progress,
					words: profile.words,
					sessions: profile.sessions.map((session) => ({
						id: session.id,
						title: session.title,
						date: session.date,
						activeMs: session.activeMs
					}))
				}))
			}
		},
		{ headers: { 'Cache-Control': 'private,no-store' } }
	);
};
