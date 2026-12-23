import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { createMobileStory, recoverMobileStory } from '#lib/server/mobile-story-requests';
export const POST: RequestHandler = async (event) =>
	json(await createMobileStory(event), { status: 202 });
export const GET: RequestHandler = async (event) => json(await recoverMobileStory(event));
